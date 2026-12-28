#!/usr/bin/env python3
"""Unit tests for Gloop shared-world multiplayer server."""

from __future__ import annotations

import json
import os
import signal
import socket
import subprocess
import sys
import tempfile
import threading
import time
import unittest
from unittest import mock
from typing import Any
from urllib.error import HTTPError
from urllib.request import Request, urlopen

SERVER_DIR = os.path.dirname(os.path.abspath(__file__))
if SERVER_DIR not in sys.path:
    sys.path.insert(0, SERVER_DIR)

import gloop_world_server as gws  # noqa: E402
import raid_battle  # noqa: E402
import swim_course  # noqa: E402


def add_player(server: Any, player_id: str, token: str) -> None:
    """Register a player with a readable ID; the server itself only hands out random ones."""
    with server.store._lock:
        server.store._db.execute(
            "INSERT OR IGNORE INTO players (player_id, token_hash, last_seen) VALUES (?, ?, ?)",
            (player_id, gws.hash_token(token), time.time()),
        )


VILLAGE: dict[str, Any] = {
    "name": "Moor", "chief": "Orra", "color": "e06040", "looks": 7, "level": 1,
    "items": [["fire", 17, 17], ["hut", 9, 9], ["tower", 13, 17]],
}
# What it takes to win three stars there, and what never wins one.
WINNING: list[list[Any]] = [
    [0, kind, 1700 + 20 * i, 2300 + 10 * i]
    for i, kind in enumerate(kind for kind, count in gws.RAID_TROOPS.items() for _ in range(count))
]
LOSING: list[list[Any]] = [[0, "warrior", 1, 1]]
FIGHTS: str = os.path.join(SERVER_DIR, "..", "tests", "data", "raid_fights.json")
SWIM_RACES: str = os.path.join(SERVER_DIR, "..", "tests", "data", "swim_races.json")


def make_valid_swim_track(water: int, ms: int) -> list[int]:
    """Trace every gate of a water smoothly so it takes exactly ms milliseconds."""
    pts = [(0.0, 0.0), *swim_course.COURSES[water]]
    seg_lens = [((pts[i][0] - pts[i - 1][0]) ** 2 + (pts[i][1] - pts[i - 1][1]) ** 2) ** 0.5 for i in range(1, len(pts))]
    total = sum(seg_lens)
    count = swim_course.places_in(ms)
    track: list[int] = []
    for idx in range(count):
        dist = total * (idx / max(1, count - 1))
        rem = dist
        x, z = pts[-1]
        for k, seg in enumerate(seg_lens):
            if rem <= seg or k == len(seg_lens) - 1:
                f = 0.0 if seg <= 0.0 else min(1.0, rem / seg)
                x = pts[k][0] + (pts[k + 1][0] - pts[k][0]) * f
                z = pts[k][1] + (pts[k + 1][1] - pts[k][1]) * f
                break
            rem -= seg
        track.extend([round(x * 10.0), round(z * 10.0)])
    return track


class TestGloopWorldServer(unittest.TestCase):
    def setUp(self) -> None:
        self.server = gws.create_server("127.0.0.1", 0, seed_demo=True)
        host, port = self.server.server_address[:2]
        self.base_url = f"http://{host}:{port}"
        self.thread = threading.Thread(target=self.server.serve_forever, daemon=True)
        self.thread.start()

    def tearDown(self) -> None:
        self.server.shutdown()
        self.server.server_close()
        self.thread.join(timeout=5.0)

    def _get_json(self, path: str) -> tuple[int, dict[str, Any]]:
        req = Request(self.base_url + path, method="GET")
        try:
            with urlopen(req, timeout=5.0) as resp:
                return resp.status, json.loads(resp.read().decode("utf-8"))
        except HTTPError as err:
            return err.code, json.loads(err.read().decode("utf-8"))

    def _post_raw(self, path: str, body: bytes, token: str = "") -> tuple[int, dict[str, Any]]:
        req = Request(
            self.base_url + path,
            data=body,
            headers={"Content-Type": "application/json", "X-Gloop-Token": token},
            method="POST",
        )
        try:
            with urlopen(req, timeout=5.0) as resp:
                return resp.status, json.loads(resp.read().decode("utf-8"))
        except HTTPError as err:
            return err.code, json.loads(err.read().decode("utf-8"))

    def _post_json(self, path: str, payload: Any) -> tuple[int, dict[str, Any]]:
        """Post as a registered player."""
        player_id = str(payload.get("player_id", ""))
        token = "token of " + player_id if player_id.isidentifier() else ""
        if token:
            add_player(self.server, player_id, token)
        return self._post_raw(path, json.dumps(payload).encode("utf-8"), token)

    def test_forget_deletes_everything_about_a_player(self) -> None:
        def call(path: str, player: str, **more: Any) -> int:
            body = json.dumps({"player_id": player, "handle": "@" + player, "species_name": "Art " + player,
                               "stage": "creature", "dna_bundle": {}, **more}).encode()
            return self._post_raw(path, body, "token of " + player)[0]

        store = self.server.store
        for player in ("weg", "bleibt"):
            add_player(self.server, player, "token of " + player)
            self.assertEqual(call("/v1/presence/sync", player), 200)
        self.assertEqual(call("/v1/encounters", "weg", target_id="bleibt", kind="visited"), 200)
        self.assertEqual(call("/v1/encounters", "bleibt", target_id="weg", kind="visited"), 200)
        for player in ("weg", "bleibt"):
            self.assertEqual(call("/v1/raid/sync", player, village=VILLAGE), 200)
        for player, target in (("weg", "bleibt"), ("bleibt", "weg")):
            self.assertEqual(call("/v1/raid/report", player, target_id=target, rev=1, orders=[[0, "warrior", 100, 100]]), 200)
        self.assertEqual(self._post_raw("/v1/forget", b'{"player_id": "weg"}', "token of bleibt")[0], 403)
        self.assertEqual(call("/v1/forget", "weg"), 200)
        self.assertEqual(call("/v1/forget", "weg"), 401)
        with store._lock:
            rows = [store._db.execute(f"SELECT * FROM {table}").fetchall() for table in ("players", "encounters", "villages", "raids")]
            left = repr([rows, store._peers, store._events])
        self.assertNotIn("weg", left)
        self.assertEqual([len(found) for found in rows], [1, 1, 1, 1])

    def test_raids_reach_the_defender(self) -> None:
        def sync(player: str, village: Any = VILLAGE) -> tuple[int, dict[str, Any]]:
            return self._post_json("/v1/raid/sync", {"player_id": player, "village": village})

        orders = [[0, "warrior", 100, 200], [12, "shaman", 300, 200], [90, "stop"]]
        self._post_json("/v1/presence/sync", {"player_id": "angreifer", "handle": "@Rauf", "species_name": "A", "stage": "tribal", "dna_bundle": {}})
        self.assertEqual(sync("angreifer")[1]["targets"], [])
        sync("ziel")
        targets = sync("angreifer")[1]["targets"]
        self.assertEqual([(t["id"], t["village"]["items"]) for t in targets], [("ziel", VILLAGE["items"])])

        def report(**more: Any) -> tuple[int, dict[str, Any]]:
            body = {"player_id": "angreifer", "target_id": "ziel", "rev": targets[0]["rev"], "orders": orders, "stars": 2, "percent": 61}
            return self._post_json("/v1/raid/report", {**body, **more})

        self.assertFalse(report(rev=9)[1]["counted"])
        self.assertEqual(report(target_id="angreifer")[0], 400)
        self.assertEqual(report(orders=[[0, "shaman", 1, 1]] * 3)[0], 400)
        self.assertEqual(report(orders=[[5, "warrior", 1, 1], [4, "warrior", 1, 1]])[0], 400)
        self.assertTrue(report()[1]["counted"])
        self.assertFalse(report()[1]["counted"], "only one raid a day on the same village")
        self.assertEqual(sync("angreifer")[1]["targets"], [])
        raid = sync("ziel")[1]["raids"][0]
        self.assertEqual((raid["by"], raid["orders"], raid["stars"], raid["village"]["items"]), ("@Rauf", orders, 0, VILLAGE["items"]), "the claimed stars are not believed")

    def test_fame_grows_with_raids_and_picks_the_opponents(self) -> None:
        def sync(player: str) -> dict[str, Any]:
            return self._post_json("/v1/raid/sync", {"player_id": player, "village": VILLAGE})[1]

        def raid(player: str, target: str, stars: int) -> bool:
            body = {"player_id": player, "target_id": target, "rev": 1, "orders": WINNING if stars == 3 else LOSING}
            return self._post_json("/v1/raid/report", body)[1]["counted"]

        for player in ("anna", "ben", "cleo", "dora"):
            self._post_json("/v1/presence/sync", {"player_id": player, "handle": "@" + player, "species_name": "A", "stage": "tribal", "dna_bundle": {}})
            self.assertEqual(sync(player)["fame"], {"points": 0, "place": 1, "of": ("anna", "ben", "cleo", "dora").index(player) + 1, "best": []})
        for target in ("ben", "cleo", "dora"):
            self.assertTrue(raid("anna", target, 3))
        self.assertEqual(sync("anna")["fame"]["points"], 26 + 25 + 24, "weaker villages are worth less")
        self.assertTrue(raid("ben", "anna", 0))
        self.assertEqual(sync("ben")["fame"]["points"], 0, "nobody falls below nothing")
        league = sync("cleo")["fame"]
        self.assertEqual((league["points"], league["place"], league["best"][0]), (0, 2, {"handle": "@anna", "points": 75 + 6, "own": False}))
        self.assertTrue(raid("anna", "ben", 3), "ben struck back, so anna may answer")
        again = self._post_json("/v1/raid/report", {"player_id": "ben", "target_id": "anna", "rev": 1, "orders": [[0, "warrior", 1, 1]], "stars": 3, "percent": 40})[1]
        self.assertEqual((again["counted"], again["fame"]), (True, 0), "the answer says what it was worth")
        self.assertEqual(sync("anna")["fame"]["points"], 81, "but only the first raid a day makes famous")
        self.assertTrue(raid("dora", "ben", 3) and raid("dora", "cleo", 3))
        self.assertEqual(sync("cleo")["targets"][-1]["id"] in ("anna", "dora"), True, "villages of the same fame come first")
        self._post_json("/v1/forget", {"player_id": "anna"})
        self.assertNotIn("@anna", [row["handle"] for row in sync("cleo")["fame"]["best"]])

    def test_the_server_fights_like_the_game(self) -> None:
        with open(FIGHTS, encoding="utf-8") as file:
            fights = json.load(file)
        self.assertGreaterEqual(len(fights), 16)
        self.assertEqual({fight["stars"] for fight in fights}, {0, 1, 2, 3})
        for i, fight in enumerate(fights):
            self.assertEqual(gws.sanitize_orders(fight["orders"]), fight["orders"])
            battle = raid_battle.RaidBattle(fight["village"]).play(fight["orders"])
            self.assertEqual(
                (battle.stars(), battle.percent(), battle.tick, [b.hp for b in battle.buildings], [[t.x, t.z, t.hp] for t in battle.troops]),
                (fight["stars"], fight["percent"], fight["tick"], fight["houses"], fight["party"]), f"fight {i}")
        self.assertEqual(gws.RAID_TROOPS, raid_battle.PARTY)
        self.assertEqual((gws.RAID_GRID, gws.RAID_TICKS), (raid_battle.GRID, raid_battle.TIME_LIMIT))
        self.assertEqual({kind: size for kind, (size, _) in gws.RAID_BUILDINGS.items()}, {kind: rule["size"] for kind, rule in raid_battle.BUILDINGS.items()})

    def test_only_the_orders_make_famous(self) -> None:
        def sync(player: str, **more: Any) -> dict[str, Any]:
            return self._post_json("/v1/raid/sync", {"player_id": player, "village": {**VILLAGE, **more}})[1]

        def report(target: str, orders: Any) -> tuple[int, dict[str, Any]]:
            return self._post_json("/v1/raid/report", {"player_id": "anna", "target_id": target, "rev": 1, "orders": orders, "stars": 3, "percent": 100})

        sync("anna"), sync("ben"), sync("cleo"), sync("dora", v=raid_battle.VERSION + 1)
        self.assertEqual(report("ben", [[0, "stop"]])[0], 400, "somebody has to land")
        self.assertEqual(report("ben", [[0, "warrior", 1800, 1800]])[0], 400, "not in the middle of the village")
        self.assertEqual(report("ben", LOSING)[1], {"ok": True, "counted": True, "fame": 0})
        seen = sync("ben")["raids"][0]
        self.assertEqual((seen["stars"], seen["percent"]), (0, 25))
        self.assertEqual(report("cleo", WINNING)[1]["fame"], 26)
        # A village of newer rules can be raided and seen, but this server cannot tell what it was worth.
        self.assertEqual(report("dora", WINNING)[1], {"ok": True, "counted": True, "fame": 0})
        self.assertEqual((sync("dora", v=raid_battle.VERSION + 1)["fame"]["points"], len(sync("dora", v=raid_battle.VERSION + 1)["raids"])), (0, 1))

    def test_the_same_raid_sent_at_once_counts_once(self) -> None:
        for player in ("anna", "ben"):
            self._post_json("/v1/raid/sync", {"player_id": player, "village": VILLAGE})
        counted: list[bool] = []
        body = {"player_id": "anna", "target_id": "ben", "rev": 1, "orders": WINNING}
        threads = [threading.Thread(target=lambda: counted.append(self._post_json("/v1/raid/report", body)[1]["counted"])) for _ in range(6)]
        for thread in threads:
            thread.start()
        for thread in threads:
            thread.join()
        self.assertEqual(sorted(counted), [False] * 5 + [True])

    def test_a_raid_can_be_answered_once(self) -> None:
        def sync(player: str) -> dict[str, Any]:
            return self._post_json("/v1/raid/sync", {"player_id": player, "village": VILLAGE})[1]

        def raid(player: str, target: str) -> bool:
            body = {"player_id": player, "target_id": target, "rev": 1, "orders": [[0, "warrior", 1, 1]], "stars": 1, "percent": 40}
            return self._post_json("/v1/raid/report", body)[1]["counted"]

        sync("anna"), sync("ben")
        self.assertEqual(sync("anna")["revenge"], [])
        self.assertTrue(raid("anna", "ben"))
        mine = sync("ben")
        self.assertEqual([(t["id"], t["rev"]) for t in mine["revenge"]], [("anna", 1)])
        self.assertEqual(mine["raids"][0]["from"], "anna")
        self.assertEqual(sync("anna")["revenge"], [], "the attacker has nothing to answer")
        self.assertFalse(raid("anna", "ben"), "no second raid on the same day")
        self.assertTrue(raid("ben", "anna"))
        mine = sync("ben")
        self.assertEqual((mine["revenge"], mine["raids"][0]["from"]), ([], ""))
        self.assertFalse(raid("ben", "anna"))
        self.assertTrue(raid("anna", "ben"), "a raid may always be answered")
        self._post_json("/v1/forget", {"player_id": "anna"})
        self.assertEqual(sync("ben")["revenge"], [])

    def test_a_duel_reaches_the_owner_of_the_creature(self) -> None:
        def join(player: str) -> None:
            self._post_json("/v1/presence/sync", {"player_id": player, "handle": "@" + player, "species_name": "A", "stage": "creature",
                                                  "dna_bundle": {"creature": {"mode": "creature", "name": player}}})

        def report(player: str, target: str, log: Any) -> tuple[int, dict[str, Any]]:
            return self._post_json("/v1/duel/report", {"player_id": player, "target_id": target, "log": log})

        log = [["bite", "charge", 90, 60], ["spit", "bite", 70, 0]]
        for player in ("anna", "ben"):
            join(player)
        self.assertTrue(report("anna", "ben", log)[1]["counted"])
        self.assertFalse(report("anna", "ben", log)[1]["counted"], "only one duel a day with the same creature")
        self.assertFalse(report("anna", "niemand", log)[1]["counted"])
        duels = self._post_json("/v1/duel/list", {"player_id": "ben"})[1]["duels"]
        self.assertEqual([(d["by"], d["log"], d["look"]["name"]) for d in duels], [("@anna", log, "anna")])
        self.assertEqual(self._post_json("/v1/duel/list", {"player_id": "anna"})[1]["duels"], [])
        for bad in (None, [], [["bite", "kick", 9, 9]], [["bite", "bite", 50, 101]], [["bite", "bite", 50, 0], ["bite", "bite", 50, 0]],
                    [["bite", "bite", 50, 50], ["bite", "bite", 60, 50]], [["bite", "bite", 50, True]], [["bite", "bite", 90, 90]] * 9, [[["x"], "bite", 9, 9]]):
            self.assertEqual(report("ben", "anna", bad)[0], 400, bad)
        self._post_json("/v1/forget", {"player_id": "anna"})
        self.assertEqual(self._post_json("/v1/duel/list", {"player_id": "ben"})[1]["duels"], [])

    def test_a_visit_reaches_the_host(self) -> None:
        def sync(player: str) -> dict[str, Any]:
            return self._post_json("/v1/raid/sync", {"player_id": player, "village": VILLAGE})[1]

        def visit(player: str, target: str, friends: Any = 3, gift: Any = False) -> tuple[int, dict[str, Any]]:
            return self._post_json("/v1/raid/visit", {"player_id": player, "target_id": target, "friends": friends, "gift": gift})

        self._post_json("/v1/presence/sync", {"player_id": "anna", "handle": "@anna", "species_name": "A", "stage": "tribal",
                                              "dna_bundle": {"creature": {"mode": "creature", "name": "anna"}}})
        self.assertFalse(visit("anna", "ben")[1]["counted"], "nobody can visit a village that is not shared")
        self.assertEqual(sync("ben")["guests"], [])
        self.assertTrue(visit("anna", "ben", 5, True)[1]["counted"])
        self.assertFalse(visit("anna", "ben")[1]["counted"], "one visit a day")
        guest = sync("ben")["guests"][0]
        self.assertEqual((guest["by"], guest["look"]["name"], guest["friends"], guest["gift"]), ("@anna", "anna", 5, True))
        self.assertNotIn("back", guest, "a guest without a shared village cannot be visited in return")
        sync("anna")
        self.assertEqual((sync("ben")["guests"][0]["back"]["id"], sync("anna")["guests"]), ("anna", []))
        for friends, gift in ((0, False), (None, True), ("x", True), (2, 1), (2, None)):
            self.assertEqual(visit("ben", "anna", friends, gift)[0], 400, (friends, gift))
        self.assertEqual(visit("ben", "ben")[0], 400)
        self._post_json("/v1/forget", {"player_id": "anna"})
        self.assertEqual(sync("ben")["guests"], [])

    def test_a_dance_reaches_the_owner_of_the_nest(self) -> None:
        for player in ("anna", "ben"):
            self._post_json("/v1/presence/sync", {"player_id": player, "handle": "@" + player, "species_name": "A", "stage": "creature",
                                                  "dna_bundle": {"creature": {"mode": "creature", "name": player}}})

        def report(player: str, target: str, rounds: Any) -> tuple[int, dict[str, Any]]:
            return self._post_json("/v1/dance/report", {"player_id": player, "target_id": target, "rounds": rounds})

        def seen(player: str) -> list[dict[str, Any]]:
            return self._post_json("/v1/dance/list", {"player_id": player})[1]["dances"]

        dance = [[[0, 1], 1], [[2, 3, 0], 0], [[1, 2, 1, 3], 1]]
        self.assertTrue(report("anna", "ben", dance)[1]["counted"])
        self.assertFalse(report("anna", "ben", dance)[1]["counted"], "only one a day with the same creature")
        self.assertFalse(report("anna", "niemand", dance)[1]["counted"])
        self.assertEqual([(d["by"], d["rounds"], d["look"]["name"]) for d in seen("ben")], [("@anna", dance, "anna")])
        self.assertEqual(seen("anna"), [])
        for bad in (None, [], dance[:2], dance * 2, [[[0, 4], 1]] + dance[1:], [[[0, 0.5], 1]] + dance[1:], [[[0, True], 1]] + dance[1:],
                    [[[0, 1], 2]] + dance[1:], [[[0, 1], None]] + dance[1:], [[[0, "x"], 1]] + dance[1:], [[0, 1]] + dance[1:]):
            self.assertEqual(report("ben", "anna", bad)[0], 400, bad)
        self.assertEqual(report("ben", "ben", dance)[0], 400)
        self._post_json("/v1/forget", {"player_id": "anna"})
        self.assertEqual(seen("ben"), [])

    def test_a_city_is_won_on_another_planet(self) -> None:
        plan = ["house", "entertainment", "factory", "turret", "turret", "empty", "empty", "empty"]
        steps = [["economic", "land", 40], ["economic", "power", 58], ["economic", "talk", 100]]

        def sync(player: str, slots: Any = plan) -> tuple[int, dict[str, Any]]:
            return self._post_json("/v1/town/sync", {"player_id": player, "slots": slots})

        def report(player: str, target: str, course: Any = steps) -> tuple[int, dict[str, Any]]:
            return self._post_json("/v1/town/report", {"player_id": player, "target_id": target, "steps": course})

        for player in ("anna", "ben"):
            self._post_json("/v1/presence/sync", {"player_id": player, "handle": "@" + player, "species_name": "A", "stage": "civ", "planet_name": "P" + player,
                                                  "dna_bundle": {k: {"mode": k, "name": player} for k in ("vehicle", "building")}})
            self.assertEqual(sync(player)[0], 200)
        towns = sync("anna")[1]["towns"]
        self.assertEqual([(t["id"], t["by"], t["name"], t["slots"], t["hall"]["name"]) for t in towns], [("ben", "@ben", "Pben", plan, "ben")])
        self.assertTrue(report("anna", "ben")[1]["counted"])
        self.assertFalse(report("anna", "ben")[1]["counted"], "only once a day")
        self.assertFalse(report("anna", "niemand")[1]["counted"])
        courses = sync("ben")[1]["courses"]
        self.assertEqual([(c["by"], c["steps"], c["look"]["name"]) for c in courses], [("@anna", steps, "anna")])
        self.assertEqual(sync("anna")[1]["courses"], [])
        all_factories = ["factory"] * 8
        all_parks = ["entertainment"] * 8
        slow_trade = [["economic", "land", 20], ["economic", "land", 40], ["economic", "land", 60], ["economic", "land", 80], ["economic", "land", 100]]
        slow_faith = [["religious", "air", 20], ["religious", "air", 40], ["religious", "air", 60], ["religious", "air", 80], ["religious", "air", 100]]
        self.assertEqual(sync("ben", all_factories)[0], 200)
        self.assertEqual(sync("anna")[1]["towns"][0]["slots"], all_factories)
        self.assertEqual(sync("ben", all_parks)[0], 200)
        self.assertEqual(sync("anna")[1]["towns"][0]["slots"], all_parks)
        self.assertTrue(report("ben", "anna", slow_trade)[1]["counted"])
        self.assertEqual(sync("anna")[1]["courses"][0]["steps"], slow_trade)
        self.assertEqual(report("ben", "anna", slow_faith)[0], 200)
        for bad in (None, [], [["economic", "land", 40]], [["love", "land", 100]], [["economic", "tunnel", 100]], [["economic", "land", 101]], [["economic", "land"]], [[["x"], "land", 100]], steps * 9):
            self.assertEqual(report("ben", "anna", bad)[0], 400, bad)
        for bad in (None, plan[:7], plan[:7] + ["bomb"], plan[:7] + [["x"]]):
            self.assertEqual(sync("ben", bad)[0], 400, bad)
        self._post_json("/v1/forget", {"player_id": "anna"})
        left = sync("ben")[1]
        self.assertEqual((left["courses"], left["towns"]), ([], []))

    def test_gifts_stand_on_home_planets(self) -> None:
        planet = {"temp": 0, "atmo": -10, "flora": [3, 3, 2], "fauna": [3, 1, 0], "colonies": 3}

        def sync(player: str, home: Any = planet) -> tuple[int, dict[str, Any]]:
            return self._post_json("/v1/home/sync", {"player_id": player, "planet": home})

        def give(player: str, target: str, **extra: Any) -> tuple[int, dict[str, Any]]:
            return self._post_json("/v1/home/gift", {"player_id": player, "target_id": target, "kind": "tree", "spot": [0, 60, 80], "tint": "33cc88", **extra})

        for player in ("anna", "ben", "cleo"):
            self._post_json("/v1/presence/sync", {"player_id": player, "handle": "@" + player, "species_name": "S" + player, "stage": "space", "planet_name": "P" + player,
                                                  "dna_bundle": {k: {"mode": k, "name": player} for k in ("spaceship", "building", "creature")}})
            self.assertEqual(sync(player)[0], 200)
        homes = {h["id"]: h for h in sync("anna")[1]["homes"]}
        self.assertEqual(sorted(homes), ["ben", "cleo"])
        rich = {**planet, "land": [96, 0, 82], "marks": {"volcano": [0, 100, 0, 0, 60, 0, -80, 0], "lake": []}}
        self.assertEqual(sync("cleo", {**rich, "marks": {**rich["marks"], "bomb": [1]}})[0], 200)
        self.assertEqual(next(h for h in sync("anna")[1]["homes"] if h["id"] == "cleo")["planet"], {**rich, "marks": {"volcano": rich["marks"]["volcano"]}})
        for wrong in ({"land": [97, 0, 0]}, {"land": 3}, {"marks": []}, {"marks": {"lake": [0, 100, 0]}}, {"marks": {"lake": [0, 100, 0, 3]}}, {"marks": {"lake": [0, 101, 0, 0]}}, {"marks": {"lake": [0, 100, 0, 0] * 4}}, {"marks": {"lake": [0, True, 0, 0]}}):
            self.assertEqual(sync("cleo", {**planet, **wrong})[0], 400, str(wrong))
        sync("cleo")
        self.assertEqual((homes["ben"]["by"], homes["ben"]["name"], homes["ben"]["species"], homes["ben"]["planet"], homes["ben"]["ship"]["name"]), ("@ben", "Pben", "Sben", planet, "ben"))
        self.assertTrue(give("anna", "ben", kind="animal")[1]["counted"])
        self.assertFalse(give("anna", "ben")[1]["counted"], "only once a day")
        self.assertFalse(give("anna", "niemand")[1]["counted"])
        self.assertTrue(give("cleo", "ben")[1]["counted"])
        gifts = sync("ben")[1]["gifts"]
        self.assertEqual([(g["by"], g["kind"], g["look"].get("name"), g["ship"]["name"]) for g in gifts], [("@cleo", "tree", None, "cleo"), ("@anna", "animal", "anna", "anna")])
        garden = next(h for h in sync("cleo")[1]["homes"] if h["id"] == "ben")["garden"]
        self.assertEqual([(g["by"], "ship" in g) for g in garden], [("@anna", False)], "the own gift is known already")
        self.assertEqual(sync("anna")[1]["homes"][0]["id"], "cleo", "planets without an own gift come first")
        for bad in ({"kind": "bomb"}, {"kind": ["x"]}, {"spot": [0, 0, 0]}, {"spot": [0, 60]}, {"spot": [0, True, 100]}, {"tint": "red"}, {"tint": "33CC88\n"}, {"tint": None}):
            self.assertEqual(give("ben", "anna", **bad)[0], 400, bad)
        for bad in (None, {}, {**planet, "temp": 101}, {**planet, "flora": [1, 2]}, {**planet, "fauna": [0, 0, 4]}, {**planet, "colonies": "3"}):
            self.assertEqual(sync("ben", bad)[0], 400, bad)
        self._post_json("/v1/forget", {"player_id": "anna"})
        left = sync("ben")[1]
        self.assertEqual(([g["by"] for g in left["gifts"]], [h["id"] for h in left["homes"]]), (["@cleo"], ["cleo"]))

    def test_bonds_feed_a_beacon_together(self) -> None:
        planet = {"temp": 0, "atmo": 0, "flora": [1, 1, 1], "fauna": [1, 1, 1], "colonies": 1}

        def bond(player: str, deed: str, other: str = "", **extra: Any) -> dict[str, Any]:
            status, answer = self._post_json("/v1/bond", {"player_id": player, "deed": deed, "target_id": other, **extra})
            self.assertEqual(status, 200)
            return answer

        people = ["anna", "ben", "cleo", "dora", "emil", "fritz", "gina"]
        for player in people:
            self._post_json("/v1/presence/sync", {"player_id": player, "handle": "@" + player, "species_name": "S" + player, "stage": "space"})
            self._post_json("/v1/home/sync", {"player_id": player, "planet": planet})
        self.assertFalse(bond("anna", "feed", amount=5)["done"], "no beacon without a bond")
        self.assertFalse(bond("ben", "yes", "anna")["done"], "nobody has asked")
        self.assertEqual((bond("anna", "ask", "ben")["asked"], bond("anna", "ask", "ben")["done"], bond("anna", "ask", "niemand")["done"]), (["ben"], False, False))
        self.assertEqual(bond("ben", "look")["asks"], [{"id": "anna", "by": "@anna", "species": "Sanna"}])
        joined = bond("ben", "yes", "anna")
        self.assertEqual((joined["done"], joined["asks"], sorted(m["id"] for m in joined["bond"]["members"])), (True, [], ["anna", "ben"]))
        self.assertTrue(joined["bond"]["name"].startswith("Bund der "))
        self.assertTrue(bond("cleo", "ask", "ben")["done"])
        self.assertTrue(bond("ben", "no", "cleo")["done"])
        self.assertIsNone(bond("cleo", "look")["bond"])
        for player in ("cleo", "dora", "emil"):
            bond(player, "ask", "ben")
            self.assertTrue(bond("ben", "yes", player)["done"])
        self.assertFalse(bond("fritz", "ask", "ben")["done"], "five are enough")
        bond("fritz", "ask", "gina")
        bond("gina", "yes", "fritz")
        self.assertFalse(bond("gina", "ask", "anna")["done"], "both have a bond")
        self.assertTrue(bond("anna", "feed", amount=40)["done"])
        self.assertFalse(bond("anna", "feed", amount=21)["done"], "sixty a week")
        self.assertTrue(bond("anna", "feed", amount=20)["done"])
        bond("gina", "feed", amount=50)
        seen = bond("ben", "feed", amount=10)
        self.assertEqual((seen["bond"]["light"], seen["bond"]["place"], [(b["light"], b["own"]) for b in seen["best"]]), (70, 1, [(70, True), (50, False)]))
        self.assertEqual({h["id"] for h in self._post_json("/v1/home/sync", {"player_id": "ben", "planet": planet})[1]["homes"][:4]}, {"anna", "cleo", "dora", "emil"})
        self._post_json("/v1/forget", {"player_id": "anna"})
        left = bond("ben", "look")
        self.assertEqual((left["bond"]["light"], left["bond"]["place"], len(left["bond"]["members"])), (10, 2, 4), "what somebody gave goes with them")
        self.assertTrue(bond("gina", "leave")["done"])
        self.assertEqual((bond("fritz", "look")["bond"], len(bond("fritz", "look")["best"])), (None, 1), "a bond of one ends")
        for bad in ({"deed": "burn"}, {"deed": ["ask"]}, {"deed": "ask"}, {"deed": "ask", "target_id": "ben"}, {"deed": "feed"}, {"deed": "feed", "amount": True},
                    {"deed": "feed", "amount": 61}, {"deed": "feed", "amount": 1.5}, {"deed": "feed", "amount": -3}):
            self.assertEqual(self._post_json("/v1/bond", {"player_id": "ben", **bad})[0], 400, bad)

    def test_bond_festival_planet_rules(self) -> None:
        planet = {"temp": 0, "atmo": 0, "flora": [1, 1, 1], "fauna": [1, 1, 1], "colonies": 1}
        spot = [0, 60, 80]

        def bond(player: str, deed: str, other: str = "", **extra: Any) -> dict[str, Any]:
            status, answer = self._post_json("/v1/bond", {"player_id": player, "deed": deed, "target_id": other, **extra})
            self.assertEqual(status, 200, answer)
            return answer

        def set_item(player: str, kind: str = "grove", **extra: Any) -> tuple[int, dict[str, Any]]:
            body = {"player_id": player, "deed": "fest", "kind": kind, "spot": spot, "tint": "5ce0c8", **extra}
            return self._post_json("/v1/bond", body)

        for player in ("anna", "ben", "cleo", "outsider"):
            self._post_json("/v1/presence/sync", {
                "player_id": player, "handle": "@" + player, "species_name": "S" + player, "stage": "space",
                "dna_bundle": {"creature": {"mode": "creature", "name": "C" + player}},
            })
            self._post_json("/v1/home/sync", {"player_id": player, "planet": planet})

        # Non-member cannot place anything and gets no fest state.
        self.assertIsNone(bond("outsider", "look")["fest"])
        self.assertFalse(set_item("outsider")[1]["done"])

        bond("anna", "ask", "ben")
        bond("ben", "yes", "anna")
        bond("cleo", "ask", "anna")
        bond("anna", "yes", "cleo")

        # No building site before beacon reaches step 1 (40).
        self.assertEqual(bond("anna", "look")["fest"]["sites"], 0)
        bond("anna", "feed", amount=39)
        self.assertEqual(bond("anna", "look")["fest"]["sites"], 0)
        self.assertFalse(set_item("anna")[1]["done"])

        # Reaching step 1 (40) grants exactly 1 site.
        bond("anna", "feed", amount=1)
        self.assertEqual(bond("anna", "look")["fest"]["sites"], 1)

        # Reaching step 2 (100) grants a second site.
        bond("ben", "feed", amount=60)
        self.assertEqual(bond("anna", "look")["fest"]["sites"], 2)

        # Invalid payloads return 400.
        for bad in (
            {"kind": "bomb"},
            {"kind": ["grove"]},
            {"spot": [0, 0, 0]},
            {"spot": [0, 60]},
            {"spot": [0, 60, 101]},
            {"spot": [0, True, 100]},
            {"tint": "red"},
            {"tint": "5ce0c8\n"},
            {"tint": None},
        ):
            self.assertEqual(set_item("anna", **bad)[0], 400, bad)

        # Client cannot forge creature look for statue.
        st, placed = set_item("anna", kind="statue", look={"name": "FAKE"})
        self.assertEqual(st, 200)
        self.assertTrue(placed["done"])
        self.assertEqual(placed["fest"]["sites"], 1)
        self.assertTrue(placed["fest"]["placed_today"])
        self.assertEqual(placed["fest"]["items"][0]["by"], "@anna")
        self.assertEqual(placed["fest"]["items"][0]["look"]["name"], "Canna")

        # Same member cannot place a second thing on the same UTC day.
        self.assertFalse(set_item("anna", kind="arch")[1]["done"])

        # Another member CAN place on the same UTC day while a site is free.
        self.assertTrue(set_item("ben", kind="lantern")[1]["done"])
        self.assertEqual(bond("cleo", "look")["fest"]["sites"], 0)

        # Every member sees the exact same items.
        self.assertEqual(
            [(i["by"], i["kind"]) for i in bond("cleo", "look")["fest"]["items"]],
            [("@anna", "statue"), ("@ben", "lantern")],
        )

        # Leaving the bond leaves the placed items there.
        self.assertTrue(bond("anna", "leave")["done"])
        after_leave = bond("ben", "look")["fest"]
        self.assertEqual([(i["by"], i["kind"]) for i in after_leave["items"]], [("@anna", "statue"), ("@ben", "lantern")])

        # Refilling past step 1 & 2 in the same week does NOT award duplicate sites.
        bond("cleo", "feed", amount=60)
        self.assertEqual(bond("ben", "look")["fest"]["sites"], 0)

        # Re-check step 3 (200) cannot be reached by 2 members alone, so verify UTC day & 40-item FIFO cap directly.
        bond_id = self.server.store._bond_of_locked("ben")
        base_now = 1_800_000_000.0
        with self.server.store._lock:
            self.server.store._db.execute(
                "INSERT INTO bond_fest (bond_id, sites) VALUES (?, 42) ON CONFLICT (bond_id) DO UPDATE SET sites = 42",
                (bond_id,),
            )
            for idx in range(41):
                ok = self.server.store._place_fest_item_locked(
                    bond_id, "ben", ("grove" if idx == 0 else "arch", spot, "5ce0c8"), base_now + idx * gws.DAY_SEC
                )
                self.assertTrue(ok, f"day {idx}")
            items = self.server.store._fest_state_locked(bond_id, "ben", base_now + 41 * gws.DAY_SEC)["items"]
        self.assertEqual(len(items), gws.FEST_MAX_ITEMS)
        # First item was anna's statue; after 41 more items (total 43), anna's statue and ben's first lantern & day-0 grove were evicted.
        self.assertTrue(all(i["kind"] == "arch" for i in items))

        # Forget removes the forgotten player's festival items completely.
        with self.server.store._lock:
            self.server.store._db.execute(
                "INSERT INTO fest_items (bond_id, author, author_handle, kind, spot, tint, look, day, created)"
                " VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)",
                (bond_id, "cleo", "@cleo", "stage", json.dumps(spot), "ffca58", "{}", 1, base_now),
            )
        self._post_json("/v1/forget", {"player_id": "cleo"})
        with self.server.store._lock:
            rows = repr(self.server.store._db.execute("SELECT * FROM fest_items").fetchall())
        self.assertNotIn("cleo", rows)

    def test_swimmers_race_against_stored_tracks(self) -> None:
        def swim(player: str, ms: int | None = None, water: Any = 1, **extra: Any) -> tuple[int, dict[str, Any]]:
            run = {} if ms is None else {"time": ms, "track": make_valid_swim_track(water if isinstance(water, int) and 0 <= water < swim_course.WATERS else 1, ms)}
            return self._post_json("/v1/swim/sync", {"player_id": player, "water": water, **run, **extra})

        for player in ("anna", "ben", "cleo", "dora", "emil"):
            self._post_json("/v1/presence/sync", {"player_id": player, "handle": "@" + player, "species_name": "A", "stage": "cell",
                                                  "dna_bundle": {"cell": {"mode": "cell", "name": player}}})
        self.assertNotIn("rank", swim("anna")[1])
        for player, ms in (("anna", 20000), ("ben", 21000), ("cleo", 23000), ("dora", 24000)):
            self.assertEqual(swim(player, ms)[0], 200)
        answer = swim("cleo", 30000)[1]
        self.assertEqual((answer["rank"], answer["of"]), (3, 4), "a slower run does not replace the best one")
        self.assertEqual([r["by"] for r in answer["rivals"]], ["@ben", "@anna", "@dora"], "the next ones ahead, then the one behind")
        self.assertEqual((answer["rivals"][0]["track"], answer["rivals"][0]["look"]["name"]), (make_valid_swim_track(1, 21000), "ben"))
        self.assertEqual([r["by"] for r in swim("emil")[1]["rivals"]], ["@dora", "@cleo", "@ben"], "the slowest for a newcomer")
        news = lambda player: self._post_json("/v1/swim/news", {"player_id": player})[1]["news"]
        self.assertEqual(news("anna"), [])
        swim("dora", 19000)
        self.assertEqual(news("anna"), [{"water": 1, "time": 19000, "by": "@dora"}])
        swim("anna", 18000)
        self.assertEqual(news("anna"), [])
        valid_20 = make_valid_swim_track(1, 20000)
        leap_20 = list(valid_20)
        leap_20[4] = leap_20[2] + 225
        for bad in (
            {"water": 5}, {"water": None}, {"time": 4000, "track": make_valid_swim_track(1, 5000)[:34]},
            {"time": 20000, "track": make_valid_swim_track(1, 19000)},
            {"time": 20000, "track": leap_20}, {"time": True, "track": valid_20}, {"time": 20000, "track": "x"},
            {"time": 20000}, {"track": valid_20},
        ):
            self.assertEqual(swim("ben", **bad)[0], 400, bad)
        self._post_json("/v1/forget", {"player_id": "dora"})
        self.assertNotIn("@dora", [r["by"] for r in swim("ben")[1]["rivals"]])

    def test_swim_courses_and_honest_races_match_game(self) -> None:
        with open(SWIM_RACES, encoding="utf-8") as file:
            data = json.load(file)
        self.assertEqual(data["min_time"], swim_course.MIN_TIME)
        self.assertEqual(data["max_time"], swim_course.MAX_TIME)
        self.assertEqual(data["gate"], swim_course.GATE)
        self.assertEqual(data["max_leap"], swim_course.MAX_LEAP)
        self.assertEqual(len(data["courses"]), swim_course.WATERS)
        for entry in data["courses"]:
            water = entry["water"]
            expected = entry["gates"]
            actual = swim_course.COURSES[water]
            self.assertEqual(len(actual), len(expected), f"water {water} gate count")
            for idx, ((ax, az), (ex, ez)) in enumerate(zip(actual, expected)):
                self.assertAlmostEqual(ax, ex, places=3, msg=f"water {water} gate {idx} x")
                self.assertAlmostEqual(az, ez, places=3, msg=f"water {water} gate {idx} z")
        races = data["races"]
        self.assertGreaterEqual(len(races), 100)
        self.assertEqual({r["water"] for r in races}, set(range(swim_course.WATERS)))
        self.assertGreaterEqual(len({r["style"] for r in races}), 8)
        players = [f"honest_{k}" for k in range(4)]
        for pid in players:
            self._post_json("/v1/presence/sync", {"player_id": pid, "handle": "@" + pid, "species_name": "A", "stage": "cell",
                                                  "dna_bundle": {"cell": {"mode": "cell", "name": pid}}})
        for idx, race in enumerate(races):
            self.assertIsNotNone(gws.sanitize_swim(race["water"], race["time"], race["track"]), f"race {idx} ({race['style']})")
            status, body = self._post_json("/v1/swim/sync", {
                "player_id": players[idx % len(players)], "water": race["water"], "time": race["time"], "track": race["track"],
            })
            self.assertEqual(status, 200, f"race {idx} ({race['style']}, water {race['water']}): {body}")

    def test_cheated_swim_tracks_are_refused(self) -> None:
        self._post_json("/v1/presence/sync", {"player_id": "cheat", "handle": "@Cheat", "species_name": "A", "stage": "cell",
                                              "dna_bundle": {"cell": {"mode": "cell", "name": "cheat"}}})
        valid = make_valid_swim_track(1, 22000)

        # 1. Stationary track claiming a fast time.
        still = [0] * (swim_course.places_in(6000) * 2)
        # 2. Straight line that never visits the gates.
        straight = [v for i in range(swim_course.places_in(20000)) for v in (i * 10, 0)]
        # 3. Does not start at the starting line (4.0 > GATE 3.1).
        bad_start = [40, 0] + valid[2:]
        # 4. Skips a middle gate by routing directly from gate 4 to gate 6.
        course1 = swim_course.COURSES[1]
        skip_pts = [(0.0, 0.0), *course1[:4], *course1[5:]]
        seg_lens = [((skip_pts[i][0] - skip_pts[i - 1][0]) ** 2 + (skip_pts[i][1] - skip_pts[i - 1][1]) ** 2) ** 0.5 for i in range(1, len(skip_pts))]
        total_skip = sum(seg_lens)
        skip_count = swim_course.places_in(22000)
        skipped_gate: list[int] = []
        for idx in range(skip_count):
            rem = total_skip * (idx / (skip_count - 1))
            x, z = skip_pts[-1]
            for k, seg in enumerate(seg_lens):
                if rem <= seg or k == len(seg_lens) - 1:
                    f = 0.0 if seg <= 0.0 else min(1.0, rem / seg)
                    x = skip_pts[k][0] + (skip_pts[k + 1][0] - skip_pts[k][0]) * f
                    z = skip_pts[k][1] + (skip_pts[k + 1][1] - skip_pts[k][1]) * f
                    break
                rem -= seg
            skipped_gate.extend([round(x * 10.0), round(z * 10.0)])
        # 5. Reversed gate order (still starts and ends at (0, 0)).
        reversed_track = [v for i in range(len(valid) - 2, -1, -2) for v in (valid[i], valid[i + 1])]
        # 6. Stops before the final gate.
        short_finish = list(valid)
        short_finish[-2], short_finish[-1] = short_finish[-8], short_finish[-7]
        short_finish[-4], short_finish[-3] = short_finish[-8], short_finish[-7]
        short_finish[-6], short_finish[-5] = short_finish[-8], short_finish[-7]
        # 7. Valid track of water 0 sent for water 1.
        wrong_water = make_valid_swim_track(0, 22000)
        # 8. Speed limit exceeded on a single step (222 tenths > MAX_SWIM_LEAP 221).
        too_fast = list(valid)
        too_fast[2], too_fast[3] = too_fast[0] + 222, too_fast[1]
        # 9. Time does not match the number of track points.
        too_few_pts = valid[:-2]
        too_many_pts = valid + [0, 0]

        cases = [
            ("stationary", 1, 6000, still),
            ("straight line", 1, 20000, straight),
            ("bad start", 1, 22000, bad_start),
            ("skipped gate", 1, 22000, skipped_gate),
            ("reversed order", 1, 22000, reversed_track),
            ("stopped before finish", 1, 22000, short_finish),
            ("wrong water", 1, 22000, wrong_water),
            ("speed limit exceeded", 1, 22000, too_fast),
            ("too few points", 1, 22000, too_few_pts),
            ("too many points", 1, 22000, too_many_pts),
            ("claimed faster time for same track", 1, 21500, valid),
            ("time below min", 1, 4999, valid),
            ("time above max", 1, 90001, valid),
        ]
        for label, water, ms, track in cases:
            status, _ = self._post_json("/v1/swim/sync", {"player_id": "cheat", "water": water, "time": ms, "track": track})
            self.assertEqual(status, 400, f"should refuse: {label}")
        # Control: the unmodified valid track is accepted.
        self.assertEqual(self._post_json("/v1/swim/sync", {"player_id": "cheat", "water": 1, "time": 22000, "track": valid})[0], 200)

    def test_impossible_villages_are_refused(self) -> None:
        fire = ["fire", 17, 17]
        for items in ([], [fire, fire], [fire, ["hut", 18, 18]], [fire, ["hut", 1, 9]], [fire, ["hut", 30, 9]], [fire, ["castle", 9, 9]],
                      [fire, ["fence", 9, 9]], [fire] + [["tower", 5 + 3 * i, 5] for i in range(8)], [fire, ["hut", None, 9]], "x"):
            status = self._post_json("/v1/raid/sync", {"player_id": "bauer", "village": {**VILLAGE, "items": items}})[0]
            self.assertEqual(status, 400, items)

    def test_health_with_seeded_demo_peers(self) -> None:
        req = Request(self.base_url + "/v1/health", method="GET")
        with urlopen(req, timeout=5.0) as resp:
            status = resp.status
            nosniff = resp.headers.get("X-Content-Type-Options")
            data = json.loads(resp.read().decode("utf-8"))
        self.assertEqual(status, 200)
        self.assertEqual(nosniff, "nosniff")
        self.assertTrue(data["ok"])
        self.assertEqual(data["players_online"], 4)
        self.assertEqual(data["world_version"], 1)
        self.assertIsInstance(data["server_time"], int)
        self.assertEqual(gws.GloopWorldRequestHandler.timeout, 5.0)

    def test_two_player_presence_sync(self) -> None:
        p1 = {
            "player_id": "p_alpha",
            "handle": "Alpha\x00",
            "species_name": "Alpha-Gloop",
            "planet_name": "Aurelia",
            "stage": "creature",
            "trait": "green",
            "diet": "herbivore",
            "city_style": "economic",
            "dna_bundle": {
                "creature": {
                    "mode": "creature",
                    "name": "Alpha-Gloop",
                    "spine_nodes": [
                        {"pos": [0.0, 0.9, 0.6], "radius": 0.42},
                        {"pos": [0.0, 0.8, -0.6], "radius": 0.38},
                    ],
                    "parts": [
                        {"id": "mouth_beak", "pos": [0.0, 0.95, 1.0], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": False},
                    ],
                    "colors": {"base": "#38d9a9", "coat": "#1971c2", "detail": "#ffe066", "pattern": 1},
                }
            },
        }
        p2 = {
            "player_id": "p_beta",
            "handle": "@Beta",
            "species_name": "Beta-Beisser",
            "planet_name": "Brimstone",
            "stage": "tribal",
            "trait": "red",
            "diet": "carnivore",
            "city_style": "military",
            "dna_bundle": {},
        }

        s1, r1 = self._post_json("/v1/presence/sync", p1)
        self.assertEqual(s1, 200)
        self.assertTrue(r1["ok"])
        self.assertEqual(r1["players_online"], 5)
        r1_ids = {p["player_id"] for p in r1["peers"]}
        self.assertNotIn("p_alpha", r1_ids)
        self.assertTrue({"demo_kora", "demo_milo", "demo_zara", "demo_lukas"}.issubset(r1_ids))

        s2, r2 = self._post_json("/v1/presence/sync", p2)
        self.assertEqual(s2, 200)
        self.assertEqual(r2["players_online"], 6)
        r2_ids = {p["player_id"] for p in r2["peers"]}
        self.assertNotIn("p_beta", r2_ids)
        self.assertIn("p_alpha", r2_ids)
        alpha_peer = next(p for p in r2["peers"] if p["player_id"] == "p_alpha")
        self.assertEqual(alpha_peer["handle"], "@Alpha")

        s1b, r1b = self._post_json("/v1/presence/sync", p1)
        self.assertEqual(s1b, 200)
        self.assertEqual(r1b["players_online"], 6)
        r1b_ids = {p["player_id"] for p in r1b["peers"]}
        self.assertNotIn("p_alpha", r1b_ids)
        self.assertIn("p_beta", r1b_ids)
        self.assertIsInstance(r1b["world_events"], list)

    def test_snapshot_stage_ordering_and_exclude(self) -> None:
        status, data = self._get_json("/v1/world/snapshot?stage=tribal&exclude=demo_kora")
        self.assertEqual(status, 200)
        self.assertTrue(data["ok"])
        self.assertEqual(data["players_online"], 4)
        ids = [p["player_id"] for p in data["peers"]]
        self.assertNotIn("demo_kora", ids)
        self.assertEqual(len(ids), 3)
        # tribal and space peers should come before cell peers
        self.assertEqual(ids[0], "demo_lukas")
        self.assertEqual(ids[1], "demo_zara")
        self.assertEqual(ids[2], "demo_milo")

    def test_announce_event_appears_in_sync_and_updates_peer(self) -> None:
        self._post_json(
            "/v1/presence/sync",
            {
                "player_id": "p_ev",
                "handle": "@Eva",
                "species_name": "Eva-Wesen",
                "planet_name": "Eden",
                "stage": "cell",
            },
        )
        status, res = self._post_json(
            "/v1/events/announce",
            {
                "player_id": "p_ev",
                "handle": "@Eva",
                "species_name": "Eva-Wesen",
                "stage": "creature",
                "text": "Hat das Land betreten!\x07",
            },
        )
        self.assertEqual(status, 200)
        self.assertTrue(res["ok"])
        self.assertEqual(res["event"]["text"], "Hat das Land betreten!")
        self.assertEqual(res["event"]["stage"], "creature")

        s2, sync_data = self._post_json(
            "/v1/presence/sync",
            {"player_id": "p_other", "handle": "@Other", "stage": "creature"},
        )
        self.assertEqual(s2, 200)
        ev_texts = [e["text"] for e in sync_data["world_events"]]
        self.assertIn("Hat das Land betreten!", ev_texts)
        eva_peer = next(p for p in sync_data["peers"] if p["player_id"] == "p_ev")
        self.assertEqual(eva_peer["stage"], "creature")

    def test_malformed_json_returns_400(self) -> None:
        status, data = self._post_raw("/v1/presence/sync", b"{bad json")
        self.assertEqual(status, 400)
        self.assertFalse(data["ok"])

        status2, data2 = self._post_raw("/v1/presence/sync", b"[1, 2, 3]")
        self.assertEqual(status2, 400)
        self.assertFalse(data2["ok"])

    def test_missing_player_id_returns_400(self) -> None:
        status, data = self._post_json("/v1/presence/sync", {"handle": "@Ghost", "stage": "cell"})
        self.assertEqual(status, 400)
        self.assertFalse(data["ok"])

        status2, data2 = self._post_json("/v1/presence/sync", {"player_id": "  \x00\n  "})
        self.assertEqual(status2, 400)
        self.assertFalse(data2["ok"])

    def test_oversized_payload_returns_413(self) -> None:
        huge = b'{"player_id":"p_big","text":"' + (b"a" * (gws.MAX_BODY_BYTES + 128)) + b'"}'
        status, data = self._post_raw("/v1/presence/sync", huge)
        self.assertEqual(status, 413)
        self.assertFalse(data["ok"])

    def test_unknown_route_returns_404(self) -> None:
        status, data = self._get_json("/v1/does-not-exist")
        self.assertEqual(status, 404)
        self.assertFalse(data["ok"])

        status2, data2 = self._post_json("/v1/unknown", {"a": 1})
        self.assertEqual(status2, 404)
        self.assertFalse(data2["ok"])

    def test_nan_and_infinity_rejected_400(self) -> None:
        status, data = self._post_raw(
            "/v1/presence/sync",
            b'{"player_id":"p_nan","dna_bundle":{"creature":{"spine_nodes":[{"pos":[NaN,0,0],"radius":0.4}]}}}',
        )
        self.assertEqual(status, 400)
        self.assertFalse(data["ok"])

        status2, data2 = self._post_raw(
            "/v1/presence/sync",
            b'{"player_id":"p_inf","dna_bundle":{"creature":{"spine_nodes":[{"pos":[Infinity,0,0],"radius":0.4}]}}}',
        )
        self.assertEqual(status2, 400)
        self.assertFalse(data2["ok"])

    def test_invalid_utf8_and_empty_body_return_400(self) -> None:
        status, data = self._post_raw("/v1/presence/sync", b"\xff\xfe\xfd")
        self.assertEqual(status, 400)
        self.assertFalse(data["ok"])

        status2, data2 = self._post_raw("/v1/presence/sync", b"")
        self.assertEqual(status2, 400)
        self.assertFalse(data2["ok"])

    def test_overlong_uri_returns_414(self) -> None:
        long_q = "a" * (gws.GloopWorldRequestHandler.MAX_PATH_LEN + 32)
        status, data = self._get_json(f"/v1/world/snapshot?exclude={long_q}")
        self.assertEqual(status, 414)
        self.assertFalse(data["ok"])

    def test_invalid_content_length_returns_400(self) -> None:
        import http.client

        host, port = self.server.server_address[:2]
        conn = http.client.HTTPConnection(host, port, timeout=5.0)
        conn.putrequest("POST", "/v1/presence/sync")
        conn.putheader("Content-Type", "application/json")
        conn.putheader("Content-Length", "not-a-number")
        conn.endheaders()
        resp = conn.getresponse()
        body = json.loads(resp.read().decode("utf-8"))
        conn.close()
        self.assertEqual(resp.status, 400)
        self.assertFalse(body["ok"])

    def test_unsupported_methods_return_405_json(self) -> None:
        import http.client

        host, port = self.server.server_address[:2]
        for method in ("PUT", "DELETE", "PATCH", "OPTIONS"):
            conn = http.client.HTTPConnection(host, port, timeout=5.0)
            conn.request(method, "/v1/health")
            resp = conn.getresponse()
            raw = resp.read().decode("utf-8")
            allow_hdr = resp.getheader("Allow")
            nosniff_hdr = resp.getheader("X-Content-Type-Options")
            conn.close()
            self.assertEqual(resp.status, 405, f"{method} should return 405")
            self.assertEqual(allow_hdr, "GET, POST")
            self.assertEqual(nosniff_hdr, "nosniff")
            body = json.loads(raw)
            self.assertFalse(body["ok"])


TOKEN_A = "a" * 64
TOKEN_B = "b" * 64
TOKEN_C = "c" * 64


class TestAsyncMultiplayer(unittest.TestCase):
    """Creatures and encounters outlast sessions and restarts."""

    def setUp(self) -> None:
        self._dir = tempfile.TemporaryDirectory()
        self.addCleanup(self._dir.cleanup)
        self.db_path = os.path.join(self._dir.name, "gloop.db")
        self.server: Any = None
        self.start()
        self.addCleanup(self.stop)

    def start(self, **options: Any) -> None:
        self.server = gws.create_server("127.0.0.1", 0, db_path=self.db_path, **options)
        self.base_url = "http://%s:%d" % self.server.server_address[:2]
        self.thread = threading.Thread(target=self.server.serve_forever, daemon=True)
        self.thread.start()

    def stop(self) -> None:
        if self.server is not None:
            self.server.shutdown()
            self.server.server_close()
            self.thread.join(timeout=5.0)
            self.server = None

    def restart(self, **options: Any) -> None:
        self.stop()
        self.start(**options)

    def request(
        self, path: str, payload: Any = None, token: str = "", headers: dict[str, str] | None = None
    ) -> tuple[int, dict[str, Any]]:
        all_headers = {"Content-Type": "application/json", **(headers or {})}
        if token:
            all_headers["X-Gloop-Token"] = token
        data = None if payload is None else json.dumps(payload).encode("utf-8")
        try:
            with urlopen(Request(self.base_url + path, data=data, headers=all_headers), timeout=5.0) as resp:
                return resp.status, json.loads(resp.read().decode("utf-8"))
        except HTTPError as err:
            return err.code, json.loads(err.read().decode("utf-8"))

    def register(self, **payload: Any) -> tuple[str, str]:
        status, body = self.request("/v1/register", payload)
        self.assertEqual(status, 200, body)
        return body["player_id"], body["token"]

    def sync(self, pid: str, token: str = "", **extra: Any) -> dict[str, Any]:
        token = token or "token of " + pid
        if self.server is not None:
            add_player(self.server, pid, token)
        payload = {"player_id": pid, "handle": "@" + pid, "species_name": pid.title(), "stage": "creature", **extra}
        status, body = self.request("/v1/presence/sync", payload, token)
        self.assertEqual(status, 200, body)
        return body

    def meet(self, sender: str, token: str, target: str, kind: str, **extra: Any) -> tuple[int, dict[str, Any]]:
        return self.request("/v1/encounters", {"player_id": sender, "target_id": target, "kind": kind, **extra}, token)

    def test_creature_survives_restart_as_offline_resident(self) -> None:
        dna = {"creature": {"mode": "creature", "name": "Mia", "colors": {"base": "#112233"}}}
        self.sync("mia", TOKEN_A, dna_bundle=dna)
        self.restart()
        body = self.sync("tom", TOKEN_B)
        self.assertEqual(body["players_online"], 1)
        self.assertEqual([p["player_id"] for p in body["peers"]], ["mia"])
        mia = body["peers"][0]
        self.assertIs(mia["online"], False)
        self.assertEqual(mia["species_name"], "Mia")
        self.assertEqual(mia["dna_bundle"]["creature"]["colors"]["base"], "#112233")

        self.sync("mia", TOKEN_A)
        self.assertIs(self.sync("tom", TOKEN_B)["peers"][0]["online"], True)

    def test_expired_peer_becomes_offline(self) -> None:
        self.sync("mia", TOKEN_A)
        with mock.patch.object(gws, "PEER_TTL_SEC", -1):
            body = self.sync("tom", TOKEN_B)
        self.assertEqual([(p["player_id"], p["online"]) for p in body["peers"]], [("mia", False)])

    def test_register_creates_random_players(self) -> None:
        first, second = self.register(), self.register()
        self.assertNotEqual(first[0], second[0])
        self.assertGreaterEqual(len(first[1]), 43)
        self.assertEqual(self.request("/v1/health")[1]["players_known"], 0)
        self.sync(*first)
        self.restart()
        self.sync(*first)
        rows = str(self.server.store._db.execute("SELECT * FROM players").fetchall())
        self.assertNotIn(first[1], rows)

    def test_known_id_cannot_be_claimed(self) -> None:
        self.sync("mia", TOKEN_A)
        self.assertNotEqual(self.register(player_id="mia")[0], "mia")
        self.assertNotEqual(self.register(player_id="alte_id")[0], "alte_id")

    def test_every_write_needs_the_own_token(self) -> None:
        self.sync("mia", TOKEN_A)
        self.sync("tom", TOKEN_B)
        self.restart()
        for token, expected in (
            ("", (401, "unknown_token")),
            ("falsch", (401, "unknown_token")),
            ("fälsch".encode("utf-8").decode("latin-1"), (401, "unknown_token")),
            (TOKEN_B, (403, "wrong_player")),
        ):
            for path, payload in (
                ("/v1/presence/sync", {"player_id": "mia", "handle": "@Dieb"}),
                ("/v1/presence/sync", {"player_id": "mia", "observe": True}),
                ("/v1/trace/sync", {"player_id": "mia", "stage": "creature", "at": [0, 0]}),
                ("/v1/events/announce", {"player_id": "mia", "text": "Hallo"}),
                ("/v1/encounters", {"player_id": "mia", "target_id": "tom", "kind": "visited"}),
            ):
                status, body = self.request(path, payload, token)
                self.assertEqual((status, body["code"]), expected, path)
        self.assertEqual(self.sync("tom", TOKEN_B)["peers"][0]["handle"], "@mia")

    def test_access_code_makes_the_server_private(self) -> None:
        self.restart(access_code="Süßwasser")
        for payload in ({}, {"access_code": "falsch"}, {"access_code": 5}):
            status, body = self.request("/v1/register", payload)
            self.assertEqual((status, body["code"]), (403, "access_code"))
        _, token = self.register(access_code="Süßwasser")
        self.assertEqual(self.request("/v1/world/snapshot")[0], 401)
        self.assertEqual(self.request("/v1/world/snapshot", token=token)[0], 200)
        self.assertEqual(self.request("/v1/health")[0], 200)

    def test_token_never_leaves_the_server(self) -> None:
        self.sync("mia", TOKEN_A)
        self.sync("tom", TOKEN_B)
        self.meet("tom", TOKEN_B, "mia", "visited")
        for body in (self.sync("mia", TOKEN_A), self.request("/v1/world/snapshot")[1]):
            text = json.dumps(body)
            self.assertNotIn("token", text)
            self.assertNotIn(TOKEN_A, text)
            self.assertNotIn(gws.hash_token(TOKEN_A), text)

    def test_demo_player_cannot_be_used(self) -> None:
        self.restart(seed_demo=True)
        self.assertEqual(self.request("/v1/presence/sync", {"player_id": "demo_kora"}, TOKEN_A)[0], 401)

    def test_observe_does_not_overwrite_the_creature(self) -> None:
        self.sync("mia", TOKEN_A, species_name="Mein Wesen")
        self.restart()
        self.sync("mia", TOKEN_A, species_name="Gloopito", observe=True)
        self.assertEqual(self.sync("tom", TOKEN_B)["peers"][0]["species_name"], "Mein Wesen")
        self.sync("neu", TOKEN_C, observe=True)
        self.assertNotIn("neu", [p["player_id"] for p in self.sync("tom", TOKEN_B)["peers"]])

    def test_inbox_is_delivered_exactly_once(self) -> None:
        self.sync("mia", TOKEN_A)
        self.sync("tom", TOKEN_B)
        self.sync("eva", TOKEN_C)
        self.assertEqual(self.meet("tom", TOKEN_B, "mia", "befriended"), (200, {"ok": True, "counted": True}))
        self.restart()
        self.meet("eva", TOKEN_C, "mia", "befriended")
        self.meet("eva", TOKEN_C, "mia", "defeated")

        first = self.sync("mia", TOKEN_A)["inbox"]
        self.assertEqual(first["counts"], {"befriended": 2, "defeated": 1})
        self.assertEqual(first["dna"], 23)
        self.assertEqual(first["from"], ["@tom", "@eva"])
        # Not confirmed yet, so a lost answer costs nothing.
        self.assertEqual(self.sync("mia", TOKEN_A)["inbox"], first)
        # What arrives before the confirmation is not swallowed by it.
        self.meet("tom", TOKEN_B, "mia", "visited")
        self.assertTrue(self.meet("tom", TOKEN_B, "mia", "helped")[1]["counted"])
        second = self.sync("mia", TOKEN_A, inbox_acks={first["world"]: first["up_to"]})["inbox"]
        self.assertEqual(second["counts"], {"visited": 1, "helped": 1})
        self.assertNotIn("inbox", self.sync("mia", TOKEN_A, inbox_acks={second["world"]: float(second["up_to"])}))
        self.restart()
        self.assertNotIn("inbox", self.sync("mia", TOKEN_A))

    def test_ack_of_another_world_is_ignored(self) -> None:
        self.sync("mia", TOKEN_A)
        self.sync("tom", TOKEN_B)
        self.meet("tom", TOKEN_B, "mia", "visited")
        self.assertIn("inbox", self.sync("mia", TOKEN_A, inbox_acks={"andere": 999}))

    def test_farming_is_limited(self) -> None:
        self.sync("mia", TOKEN_A)
        self.sync("tom", TOKEN_B)
        empty, _ = self.register()
        self.assertEqual(self.meet("mia", TOKEN_A, "mia", "gift")[0], 400)
        self.assertEqual(self.meet("tom", TOKEN_B, "mia", "geklaut")[0], 400)
        self.assertFalse(self.meet("tom", TOKEN_B, empty, "visited")[1]["counted"])
        self.assertFalse(self.meet("tom", TOKEN_B, "niemand", "visited")[1]["counted"])

        self.assertTrue(self.meet("tom", TOKEN_B, "mia", "gift", dna=99999)[1]["counted"])
        self.assertFalse(self.meet("tom", TOKEN_B, "mia", "gift")[1]["counted"])
        inbox = self.sync("mia", TOKEN_A)["inbox"]
        self.assertEqual(inbox["dna"], gws.MAX_GIFT_DNA)
        # The confirmation must not reopen the daily limit.
        self.sync("mia", TOKEN_A, inbox_acks={inbox["world"]: inbox["up_to"]})
        self.assertFalse(self.meet("tom", TOKEN_B, "mia", "gift")[1]["counted"])

    def test_daily_dna_is_capped(self) -> None:
        self.sync("mia", TOKEN_A)
        for i in range(8):
            token = f"{i:064d}"
            self.sync(f"freund{i}", token)
            self.assertTrue(self.meet(f"freund{i}", token, "mia", "gift", dna=25)[1]["counted"])
        inbox = self.sync("mia", TOKEN_A)["inbox"]
        self.assertEqual(inbox["counts"], {"gift": 8})
        self.assertEqual(inbox["dna"], gws.MAX_DNA_PER_DAY)

    def test_storage_is_bounded(self) -> None:
        with mock.patch.object(gws, "MAX_STORED_PLAYERS", 3):
            for i in range(3):
                self.sync(f"p{i}")
            # Devices that never sent a creature must not push out real ones.
            for _ in range(3):
                self.register()
            self.assertEqual(self.request("/v1/health")[1]["players_known"], 3)
            for i in range(3, 6):
                self.sync(f"p{i}")
            self.register()
            self.assertEqual(self.request("/v1/health")[1]["players_known"], 3)
        with mock.patch.object(gws, "MAX_STORED_AGE_SEC", -1):
            self.restart()
        self.assertEqual(self.request("/v1/health")[1]["players_known"], 0)

    def test_answer_stays_below_client_limit(self) -> None:
        parts = [{"id": "x" * 60, "pos": [1.2345, 2.3456, 3.4567]} for _ in range(48)]
        bundle = {mode: {"parts": parts} for mode in gws.DNA_BUNDLE_KEYS}
        for i in range(gws.MAX_PEER_RESPONSE + 5):
            self.sync(f"p{i}", dna_bundle=bundle)
        body = self.sync("tom", TOKEN_B)
        self.assertLess(len(json.dumps(body, ensure_ascii=False).encode("utf-8")), 524288)
        self.assertGreater(len(body["peers"]), 5)
        self.assertLessEqual(len(body["peers"]), gws.MAX_PEER_RESPONSE)

    def test_lone_surrogate_does_not_break_answers(self) -> None:
        self.sync("mia", TOKEN_A, species_name="M\ud800ia")
        self.assertEqual(self.sync("tom", TOKEN_B)["peers"][0]["species_name"], "Mia")

    def test_player_limit(self) -> None:
        self.restart(player_rate=(0.001, 3.0))
        for _ in range(3):
            self.sync("mia", TOKEN_A)
        # A stranger without the token cannot use up the limit either.
        self.assertEqual(self.request("/v1/presence/sync", {"player_id": "mia"}, "falsch")[0], 401)
        self.assertEqual(self.request("/v1/presence/sync", {"player_id": "mia"}, TOKEN_A)[0], 429)
        self.sync("tom", TOKEN_B)

    def test_ip_limit_ignores_forwarded_header_by_default(self) -> None:
        self.restart(ip_rate=(0.001, 2.0))
        codes = [self.request("/v1/world/snapshot", headers={"X-Forwarded-For": f"10.0.0.{i}"})[0] for i in range(3)]
        self.assertEqual(codes, [200, 200, 429])
        self.assertEqual(self.request("/v1/register", {})[0], 429)
        self.assertEqual(self.request("/v1/health")[0], 200)

    def test_ip_limit_behind_proxy_uses_last_address(self) -> None:
        self.restart(ip_rate=(0.001, 2.0), trust_proxy=True)
        codes = [self.request("/v1/world/snapshot", headers={"X-Forwarded-For": f"9.9.9.{i}, 10.0.0.1"})[0] for i in range(3)]
        self.assertEqual(codes, [200, 200, 429])
        self.assertEqual(self.request("/v1/world/snapshot", headers={"X-Forwarded-For": "10.0.0.2"})[0], 200)

    def test_registration_is_limited_with_retry_after(self) -> None:
        self.restart(register_rate=(0.1, 2.0))
        self.register()
        self.register()
        with self.assertRaises(HTTPError) as caught:
            urlopen(Request(self.base_url + "/v1/register", data=b'{"a": 1}'), timeout=5.0)
        with caught.exception as answer:
            self.assertEqual(answer.code, 429)
            self.assertIn(int(answer.headers["Retry-After"]), range(8, 11))

    def test_messages_are_limited(self) -> None:
        self.sync("mia", TOKEN_A)
        event = {"player_id": "mia", "text": "Hallo"}
        codes = [self.request("/v1/events/announce", event, TOKEN_A)[0] for _ in range(6)]
        self.assertEqual(codes, [200] * 5 + [429])

    def test_ways_of_others_come_nearest_first(self) -> None:
        def way(x: int) -> list[int]:
            return [v for i in range(30) for v in (x + i * 20, 0)]

        look = {"creature": {"mode": "creature", "name": "Mia"}}
        self.sync("mia", TOKEN_A, dna_bundle=look)
        self.sync("tom", TOKEN_B)
        ask = {"stage": "creature", "at": [900, 0]}
        self.assertEqual(self.request("/v1/trace/sync", {"player_id": "tom", **ask}, TOKEN_B)[1]["traces"], [])
        status, _ = self.request("/v1/trace/sync", {"player_id": "mia", **ask, "track": way(1000), "calls": [[4, 1]]}, TOKEN_A)
        self.assertEqual(status, 200)
        for number, x in enumerate((0, 1200, 9000)):
            pid, token = self.register()
            self.sync(pid, token, handle=f"@W{number}")
            self.request("/v1/trace/sync", {"player_id": pid, **ask, "track": way(x)}, token)
        self.restart()
        _, body = self.request("/v1/trace/sync", {"player_id": "tom", **ask}, TOKEN_B)
        self.assertEqual([t["by"] for t in body["traces"]], ["@mia", "@W1", "@W0"])
        self.assertEqual((body["traces"][0]["calls"], body["traces"][0]["look"]["name"]), ([[4, 1]], "Mia"))
        self.assertEqual(self.request("/v1/trace/sync", {"player_id": "tom", **ask, "stage": "cell"}, TOKEN_B)[1]["traces"], [])

        leap = way(0)
        leap[20] = 9000
        for wrong in ({"track": way(0)[:20]}, {"track": leap}, {"track": way(0), "calls": [[99, 0]]}, {"track": way(0), "calls": [[0, 7]]},
                      {"stage": "civ"}, {"at": [1]}, {"at": ["x", 0]}, {"track": ["1"] * 60}):
            self.assertEqual(self.request("/v1/trace/sync", {"player_id": "tom", **ask, **wrong}, TOKEN_B)[0], 400, wrong)
        self.request("/v1/forget", {"player_id": "mia"}, TOKEN_A)
        _, body = self.request("/v1/trace/sync", {"player_id": "tom", **ask}, TOKEN_B)
        self.assertNotIn("@mia", [t["by"] for t in body["traces"]])

    def crate(self, pid: str, token: str, **payload: Any) -> dict[str, Any]:
        status, body = self.request("/v1/crate", {"player_id": pid, **payload}, token)
        self.assertEqual(status, 200, body)
        return body

    def test_a_crate_travels_and_collects_stamps(self) -> None:
        self.sync("mia", TOKEN_A)
        self.sync("tom", TOKEN_B)
        self.assertEqual((self.crate("mia", TOKEN_A)["mine"], self.crate("mia", TOKEN_A)["found"]), (None, None))
        sent = self.crate("mia", TOKEN_A, deed="send", icon="star")
        self.assertTrue(sent["counted"])
        self.assertIsNone(sent["found"], "Nobody finds the own crate")
        self.assertFalse(self.crate("mia", TOKEN_A, deed="send", icon="leaf")["counted"], "Only one is afloat")
        found = self.crate("tom", TOKEN_B)["found"]
        self.assertEqual(found["stamps"], [{"by": "@mia", "icon": "star"}])
        self.assertNotIn("mia", json.dumps(found).replace("@mia", ""), "Player ids stay on the server")
        self.assertFalse(self.crate("mia", TOKEN_A, deed="stamp", icon="leaf", crate=found["id"])["counted"])
        after = self.crate("tom", TOKEN_B, deed="stamp", icon="heart", crate=found["id"])
        self.assertTrue(after["counted"])
        self.assertIsNone(after["found"])
        self.assertFalse(self.crate("tom", TOKEN_B, deed="stamp", icon="star", crate=found["id"])["counted"], "One stamp each")
        self.restart()
        self.assertEqual(
            self.crate("mia", TOKEN_A)["mine"]["stamps"], [{"by": "@mia", "icon": "star"}, {"by": "@tom", "icon": "heart"}]
        )

    def test_a_full_crate_makes_room_for_the_next(self) -> None:
        self.sync("mia", TOKEN_A)
        first = self.crate("mia", TOKEN_A, deed="send", icon="star")["mine"]["id"]
        for i in range(gws.MAX_CRATE_STAMPS):
            pid = "gast%d" % i
            self.sync(pid)
            answer = self.crate(pid, "token of " + pid, deed="stamp", icon="leaf", crate=first)
            self.assertEqual(answer["counted"], i < gws.MAX_CRATE_STAMPS - 1)
            self.assertIsNone(answer["found"])
        fresh = self.crate("mia", TOKEN_A, deed="send", icon="heart")
        self.assertTrue(fresh["counted"])
        self.assertEqual((fresh["mine"]["id"] > first, len(fresh["mine"]["stamps"])), (True, 1))

    def test_crates_are_limited_and_forgotten(self) -> None:
        self.sync("mia", TOKEN_A)
        for i in range(gws.MAX_CRATES_PER_DAY + 1):
            pid = "gast%d" % i
            self.sync(pid)
            self.crate(pid, "token of " + pid, deed="send", icon="leaf")
        for i in range(gws.MAX_CRATES_PER_DAY):
            found = self.crate("mia", TOKEN_A)["found"]
            self.assertEqual(found["stamps"][0]["by"], "@gast%d" % i, "The one waiting longest comes first")
            self.assertTrue(self.crate("mia", TOKEN_A, deed="stamp", icon="sing", crate=found["id"])["counted"])
        self.assertIsNone(self.crate("mia", TOKEN_A)["found"])
        self.assertEqual(self.request("/v1/forget", {"player_id": "mia"}, TOKEN_A)[0], 200)
        self.assertEqual(len(self.crate("gast0", "token of gast0")["mine"]["stamps"]), 1)
        self.assertEqual(self.request("/v1/forget", {"player_id": "gast0"}, "token of gast0")[0], 200)
        with self.server.store._lock:
            left = self.server.store._db.execute("SELECT COUNT(*) FROM crate_stamps").fetchone()[0]
        self.assertEqual(left, gws.MAX_CRATES_PER_DAY)

    def test_odd_crates_are_refused(self) -> None:
        self.sync("mia", TOKEN_A)
        for payload in (
            {"deed": "sink"}, {"deed": "send"}, {"deed": "send", "icon": "Hallo"}, {"deed": "send", "icon": ["star"]},
            {"deed": "stamp", "icon": "star", "crate": "1"}, {"deed": "stamp", "icon": "star", "crate": True},
            {"deed": "stamp", "icon": "star", "crate": -1}, {"deed": ["send"], "icon": "star"},
        ):
            self.assertEqual(self.request("/v1/crate", {"player_id": "mia", **payload}, TOKEN_A)[0], 400, payload)
        self.assertEqual(self.request("/v1/crate", {"player_id": "mia"}, TOKEN_B)[0], 401)

    def test_too_many_parallel_requests_are_dropped(self) -> None:
        with mock.patch.object(gws, "MAX_CONCURRENT_REQUESTS", 1):
            self.restart()
        port = self.server.server_address[1]
        with socket.create_connection(("127.0.0.1", port)) as slow:
            slow.sendall(b"GET /v1/hea")
            time.sleep(0.2)
            with self.assertRaises(OSError):
                self.request("/v1/health")
        time.sleep(0.2)
        self.assertEqual(self.request("/v1/health")[0], 200)

    def test_large_body_is_refused(self) -> None:
        big = {"access_code": "x" * gws.MAX_BODY_BYTES}
        self.assertEqual(self.request("/v1/register", big)[0], 413)

    def test_damaged_database_is_set_aside(self) -> None:
        self.stop()
        with open(self.db_path, "wb") as file:
            file.write(b"kaputt" * 1000)
        with mock.patch("sys.stderr"):
            self.start()
        self.sync("mia", TOKEN_A)
        damaged = sorted(name for name in os.listdir(self._dir.name) if ".damaged-" in name)
        with open(os.path.join(self._dir.name, damaged[0]), "rb") as file:
            self.assertTrue(file.read().startswith(b"kaputt"))

    def test_unusable_path_is_not_replaced(self) -> None:
        with self.assertRaises(gws.sqlite3.OperationalError):
            gws.open_database(os.path.join(self._dir.name, "fehlt", "gloop.db"))

    def test_storage_failure_answers_503(self) -> None:
        self.sync("mia", TOKEN_A)
        with self.server.store._lock:
            self.server.store._db.execute("DROP TABLE players")
        with mock.patch("sys.stderr"):
            self.assertEqual(self.request("/v1/presence/sync", {"player_id": "mia"}, TOKEN_A)[0], 503)
            self.assertEqual(self.request("/v1/health")[0], 503)

    def test_sigterm_stops_cleanly_and_keeps_data(self) -> None:
        self.stop()
        with socket.socket() as probe:
            probe.bind(("127.0.0.1", 0))
            port = probe.getsockname()[1]
        script = os.path.join(SERVER_DIR, "gloop_world_server.py")
        process = subprocess.Popen(
            [sys.executable, script, "--host", "127.0.0.1", "--port", str(port), "--db", self.db_path],
            stdout=subprocess.PIPE,
            text=True,
        )
        try:
            self.assertIn("listening", process.stdout.readline())
            self.base_url = f"http://127.0.0.1:{port}"
            self.sync(*self.register())
            started = time.monotonic()
            process.send_signal(signal.SIGTERM)
            self.assertEqual(process.wait(timeout=5.0), 0)
            self.assertLess(time.monotonic() - started, 3.0)
        finally:
            process.kill()
            process.communicate()
        self.start()
        self.assertEqual(self.request("/v1/health")[1]["players_known"], 1)


if __name__ == "__main__":
    unittest.main(verbosity=2)
