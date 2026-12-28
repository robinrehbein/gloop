"""The fight for a stored village, exactly as src/stages/raid/raid_battle.gd fights it.

The game sends the orders of a raid, and the server plays them again, so nobody can claim stars they did
not win. Both sides only use whole numbers and no chance. tests/data/raid_fights.json holds fights that the
tests of both sides must end the same way: whoever changes a rule changes it here and there.
"""

from __future__ import annotations

import math
from typing import Any

GRID: int = 36
CELL: int = 100
TIME_LIMIT: int = 1200
# RaidBattle.VERSION of the rules below.
VERSION: int = 1

BUILDINGS: dict[str, dict[str, int]] = {
    "fire": {"size": 3, "hp": 900, "share": 5},
    "hut": {"size": 3, "hp": 520, "share": 3},
    "store": {"size": 2, "hp": 360, "share": 3},
    "tower": {"size": 2, "hp": 460, "share": 4, "reach": 720, "damage": 26, "pause": 8},
    "sling": {"size": 2, "hp": 420, "share": 4, "reach": 900, "near": 260, "damage": 40, "pause": 24, "splash": 150},
    "drum": {"size": 2, "hp": 440, "share": 4, "reach": 330, "damage": 16, "pause": 12, "splash": 330},
    "fence": {"size": 1, "hp": 240, "share": 0},
}
TROOPS: dict[str, dict[str, int]] = {
    "warrior": {"hp": 300, "damage": 26, "pause": 8, "reach": 80, "speed": 17},
    "thrower": {"hp": 115, "damage": 32, "pause": 11, "reach": 430, "speed": 19},
    "runner": {"hp": 160, "damage": 20, "pause": 7, "reach": 80, "speed": 32},
    "shaman": {"hp": 150, "damage": 16, "pause": 10, "reach": 480, "speed": 18, "heals": 380},
}
PARTY: dict[str, int] = {"warrior": 7, "thrower": 5, "runner": 4, "shaman": 2}
FAR: int = 1 << 30


def _part(value: int, speed: int, length: int) -> int:
    """value * speed / length, cut towards zero like the game does it."""
    whole = abs(value) * speed // length
    return whole if value >= 0 else -whole


def _ways() -> list[list[tuple[int, int, int, int]]]:
    """For every cell its neighbours in reading order: cell, step, and the two cells a diagonal squeezes past."""
    out = []
    for z in range(GRID):
        for x in range(GRID):
            near = []
            for dz in (-1, 0, 1):
                for dx in (-1, 0, 1):
                    if (dx or dz) and 0 <= x + dx < GRID and 0 <= z + dz < GRID:
                        slant = bool(dx and dz)
                        near.append((
                            (z + dz) * GRID + x + dx, 14 if slant else 10,
                            z * GRID + x + dx if slant else -1, (z + dz) * GRID + x if slant else -1,
                        ))
            out.append(near)
    return out


WAYS = _ways()


class Building:
    __slots__ = ("kind", "x", "z", "size", "hp", "wait", "damage", "low", "high", "mid", "rule")

    def __init__(self, kind: str, x: int, z: int, level: int) -> None:
        self.kind, self.x, self.z, self.rule = kind, x, z, BUILDINGS[kind]
        self.size = self.rule["size"]
        self.hp = self.rule["hp"] * (92 + level * 8) // 100
        self.damage = self.rule.get("damage", 0) * (94 + level * 6) // 100
        self.wait = 0
        self.low = (x * CELL, z * CELL)
        self.high = ((x + self.size) * CELL, (z + self.size) * CELL)
        self.mid = (x * CELL + self.size * CELL // 2, z * CELL + self.size * CELL // 2)

    def gap(self, x: int, z: int) -> int:
        """Distance to the edge."""
        dx = max(self.low[0] - x, x - self.high[0], 0)
        dz = max(self.low[1] - z, z - self.high[1], 0)
        return math.isqrt(dx * dx + dz * dz)


class Troop:
    __slots__ = ("kind", "x", "z", "hp", "most", "wait", "aim", "block", "rule")

    def __init__(self, kind: str, x: int, z: int) -> None:
        self.kind, self.x, self.z, self.rule = kind, x, z, TROOPS[kind]
        self.hp = self.most = self.rule["hp"]
        self.wait = 0
        self.aim = self.block = -1


class RaidBattle:
    def __init__(self, village: dict[str, Any]) -> None:
        self.left = dict(PARTY)
        self.buildings: list[Building] = []
        self.troops: list[Troop] = []
        self.shots: list[list[Any]] = []
        self.tick = 0
        self.finished = False
        # Which building stands on a cell, -1 for none. Ruins are taken out.
        self._cells = [-1] * (GRID * GRID)
        self._fields: dict[int, list[int]] = {}
        level = max(1, min(20, village["level"]))
        for kind, x, z in village["items"]:
            size = BUILDINGS[kind]["size"]
            ground = [cz * GRID + cx for cz in range(z, z + size) for cx in range(x, x + size)]
            if min(x, z) < 0 or max(x, z) + size > GRID or any(self._cells[c] >= 0 for c in ground):
                continue
            for c in ground:
                self._cells[c] = len(self.buildings)
            self.buildings.append(Building(kind, x, z, level))
        self._share_total = sum(b.rule["share"] for b in self.buildings)
        self._open = self._open_ground()

    def _open_ground(self) -> list[bool]:
        """Where troops may land: two cells away from every building and not inside the walls."""
        is_open = [False] * (GRID * GRID)
        todo = [c for i in range(GRID) for c in (i, (GRID - 1) * GRID + i, i * GRID, i * GRID + GRID - 1)]
        while todo:
            c = todo.pop()
            if is_open[c]:
                continue
            x, z = c % GRID * CELL + CELL // 2, c // GRID * CELL + CELL // 2
            if any(b.gap(x, z) < 200 for b in self.buildings):
                continue
            is_open[c] = True
            todo.extend(way[0] for way in WAYS[c] if way[1] == 10)
        return is_open

    def play(self, orders: list[list[Any]]) -> "RaidBattle":
        todo = 0
        while not self.finished:
            while todo < len(orders) and orders[todo][0] <= self.tick:
                order = orders[todo]
                if order[1] == "stop":
                    self.finished = True
                else:
                    self.deploy(order[1], order[2], order[3])
                todo += 1
            self.step()
        return self

    def deploy(self, kind: str, x: int, z: int) -> bool:
        if self.finished or self.left.get(kind, 0) <= 0:
            return False
        if not (0 <= x < GRID * CELL and 0 <= z < GRID * CELL) or not self._open[z // CELL * GRID + x // CELL]:
            return False
        self.left[kind] -= 1
        self.troops.append(Troop(kind, x, z))
        return True

    def percent(self) -> int:
        """Destroyed share of the village."""
        return sum(b.rule["share"] for b in self.buildings if b.hp <= 0) * 100 // max(1, self._share_total)

    def stars(self) -> int:
        share = self.percent()
        return (share >= 50) + (share >= 100) + sum(1 for b in self.buildings if b.kind == "fire" and b.hp <= 0)

    def step(self) -> None:
        if self.finished:
            return
        self.tick += 1
        for t in self.troops:
            if t.hp > 0:
                self._move(t)
        self._spread()
        for b in self.buildings:
            if b.hp > 0 and b.damage > 0:
                self._defend(b)
        self._fly()
        fighting = any(t.hp > 0 and t.kind != "shaman" for t in self.troops)
        fighting = fighting or any(n > 0 and kind != "shaman" for kind, n in self.left.items())
        if not fighting or self.percent() >= 100 or self.tick >= TIME_LIMIT:
            self.finished = True

    def _move(self, t: Troop) -> None:
        t.wait = max(0, t.wait - 1)
        if t.kind == "shaman" and t.wait == 0 and self._heal(t):
            return
        if t.aim < 0 or self.buildings[t.aim].hp <= 0:
            t.aim, t.block = self._pick(t), -1
        if t.aim < 0:
            return
        if t.block >= 0 and self.buildings[t.block].hp <= 0:
            t.block = -1
        prey = t.block if t.block >= 0 else t.aim
        target = self.buildings[prey]
        if target.gap(t.x, t.z) > t.rule["reach"]:
            self._walk(t)
        elif t.kind != "shaman" and t.wait == 0:
            t.wait = t.rule["pause"]
            damage = t.rule["damage"] * (2 if t.kind == "runner" and target.kind == "store" else 1)
            if t.kind == "thrower":
                self._shoot("torch", (t.x, t.z), target.mid, prey, damage, 0)
            else:
                self._hurt_building(prey, damage)

    def _walk(self, t: Troop) -> None:
        cells = self._cells
        field = self._field(t.aim)
        here = t.z // CELL * GRID + t.x // CELL
        best, least = here, field[here]
        for cell, _, side, other in WAYS[here]:
            if field[cell] < least and (side < 0 or (cells[side] < 0 and cells[other] < 0)):
                best, least = cell, field[cell]
        wall = cells[best]
        if wall >= 0 and wall != t.aim and not (t.kind == "runner" and self.buildings[wall].kind == "fence"):
            if t.kind != "shaman":
                t.block = wall
            return
        goal_x, goal_z = best % GRID * CELL + CELL // 2, best // GRID * CELL + CELL // 2
        dx, dz, speed = goal_x - t.x, goal_z - t.z, t.rule["speed"]
        length = math.isqrt(dx * dx + dz * dz)
        if length <= speed:
            t.x, t.z = goal_x, goal_z
        else:
            t.x += _part(dx, speed, length)
            t.z += _part(dz, speed, length)

    def _spread(self) -> None:
        """Keeps the party from walking inside each other."""
        troops = self.troops
        for i, a in enumerate(troops):
            if a.hp <= 0:
                continue
            for j in range(i + 1, len(troops)):
                b = troops[j]
                dx, dz = b.x - a.x, b.z - a.z
                if b.hp <= 0 or not (-105 < dx < 105 and -105 < dz < 105):
                    continue
                length = math.isqrt(dx * dx + dz * dz)
                if length >= 105:
                    continue
                if length == 0:
                    dx, dz = 1 + j % 3, 1 + i % 3
                    length = math.isqrt(dx * dx + dz * dz)
                push_x, push_z = _part(dx, 6, max(1, length)), _part(dz, 6, max(1, length))
                self._nudge(a, -push_x, -push_z)
                self._nudge(b, push_x, push_z)

    def _nudge(self, t: Troop, dx: int, dz: int) -> None:
        x, z = t.x + dx, t.z + dz
        if 0 <= x < GRID * CELL and 0 <= z < GRID * CELL and self._cells[z // CELL * GRID + x // CELL] < 0:
            t.x, t.z = x, z

    def _heal(self, me: Troop) -> bool:
        helped = False
        for t in self.troops:
            if 0 < t.hp < t.most and math.isqrt((t.x - me.x) ** 2 + (t.z - me.z) ** 2) <= me.rule["heals"]:
                t.hp = min(t.most, t.hp + me.rule["damage"])
                helped = True
        if helped:
            me.wait = me.rule["pause"]
        return helped

    def _pick(self, t: Troop) -> int:
        best, nearest = -1, FAR
        for i, b in enumerate(self.buildings):
            if b.hp <= 0 or b.kind == "fence":
                continue
            far = b.gap(t.x, t.z) + (100000 if t.kind == "runner" and b.kind != "store" else 0)
            if far < nearest:
                best, nearest = i, far
        return best

    def _defend(self, b: Building) -> None:
        b.wait = max(0, b.wait - 1)
        if b.wait > 0:
            return
        aim, nearest, near = -1, b.rule["reach"] + 1, b.rule.get("near", 0)
        for i, t in enumerate(self.troops):
            if t.hp > 0:
                far = math.isqrt((t.x - b.mid[0]) ** 2 + (t.z - b.mid[1]) ** 2)
                if near <= far < nearest:
                    aim, nearest = i, far
        if aim < 0:
            return
        b.wait = b.rule["pause"]
        if b.kind == "drum":
            self._hurt_around(b.mid, b.rule["splash"], b.damage)
        else:
            t = self.troops[aim]
            self._shoot("spear" if b.kind == "tower" else "stone", b.mid, (t.x, t.z), aim, b.damage, b.rule.get("splash", 0))

    def _shoot(self, kind: str, start: tuple[int, int], to: tuple[int, int], target: int, damage: int, splash: int) -> None:
        way = math.isqrt((to[0] - start[0]) ** 2 + (to[1] - start[1]) ** 2)
        self.shots.append([kind, max(2, way // (45 if kind == "stone" else 80)), to, target, damage, splash])

    def _fly(self) -> None:
        flying = []
        for shot in self.shots:
            shot[1] -= 1
            kind, left, to, target, damage, splash = shot
            if left > 0:
                flying.append(shot)
            elif kind == "torch":
                self._hurt_building(target, damage)
            elif kind == "stone":
                self._hurt_around(to, splash, damage)
            else:
                self.troops[target].hp = max(0, self.troops[target].hp - damage)
        self.shots = flying

    def _hurt_around(self, at: tuple[int, int], reach: int, damage: int) -> None:
        for t in self.troops:
            if math.isqrt((t.x - at[0]) ** 2 + (t.z - at[1]) ** 2) <= reach:
                t.hp = max(0, t.hp - damage)

    def _hurt_building(self, index: int, damage: int) -> None:
        b = self.buildings[index]
        if b.hp <= 0:
            return
        b.hp = max(0, b.hp - damage)
        if b.hp == 0:
            self._cells = [-1 if c == index else c for c in self._cells]
            self._fields.clear()

    def _field(self, target: int) -> list[int]:
        """Cost of the way from every cell to a building. Fences and other houses can be broken, that takes long."""
        cost = self._fields.get(target)
        if cost is not None:
            return cost
        cells = self._cells
        price = [90 if b.kind == "fence" else 220 for b in self.buildings] + [0]
        price[target] = 0
        cost = [FAR] * (GRID * GRID)
        b = self.buildings[target]
        first = [z * GRID + x for z in range(b.z, b.z + b.size) for x in range(b.x, b.x + b.size)]
        for c in first:
            cost[c] = 0
        rings: dict[int, list[int]] = {0: first}
        now = last = 0
        while now <= last:
            for c in rings.pop(now, ()):
                if cost[c] != now:
                    continue
                # The way leads from the neighbour into this cell, so this cell sets the price.
                base = now + price[cells[c]]
                for cell, step, side, other in WAYS[c]:
                    total = base + step
                    if total < cost[cell] and (side < 0 or (cells[side] < 0 and cells[other] < 0)):
                        cost[cell] = total
                        rings.setdefault(total, []).append(cell)
                        last = max(last, total)
            now += 1
        self._fields[target] = cost
        return cost
