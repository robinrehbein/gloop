"""Swim race courses and track validation, matching src/stages/cell/swim_rules.gd.

The game sends a player's best time and sampled track (one (x, z) point in tenths of course units
every 0.25 s). The server verifies that the track starts at the starting line, passes every gate of
that water in order, never exceeds the speed limit between consecutive points, and has the exact
number of points required for the claimed time.

Speed limit derivation from src/stages/cell/cell_stage.gd, creature_dna.gd, part_catalog.gd,
game_state.gd and cell_regions.gd (in course units, where CellEcology.reach cancels out):
- All five cell speed parts (jet 26, flagellum 18, fin 14, cilia 12, siphon 4) + base 2 => speed = 76
- Max swim_speed (1.9) * max ur_mutation speed_mult (1.0 + 0.14 + 0.08 = 1.22) => _swim_speed_mult = 2.318
- Max steady speed: (5.0 + 76 * 0.22) * 2.318 = 50.35 u/s; peak stroke (* 1.14) = 57.40 u/s
- Boost impulse: +11.5 * 2.318 = +26.66 u/s
- Max ocean current (zero during races): (hypot(0.65, 0.55) + 3.8) * 0.65 = +3.02 u/s
- Peak instantaneous speed: 87.08 u/s => 21.77 course units (217.7 tenths) in 0.25 s
- Small tolerance for rounding and frame timing => MAX_LEAP = 220 (MAX_STEP_TENTHS = 221.0).
"""

from __future__ import annotations

import math
from typing import Any

WATERS: int = 5
STEP: float = 0.25
MIN_TIME: int = 5_000
MAX_TIME: int = 90_000
GATE: float = 3.1
GATE_SLACK: float = 0.6
MAX_COORD: int = 2_000
MAX_LEAP: int = 220
MAX_STEP_TENTHS: float = float(MAX_LEAP + 1)

# Gates, radius, wave strength and wave count per water (SwimRules.SHAPES).
SHAPES: tuple[tuple[int, float, float, float], ...] = (
    (12, 39.0, 0.14, 2.0),
    (20, 38.0, 0.22, 5.0),
    (15, 39.0, 0.34, 3.0),
    (16, 38.0, 0.0, 0.0),
    (16, 33.0, 0.24, 4.0),
)

# Start coordinates in world space (SwimRules.start_of), used to rotate each ring towards the center.
STARTS: tuple[tuple[float, float], ...] = (
    (15.0, -13.0),
    (76.0034942626953, 13.1584100723267),
    (-79.5182952880859, -6.95853519439697),
    (12.3440532684326, -44.7044944763184),
    (5.69090270996094, 80.16748046875),
)


def gates(water: int) -> tuple[tuple[float, float], ...]:
    """Return the gates of one water in swimming order, ending back at the start (0, 0)."""
    idx = max(0, min(WATERS - 1, water))
    count, radius, amp, waves = SHAPES[idx]
    raw: list[tuple[float, float]] = []
    for i in range(count):
        angle = math.tau * float(i) / float(count)
        if idx == 3:
            raw.append((math.cos(angle) * radius, math.sin(angle * 2.0) * 0.72 * radius))
        else:
            reach = radius * (1.0 + amp * math.sin(angle * waves + 0.6))
            raw.append((math.cos(angle) * reach, math.sin(angle) * reach))
    sx, sz = STARTS[idx]
    turn = math.atan2(-sz, -sx) - math.pi
    ct, st = math.cos(turn), math.sin(turn)
    x0, z0 = raw[0]
    out: list[tuple[float, float]] = []
    for i in range(1, count + 1):
        dx = raw[i % count][0] - x0
        dz = raw[i % count][1] - z0
        out.append((dx * ct - dz * st, dx * st + dz * ct))
    return tuple(out)


COURSES: tuple[tuple[tuple[float, float], ...], ...] = tuple(gates(w) for w in range(WATERS))


def places_in(time_ms: int) -> int:
    return -(-time_ms // 250) + 1


def passes(ax: float, az: float, bx: float, bz: float, gx: float, gz: float, radius: float) -> bool:
    """Whether the segment (a -> b) comes within radius of gate g."""
    dx, dz = bx - ax, bz - az
    len_sq = dx * dx + dz * dz
    if len_sq <= 0.0:
        cx, cz = ax, az
    else:
        t = ((gx - ax) * dx + (gz - az) * dz) / len_sq
        t = 0.0 if t < 0.0 else (1.0 if t > 1.0 else t)
        cx, cz = ax + dx * t, az + dz * t
    return math.hypot(gx - cx, gz - cz) <= radius


def clean_run(water: Any, time_ms: Any, track: Any) -> tuple[int, list[int]] | None:
    """Validate a claimed swim time and track for one water; None if anything is impossible."""
    if type(water) is not int or not 0 <= water < WATERS:
        return None
    if type(time_ms) not in (int, float) or not math.isfinite(time_ms):
        return None
    if not MIN_TIME <= time_ms <= MAX_TIME or not isinstance(track, list):
        return None
    ms = int(time_ms)
    if len(track) != places_in(ms) * 2:
        return None
    if any(type(v) not in (int, float) or not math.isfinite(v) or not abs(v) < MAX_COORD for v in track):
        return None
    clean = [int(v) for v in track]
    if math.hypot(clean[0] * 0.1, clean[1] * 0.1) > GATE:
        return None
    course = COURSES[water]
    reach = GATE + GATE_SLACK
    next_gate = 0
    for i in range(2, len(clean), 2):
        dx_t = clean[i] - clean[i - 2]
        dz_t = clean[i + 1] - clean[i - 1]
        if math.hypot(dx_t, dz_t) > MAX_STEP_TENTHS:
            return None
        ax, az = clean[i - 2] * 0.1, clean[i - 1] * 0.1
        bx, bz = clean[i] * 0.1, clean[i + 1] * 0.1
        while next_gate < len(course) and passes(ax, az, bx, bz, course[next_gate][0], course[next_gate][1], reach):
            next_gate += 1
    return (ms, clean) if next_gate == len(course) else None
