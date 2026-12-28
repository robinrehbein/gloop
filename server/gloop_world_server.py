#!/usr/bin/env python3
"""Lightweight shared-world multiplayer server for Gloop (pure Python 3 stdlib).

Creatures and the encounters other players had with them live in SQLite, so they
outlast a session and a restart. Who is online right now is only kept in memory.
"""

from __future__ import annotations

import argparse
import hashlib
import hmac
from http import HTTPStatus
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import ipaddress
import json
import math
import os
import re
import secrets
import signal
import sqlite3
import sys
import threading
import time
from typing import Any, Callable
import uuid
from urllib.parse import parse_qs, urlparse

import raid_battle
import swim_course

PEER_TTL_SEC: int = 300
MAX_BODY_BYTES: int = 65536
MAX_EVENTS: int = 40
MAX_EVENT_RESPONSE: int = 20
MAX_PEERS: int = 256
WORLD_VERSION: int = 1

# Stored creatures: the least recently seen go first.
MAX_STORED_PLAYERS: int = 5000
MAX_STORED_AGE_SEC: int = 90 * 86400
# Registered, but never sent a creature.
MAX_EMPTY_AGE_SEC: int = 7 * 86400
PRUNE_INTERVAL_SEC: int = 3600
# The client rejects answers above 512 KiB, so the peer list stays well below.
MAX_PEER_RESPONSE: int = 40
MAX_PEER_BYTES: int = 380_000

DAY_SEC: int = 86400
ENCOUNTER_DNA: dict[str, int] = {"befriended": 10, "defeated": 3, "visited": 2, "gift": 10, "helped": 8}
MAX_GIFT_DNA: int = 25
MAX_DNA_PER_DAY: int = 120
MAX_DNA_PER_INBOX: int = 300
MAX_PENDING_ENCOUNTERS: int = 200
MAX_SENT_PER_DAY: int = 100
MAX_INBOX_HANDLES: int = 5

# Raids, same numbers as in src/stages/raid. The game fights them, raid_battle.py fights them again.
RAID_GRID: int = 36
RAID_MARGIN: int = 4
RAID_TICKS: int = 1200
RAID_TROOPS: dict[str, int] = {"warrior": 7, "thrower": 5, "runner": 4, "shaman": 2}
# Size in cells and how many a village may have.
RAID_BUILDINGS: dict[str, tuple[int, int]] = {
    "fire": (3, 1), "hut": (3, 8), "store": (2, 8), "tower": (2, 9), "sling": (2, 5), "drum": (2, 4), "fence": (1, 64),
}
MAX_RAID_LEVEL: int = 10
# Fame, same numbers as in raid_fame.gd.
FAME_NEEDS: tuple[int, ...] = (0, 30, 80, 150, 250, 380, 550)
FAME_BY_STARS: tuple[int, ...] = (-6, 10, 18, 26)
FAME_HELD: int = 2
MAX_FAME: int = 99999
MAX_FAME_SHOWN: int = 5
MAX_RAID_TARGETS: int = 5
MAX_RAIDS_KEPT: int = 10
MAX_GUESTS_SHOWN: int = 4
VILLAGE_HOSTS: int = 5  # Locals a guest can make friends with, see raid_visit.gd.
DUEL_MOVES: tuple[str, ...] = ("bite", "strike", "spit", "charge")
MAX_DUEL_ROUNDS: int = 8
MAX_DUELS_KEPT: int = 5
# A dance at the nest of somebody else: steps per round, out of four kinds.
DANCE_ROUNDS: tuple[int, ...] = (2, 3, 4)
SWIM_WATERS: int = swim_course.WATERS
# Milliseconds a race may take, and tenths between two places of a track, 250 ms apart.
SWIM_TIME: tuple[int, int] = (swim_course.MIN_TIME, swim_course.MAX_TIME)
MAX_SWIM_LEAP: int = int(swim_course.MAX_STEP_TENTHS)
TOWN_SLOTS: int = 8
TOWN_BUILDINGS: tuple[str, ...] = ("house", "entertainment", "factory", "turret", "empty")
TOWN_PATHS: tuple[str, ...] = ("military", "economic", "religious")
# "power" is a superpower, "talk" the envoy who ends it with words.
TOWN_ROUTES: tuple[str, ...] = ("land", "sea", "air", "power", "talk")
MAX_TOWN_STEPS: int = 24
MAX_TOWN_GUESTS: int = 4
CRATE_ICONS = ("heart", "star", "leaf", "sing", "fossil", "planet")
MAX_CRATE_STAMPS = 8
MAX_CRATES_PER_DAY = 5
CRATE_AWAY_SEC = 7 * 86400.0
MAX_COURSES_KEPT: int = 5
# A home planet: climate and the levels of plants, animals and colonies.
HOME_GIFTS: tuple[str, ...] = ("tree", "stone", "animal")
# Which coasts it has, and how many groves, herds, lakes and volcanoes may stand on it.
HOME_LAND: tuple[int, ...] = (97, 89, 83)
HOME_MARKS: dict[str, int] = {"flora": 9, "fauna": 9, "lake": 3, "volcano": 3}
MAX_HOMES: int = 5
MAX_HOME_GIFTS_KEPT: int = 8
MAX_GARDEN_SHOWN: int = 4
# A bond of players feeds one beacon together. It burns down every Monday (UTC).
BOND_DEEDS: tuple[str, ...] = ("look", "ask", "yes", "no", "feed", "leave", "fest")
BOND_SIZE: int = 5
MAX_LIGHT_A_WEEK: int = 60
BOND_STEPS: tuple[int, ...] = (40, 100, 200)
FEST_KINDS: tuple[str, ...] = ("grove", "fountain", "lantern", "statue", "stage", "arch")
FEST_MAX_ITEMS: int = 40
MAX_BOND_ASKS: int = 6
MAX_BONDS_SHOWN: int = 5
BOND_ASK_AGE_SEC: float = 30.0 * 86400.0
WEEK_SEC: int = 7 * 86400
# The server picks the names, so nobody can write something to strangers with them.
BOND_FIRST: tuple[str, ...] = ("Stern", "Licht", "Nebel", "Sonnen", "Mond", "Glut", "Morgen", "Schweif")
BOND_LAST: tuple[str, ...] = ("funken", "wanderer", "hüter", "segler", "gärtner", "weber", "lotsen", "finder")
# The way of a player through a phase: tenths, one place every half second.
TRACE_STAGES: tuple[str, ...] = ("cell", "creature")
TRACE_PLACES: tuple[int, int] = (30, 120)
MAX_TRACE_LEAP: int = 261
MAX_TRACE_FAR: int = 20_000
MAX_TRACE_CALLS: int = 12
TRACE_CALLS: int = 4
MAX_TRACES: int = 3

# Requests per second and burst. A player sends far less than one per second.
IP_RATE: tuple[float, float] = (120.0, 300.0)
PLAYER_RATE: tuple[float, float] = (15.0, 60.0)
REGISTER_RATE: tuple[float, float] = (20.0 / 3600.0, 10.0)
EVENT_RATE: tuple[float, float] = (0.1, 5.0)
MAX_RATE_BUCKETS: int = 10_000
MAX_CONCURRENT_REQUESTS: int = 128

MAX_PLAYER_ID_LEN: int = 64
MAX_HANDLE_LEN: int = 24
MAX_NAME_LEN: int = 40
MAX_TEXT_LEN: int = 160
MAX_DNA_NAME_LEN: int = 64
MAX_PART_ID_LEN: int = 64
MAX_SPINE_NODES: int = 12
MAX_PARTS: int = 48

VALID_STAGES: tuple[str, ...] = ("cell", "creature", "tribal", "civ", "space")
STAGE_ORDER: dict[str, int] = {stage: idx for idx, stage in enumerate(VALID_STAGES)}
VALID_TRAITS: tuple[str, ...] = ("red", "green", "blue")
VALID_DIETS: tuple[str, ...] = ("herbivore", "carnivore", "omnivore")
VALID_CITY_STYLES: tuple[str, ...] = ("military", "economic", "religious")
DNA_BUNDLE_KEYS: tuple[str, ...] = (
    "cell",
    "creature",
    "outfit",
    "vehicle",
    "building",
    "spaceship",
)

# Lone surrogates are valid in JSON but cannot be encoded again.
_CONTROL_CHAR_RE = re.compile(r"[\x00-\x1f\x7f\ud800-\udfff]")
_HEX_COLOR_RE = re.compile(r"^#(?:[0-9a-fA-F]{3,4}|[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$")


def _strip_control(value: Any, max_len: int) -> str:
    if not isinstance(value, str):
        return ""
    cleaned = _CONTROL_CHAR_RE.sub("", value).strip()
    if len(cleaned) > max_len:
        cleaned = cleaned[:max_len].strip()
    return cleaned


def sanitize_player_id(value: Any) -> str:
    return _strip_control(value, MAX_PLAYER_ID_LEN)


def sanitize_handle(value: Any, fallback: str = "@Gloop") -> str:
    cleaned = _strip_control(value, MAX_HANDLE_LEN + 4).lstrip("@").strip()
    if not cleaned:
        return fallback
    handle = f"@{cleaned}"
    if len(handle) > MAX_HANDLE_LEN:
        handle = handle[:MAX_HANDLE_LEN].rstrip()
    return handle if len(handle) > 1 else fallback


def sanitize_name(value: Any, fallback: str = "") -> str:
    cleaned = _strip_control(value, MAX_NAME_LEN)
    return cleaned if cleaned else fallback


def sanitize_text(value: Any) -> str:
    return _strip_control(value, MAX_TEXT_LEN)


def sanitize_allowlist(value: Any, allowlist: tuple[str, ...], fallback: str) -> str:
    cleaned = _strip_control(value, 32).lower()
    return cleaned if cleaned in allowlist else fallback


def _safe_float(value: Any, fallback: float, lo: float, hi: float) -> float:
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        return fallback
    num = float(value)
    if not math.isfinite(num):
        return fallback
    if num < lo:
        return lo
    if num > hi:
        return hi
    return round(num, 4)


def _safe_int(value: Any, fallback: int, lo: int, hi: int) -> int:
    if isinstance(value, bool):
        return fallback
    if isinstance(value, int):
        num = value
    elif isinstance(value, float) and math.isfinite(value):
        num = int(value)
    else:
        return fallback
    return max(lo, min(hi, num))


def _safe_vec3(value: Any, fallback: tuple[float, float, float], lo: float, hi: float) -> list[float]:
    if not isinstance(value, list) or len(value) < 3:
        return [fallback[0], fallback[1], fallback[2]]
    return [
        _safe_float(value[0], fallback[0], lo, hi),
        _safe_float(value[1], fallback[1], lo, hi),
        _safe_float(value[2], fallback[2], lo, hi),
    ]


def _sanitize_hex(value: Any, fallback: str) -> str:
    if not isinstance(value, str):
        return fallback
    cleaned = value.strip()
    if _HEX_COLOR_RE.match(cleaned):
        return cleaned.lower()
    return fallback


def _sanitize_dna_dict(raw: Any, mode_hint: str) -> dict[str, Any] | None:
    if not isinstance(raw, dict):
        return None
    mode = sanitize_allowlist(raw.get("mode", mode_hint), DNA_BUNDLE_KEYS, mode_hint)
    name = _strip_control(raw.get("name", ""), MAX_DNA_NAME_LEN) or "Gloopito"
    default_y = 0.0 if mode == "cell" else 0.8

    spine_out: list[dict[str, Any]] = []
    spine_in = raw.get("spine_nodes")
    if isinstance(spine_in, list):
        for node in spine_in[:64]:
            if len(spine_out) >= MAX_SPINE_NODES:
                break
            if not isinstance(node, dict):
                continue
            pos = _safe_vec3(node.get("pos"), (0.0, default_y, 0.0), -8.0, 8.0)
            radius = _safe_float(node.get("radius"), 0.45, 0.14, 1.35)
            spine_out.append({"pos": pos, "radius": radius})

    parts_out: list[dict[str, Any]] = []
    parts_in = raw.get("parts")
    if isinstance(parts_in, list):
        for item in parts_in[:256]:
            if len(parts_out) >= MAX_PARTS:
                break
            if not isinstance(item, dict):
                continue
            part_id = _strip_control(item.get("id"), MAX_PART_ID_LEN)
            if not part_id:
                continue
            entry: dict[str, Any] = {
                "id": part_id,
                "pos": _safe_vec3(item.get("pos"), (0.0, default_y, 0.0), -10.0, 10.0),
                "rot": _safe_vec3(item.get("rot"), (0.0, 0.0, 0.0), -math.pi, math.pi),
                "scale": _safe_float(item.get("scale"), 1.0, 0.35, 2.5),
                "mirrored": bool(item.get("mirrored")) if isinstance(item.get("mirrored"), bool) else False,
            }
            if "color" in item and isinstance(item.get("color"), str):
                col = _sanitize_hex(item.get("color"), "")
                if col:
                    entry["color"] = col
            if "spine_t" in item:
                st = item.get("spine_t")
                if not isinstance(st, bool) and isinstance(st, (int, float)) and math.isfinite(float(st)):
                    entry["spine_t"] = _safe_float(st, 0.5, -0.2, 1.2)
            if "local_dir" in item and isinstance(item.get("local_dir"), list) and len(item["local_dir"]) >= 3:
                ld = _safe_vec3(item.get("local_dir"), (0.0, 0.0, 1.0), -1.0, 1.0)
                if any(abs(c) > 0.0001 for c in ld):
                    entry["local_dir"] = ld
            if "embed" in item:
                emb = item.get("embed")
                if not isinstance(emb, bool) and isinstance(emb, (int, float)) and math.isfinite(float(emb)):
                    entry["embed"] = _safe_float(emb, 0.05, 0.0, 0.25)
            parts_out.append(entry)

    cols_in = raw.get("colors")
    cols = cols_in if isinstance(cols_in, dict) else {}
    colors_out = {
        "base": _sanitize_hex(cols.get("base"), "#2ed9b8"),
        "coat": _sanitize_hex(cols.get("coat"), "#f77f54"),
        "detail": _sanitize_hex(cols.get("detail"), "#ffe680"),
        "pattern": _safe_int(cols.get("pattern"), 1, 0, 3),
    }

    return {
        "mode": mode,
        "name": name,
        "spine_nodes": spine_out,
        "parts": parts_out,
        "colors": colors_out,
    }


def sanitize_dna_bundle(raw: Any) -> dict[str, dict[str, Any]]:
    if not isinstance(raw, dict):
        return {}
    bundle: dict[str, dict[str, Any]] = {}
    for key in DNA_BUNDLE_KEYS:
        if key not in raw:
            continue
        sanitized = _sanitize_dna_dict(raw.get(key), key)
        if sanitized is not None:
            bundle[key] = sanitized
    return bundle


def sanitize_village(raw: Any) -> dict[str, Any] | None:
    """Check a village plan. Anything the game could not have built is refused as a whole."""
    if not isinstance(raw, dict) or not isinstance(raw.get("items"), list) or len(raw["items"]) > 120:
        return None
    level = _safe_int(raw.get("level"), 1, 1, MAX_RAID_LEVEL)
    counts: dict[str, int] = {}
    taken: set[tuple[int, int]] = set()
    items: list[list[Any]] = []
    for item in raw["items"]:
        if not isinstance(item, list) or len(item) != 3 or not isinstance(item[0], str) or item[0] not in RAID_BUILDINGS:
            return None
        kind = item[0]
        size, most = RAID_BUILDINGS[kind]
        x = _safe_int(item[1], -1, -1, RAID_GRID)
        z = _safe_int(item[2], -1, -1, RAID_GRID)
        if min(x, z) < RAID_MARGIN or max(x, z) + size > RAID_GRID - RAID_MARGIN:
            return None
        cells = {(cx, cz) for cx in range(x, x + size) for cz in range(z, z + size)}
        counts[kind] = counts.get(kind, 0) + 1
        if cells & taken or counts[kind] > most:
            return None
        taken |= cells
        items.append([kind, x, z])
    houses = len(items) - counts.get("fence", 0)
    if counts.get("fire") != 1 or houses > 7 + (level - 1) * 3 // 2 or (level < 2 and "fence" in counts):
        return None
    return {
        "name": sanitize_name(raw.get("name"), fallback="Dorf"),
        "chief": sanitize_name(raw.get("chief"), fallback="Gloop"),
        "color": _sanitize_hex(raw.get("color"), "e06040"),
        "looks": _safe_int(raw.get("looks"), 1, 1, 99999),
        # Version of the fighting rules, the game only shows villages it can replay.
        "v": _safe_int(raw.get("v"), 1, 1, 9999),
        "level": level,
        "items": items,
    }


def sanitize_orders(raw: Any) -> list[list[Any]] | None:
    """Check the orders of a raid: nobody sends more troops than there are."""
    if not isinstance(raw, list) or not raw or len(raw) > sum(RAID_TROOPS.values()) + 1:
        return None
    left = dict(RAID_TROOPS)
    orders: list[list[Any]] = []
    last = 0
    for order in raw:
        if not isinstance(order, list) or len(order) < 2 or not isinstance(order[1], str):
            return None
        tick = _safe_int(order[0], -1, -1, RAID_TICKS)
        if tick < last:
            return None
        last = tick
        if order[1] == "stop":
            orders.append([tick, "stop"])
            break
        if len(order) != 4 or left.get(order[1], 0) <= 0:
            return None
        left[order[1]] -= 1
        most = RAID_GRID * 100 - 1
        orders.append([tick, order[1], _safe_int(order[2], 0, 0, most), _safe_int(order[3], 0, 0, most)])
    return orders


def sanitize_duel(raw: Any) -> list[list[Any]] | None:
    """Check the rounds of a duel: [move, answer, own life, other life], and life only ever goes down."""
    if not isinstance(raw, list) or not 1 <= len(raw) <= MAX_DUEL_ROUNDS:
        return None
    rounds: list[list[Any]] = []
    left = [100, 100]
    for row in raw:
        if not isinstance(row, list) or len(row) != 4 or min(left) <= 0:
            return None
        if row[0] not in DUEL_MOVES or row[1] not in DUEL_MOVES:
            return None
        life = [_safe_int(value, -1, -1, 101) for value in row[2:]]
        if not all(0 <= now <= before for now, before in zip(life, left)):
            return None
        left = life
        rounds.append([row[0], row[1], *life])
    return rounds


def sanitize_dance(raw: Any) -> list[list[Any]] | None:
    """Check a dance: every round is its steps and whether the guest got them right."""
    if not isinstance(raw, list) or len(raw) != len(DANCE_ROUNDS):
        return None
    rounds: list[list[Any]] = []
    for row, count in zip(raw, DANCE_ROUNDS):
        if not isinstance(row, list) or len(row) != 2 or not isinstance(row[0], list) or len(row[0]) != count:
            return None
        if any(type(v) not in (int, float) or v not in range(TRACE_CALLS) for v in row[0]):
            return None
        if type(row[1]) not in (int, float) or row[1] not in (0, 1):
            return None
        rounds.append([[int(v) for v in row[0]], int(row[1])])
    return rounds


def sanitize_swim(water: int, time_ms: Any, track: Any) -> tuple[int, list[int]] | None:
    """Check a swim race track against the course of that water: start, all gates in order, speed limit, length."""
    return swim_course.clean_run(water, time_ms, track)


def sanitize_town(raw: Any) -> list[str] | None:
    """The building places of a capital, always the full ring."""
    if not isinstance(raw, list) or len(raw) != TOWN_SLOTS or any(kind not in TOWN_BUILDINGS for kind in raw):
        return None
    return list(raw)


def sanitize_course(raw: Any) -> list[list[Any]] | None:
    """Check how a city was won: [path, route, percent reached] per step, and the last step reaches 100."""
    if not isinstance(raw, list) or not 1 <= len(raw) <= MAX_TOWN_STEPS:
        return None
    steps: list[list[Any]] = []
    for row in raw:
        if not isinstance(row, list) or len(row) != 3 or row[0] not in TOWN_PATHS or row[1] not in TOWN_ROUTES:
            return None
        percent = _safe_int(row[2], -1, -1, 101)
        if not 0 <= percent <= 100:
            return None
        steps.append([row[0], row[1], percent])
    return steps if steps[-1][2] == 100 else None


def sanitize_trace(track: Any, calls: Any) -> tuple[list[int], list[list[int]]] | None:
    """Check a way: x and z in turn without leaps, and the calls on it as [place, kind]."""
    if not isinstance(track, list) or len(track) % 2 or not TRACE_PLACES[0] <= len(track) // 2 <= TRACE_PLACES[1]:
        return None
    if any(type(v) not in (int, float) or not abs(v) <= MAX_TRACE_FAR for v in track):
        return None
    clean = [int(v) for v in track]
    for i in range(2, len(clean), 2):
        if math.hypot(clean[i] - clean[i - 2], clean[i + 1] - clean[i - 1]) > MAX_TRACE_LEAP:
            return None
    if not isinstance(calls, list) or len(calls) > MAX_TRACE_CALLS:
        return None
    for call in calls:
        if not isinstance(call, list) or len(call) != 2 or any(type(v) not in (int, float) for v in call):
            return None
        if not (0 <= call[0] < len(clean) // 2 and 0 <= call[1] < TRACE_CALLS):
            return None
    return clean, [[int(call[0]), int(call[1])] for call in calls]


def sanitize_home(raw: Any) -> dict[str, Any] | None:
    """A home planet as others will see it. Everything is a small whole number."""
    if not isinstance(raw, dict):
        return None
    home: dict[str, Any] = {}
    for key, low, high in (("temp", -100, 100), ("atmo", -100, 100), ("colonies", 0, 4)):
        value = raw.get(key)
        if type(value) not in (int, float) or not low <= value <= high:
            return None
        home[key] = int(value)
    for key in ("flora", "fauna"):
        row = raw.get(key)
        if not isinstance(row, list) or len(row) != 3 or any(type(v) not in (int, float) or not 0 <= v <= 3 for v in row):
            return None
        home[key] = [int(v) for v in row]
    # Both are missing in what older versions of the game send.
    land = raw.get("land")
    if land is not None:
        if not isinstance(land, list) or len(land) != 3 or any(type(v) not in (int, float) or not 0 <= v < top for v, top in zip(land, HOME_LAND)):
            return None
        home["land"] = [int(v) for v in land]
    marks = raw.get("marks")
    if marks is not None:
        if not isinstance(marks, dict):
            return None
        home["marks"] = {}
        for key, most in HOME_MARKS.items():
            flat = marks.get(key, [])
            if not isinstance(flat, list) or len(flat) % 4 or len(flat) > most * 4:
                return None
            if any(type(v) not in (int, float) or not (0 <= v <= 2 if i % 4 == 3 else -100 <= v <= 100) for i, v in enumerate(flat)):
                return None
            if flat:
                home["marks"][key] = [int(v) for v in flat]
    return home


def sanitize_gift(raw: dict[str, Any]) -> tuple[str, list[int], str] | None:
    """Kind, place on the planet (a direction in hundredths) and colour of a gift."""
    kind, spot, tint = raw.get("kind"), raw.get("spot"), raw.get("tint")
    if kind not in HOME_GIFTS or not isinstance(tint, str) or not re.fullmatch(r"[0-9a-f]{6}", tint):
        return None
    if not isinstance(spot, list) or len(spot) != 3 or any(type(v) not in (int, float) or not -100 <= v <= 100 for v in spot):
        return None
    clean = [int(v) for v in spot]
    return (kind, clean, tint) if 90 <= math.hypot(*clean) <= 110 else None


def sanitize_fest_item(raw: dict[str, Any]) -> tuple[str, list[int], str] | None:
    """Kind, place on the festival planet (direction in hundredths) and colour."""
    kind, spot, tint = raw.get("kind"), raw.get("spot"), raw.get("tint")
    if kind not in FEST_KINDS or not isinstance(tint, str) or not re.fullmatch(r"[0-9a-f]{6}", tint):
        return None
    if not isinstance(spot, list) or len(spot) != 3 or any(type(v) not in (int, float) or not -100 <= v <= 100 for v in spot):
        return None
    clean = [int(v) for v in spot]
    return (kind, clean, tint) if 90 <= math.hypot(*clean) <= 110 else None


def _reject_non_finite(token: str) -> Any:
    raise ValueError(f"Non-finite JSON constant not allowed: {token}")


def parse_json_object(raw_bytes: bytes) -> dict[str, Any]:
    if not raw_bytes:
        raise ValueError("Empty request body")
    text = raw_bytes.decode("utf-8")
    parsed = json.loads(text, parse_constant=_reject_non_finite)
    if not isinstance(parsed, dict):
        raise ValueError("JSON root must be an object")
    return parsed


def _make_demo_peers(now: float) -> list[dict[str, Any]]:
    return [
        {
            "player_id": "demo_kora",
            "handle": "@Kora",
            "species_name": "Kora-Läufer",
            "planet_name": "Korallia",
            "stage": "creature",
            "trait": "green",
            "diet": "herbivore",
            "city_style": "economic",
            "is_demo": True,
            "last_seen_unix": now,
            "dna_bundle": {
                "cell": {
                    "mode": "cell",
                    "name": "Kora-Keim",
                    "spine_nodes": [
                        {"pos": [0.0, 0.0, 0.65], "radius": 0.4},
                        {"pos": [0.0, 0.0, 0.1], "radius": 0.54},
                        {"pos": [0.0, 0.0, -0.45], "radius": 0.36},
                    ],
                    "parts": [
                        {"id": "cell_filter_mouth", "pos": [0.0, 0.0, 0.96], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": False},
                        {"id": "cell_bulb_eye", "pos": [0.26, 0.28, 0.44], "rot": [0.0, 0.25, 0.0], "scale": 1.0, "mirrored": True},
                        {"id": "cell_fin", "pos": [0.44, 0.0, 0.06], "rot": [0.0, 0.0, -0.8], "scale": 0.95, "mirrored": True},
                        {"id": "cell_flagellum", "pos": [0.0, 0.0, -0.92], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": False},
                    ],
                    "colors": {"base": "#38d9a9", "coat": "#1971c2", "detail": "#ffe066", "pattern": 1},
                },
                "creature": {
                    "mode": "creature",
                    "name": "Kora-Läufer",
                    "spine_nodes": [
                        {"pos": [0.0, 1.02, 0.88], "radius": 0.38},
                        {"pos": [0.0, 0.86, 0.24], "radius": 0.5},
                        {"pos": [0.0, 0.8, -0.36], "radius": 0.44},
                        {"pos": [0.0, 0.72, -0.94], "radius": 0.22},
                    ],
                    "parts": [
                        {"id": "mouth_songbird", "pos": [0.0, 0.98, 1.2], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": False},
                        {"id": "eye_stalk", "pos": [0.22, 1.18, 0.94], "rot": [0.0, 0.22, 0.0], "scale": 1.0, "mirrored": True},
                        {"id": "leg_runner", "pos": [0.35, 0.56, 0.26], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": True},
                        {"id": "leg_runner", "pos": [0.34, 0.54, -0.4], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": True},
                        {"id": "detail_crest", "pos": [0.0, 1.28, 0.52], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": False},
                        {"id": "detail_feathers", "pos": [0.0, 0.78, -0.96], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": False},
                    ],
                    "colors": {"base": "#38d9a9", "coat": "#1971c2", "detail": "#ffe066", "pattern": 2},
                },
            },
        },
        {
            "player_id": "demo_milo",
            "handle": "@Milo",
            "species_name": "Milo-Spross",
            "planet_name": "Mooswelt",
            "stage": "cell",
            "trait": "blue",
            "diet": "omnivore",
            "city_style": "economic",
            "is_demo": True,
            "last_seen_unix": now,
            "dna_bundle": {
                "cell": {
                    "mode": "cell",
                    "name": "Milo-Spross",
                    "spine_nodes": [
                        {"pos": [0.0, 0.0, 0.68], "radius": 0.44},
                        {"pos": [0.0, 0.0, 0.14], "radius": 0.58},
                        {"pos": [0.0, 0.0, -0.44], "radius": 0.4},
                    ],
                    "parts": [
                        {"id": "cell_proboscis", "pos": [0.0, 0.0, 0.98], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": False},
                        {"id": "cell_eyespot", "pos": [0.24, 0.3, 0.48], "rot": [0.0, 0.2, 0.0], "scale": 1.0, "mirrored": True},
                        {"id": "cell_cilia", "pos": [0.46, 0.0, 0.12], "rot": [0.0, 0.0, -1.0], "scale": 0.95, "mirrored": True},
                        {"id": "cell_biolum_lure", "pos": [0.0, 0.34, 0.28], "rot": [0.0, 0.0, 0.0], "scale": 0.9, "mirrored": False},
                        {"id": "cell_jet", "pos": [0.0, 0.0, -0.94], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": False},
                    ],
                    "colors": {"base": "#74c0fc", "coat": "#2b8a3e", "detail": "#d8f5a2", "pattern": 1},
                },
                "creature": {
                    "mode": "creature",
                    "name": "Milo-Spross",
                    "spine_nodes": [
                        {"pos": [0.0, 0.94, 0.8], "radius": 0.42},
                        {"pos": [0.0, 0.82, 0.2], "radius": 0.54},
                        {"pos": [0.0, 0.76, -0.38], "radius": 0.44},
                        {"pos": [0.0, 0.66, -0.9], "radius": 0.24},
                    ],
                    "parts": [
                        {"id": "mouth_omni", "pos": [0.0, 0.92, 1.12], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": False},
                        {"id": "eye_compound", "pos": [0.24, 1.12, 0.86], "rot": [0.0, 0.25, 0.0], "scale": 1.0, "mirrored": True},
                        {"id": "leg_webbed", "pos": [0.36, 0.54, 0.2], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": True},
                        {"id": "detail_biolum", "pos": [0.0, 1.24, 0.14], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": False},
                    ],
                    "colors": {"base": "#74c0fc", "coat": "#2b8a3e", "detail": "#d8f5a2", "pattern": 3},
                },
            },
        },
        {
            "player_id": "demo_zara",
            "handle": "@Zara",
            "species_name": "Zara-Stern",
            "planet_name": "Zephyra",
            "stage": "space",
            "trait": "blue",
            "diet": "omnivore",
            "city_style": "religious",
            "is_demo": True,
            "last_seen_unix": now,
            "dna_bundle": {
                "creature": {
                    "mode": "creature",
                    "name": "Zara-Stern",
                    "spine_nodes": [
                        {"pos": [0.0, 1.0, 0.86], "radius": 0.36},
                        {"pos": [0.0, 0.86, 0.24], "radius": 0.48},
                        {"pos": [0.0, 0.8, -0.34], "radius": 0.4},
                        {"pos": [0.0, 0.72, -0.92], "radius": 0.2},
                    ],
                    "parts": [
                        {"id": "mouth_duckbill", "pos": [0.0, 0.98, 1.16], "rot": [0.0, 0.0, 0.0], "scale": 0.95, "mirrored": False},
                        {"id": "eye_tri", "pos": [0.22, 1.16, 0.9], "rot": [0.0, 0.22, 0.0], "scale": 1.0, "mirrored": True},
                        {"id": "leg_hopper", "pos": [0.34, 0.56, 0.16], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": True},
                        {"id": "wing_feathered", "pos": [0.34, 1.06, 0.22], "rot": [0.0, 0.0, 0.0], "scale": 1.05, "mirrored": True},
                        {"id": "arm_grasper", "pos": [0.32, 0.9, 0.48], "rot": [0.0, 0.0, 0.0], "scale": 0.9, "mirrored": True},
                    ],
                    "colors": {"base": "#e599f7", "coat": "#5f3dc4", "detail": "#ffdeeb", "pattern": 2},
                },
                "vehicle": {
                    "mode": "vehicle",
                    "name": "Zara-Gleiter",
                    "spine_nodes": [
                        {"pos": [0.0, 0.52, 0.72], "radius": 0.42},
                        {"pos": [0.0, 0.52, -0.72], "radius": 0.46},
                    ],
                    "parts": [
                        {"id": "veh_hull_speeder", "pos": [0.0, 0.52, 0.0], "rot": [0.0, 0.0, 0.0], "scale": 1.1, "mirrored": False},
                        {"id": "veh_hover", "pos": [0.46, 0.28, 0.4], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": True},
                        {"id": "veh_hover", "pos": [0.46, 0.28, -0.4], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": True},
                        {"id": "veh_holo_projector", "pos": [0.0, 0.88, 0.06], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": False},
                    ],
                    "colors": {"base": "#e599f7", "coat": "#5f3dc4", "detail": "#ffdeeb", "pattern": 1},
                },
                "building": {
                    "mode": "building",
                    "name": "Zara-Tempel",
                    "spine_nodes": [
                        {"pos": [0.0, 0.45, 0.0], "radius": 0.65},
                        {"pos": [0.0, 1.35, 0.0], "radius": 0.48},
                    ],
                    "parts": [
                        {"id": "bld_dome", "pos": [0.0, 1.45, 0.0], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": False},
                        {"id": "bld_monolith", "pos": [0.0, 1.9, 0.0], "rot": [0.0, 0.0, 0.0], "scale": 0.9, "mirrored": False},
                        {"id": "bld_solar_wing", "pos": [0.56, 0.95, 0.0], "rot": [0.0, 0.0, 0.0], "scale": 0.9, "mirrored": True},
                    ],
                    "colors": {"base": "#e599f7", "coat": "#5f3dc4", "detail": "#ffdeeb", "pattern": 0},
                },
                "spaceship": {
                    "mode": "spaceship",
                    "name": "Zephyra-Stern",
                    "spine_nodes": [
                        {"pos": [0.0, 0.85, 0.85], "radius": 0.36},
                        {"pos": [0.0, 0.85, 0.0], "radius": 0.52},
                        {"pos": [0.0, 0.85, -0.82], "radius": 0.34},
                    ],
                    "parts": [
                        {"id": "ship_hull_saucer", "pos": [0.0, 1.0, 0.15], "rot": [0.0, 0.0, 0.0], "scale": 1.05, "mirrored": False},
                        {"id": "ship_wings_ring", "pos": [0.46, 0.84, -0.05], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": True},
                        {"id": "ship_thruster_ion", "pos": [0.22, 0.82, -0.94], "rot": [0.0, 0.0, 0.0], "scale": 0.95, "mirrored": True},
                        {"id": "ship_radar_dish", "pos": [0.0, 1.25, -0.25], "rot": [0.0, 0.0, 0.0], "scale": 0.9, "mirrored": False},
                        {"id": "ship_beam", "pos": [0.0, 0.42, 0.0], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": False},
                    ],
                    "colors": {"base": "#e599f7", "coat": "#5f3dc4", "detail": "#ffdeeb", "pattern": 2},
                },
            },
        },
        {
            "player_id": "demo_lukas",
            "handle": "@Lukas",
            "species_name": "Lukas-Zahn",
            "planet_name": "Vulkanis",
            "stage": "tribal",
            "trait": "red",
            "diet": "carnivore",
            "city_style": "military",
            "is_demo": True,
            "last_seen_unix": now,
            "dna_bundle": {
                "creature": {
                    "mode": "creature",
                    "name": "Lukas-Zahn",
                    "spine_nodes": [
                        {"pos": [0.0, 0.98, 0.88], "radius": 0.44},
                        {"pos": [0.0, 0.86, 0.22], "radius": 0.56},
                        {"pos": [0.0, 0.8, -0.36], "radius": 0.48},
                        {"pos": [0.0, 0.72, -0.96], "radius": 0.26},
                    ],
                    "parts": [
                        {"id": "mouth_fang", "pos": [0.0, 0.94, 1.22], "rot": [0.0, 0.0, 0.0], "scale": 1.05, "mirrored": False},
                        {"id": "eye_fierce", "pos": [0.24, 1.14, 0.94], "rot": [0.0, 0.2, 0.0], "scale": 1.0, "mirrored": True},
                        {"id": "leg_hoof", "pos": [0.38, 0.54, 0.28], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": True},
                        {"id": "leg_hoof", "pos": [0.36, 0.52, -0.42], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": True},
                        {"id": "arm_claw", "pos": [0.38, 0.9, 0.44], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": True},
                        {"id": "detail_horn", "pos": [0.24, 1.28, 0.62], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": True},
                        {"id": "detail_spike", "pos": [0.0, 1.22, -0.08], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": False},
                    ],
                    "colors": {"base": "#ff6b6b", "coat": "#845ef7", "detail": "#ffd43b", "pattern": 1},
                },
                "outfit": {
                    "mode": "outfit",
                    "name": "Lukas-Häuptling",
                    "spine_nodes": [
                        {"pos": [0.0, 0.98, 0.88], "radius": 0.44},
                        {"pos": [0.0, 0.86, 0.22], "radius": 0.56},
                        {"pos": [0.0, 0.8, -0.36], "radius": 0.48},
                    ],
                    "parts": [
                        {"id": "outfit_horn_crown", "pos": [0.0, 1.32, 0.62], "rot": [0.0, 0.0, 0.0], "scale": 1.05, "mirrored": False},
                        {"id": "outfit_shoulderpads", "pos": [0.38, 1.04, 0.3], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": True},
                        {"id": "outfit_war_shield", "pos": [0.0, 1.08, -0.3], "rot": [0.0, 0.0, 0.0], "scale": 1.0, "mirrored": False},
                    ],
                    "colors": {"base": "#ff6b6b", "coat": "#845ef7", "detail": "#ffd43b", "pattern": 1},
                },
            },
        },
    ]


class RequestDenied(Exception):
    """The request is refused; the code tells the client why."""

    def __init__(self, status: int, code: str, message: str) -> None:
        super().__init__(message)
        self.status = status
        self.code = code


class RateLimited(Exception):
    """Too many requests; the client may retry after the given seconds."""

    def __init__(self, retry_after: float) -> None:
        super().__init__("Too many requests")
        self.retry_after = retry_after


class RateLimiter:
    """Token buckets per key with a bounded table."""

    def __init__(self, rate: float, burst: float) -> None:
        self._rate = rate
        self._burst = burst
        self._lock = threading.Lock()
        self._buckets: dict[str, tuple[float, float]] = {}

    def check(self, key: str) -> None:
        """Count one request or raise RateLimited."""
        now = time.monotonic()
        with self._lock:
            level, seen = self._buckets.pop(key, (self._burst, now))
            level = min(self._burst, level + (now - seen) * self._rate)
            allowed = level >= 1.0
            # Re-inserting keeps the table ordered by last use.
            self._buckets[key] = (level - 1.0 if allowed else level, now)
            if len(self._buckets) > MAX_RATE_BUCKETS:
                self._buckets.pop(next(iter(self._buckets)))
        if not allowed:
            raise RateLimited((1.0 - level) / self._rate)


def raid_fame_gain(stars: int, own: int, theirs: int) -> int:
    """Same as RaidFame.gain() in the game: strong villages are worth more, a rank is never lost."""
    if stars == 0:
        return max(FAME_BY_STARS[0], max(need for need in FAME_NEEDS if own >= need) - own)
    return FAME_BY_STARS[stars] + max(-6, min(6, int((theirs - own) / 25)))


def hash_token(token: str) -> str:
    """Tokens are long and random, so a plain hash is enough to store them safely."""
    return hashlib.sha256(token.encode("utf-8", "replace")).hexdigest()


_SCHEMA = """
CREATE TABLE IF NOT EXISTS meta (key TEXT PRIMARY KEY, value TEXT NOT NULL);
CREATE TABLE IF NOT EXISTS players (
    player_id TEXT PRIMARY KEY,
    token_hash TEXT NOT NULL UNIQUE,
    profile TEXT NOT NULL DEFAULT '',
    last_seen REAL NOT NULL
);
CREATE INDEX IF NOT EXISTS players_seen ON players (last_seen);
CREATE TABLE IF NOT EXISTS encounters (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    recipient TEXT NOT NULL,
    sender TEXT NOT NULL,
    sender_handle TEXT NOT NULL,
    kind TEXT NOT NULL,
    dna INTEGER NOT NULL,
    created REAL NOT NULL,
    delivered INTEGER NOT NULL DEFAULT 0
);
CREATE INDEX IF NOT EXISTS encounters_recipient ON encounters (recipient, delivered);
CREATE INDEX IF NOT EXISTS encounters_sender ON encounters (sender, created);
CREATE TABLE IF NOT EXISTS villages (
    player_id TEXT PRIMARY KEY,
    village TEXT NOT NULL,
    level INTEGER NOT NULL,
    rev INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS villages_level ON villages (level);
CREATE TABLE IF NOT EXISTS fame (player_id TEXT PRIMARY KEY, points INTEGER NOT NULL);
CREATE INDEX IF NOT EXISTS fame_points ON fame (points);
CREATE TABLE IF NOT EXISTS raids (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    defender TEXT NOT NULL,
    attacker TEXT NOT NULL,
    attacker_handle TEXT NOT NULL,
    look TEXT NOT NULL,
    village TEXT NOT NULL,
    orders TEXT NOT NULL,
    stars INTEGER NOT NULL,
    percent INTEGER NOT NULL,
    created REAL NOT NULL
);
CREATE INDEX IF NOT EXISTS raids_defender ON raids (defender, id);
CREATE INDEX IF NOT EXISTS raids_attacker ON raids (attacker, created);
CREATE TABLE IF NOT EXISTS visits (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    host TEXT NOT NULL,
    guest TEXT NOT NULL,
    guest_handle TEXT NOT NULL,
    look TEXT NOT NULL,
    friends INTEGER NOT NULL,
    gift INTEGER NOT NULL,
    created REAL NOT NULL
);
CREATE INDEX IF NOT EXISTS visits_host ON visits (host, id);
CREATE INDEX IF NOT EXISTS visits_guest ON visits (guest, created);
CREATE TABLE IF NOT EXISTS duels (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    target TEXT NOT NULL,
    challenger TEXT NOT NULL,
    challenger_handle TEXT NOT NULL,
    look TEXT NOT NULL,
    log TEXT NOT NULL,
    created REAL NOT NULL
);
CREATE INDEX IF NOT EXISTS duels_target ON duels (target, id);
CREATE INDEX IF NOT EXISTS duels_challenger ON duels (challenger, created);
CREATE TABLE IF NOT EXISTS dances (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    target TEXT NOT NULL,
    guest TEXT NOT NULL,
    guest_handle TEXT NOT NULL,
    look TEXT NOT NULL,
    rounds TEXT NOT NULL,
    created REAL NOT NULL
);
CREATE INDEX IF NOT EXISTS dances_target ON dances (target, id);
CREATE INDEX IF NOT EXISTS dances_guest ON dances (guest, created);
CREATE TABLE IF NOT EXISTS swims (
    player_id TEXT NOT NULL,
    water INTEGER NOT NULL,
    time INTEGER NOT NULL,
    look TEXT NOT NULL,
    track TEXT NOT NULL,
    created REAL NOT NULL,
    PRIMARY KEY (player_id, water)
);
CREATE INDEX IF NOT EXISTS swims_time ON swims (water, time);
CREATE TABLE IF NOT EXISTS towns (
    player_id TEXT PRIMARY KEY,
    slots TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS courses (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    target TEXT NOT NULL,
    winner TEXT NOT NULL,
    winner_handle TEXT NOT NULL,
    look TEXT NOT NULL,
    steps TEXT NOT NULL,
    created REAL NOT NULL
);
CREATE INDEX IF NOT EXISTS courses_target ON courses (target, id);
CREATE INDEX IF NOT EXISTS courses_winner ON courses (winner, created);
CREATE TABLE IF NOT EXISTS homes (
    player_id TEXT PRIMARY KEY,
    planet TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS traces (
    player_id TEXT NOT NULL,
    stage TEXT NOT NULL,
    x INTEGER NOT NULL,
    z INTEGER NOT NULL,
    track TEXT NOT NULL,
    calls TEXT NOT NULL,
    PRIMARY KEY (player_id, stage)
);
CREATE TABLE IF NOT EXISTS bonds (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL);
CREATE TABLE IF NOT EXISTS bond_members (player_id TEXT PRIMARY KEY, bond_id INTEGER NOT NULL);
CREATE INDEX IF NOT EXISTS bond_members_bond ON bond_members (bond_id);
CREATE TABLE IF NOT EXISTS bond_asks (
    asker TEXT NOT NULL,
    target TEXT NOT NULL,
    created REAL NOT NULL,
    PRIMARY KEY (asker, target)
);
CREATE INDEX IF NOT EXISTS bond_asks_target ON bond_asks (target);
CREATE TABLE IF NOT EXISTS bond_light (
    week INTEGER NOT NULL,
    bond_id INTEGER NOT NULL,
    player_id TEXT NOT NULL,
    amount INTEGER NOT NULL,
    PRIMARY KEY (week, bond_id, player_id)
);
CREATE TABLE IF NOT EXISTS bond_fest (
    bond_id INTEGER PRIMARY KEY,
    sites INTEGER NOT NULL DEFAULT 0
);
CREATE TABLE IF NOT EXISTS bond_fest_steps (
    bond_id INTEGER NOT NULL,
    week INTEGER NOT NULL,
    step INTEGER NOT NULL,
    PRIMARY KEY (bond_id, week, step)
);
CREATE TABLE IF NOT EXISTS fest_items (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    bond_id INTEGER NOT NULL,
    author TEXT NOT NULL,
    author_handle TEXT NOT NULL,
    kind TEXT NOT NULL,
    spot TEXT NOT NULL,
    tint TEXT NOT NULL,
    look TEXT NOT NULL,
    day INTEGER NOT NULL,
    created REAL NOT NULL
);
CREATE INDEX IF NOT EXISTS fest_items_bond ON fest_items (bond_id, id);
CREATE INDEX IF NOT EXISTS fest_items_author_day ON fest_items (author, day);
CREATE TABLE IF NOT EXISTS gifts (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    target TEXT NOT NULL,
    giver TEXT NOT NULL,
    giver_handle TEXT NOT NULL,
    kind TEXT NOT NULL,
    spot TEXT NOT NULL,
    tint TEXT NOT NULL,
    look TEXT NOT NULL,
    ship TEXT NOT NULL,
    created REAL NOT NULL
);
CREATE INDEX IF NOT EXISTS gifts_target ON gifts (target, id);
CREATE INDEX IF NOT EXISTS gifts_giver ON gifts (giver, created);
CREATE TABLE IF NOT EXISTS crates (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    owner TEXT NOT NULL UNIQUE,
    born REAL NOT NULL,
    moved REAL NOT NULL
);
CREATE TABLE IF NOT EXISTS crate_stamps (
    crate_id INTEGER NOT NULL,
    player_id TEXT NOT NULL,
    icon TEXT NOT NULL,
    created REAL NOT NULL,
    PRIMARY KEY (crate_id, player_id)
);
CREATE INDEX IF NOT EXISTS crate_stamps_player ON crate_stamps (player_id, created);
"""


def _connect(db_path: str) -> sqlite3.Connection:
    db = sqlite3.connect(db_path or ":memory:", check_same_thread=False, isolation_level=None)
    try:
        db.execute("PRAGMA journal_mode=WAL")
        db.execute("PRAGMA synchronous=NORMAL")
        # Deleted players must not stay readable in unused pages of the file.
        db.execute("PRAGMA secure_delete=ON")
        if db.execute("PRAGMA quick_check(1)").fetchone()[0] != "ok":
            raise sqlite3.DatabaseError("quick_check failed")
        db.executescript(_SCHEMA)
    except sqlite3.Error:
        db.close()
        raise
    return db


def open_database(db_path: str) -> sqlite3.Connection:
    """Open the database. A damaged file is set aside, so the world starts empty instead of not at all."""
    try:
        return _connect(db_path)
    except sqlite3.OperationalError:
        # Locked, full or not writable: the data itself may be fine.
        raise
    except sqlite3.DatabaseError as exc:
        backup = f"{db_path}.damaged-{int(time.time())}"
        print(f"Database {db_path!r} is damaged ({exc}), keeping it as {backup!r}", file=sys.stderr, flush=True)
        for suffix in ("", "-wal", "-shm"):
            if os.path.exists(db_path + suffix):
                os.replace(db_path + suffix, backup + suffix)
        return _connect(db_path)


class WorldStore:
    """Thread-safe store: online peers and events in memory, creatures and encounters in SQLite."""

    def __init__(
        self,
        seed_demo: bool = False,
        db_path: str = "",
        player_rate: tuple[float, float] = PLAYER_RATE,
        register_rate: tuple[float, float] = REGISTER_RATE,
        access_code: str = "",
    ) -> None:
        self.access_code = access_code
        self._lock = threading.Lock()
        self._raid_lock = threading.Lock()
        self._player_limiter = RateLimiter(*player_rate)
        self._register_limiter = RateLimiter(*register_rate)
        self._event_limiter = RateLimiter(*EVENT_RATE)
        # Every access happens under the lock, so one connection serves all threads.
        self._db = open_database(db_path)
        self._db.execute("INSERT OR IGNORE INTO meta VALUES ('world_id', ?)", (uuid.uuid4().hex,))
        self._world_id: str = self._db.execute("SELECT value FROM meta WHERE key = 'world_id'").fetchone()[0]
        self._next_prune: float = 0.0
        self._peers: dict[str, dict[str, Any]] = {}
        self._events: list[dict[str, Any]] = []
        # Clients skip event IDs they know, so a restarted server must not reuse them.
        self._next_event_id: int = int(time.time())
        self._prune_db_locked(time.time())
        if seed_demo:
            self._seed_demo_data()

    def close(self) -> None:
        with self._lock:
            self._db.close()

    def _prune_db_locked(self, now: float) -> None:
        self._next_prune = now + PRUNE_INTERVAL_SEC
        cutoff = now - MAX_STORED_AGE_SEC
        self._db.execute(
            "DELETE FROM players WHERE last_seen < ? OR (profile = '' AND last_seen < ?)",
            (cutoff, now - MAX_EMPTY_AGE_SEC),
        )
        self._db.execute(
            "DELETE FROM players WHERE player_id IN"
            " (SELECT player_id FROM players ORDER BY profile = '', last_seen DESC LIMIT -1 OFFSET ?)",
            (MAX_STORED_PLAYERS,),
        )
        # Delivered encounters stay for a day, because the daily limits count them.
        self._db.execute(
            "DELETE FROM encounters WHERE created < ? OR (delivered = 1 AND created < ?)"
            " OR recipient NOT IN (SELECT player_id FROM players)",
            (cutoff, now - DAY_SEC),
        )
        self._db.execute("DELETE FROM villages WHERE player_id NOT IN (SELECT player_id FROM players)")
        self._db.execute("DELETE FROM fame WHERE player_id NOT IN (SELECT player_id FROM players)")
        self._db.execute("DELETE FROM raids WHERE created < ? OR defender NOT IN (SELECT player_id FROM players)", (cutoff,))
        self._db.execute("DELETE FROM visits WHERE created < ? OR host NOT IN (SELECT player_id FROM players)", (cutoff,))
        self._db.execute("DELETE FROM duels WHERE created < ? OR target NOT IN (SELECT player_id FROM players)", (cutoff,))
        self._db.execute("DELETE FROM dances WHERE created < ? OR target NOT IN (SELECT player_id FROM players)", (cutoff,))
        self._db.execute("DELETE FROM swims WHERE player_id NOT IN (SELECT player_id FROM players)")
        self._db.execute("DELETE FROM towns WHERE player_id NOT IN (SELECT player_id FROM players)")
        self._db.execute("DELETE FROM courses WHERE created < ? OR target NOT IN (SELECT player_id FROM players)", (cutoff,))
        self._db.execute("DELETE FROM homes WHERE player_id NOT IN (SELECT player_id FROM players)")
        self._db.execute("DELETE FROM traces WHERE player_id NOT IN (SELECT player_id FROM players)")
        for (gone,) in self._db.execute(
            "SELECT player_id FROM bond_members WHERE player_id NOT IN (SELECT player_id FROM players)"
        ).fetchall():
            self._leave_bond_locked(gone)
        self._db.execute(
            "DELETE FROM bond_asks WHERE created < ? OR asker NOT IN (SELECT player_id FROM players)"
            " OR target NOT IN (SELECT player_id FROM players)",
            (now - BOND_ASK_AGE_SEC,),
        )
        self._db.execute("DELETE FROM bond_light WHERE week < ?", (self._week(now) - 1,))
        self._db.execute("DELETE FROM bond_fest_steps WHERE week < ?", (self._week(now) - 2,))
        self._db.execute("DELETE FROM crates WHERE born < ? OR owner NOT IN (SELECT player_id FROM players)", (cutoff,))
        self._db.execute(
            "DELETE FROM crate_stamps WHERE crate_id NOT IN (SELECT id FROM crates)"
            " OR player_id NOT IN (SELECT player_id FROM players)"
        )
        # Gifts stand for good, as long as the planet does.
        self._db.execute("DELETE FROM gifts WHERE target NOT IN (SELECT player_id FROM players)")

    def register(self, payload: dict[str, Any], client_ip: str = "") -> dict[str, Any]:
        """Create a player for a device. The token is only ever sent in this answer.

        The server picks the ID: IDs are public, so a wish for a known one could be a hijack.
        """
        self._register_limiter.check(client_ip)
        if self.access_code:
            code = payload.get("access_code")
            given = code if isinstance(code, str) else ""
            if not hmac.compare_digest(hash_token(given), hash_token(self.access_code)):
                raise RequestDenied(HTTPStatus.FORBIDDEN, "access_code", "Access code required")
        player_id = "glp_" + secrets.token_hex(8)
        token = secrets.token_urlsafe(32)
        now = time.time()
        with self._lock:
            self._db.execute(
                "INSERT INTO players (player_id, token_hash, last_seen) VALUES (?, ?, ?)",
                (player_id, hash_token(token), now),
            )
            if int(self._db.execute("SELECT COUNT(*) FROM players").fetchone()[0]) > MAX_STORED_PLAYERS:
                self._prune_db_locked(now)
        return {"ok": True, "player_id": player_id, "token": token}

    def _authorize_locked(self, player_id: str, token: str) -> None:
        """Make sure that the token belongs to exactly this player."""
        token_hash = hash_token(token)
        row = self._db.execute("SELECT token_hash FROM players WHERE player_id = ?", (player_id,)).fetchone()
        if not token or row is None or not hmac.compare_digest(row[0], token_hash):
            if token and self._is_token_known_locked(token_hash):
                raise RequestDenied(HTTPStatus.FORBIDDEN, "wrong_player", "Token belongs to another player")
            raise RequestDenied(HTTPStatus.UNAUTHORIZED, "unknown_token", "Register first")
        # Counted only now, so nobody can use up the limit of someone else.
        self._player_limiter.check(player_id)

    def _is_token_known_locked(self, token_hash: str) -> bool:
        return self._db.execute("SELECT 1 FROM players WHERE token_hash = ?", (token_hash,)).fetchone() is not None

    def _stored_profile_locked(self, player_id: str) -> dict[str, Any] | None:
        row = self._db.execute("SELECT profile, last_seen FROM players WHERE player_id = ?", (player_id,)).fetchone()
        if row is None or not row[0]:
            return None
        return {**json.loads(row[0]), "is_demo": False, "last_seen_unix": row[1]}

    def _revive_locked(self, player_id: str, now: float) -> bool:
        """Bring a stored player back online without a new profile."""
        if player_id not in self._peers:
            profile = self._stored_profile_locked(player_id)
            if profile is None:
                return False
            self._evict_if_full_locked(player_id)
            self._peers[player_id] = profile
        self._peers[player_id]["last_seen_unix"] = now
        return True

    def _seed_demo_data(self) -> None:
        now = time.time()
        with self._lock:
            for peer in _make_demo_peers(now):
                self._peers[peer["player_id"]] = peer
            self._append_event_locked(
                player_id="demo_kora",
                handle="@Kora",
                species_name="Kora-Läufer",
                stage="creature",
                text="Hat auf Korallia ein neues Nest entdeckt.",
                now=now - 45.0,
            )
            self._append_event_locked(
                player_id="demo_zara",
                handle="@Zara",
                species_name="Zara-Stern",
                stage="space",
                text="Grüßt aus dem Orbit von Zephyra!",
                now=now - 15.0,
            )

    def _prune_locked(self, now: float) -> None:
        expired: list[str] = []
        for pid, peer in self._peers.items():
            if peer.get("is_demo"):
                peer["last_seen_unix"] = now
                continue
            last_seen = float(peer.get("last_seen_unix", 0.0))
            if now - last_seen > PEER_TTL_SEC:
                expired.append(pid)
        for pid in expired:
            self._peers.pop(pid, None)

    def _evict_if_full_locked(self, incoming_pid: str) -> None:
        if incoming_pid in self._peers or len(self._peers) < MAX_PEERS:
            return
        candidates = [
            (float(p.get("last_seen_unix", 0.0)), pid)
            for pid, p in self._peers.items()
            if not p.get("is_demo")
        ]
        if candidates:
            candidates.sort()
            self._peers.pop(candidates[0][1], None)

    def _append_event_locked(
        self,
        player_id: str,
        handle: str,
        species_name: str,
        stage: str,
        text: str,
        now: float,
    ) -> dict[str, Any]:
        event = {
            "id": self._next_event_id,
            "unix": int(now),
            "player_id": player_id,
            "handle": handle,
            "species_name": species_name,
            "stage": stage,
            "text": text,
        }
        self._next_event_id += 1
        self._events.append(event)
        if len(self._events) > MAX_EVENTS:
            self._events = self._events[-MAX_EVENTS:]
        return dict(event)

    def _format_peers_locked(self, exclude_id: str = "", stage_filter: str = "") -> list[dict[str, Any]]:
        """Return who is online, filled up with the most recent offline creatures."""
        peers = [{**p, "online": True} for pid, p in self._peers.items() if pid != exclude_id]
        peers.sort(key=lambda p: (bool(p.get("is_demo")), -float(p["last_seen_unix"]), str(p["player_id"])))
        peers = peers[:MAX_PEER_RESPONSE]
        recent = self._db.execute(
            "SELECT player_id FROM players WHERE profile != '' ORDER BY last_seen DESC LIMIT ?",
            (MAX_PEER_RESPONSE + len(self._peers) + 1,),
        ).fetchall()
        for (pid,) in recent:
            if len(peers) >= MAX_PEER_RESPONSE:
                break
            if pid == exclude_id or pid in self._peers:
                continue
            profile = self._stored_profile_locked(pid)
            if profile is not None:
                peers.append({**profile, "online": False})

        budget = MAX_PEER_BYTES
        fitting: list[dict[str, Any]] = []
        for peer in peers:
            size = len(json.dumps(peer, ensure_ascii=False).encode("utf-8"))
            if size <= budget:
                budget -= size
                fitting.append(peer)

        if stage_filter in STAGE_ORDER:
            target_rank = STAGE_ORDER[stage_filter]

            def sort_key(peer: dict[str, Any]) -> tuple[int, int, bool, float, str]:
                peer_rank = STAGE_ORDER.get(str(peer.get("stage", "")), 0)
                bucket = 0 if peer_rank >= target_rank else 1
                dist = abs(peer_rank - target_rank)
                return (bucket, dist, not peer["online"], -float(peer["last_seen_unix"]), str(peer["player_id"]))

            fitting.sort(key=sort_key)
        return fitting

    def _inbox_locked(self, player_id: str, payload: dict[str, Any]) -> dict[str, Any]:
        """Confirm what the client already has and summarize what is new since then."""
        # IDs only mean something within one database, a fresh one counts from 1 again.
        acks = payload.get("inbox_acks")
        ack = _safe_int(acks.get(self._world_id), 0, 0, 2**53) if isinstance(acks, dict) else 0
        if ack > 0:
            self._db.execute(
                "UPDATE encounters SET delivered = 1 WHERE recipient = ? AND delivered = 0 AND id <= ?",
                (player_id, ack),
            )
        rows = self._db.execute(
            "SELECT id, sender_handle, kind, dna FROM encounters WHERE recipient = ? AND delivered = 0 ORDER BY id",
            (player_id,),
        ).fetchall()
        if not rows:
            return {}
        counts: dict[str, int] = {}
        for row in rows:
            counts[row[2]] = counts.get(row[2], 0) + 1
        return {
            "world": self._world_id,
            "up_to": rows[-1][0],
            "counts": counts,
            "dna": min(MAX_DNA_PER_INBOX, sum(row[3] for row in rows)),
            "from": list(dict.fromkeys(row[1] for row in rows))[:MAX_INBOX_HANDLES],
        }

    def forget(self, payload: dict[str, Any], token: str = "") -> dict[str, Any]:
        """Delete everything about a player, on their own request."""
        player_id = sanitize_player_id(payload.get("player_id"))
        if not player_id:
            raise ValueError("Missing or invalid 'player_id'")
        with self._lock:
            self._authorize_locked(player_id, token)
            self._db.execute("DELETE FROM encounters WHERE recipient = ?", (player_id,))
            # What others received still counts for their daily limit, but no longer says from whom.
            self._db.execute("UPDATE encounters SET sender = '', sender_handle = '@Gloop' WHERE sender = ?", (player_id,))
            self._db.execute("DELETE FROM villages WHERE player_id = ?", (player_id,))
            self._db.execute("DELETE FROM fame WHERE player_id = ?", (player_id,))
            self._db.execute("DELETE FROM raids WHERE defender = ?", (player_id,))
            self._db.execute("UPDATE raids SET attacker = '', attacker_handle = '@Gloop', look = '' WHERE attacker = ?", (player_id,))
            self._db.execute("DELETE FROM visits WHERE host = ? OR guest = ?", (player_id, player_id))
            # A duel is nothing without the look of the challenger, so it goes on both sides.
            self._db.execute("DELETE FROM duels WHERE target = ? OR challenger = ?", (player_id, player_id))
            self._db.execute("DELETE FROM dances WHERE target = ? OR guest = ?", (player_id, player_id))
            self._db.execute("DELETE FROM swims WHERE player_id = ?", (player_id,))
            self._db.execute("DELETE FROM towns WHERE player_id = ?", (player_id,))
            self._db.execute("DELETE FROM courses WHERE target = ? OR winner = ?", (player_id, player_id))
            self._db.execute("DELETE FROM homes WHERE player_id = ?", (player_id,))
            self._db.execute("DELETE FROM traces WHERE player_id = ?", (player_id,))
            self._db.execute("DELETE FROM gifts WHERE target = ? OR giver = ?", (player_id, player_id))
            self._db.execute(
                "DELETE FROM crate_stamps WHERE player_id = ? OR crate_id IN (SELECT id FROM crates WHERE owner = ?)",
                (player_id, player_id),
            )
            self._db.execute("DELETE FROM crates WHERE owner = ?", (player_id,))
            self._db.execute("DELETE FROM fest_items WHERE author = ?", (player_id,))
            self._leave_bond_locked(player_id)
            self._db.execute("DELETE FROM bond_asks WHERE asker = ? OR target = ?", (player_id, player_id))
            self._db.execute("DELETE FROM players WHERE player_id = ?", (player_id,))
            self._peers.pop(player_id, None)
            self._events = [event for event in self._events if event["player_id"] != player_id]
        return {"ok": True}

    def report_encounter(self, payload: dict[str, Any], token: str = "") -> dict[str, Any]:
        """Record what the sender did with the creature of another player."""
        sender = sanitize_player_id(payload.get("player_id"))
        recipient = sanitize_player_id(payload.get("target_id"))
        if not sender or not recipient:
            raise ValueError("Missing or invalid 'player_id' or 'target_id'")
        kind = payload.get("kind")
        if not isinstance(kind, str) or kind not in ENCOUNTER_DNA:
            raise ValueError("Unknown 'kind'")
        if sender == recipient:
            raise ValueError("Encounters with yourself do not count")
        dna = ENCOUNTER_DNA[kind]
        if kind == "gift":
            dna = _safe_int(payload.get("dna"), dna, 1, MAX_GIFT_DNA)

        now = time.time()
        day_ago = now - DAY_SEC
        with self._lock:
            self._authorize_locked(sender, token)
            # Demo players and devices without a creature have no inbox.
            if self._stored_profile_locked(recipient) is None:
                return {"ok": True, "counted": False}

            def count(where: str, *args: Any) -> int:
                return int(self._db.execute(f"SELECT COUNT(*) FROM encounters WHERE {where}", args).fetchone()[0])

            if (
                count("sender = ? AND recipient = ? AND kind = ? AND created > ?", sender, recipient, kind, day_ago) > 0
                or count("sender = ? AND created > ?", sender, day_ago) >= MAX_SENT_PER_DAY
                or count("recipient = ? AND delivered = 0", recipient) >= MAX_PENDING_ENCOUNTERS
            ):
                return {"ok": True, "counted": False}
            earned = self._db.execute(
                "SELECT COALESCE(SUM(dna), 0) FROM encounters WHERE recipient = ? AND created > ?", (recipient, day_ago)
            ).fetchone()[0]
            dna = max(0, min(dna, MAX_DNA_PER_DAY - int(earned)))
            profile = self._stored_profile_locked(sender) or {}
            self._db.execute(
                "INSERT INTO encounters (recipient, sender, sender_handle, kind, dna, created) VALUES (?, ?, ?, ?, ?, ?)",
                (recipient, sender, str(profile.get("handle", "@Gloop")), kind, dna, now),
            )
        return {"ok": True, "counted": True}

    def report_duel(self, payload: dict[str, Any], token: str = "") -> dict[str, Any]:
        """Write a duel down, so the owner of the other creature can watch it."""
        challenger = sanitize_player_id(payload.get("player_id"))
        target = sanitize_player_id(payload.get("target_id"))
        rounds = sanitize_duel(payload.get("log"))
        if not challenger or not target or challenger == target or rounds is None:
            raise ValueError("Invalid duel")
        now = time.time()
        with self._lock:
            self._authorize_locked(challenger, token)
            look = ((self._stored_profile_locked(challenger) or {}).get("dna_bundle") or {}).get("creature")
            today = self._db.execute(
                "SELECT COUNT(*), COALESCE(SUM(target = ?), 0) FROM duels WHERE challenger = ? AND created > ?",
                (target, challenger, now - DAY_SEC),
            ).fetchone()
            if not look or self._stored_profile_locked(target) is None or today[1] > 0 or today[0] >= MAX_SENT_PER_DAY:
                return {"ok": True, "counted": False}
            handle = str((self._stored_profile_locked(challenger) or {}).get("handle", "@Gloop"))
            self._db.execute(
                "INSERT INTO duels (target, challenger, challenger_handle, look, log, created) VALUES (?, ?, ?, ?, ?, ?)",
                (target, challenger, handle, json.dumps(look, ensure_ascii=False), json.dumps(rounds), now),
            )
            # Duels of the last day stay longer, because the daily limits count them.
            self._db.execute(
                "DELETE FROM duels WHERE target = ? AND created < ? AND id NOT IN"
                " (SELECT id FROM duels WHERE target = ? ORDER BY id DESC LIMIT ?)",
                (target, now - DAY_SEC, target, MAX_DUELS_KEPT),
            )
        return {"ok": True, "counted": True}

    def list_duels(self, payload: dict[str, Any], token: str = "") -> dict[str, Any]:
        """The latest duels others fought against the creature of this player."""
        player_id = sanitize_player_id(payload.get("player_id"))
        if not player_id:
            raise ValueError("Missing or invalid 'player_id'")
        with self._lock:
            self._authorize_locked(player_id, token)
            rows = self._db.execute(
                "SELECT challenger_handle, look, log, created FROM duels WHERE target = ? ORDER BY id DESC LIMIT ?",
                (player_id, MAX_DUELS_KEPT),
            ).fetchall()
        # Milliseconds, so two duels in the same second are still two.
        return {"ok": True, "duels": [
            {"by": row[0], "look": json.loads(row[1]), "log": json.loads(row[2]), "at": int(row[3] * 1000)} for row in rows
        ]}

    def report_dance(self, payload: dict[str, Any], token: str = "") -> dict[str, Any]:
        """Write a dance down, so the owner of the nest can watch it."""
        guest = sanitize_player_id(payload.get("player_id"))
        target = sanitize_player_id(payload.get("target_id"))
        rounds = sanitize_dance(payload.get("rounds"))
        if not guest or not target or guest == target or rounds is None:
            raise ValueError("Invalid dance")
        now = time.time()
        with self._lock:
            self._authorize_locked(guest, token)
            profile = self._stored_profile_locked(guest) or {}
            look = (profile.get("dna_bundle") or {}).get("creature")
            today = self._db.execute(
                "SELECT COUNT(*), COALESCE(SUM(target = ?), 0) FROM dances WHERE guest = ? AND created > ?",
                (target, guest, now - DAY_SEC),
            ).fetchone()
            if not look or self._stored_profile_locked(target) is None or today[1] > 0 or today[0] >= MAX_SENT_PER_DAY:
                return {"ok": True, "counted": False}
            self._db.execute(
                "INSERT INTO dances (target, guest, guest_handle, look, rounds, created) VALUES (?, ?, ?, ?, ?, ?)",
                (target, guest, str(profile.get("handle", "@Gloop")), json.dumps(look, ensure_ascii=False), json.dumps(rounds), now),
            )
            # Dances of the last day stay longer, because the daily limits count them.
            self._db.execute(
                "DELETE FROM dances WHERE target = ? AND created < ? AND id NOT IN"
                " (SELECT id FROM dances WHERE target = ? ORDER BY id DESC LIMIT ?)",
                (target, now - DAY_SEC, target, MAX_DUELS_KEPT),
            )
        return {"ok": True, "counted": True}

    def list_dances(self, payload: dict[str, Any], token: str = "") -> dict[str, Any]:
        """The latest dances others had at the nest of this player."""
        player_id = sanitize_player_id(payload.get("player_id"))
        if not player_id:
            raise ValueError("Missing or invalid 'player_id'")
        with self._lock:
            self._authorize_locked(player_id, token)
            rows = self._db.execute(
                "SELECT guest_handle, look, rounds, created FROM dances WHERE target = ? ORDER BY id DESC LIMIT ?",
                (player_id, MAX_DUELS_KEPT),
            ).fetchall()
        return {"ok": True, "dances": [
            {"by": row[0], "look": json.loads(row[1]), "rounds": json.loads(row[2]), "at": int(row[3] * 1000)} for row in rows
        ]}

    def sync_swim(self, payload: dict[str, Any], token: str = "") -> dict[str, Any]:
        """Keep the best track of a player in one water and return others to swim against."""
        player_id = sanitize_player_id(payload.get("player_id"))
        water = _safe_int(payload.get("water"), -1, -1, SWIM_WATERS)
        if not player_id or not 0 <= water < SWIM_WATERS:
            raise ValueError("Invalid swim")
        run = None
        if payload.get("track") is not None or payload.get("time") is not None:
            run = sanitize_swim(water, payload.get("time"), payload.get("track"))
            if run is None:
                raise ValueError("Invalid 'track'")
        with self._lock:
            self._authorize_locked(player_id, token)
            look = ((self._stored_profile_locked(player_id) or {}).get("dna_bundle") or {}).get("cell")
            old = self._db.execute("SELECT time FROM swims WHERE player_id = ? AND water = ?", (player_id, water)).fetchone()
            if run is not None and look and (old is None or run[0] < old[0]):
                self._db.execute(
                    "INSERT OR REPLACE INTO swims (player_id, water, time, look, track, created) VALUES (?, ?, ?, ?, ?, ?)",
                    (player_id, water, run[0], json.dumps(look, ensure_ascii=False), json.dumps(run[1]), time.time()),
                )
                old = run
            mine = old[0] if old else SWIM_TIME[1] + 1
            select = (
                "SELECT s.time, s.look, s.track, p.profile FROM swims s JOIN players p ON p.player_id = s.player_id"
                " WHERE s.water = ? AND s.player_id != ? AND s.time "
            )
            # The two just ahead and the one just behind make the closest race.
            ahead = self._db.execute(select + "< ? ORDER BY s.time DESC LIMIT 3", (water, player_id, mine)).fetchall()
            behind = self._db.execute(select + ">= ? ORDER BY s.time LIMIT 3", (water, player_id, mine)).fetchall()
            rows = (ahead[: 3 - min(1, len(behind))] + behind)[:3]
            faster, everybody = self._db.execute(
                "SELECT COALESCE(SUM(time < ?), 0), COUNT(*) FROM swims WHERE water = ?", (mine, water)
            ).fetchone()
        answer: dict[str, Any] = {"ok": True, "rivals": [
            {"by": str((json.loads(row[3] or "{}")).get("handle", "@Gloop")), "time": row[0], "look": json.loads(row[1]), "track": json.loads(row[2])}
            for row in rows
        ]}
        if old:
            answer.update({"rank": faster + 1, "of": everybody})
        return answer

    def swim_news(self, payload: dict[str, Any], token: str = "") -> dict[str, Any]:
        """Per water the latest player who beat the own time after it was set."""
        player_id = sanitize_player_id(payload.get("player_id"))
        if not player_id:
            raise ValueError("Missing or invalid 'player_id'")
        with self._lock:
            self._authorize_locked(player_id, token)
            rows = self._db.execute(
                "SELECT s.water, s.time, p.profile, MAX(s.created) FROM swims m JOIN swims s ON s.water = m.water AND s.time < m.time"
                " AND s.created > m.created JOIN players p ON p.player_id = s.player_id WHERE m.player_id = ? GROUP BY s.water ORDER BY 4 DESC",
                (player_id,),
            ).fetchall()
        return {"ok": True, "news": [
            {"water": row[0], "time": row[1], "by": str((json.loads(row[2] or "{}")).get("handle", "@Gloop"))} for row in rows
        ]}

    def sync_town(self, payload: dict[str, Any], token: str = "") -> dict[str, Any]:
        """Store the own capital, return capitals of others and how others won the own one on their planets."""
        player_id = sanitize_player_id(payload.get("player_id"))
        slots = sanitize_town(payload.get("slots"))
        if not player_id or slots is None:
            raise ValueError("Invalid town")
        with self._lock:
            self._authorize_locked(player_id, token)
            self._db.execute("INSERT OR REPLACE INTO towns (player_id, slots) VALUES (?, ?)", (player_id, json.dumps(slots)))
            # Cities this player has not won lately come first.
            rows = self._db.execute(
                "SELECT t.player_id, t.slots, p.profile FROM towns t JOIN players p ON p.player_id = t.player_id"
                " WHERE t.player_id != ? AND p.profile != ''"
                " ORDER BY t.player_id IN (SELECT target FROM courses WHERE winner = ?), RANDOM() LIMIT ?",
                (player_id, player_id, MAX_TOWN_GUESTS),
            ).fetchall()
            won = self._db.execute(
                "SELECT winner_handle, look, steps, created FROM courses WHERE target = ? ORDER BY id DESC LIMIT ?",
                (player_id, MAX_COURSES_KEPT),
            ).fetchall()
        towns = []
        for row in rows:
            profile = json.loads(row[2])
            towns.append({
                "id": row[0], "slots": json.loads(row[1]), "by": str(profile.get("handle", "@Gloop")),
                "name": str(profile.get("planet_name", "Gloopia")), "style": str(profile.get("city_style", "religious")),
                "hall": (profile.get("dna_bundle") or {}).get("building") or {},
            })
        return {"ok": True, "towns": towns, "courses": [
            {"by": row[0], "look": json.loads(row[1]), "steps": json.loads(row[2]), "at": int(row[3] * 1000)} for row in won
        ]}

    def report_town(self, payload: dict[str, Any], token: str = "") -> dict[str, Any]:
        """Write down how a player won the city of another one. The other one keeps the city."""
        winner = sanitize_player_id(payload.get("player_id"))
        target = sanitize_player_id(payload.get("target_id"))
        steps = sanitize_course(payload.get("steps"))
        if not winner or not target or winner == target or steps is None:
            raise ValueError("Invalid course")
        now = time.time()
        with self._lock:
            self._authorize_locked(winner, token)
            known = self._db.execute("SELECT 1 FROM towns WHERE player_id = ?", (target,)).fetchone()
            today = self._db.execute(
                "SELECT COUNT(*), COALESCE(SUM(target = ?), 0) FROM courses WHERE winner = ? AND created > ?",
                (target, winner, now - DAY_SEC),
            ).fetchone()
            if known is None or today[1] > 0 or today[0] >= MAX_SENT_PER_DAY:
                return {"ok": True, "counted": False}
            profile = self._stored_profile_locked(winner) or {}
            look = (profile.get("dna_bundle") or {}).get("vehicle") or {}
            self._db.execute(
                "INSERT INTO courses (target, winner, winner_handle, look, steps, created) VALUES (?, ?, ?, ?, ?, ?)",
                (target, winner, str(profile.get("handle", "@Gloop")), json.dumps(look, ensure_ascii=False), json.dumps(steps), now),
            )
            # Courses of the last day stay longer, because the daily limits count them.
            self._db.execute(
                "DELETE FROM courses WHERE target = ? AND created < ? AND id NOT IN"
                " (SELECT id FROM courses WHERE target = ? ORDER BY id DESC LIMIT ?)",
                (target, now - DAY_SEC, target, MAX_COURSES_KEPT),
            )
        return {"ok": True, "counted": True}

    def crate(self, payload: dict[str, Any], token: str = "") -> dict[str, Any]:
        """Send the own travelling crate, stamp one of another player, or just look where they are.

        A crate drifts from player to player until it is full. Only pictures can be left in it, no words.
        """
        player_id = sanitize_player_id(payload.get("player_id"))
        deed = payload.get("deed", "look")
        icon = payload.get("icon", "")
        crate_id = payload.get("crate", 0)
        if not player_id or deed not in ("look", "send", "stamp") or (deed != "look" and icon not in CRATE_ICONS):
            raise ValueError("Invalid crate")
        if isinstance(crate_id, bool) or not isinstance(crate_id, int) or not 0 <= crate_id < 2**53:
            raise ValueError("Invalid crate")
        now = time.time()
        counted = False
        with self._lock:
            self._authorize_locked(player_id, token)
            if deed == "send":
                counted = self._send_crate_locked(player_id, icon, now)
            elif deed == "stamp":
                counted = self._stamp_crate_locked(player_id, crate_id, icon, now)
            own = self._db.execute("SELECT id FROM crates WHERE owner = ?", (player_id,)).fetchone()
            found = None
            if self._stamps_today_locked(player_id, now) < MAX_CRATES_PER_DAY:
                # The crate that has been waiting longest comes first.
                found = self._db.execute(
                    "SELECT c.id FROM crates c JOIN players p ON p.player_id = c.owner WHERE c.owner != ? AND p.profile != ''"
                    " AND NOT EXISTS (SELECT 1 FROM crate_stamps s WHERE s.crate_id = c.id AND s.player_id = ?)"
                    " AND (SELECT COUNT(*) FROM crate_stamps s WHERE s.crate_id = c.id) < ? ORDER BY c.moved LIMIT 1",
                    (player_id, player_id, MAX_CRATE_STAMPS),
                ).fetchone()
            return {
                "ok": True, "counted": counted,
                "mine": self._crate_locked(own[0]) if own else None,
                "found": self._crate_locked(found[0]) if found else None,
            }

    def _stamps_today_locked(self, player_id: str, now: float) -> int:
        return int(self._db.execute(
            "SELECT COUNT(*) FROM crate_stamps s JOIN crates c ON c.id = s.crate_id"
            " WHERE s.player_id = ? AND c.owner != ? AND s.created > ?",
            (player_id, player_id, now - DAY_SEC),
        ).fetchone()[0])

    def _send_crate_locked(self, player_id: str, icon: str, now: float) -> bool:
        """One crate per player is afloat. The next one leaves when it is full or has been away for long."""
        old = self._db.execute(
            "SELECT id, born, (SELECT COUNT(*) FROM crate_stamps WHERE crate_id = crates.id) FROM crates WHERE owner = ?",
            (player_id,),
        ).fetchone()
        if old is not None:
            if old[2] < MAX_CRATE_STAMPS and now - old[1] < CRATE_AWAY_SEC:
                return False
            self._db.execute("DELETE FROM crate_stamps WHERE crate_id = ?", (old[0],))
            self._db.execute("DELETE FROM crates WHERE id = ?", (old[0],))
        fresh = self._db.execute("INSERT INTO crates (owner, born, moved) VALUES (?, ?, ?)", (player_id, now, now)).lastrowid
        self._db.execute("INSERT INTO crate_stamps VALUES (?, ?, ?, ?)", (fresh, player_id, icon, now))
        return True

    def _stamp_crate_locked(self, player_id: str, crate_id: int, icon: str, now: float) -> bool:
        crate = self._db.execute("SELECT owner FROM crates WHERE id = ?", (crate_id,)).fetchone()
        if crate is None or crate[0] == player_id or self._stamps_today_locked(player_id, now) >= MAX_CRATES_PER_DAY:
            return False
        total = self._db.execute("SELECT COUNT(*) FROM crate_stamps WHERE crate_id = ?", (crate_id,)).fetchone()[0]
        if total >= MAX_CRATE_STAMPS:
            return False
        done = self._db.execute(
            "INSERT OR IGNORE INTO crate_stamps VALUES (?, ?, ?, ?)", (crate_id, player_id, icon, now)
        ).rowcount
        self._db.execute("UPDATE crates SET moved = ? WHERE id = ?", (now, crate_id))
        return done > 0

    def _crate_locked(self, crate_id: int) -> dict[str, Any]:
        """The stamps of a crate, the one of its owner first."""
        born = self._db.execute("SELECT born FROM crates WHERE id = ?", (crate_id,)).fetchone()[0]
        rows = self._db.execute(
            "SELECT p.profile, s.icon FROM crate_stamps s JOIN players p ON p.player_id = s.player_id"
            " JOIN crates c ON c.id = s.crate_id WHERE s.crate_id = ? ORDER BY s.player_id != c.owner, s.created",
            (crate_id,),
        ).fetchall()
        stamps = [{"by": str((json.loads(row[0]) if row[0] else {}).get("handle", "@Gloop")), "icon": row[1]} for row in rows]
        return {"id": crate_id, "born": int(born), "stamps": stamps}

    def sync_home(self, payload: dict[str, Any], token: str = "") -> dict[str, Any]:
        """Store the own home planet, return those of others with their gifts, and the gifts on the own one."""
        player_id = sanitize_player_id(payload.get("player_id"))
        planet = sanitize_home(payload.get("planet"))
        if not player_id or planet is None:
            raise ValueError("Invalid home planet")
        with self._lock:
            self._authorize_locked(player_id, token)
            self._db.execute("INSERT OR REPLACE INTO homes (player_id, planet) VALUES (?, ?)", (player_id, json.dumps(planet)))
            # Friends of the same bond come first, then planets without a gift from this player.
            rows = self._db.execute(
                "SELECT h.player_id, h.planet, p.profile FROM homes h JOIN players p ON p.player_id = h.player_id"
                " WHERE h.player_id != ? AND p.profile != ''"
                " ORDER BY h.player_id NOT IN (SELECT player_id FROM bond_members WHERE bond_id ="
                " (SELECT bond_id FROM bond_members WHERE player_id = ?)),"
                " h.player_id IN (SELECT target FROM gifts WHERE giver = ?), RANDOM() LIMIT ?",
                (player_id, player_id, player_id, MAX_HOMES),
            ).fetchall()
            homes = []
            for row in rows:
                profile = json.loads(row[2])
                bundle = profile.get("dna_bundle") or {}
                homes.append({
                    "id": row[0], "planet": json.loads(row[1]), "by": str(profile.get("handle", "@Gloop")),
                    "name": str(profile.get("planet_name", "Gloopia")), "species": str(profile.get("species_name", "Gloop")),
                    "ship": bundle.get("spaceship") or {}, "hall": bundle.get("building") or {},
                    "garden": self._gifts_locked(row[0], MAX_GARDEN_SHOWN, player_id),
                })
            return {"ok": True, "homes": homes, "gifts": self._gifts_locked(player_id, MAX_HOME_GIFTS_KEPT, "", True)}

    def _gifts_locked(self, target: str, limit: int, without: str = "", with_ship: bool = False) -> list[dict[str, Any]]:
        rows = self._db.execute(
            "SELECT giver_handle, kind, spot, tint, look, ship, created FROM gifts WHERE target = ? AND giver != ? ORDER BY id DESC LIMIT ?",
            (target, without, limit),
        ).fetchall()
        gifts = []
        for row in rows:
            gift = {"by": row[0], "kind": row[1], "spot": json.loads(row[2]), "tint": row[3], "look": json.loads(row[4]), "at": int(row[6] * 1000)}
            if with_ship:
                gift["ship"] = json.loads(row[5])
            gifts.append(gift)
        return gifts

    def report_gift(self, payload: dict[str, Any], token: str = "") -> dict[str, Any]:
        """Put a gift on the home planet of another player. A new one from the same player takes the place of the old one."""
        giver = sanitize_player_id(payload.get("player_id"))
        target = sanitize_player_id(payload.get("target_id"))
        gift = sanitize_gift(payload)
        if not giver or not target or giver == target or gift is None:
            raise ValueError("Invalid gift")
        kind, spot, tint = gift
        now = time.time()
        with self._lock:
            self._authorize_locked(giver, token)
            known = self._db.execute("SELECT 1 FROM homes WHERE player_id = ?", (target,)).fetchone()
            today = self._db.execute(
                "SELECT COUNT(*), COALESCE(SUM(target = ?), 0) FROM gifts WHERE giver = ? AND created > ?",
                (target, giver, now - DAY_SEC),
            ).fetchone()
            if known is None or today[1] > 0 or today[0] >= MAX_SENT_PER_DAY:
                return {"ok": True, "counted": False}
            profile = self._stored_profile_locked(giver) or {}
            bundle = profile.get("dna_bundle") or {}
            look = (bundle.get("creature") or {}) if kind == "animal" else {}
            self._db.execute("DELETE FROM gifts WHERE target = ? AND giver = ?", (target, giver))
            self._db.execute(
                "INSERT INTO gifts (target, giver, giver_handle, kind, spot, tint, look, ship, created) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)",
                (target, giver, str(profile.get("handle", "@Gloop")), kind, json.dumps(spot), tint,
                 json.dumps(look, ensure_ascii=False), json.dumps(bundle.get("spaceship") or {}, ensure_ascii=False), now),
            )
            # Gifts of the last day stay longer, because the daily limits count them.
            self._db.execute(
                "DELETE FROM gifts WHERE target = ? AND created < ? AND id NOT IN"
                " (SELECT id FROM gifts WHERE target = ? ORDER BY id DESC LIMIT ?)",
                (target, now - DAY_SEC, target, MAX_HOME_GIFTS_KEPT),
            )
        return {"ok": True, "counted": True}

    @staticmethod
    def _week(now: float) -> int:
        """Weeks since 1970, counted from Monday to Sunday."""
        return int(now + 3 * DAY_SEC) // WEEK_SEC

    def _bond_of_locked(self, player_id: str) -> int:
        row = self._db.execute("SELECT bond_id FROM bond_members WHERE player_id = ?", (player_id,)).fetchone()
        return int(row[0]) if row else 0

    def _bond_size_locked(self, bond: int) -> int:
        return int(self._db.execute("SELECT COUNT(*) FROM bond_members WHERE bond_id = ?", (bond,)).fetchone()[0])

    def _leave_bond_locked(self, player_id: str) -> None:
        """What somebody gave goes with them; festival items stay. A bond of one ends."""
        bond = self._bond_of_locked(player_id)
        if not bond:
            return
        self._db.execute("DELETE FROM bond_members WHERE player_id = ?", (player_id,))
        self._db.execute("DELETE FROM bond_light WHERE player_id = ?", (player_id,))
        if self._bond_size_locked(bond) < 2:
            for table, key in (
                ("bond_members", "bond_id"),
                ("bond_light", "bond_id"),
                ("bond_fest", "bond_id"),
                ("bond_fest_steps", "bond_id"),
                ("fest_items", "bond_id"),
                ("bonds", "id"),
            ):
                self._db.execute(f"DELETE FROM {table} WHERE {key} = ?", (bond,))

    def _award_fest_steps_locked(self, bond: int, week: int, total_light: int) -> None:
        gained = 0
        for step_idx, needed in enumerate(BOND_STEPS, start=1):
            if total_light >= needed:
                cur = self._db.execute(
                    "INSERT OR IGNORE INTO bond_fest_steps (bond_id, week, step) VALUES (?, ?, ?)",
                    (bond, week, step_idx),
                )
                if cur.rowcount > 0:
                    gained += 1
        if gained > 0:
            self._db.execute(
                "INSERT INTO bond_fest (bond_id, sites) VALUES (?, ?)"
                " ON CONFLICT (bond_id) DO UPDATE SET sites = sites + excluded.sites",
                (bond, gained),
            )

    def _place_fest_item_locked(self, bond: int, player_id: str, fest: tuple[str, list[int], str], now: float) -> bool:
        if not bond:
            return False
        day = int(now) // DAY_SEC
        already = self._db.execute(
            "SELECT 1 FROM fest_items WHERE author = ? AND day = ? LIMIT 1",
            (player_id, day),
        ).fetchone()
        if already is not None:
            return False
        spent = self._db.execute(
            "UPDATE bond_fest SET sites = sites - 1 WHERE bond_id = ? AND sites > 0",
            (bond,),
        ).rowcount
        if spent < 1:
            return False
        kind, spot, tint = fest
        profile = self._stored_profile_locked(player_id) or {}
        bundle = profile.get("dna_bundle") or {}
        look = (bundle.get("creature") or {}) if kind == "statue" else {}
        self._db.execute(
            "INSERT INTO fest_items (bond_id, author, author_handle, kind, spot, tint, look, day, created)"
            " VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)",
            (bond, player_id, str(profile.get("handle", "@Gloop")), kind, json.dumps(spot), tint,
             json.dumps(look, ensure_ascii=False), day, now),
        )
        self._db.execute(
            "DELETE FROM fest_items WHERE bond_id = ? AND id NOT IN"
            " (SELECT id FROM fest_items WHERE bond_id = ? ORDER BY id DESC LIMIT ?)",
            (bond, bond, FEST_MAX_ITEMS),
        )
        return True

    def _fest_state_locked(self, bond: int, player_id: str, now: float) -> dict[str, Any]:
        day = int(now) // DAY_SEC
        site_row = self._db.execute("SELECT sites FROM bond_fest WHERE bond_id = ?", (bond,)).fetchone()
        sites = int(site_row[0]) if site_row else 0
        placed_today = self._db.execute(
            "SELECT 1 FROM fest_items WHERE author = ? AND day = ? LIMIT 1",
            (player_id, day),
        ).fetchone() is not None
        rows = self._db.execute(
            "SELECT id, author, author_handle, kind, spot, tint, look, day, created"
            " FROM fest_items WHERE bond_id = ? ORDER BY id ASC LIMIT ?",
            (bond, FEST_MAX_ITEMS),
        ).fetchall()
        items = [
            {
                "id": int(r[0]),
                "author": r[1],
                "by": r[2],
                "kind": r[3],
                "spot": json.loads(r[4]),
                "tint": r[5],
                "look": json.loads(r[6]),
                "day": int(r[7]),
                "at": int(r[8] * 1000),
            }
            for r in rows
        ]
        return {"sites": sites, "today": day, "placed_today": placed_today, "items": items}

    def _new_bond_locked(self) -> int:
        taken = {row[0] for row in self._db.execute("SELECT name FROM bonds")}
        names = [f"Bund der {a}{b}" for a in BOND_FIRST for b in BOND_LAST]
        free = [name for name in names if name not in taken]
        name = secrets.choice(free) if free else f"{secrets.choice(names)} {len(taken) + 1}"
        return int(self._db.execute("INSERT INTO bonds (name) VALUES (?)", (name,)).lastrowid or 0)

    def _bond_deed_locked(self, deed: str, player_id: str, other: str, amount: int, now: float) -> bool:
        own = self._bond_of_locked(player_id)
        if deed == "leave":
            self._leave_bond_locked(player_id)
            return own > 0
        if deed == "feed":
            week = self._week(now)
            row = self._db.execute("SELECT amount FROM bond_light WHERE week = ? AND player_id = ?", (week, player_id)).fetchone()
            if not own or (int(row[0]) if row else 0) + amount > MAX_LIGHT_A_WEEK:
                return False
            self._db.execute(
                "INSERT INTO bond_light (week, bond_id, player_id, amount) VALUES (?, ?, ?, ?)"
                " ON CONFLICT (week, bond_id, player_id) DO UPDATE SET amount = amount + excluded.amount",
                (week, own, player_id, amount),
            )
            total_row = self._db.execute(
                "SELECT COALESCE(SUM(amount), 0) FROM bond_light WHERE week = ? AND bond_id = ?",
                (week, own),
            ).fetchone()
            self._award_fest_steps_locked(own, week, int(total_row[0]) if total_row else 0)
            return True
        theirs = self._bond_of_locked(other)
        fits = not (own and theirs) and self._bond_size_locked(own or theirs) < BOND_SIZE
        if deed == "ask":
            def count(where: str, *args: Any) -> int:
                return int(self._db.execute(f"SELECT COUNT(*) FROM bond_asks WHERE {where}", args).fetchone()[0])

            known = self._db.execute("SELECT 1 FROM homes WHERE player_id = ?", (other,)).fetchone()
            if known is None or not fits or count("asker = ? AND target = ?", player_id, other) or count("target = ?", other) >= MAX_BOND_ASKS \
                    or count("asker = ?", player_id) >= MAX_SENT_PER_DAY:
                return False
            self._db.execute("INSERT INTO bond_asks (asker, target, created) VALUES (?, ?, ?)", (player_id, other, now))
            return True
        # Yes or no: the question is answered in any case.
        asked = self._db.execute("DELETE FROM bond_asks WHERE asker = ? AND target = ?", (other, player_id)).rowcount > 0
        if deed == "no" or not asked or not fits:
            return deed == "no" and asked
        self._db.execute("DELETE FROM bond_asks WHERE asker = ? AND target = ?", (player_id, other))
        bond = own or theirs or self._new_bond_locked()
        for member in (player_id, other):
            self._db.execute("INSERT OR IGNORE INTO bond_members (player_id, bond_id) VALUES (?, ?)", (member, bond))
        return True

    def bond(self, payload: dict[str, Any], token: str = "") -> dict[str, Any]:
        """Do one thing in the bond of a player and return how everything stands afterwards."""
        player_id = sanitize_player_id(payload.get("player_id"))
        other = sanitize_player_id(payload.get("target_id"))
        deed = payload.get("deed")
        amount = payload.get("amount", 0)
        if not player_id or not isinstance(deed, str) or deed not in BOND_DEEDS:
            raise ValueError("Unknown deed")
        if deed in ("ask", "yes", "no") and (not other or other == player_id):
            raise ValueError("Invalid 'target_id'")
        if deed == "feed":
            if isinstance(amount, bool) or not isinstance(amount, (int, float)) or amount != int(amount) or not 1 <= amount <= MAX_LIGHT_A_WEEK:
                raise ValueError("Invalid 'amount'")
            amount = int(amount)
        fest: tuple[str, list[int], str] | None = None
        if deed == "fest":
            fest = sanitize_fest_item(payload)
            if fest is None:
                raise ValueError("Invalid fest item")
        now = time.time()
        with self._lock:
            self._authorize_locked(player_id, token)
            if deed == "fest":
                assert fest is not None
                done = self._place_fest_item_locked(self._bond_of_locked(player_id), player_id, fest, now)
            else:
                done = deed == "look" or self._bond_deed_locked(deed, player_id, other, amount, now)
            return {"ok": True, "done": done, **self._bond_state_locked(player_id, now)}

    def _bond_state_locked(self, player_id: str, now: float) -> dict[str, Any]:
        week = self._week(now)

        def who(pid: str) -> dict[str, Any]:
            profile = self._stored_profile_locked(pid) or {}
            return {"id": pid, "by": str(profile.get("handle", "@Gloop")), "species": str(profile.get("species_name", "Gloop"))}

        own = self._bond_of_locked(player_id)
        totals = self._db.execute(
            "SELECT b.id, b.name, SUM(l.amount) AS light FROM bond_light l JOIN bonds b ON b.id = l.bond_id"
            " WHERE l.week = ? GROUP BY b.id ORDER BY light DESC, b.id",
            (week,),
        ).fetchall()
        bond = None
        if own:
            light = next((int(row[2]) for row in totals if row[0] == own), 0)
            bond = {
                "name": self._db.execute("SELECT name FROM bonds WHERE id = ?", (own,)).fetchone()[0],
                "light": light,
                "place": 1 + sum(1 for row in totals if int(row[2]) > light),
                "members": [
                    {**who(row[0]), "light": int(row[1])}
                    for row in self._db.execute(
                        "SELECT m.player_id, COALESCE(l.amount, 0) FROM bond_members m LEFT JOIN bond_light l"
                        " ON l.player_id = m.player_id AND l.bond_id = m.bond_id AND l.week = ?"
                        " WHERE m.bond_id = ? ORDER BY m.rowid", (week, own),
                    ).fetchall()
                ],
            }
        asks = self._db.execute("SELECT asker FROM bond_asks WHERE target = ? ORDER BY created", (player_id,)).fetchall()
        asked = self._db.execute("SELECT target FROM bond_asks WHERE asker = ?", (player_id,)).fetchall()
        return {
            "week": week,
            "left": WEEK_SEC - int(now + 3 * DAY_SEC) % WEEK_SEC,
            "bond": bond,
            "fest": self._fest_state_locked(own, player_id, now) if own else None,
            "asks": [who(row[0]) for row in asks],
            "asked": [row[0] for row in asked],
            "best": [{"name": row[1], "light": int(row[2]), "own": row[0] == own} for row in totals[:MAX_BONDS_SHOWN]],
        }

    def raid_sync(self, payload: dict[str, Any], token: str = "") -> dict[str, Any]:
        """Store the own village, return villages to attack and what happened to the own one."""
        player_id = sanitize_player_id(payload.get("player_id"))
        if not player_id:
            raise ValueError("Missing or invalid 'player_id'")
        village = sanitize_village(payload.get("village"))
        if village is None:
            raise ValueError("Invalid 'village'")
        now = time.time()
        plan = json.dumps(village, ensure_ascii=False)
        with self._lock:
            self._authorize_locked(player_id, token)
            old = self._db.execute("SELECT village, rev FROM villages WHERE player_id = ?", (player_id,)).fetchone()
            if old is None or old[0] != plan:
                rev = int(old[1]) + 1 if old else 1
                self._db.execute(
                    "INSERT OR REPLACE INTO villages (player_id, village, level, rev) VALUES (?, ?, ?, ?)",
                    (player_id, plan, village["level"], rev),
                )
            own_fame = self._fame_locked(player_id)
            # One level weighs as much as 40 fame. Close ones come in a different order every time.
            rows = self._db.execute(
                "SELECT v.player_id, v.village, v.rev, p.profile, COALESCE(f.points, 0) FROM villages v"
                " JOIN players p ON p.player_id = v.player_id LEFT JOIN fame f ON f.player_id = v.player_id"
                " WHERE v.player_id != ? AND v.player_id NOT IN (SELECT defender FROM raids WHERE attacker = ? AND created > ?)"
                " ORDER BY (ABS(v.level - ?) * 40 + ABS(COALESCE(f.points, 0) - ?)) / 40, RANDOM() LIMIT ?",
                (player_id, player_id, now - DAY_SEC, village["level"], own_fame, MAX_RAID_TARGETS),
            ).fetchall()
            # Whoever raided this village and was not raided back since then.
            back = self._db.execute(
                "SELECT v.player_id, v.village, v.rev, p.profile, COALESCE(f.points, 0) FROM villages v"
                " JOIN players p ON p.player_id = v.player_id LEFT JOIN fame f ON f.player_id = v.player_id"
                " JOIN (SELECT attacker, MAX(id) AS last FROM raids WHERE defender = ? AND attacker != '' GROUP BY attacker) r"
                " ON r.attacker = v.player_id"
                " WHERE r.last > COALESCE((SELECT MAX(id) FROM raids WHERE attacker = ? AND defender = v.player_id), 0)"
                " ORDER BY r.last DESC LIMIT ?",
                (player_id, player_id, MAX_RAID_TARGETS),
            ).fetchall()
            log = self._db.execute(
                "SELECT id, attacker_handle, look, village, orders, stars, percent, created, attacker FROM raids"
                " WHERE defender = ? ORDER BY id DESC LIMIT ?",
                (player_id, MAX_RAIDS_KEPT),
            ).fetchall()
            guests = self._db.execute(
                "SELECT g.id, g.guest_handle, g.look, g.friends, g.gift, g.created, g.guest, v.village, v.rev, p.profile"
                " FROM visits g LEFT JOIN villages v ON v.player_id = g.guest LEFT JOIN players p ON p.player_id = g.guest"
                " WHERE g.host = ? ORDER BY g.id DESC LIMIT ?",
                (player_id, MAX_GUESTS_SHOWN),
            ).fetchall()
            league = self._league_locked(player_id, own_fame)
        visits = []
        for row in guests:
            visit = {"id": row[0], "by": row[1], "look": json.loads(row[2]) if row[2] else {}, "friends": row[3], "gift": bool(row[4]), "at": int(row[5])}
            if row[7]:
                visit["back"] = self._raid_target((row[6], row[7], row[8], row[9]))
            visits.append(visit)
        revenge = [self._raid_target(row) for row in back]
        open_ids = {target["id"] for target in revenge}
        raids = [
            {
                "id": row[0], "by": row[1], "look": json.loads(row[2]) if row[2] else {}, "village": json.loads(row[3]),
                "orders": json.loads(row[4]), "stars": row[5], "percent": row[6], "at": int(row[7]),
                "from": row[8] if row[8] in open_ids else "",
            }
            for row in log
        ]
        return {"ok": True, "targets": [self._raid_target(row) for row in rows], "raids": raids, "revenge": revenge, "guests": visits, "fame": league}

    def _fame_locked(self, player_id: str) -> int:
        row = self._db.execute("SELECT points FROM fame WHERE player_id = ?", (player_id,)).fetchone()
        return int(row[0]) if row else 0

    def _add_fame_locked(self, player_id: str, more: int) -> None:
        self._db.execute(
            "INSERT OR REPLACE INTO fame (player_id, points) VALUES (?, ?)",
            (player_id, max(0, min(MAX_FAME, self._fame_locked(player_id) + more))),
        )

    def _league_locked(self, player_id: str, own: int) -> dict[str, Any]:
        """Own place and the best. Whoever has no fame yet stands behind everybody who has."""
        best = self._db.execute(
            "SELECT f.player_id, f.points, p.profile FROM fame f JOIN players p ON p.player_id = f.player_id"
            " JOIN villages v ON v.player_id = f.player_id WHERE f.points > 0 ORDER BY f.points DESC, f.player_id = ? DESC LIMIT ?",
            (player_id, MAX_FAME_SHOWN),
        ).fetchall()
        ahead = self._db.execute(
            "SELECT COUNT(*) FROM fame f JOIN villages v ON v.player_id = f.player_id WHERE f.points > ?", (own,)
        ).fetchone()[0]
        return {
            "points": own,
            "place": 1 + int(ahead),
            "of": int(self._db.execute("SELECT COUNT(*) FROM villages").fetchone()[0]),
            "best": [
                {"handle": str((json.loads(row[2]) if row[2] else {}).get("handle", "@Gloop")), "points": int(row[1]), "own": row[0] == player_id}
                for row in best
            ],
        }

    @classmethod
    def _raid_target(cls, row: tuple[Any, ...]) -> dict[str, Any]:
        target_id, plan, rev, profile_text = row[:4]
        profile = json.loads(profile_text) if profile_text else {}
        return {
            "id": target_id,
            "rev": rev,
            "handle": str(profile.get("handle", "@Gloop")),
            "look": cls._raid_look(profile),
            "village": json.loads(plan),
            "fame": int(row[4]) if len(row) > 4 else 0,
        }

    @staticmethod
    def _raid_look(profile: dict[str, Any]) -> dict[str, Any]:
        bundle = profile.get("dna_bundle") or {}
        return bundle.get("tribal") or bundle.get("creature") or {}

    def report_raid(self, payload: dict[str, Any], token: str = "") -> dict[str, Any]:
        """Write a raid down for the defender. What it brought comes from the orders, never from the attacker."""
        attacker = sanitize_player_id(payload.get("player_id"))
        defender = sanitize_player_id(payload.get("target_id"))
        orders = sanitize_orders(payload.get("orders"))
        if not attacker or not defender or attacker == defender or orders is None:
            raise ValueError("Invalid raid")
        # The fight takes a moment, and nobody else shall wait for it. One after the other, so the same report
        # sent many times at once is only fought once.
        with self._raid_lock:
            with self._lock:
                self._authorize_locked(attacker, token)
                plan = self._raid_plan_locked(attacker, defender, payload.get("rev"), time.time())[0]
            if plan is None:
                return {"ok": True, "counted": False, "fame": 0}
            village = json.loads(plan)
            known = village.get("v", 1) == raid_battle.VERSION
            if known:
                battle = raid_battle.RaidBattle(village).play(orders)
                if not battle.troops:
                    raise ValueError("Nobody landed")
                stars, percent = battle.stars(), battle.percent()
            else:
                # Fought by rules this server does not know: the defender may see it, but it makes nobody famous.
                stars, percent = _safe_int(payload.get("stars"), 0, 0, 3), _safe_int(payload.get("percent"), 0, 0, 100)
            return self._store_raid(attacker, defender, payload.get("rev"), orders, stars, percent, known)

    def _raid_plan_locked(self, attacker: str, defender: str, rev: Any, now: float) -> tuple[str | None, bool]:
        """The village if this raid counts, and whether it is the first one today."""
        row = self._db.execute("SELECT village, rev FROM villages WHERE player_id = ?", (defender,)).fetchone()
        today = self._db.execute(
            "SELECT COUNT(*), COALESCE(SUM(defender = ?), 0) FROM raids WHERE attacker = ? AND created > ?",
            (defender, attacker, now - DAY_SEC),
        ).fetchone()
        # One raid a day on the same village, unless they struck back since the last one.
        last = self._db.execute(
            "SELECT COALESCE(MAX(CASE WHEN attacker = ? THEN id END), 0), COALESCE(MAX(CASE WHEN attacker = ? THEN id END), 0)"
            " FROM raids WHERE defender IN (?, ?) AND attacker IN (?, ?)",
            (attacker, defender, attacker, defender, attacker, defender),
        ).fetchone()
        repeated = today[1] > 0 and last[0] > last[1]
        # A village that was rebuilt in the meantime would show another fight.
        if row is None or row[1] != rev or repeated or today[0] >= MAX_SENT_PER_DAY:
            return None, False
        return row[0], today[1] == 0

    def _store_raid(
        self, attacker: str, defender: str, rev: Any, orders: list[list[Any]], stars: int, percent: int, famous: bool
    ) -> dict[str, Any]:
        now = time.time()
        with self._lock:
            # The village may have changed during the fight.
            plan, first = self._raid_plan_locked(attacker, defender, rev, now)
            if plan is None:
                return {"ok": True, "counted": False, "fame": 0}
            profile = self._stored_profile_locked(attacker) or {}
            look = self._raid_look(profile)
            self._db.execute(
                "INSERT INTO raids (defender, attacker, attacker_handle, look, village, orders, stars, percent, created)"
                " VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)",
                (
                    defender, attacker, str(profile.get("handle", "@Gloop")), json.dumps(look, ensure_ascii=False) if look else "",
                    plan, json.dumps(orders), stars, percent, now,
                ),
            )
            # Striking back and forth all day is fine, but only the first raid a day on a village makes famous.
            more = 0
            if first and famous:
                more = raid_fame_gain(stars, self._fame_locked(attacker), self._fame_locked(defender))
                self._add_fame_locked(attacker, more)
                self._add_fame_locked(defender, (3 - stars) * FAME_HELD)
            # Raids of the last day stay longer, because the daily limits count them.
            self._db.execute(
                "DELETE FROM raids WHERE defender = ? AND created < ? AND id NOT IN"
                " (SELECT id FROM raids WHERE defender = ? ORDER BY id DESC LIMIT ?)",
                (defender, now - DAY_SEC, defender, MAX_RAIDS_KEPT),
            )
        return {"ok": True, "counted": True, "fame": more}

    def report_visit(self, payload: dict[str, Any], token: str = "") -> dict[str, Any]:
        """Write a friendly visit down, so the guest shows up at the fire of the host."""
        guest = sanitize_player_id(payload.get("player_id"))
        host = sanitize_player_id(payload.get("target_id"))
        friends = _safe_int(payload.get("friends"), -1, -1, VILLAGE_HOSTS)
        gift = payload.get("gift")
        if not guest or not host or guest == host or friends < 0 or not isinstance(gift, bool) or (friends == 0 and not gift):
            raise ValueError("Invalid visit")
        now = time.time()
        with self._lock:
            self._authorize_locked(guest, token)
            today = self._db.execute(
                "SELECT COUNT(*), COALESCE(SUM(host = ?), 0) FROM visits WHERE guest = ? AND created > ?",
                (host, guest, now - DAY_SEC),
            ).fetchone()
            known = self._db.execute("SELECT 1 FROM villages WHERE player_id = ?", (host,)).fetchone()
            if known is None or today[1] > 0 or today[0] >= MAX_SENT_PER_DAY:
                return {"ok": True, "counted": False}
            profile = self._stored_profile_locked(guest) or {}
            look = self._raid_look(profile)
            self._db.execute(
                "INSERT INTO visits (host, guest, guest_handle, look, friends, gift, created) VALUES (?, ?, ?, ?, ?, ?, ?)",
                (host, guest, str(profile.get("handle", "@Gloop")), json.dumps(look, ensure_ascii=False) if look else "", friends, int(gift), now),
            )
            # Visits of the last day stay longer, because the daily limits count them.
            self._db.execute(
                "DELETE FROM visits WHERE host = ? AND created < ? AND id NOT IN"
                " (SELECT id FROM visits WHERE host = ? ORDER BY id DESC LIMIT ?)",
                (host, now - DAY_SEC, host, MAX_RAIDS_KEPT),
            )
        return {"ok": True, "counted": True}

    def health(self) -> dict[str, Any]:
        now = time.time()
        with self._lock:
            self._prune_locked(now)
            players_online = len(self._peers)
            players_known = int(self._db.execute("SELECT COUNT(*) FROM players WHERE profile != ''").fetchone()[0])
        return {
            "ok": True,
            "players_online": players_online,
            "players_known": players_known,
            "world_version": WORLD_VERSION,
            "server_time": int(now),
        }

    def sync_presence(self, payload: dict[str, Any], token: str = "") -> dict[str, Any]:
        """Store the creature of a player and return the others, plus what is in the inbox.

        With "observe" nothing is stored: a client whose savegame is not loaded yet only has a default creature.
        """
        player_id = sanitize_player_id(payload.get("player_id"))
        if not player_id:
            raise ValueError("Missing or invalid 'player_id'")

        now = time.time()
        handle = sanitize_handle(payload.get("handle"), fallback="@Gloop")
        species_name = sanitize_name(payload.get("species_name"), fallback="Gloopito")
        planet_name = sanitize_name(payload.get("planet_name"), fallback="Gloopia")
        stage = sanitize_allowlist(payload.get("stage"), VALID_STAGES, "cell")
        trait = sanitize_allowlist(payload.get("trait"), VALID_TRAITS, "green")
        diet = sanitize_allowlist(payload.get("diet"), VALID_DIETS, "omnivore")
        city_style = sanitize_allowlist(payload.get("city_style"), VALID_CITY_STYLES, "economic")
        dna_bundle = sanitize_dna_bundle(payload.get("dna_bundle"))

        with self._lock:
            self._authorize_locked(player_id, token)
            self._prune_locked(now)
            if now >= self._next_prune:
                self._prune_db_locked(now)
            if payload.get("observe") is True:
                self._revive_locked(player_id, now)
                self._db.execute("UPDATE players SET last_seen = ? WHERE player_id = ?", (now, player_id))
            else:
                profile = {
                    "player_id": player_id,
                    "handle": handle,
                    "species_name": species_name,
                    "planet_name": planet_name,
                    "stage": stage,
                    "trait": trait,
                    "diet": diet,
                    "city_style": city_style,
                    "dna_bundle": dna_bundle,
                }
                self._db.execute(
                    "UPDATE players SET profile = ?, last_seen = ? WHERE player_id = ?",
                    (json.dumps(profile, ensure_ascii=False), now, player_id),
                )
                self._evict_if_full_locked(player_id)
                self._peers[player_id] = {**profile, "is_demo": False, "last_seen_unix": now}
            inbox = self._inbox_locked(player_id, payload)
            players_online = len(self._peers)
            peers = self._format_peers_locked(exclude_id=player_id)
            events = [dict(e) for e in self._events[-MAX_EVENT_RESPONSE:]]

        result: dict[str, Any] = {
            "ok": True,
            "players_online": players_online,
            "peers": peers,
            "world_events": events,
        }
        if inbox:
            result["inbox"] = inbox
        return result

    def sync_trace(self, payload: dict[str, Any], token: str = "") -> dict[str, Any]:
        """Keep the latest way of a player through a phase and return ways of others that begin close by."""
        player_id = sanitize_player_id(payload.get("player_id"))
        stage = payload.get("stage")
        at = payload.get("at")
        if not player_id or stage not in TRACE_STAGES or not isinstance(at, list) or len(at) != 2:
            raise ValueError("Invalid trace")
        if any(type(v) not in (int, float) or not abs(v) <= MAX_TRACE_FAR for v in at):
            raise ValueError("Invalid 'at'")
        trace = None
        if payload.get("track") is not None:
            trace = sanitize_trace(payload.get("track"), payload.get("calls", []))
            if trace is None:
                raise ValueError("Invalid 'track'")
        with self._lock:
            self._authorize_locked(player_id, token)
            if trace is not None:
                self._db.execute(
                    "INSERT OR REPLACE INTO traces (player_id, stage, x, z, track, calls) VALUES (?, ?, ?, ?, ?, ?)",
                    (player_id, stage, trace[0][0], trace[0][1], json.dumps(trace[0]), json.dumps(trace[1])),
                )
            rows = self._db.execute(
                "SELECT t.player_id, t.track, t.calls, p.profile FROM traces t JOIN players p ON p.player_id = t.player_id"
                " WHERE t.stage = ? AND t.player_id != ? AND p.profile != ''"
                " ORDER BY (t.x - ?) * (t.x - ?) + (t.z - ?) * (t.z - ?) LIMIT ?",
                (stage, player_id, at[0], at[0], at[1], at[1], MAX_TRACES),
            ).fetchall()
        traces = []
        for row in rows:
            profile = json.loads(row[3])
            traces.append({
                "id": row[0], "by": str(profile.get("handle", "@Gloop")),
                "look": (profile.get("dna_bundle") or {}).get(stage) or {},
                "track": json.loads(row[1]), "calls": json.loads(row[2]),
            })
        return {"ok": True, "traces": traces}

    def snapshot(self, stage_filter: str = "", exclude_id: str = "", token: str = "") -> dict[str, Any]:
        clean_stage = _strip_control(stage_filter, 32).lower()
        if clean_stage not in STAGE_ORDER:
            clean_stage = ""
        clean_exclude = sanitize_player_id(exclude_id)
        now = time.time()
        with self._lock:
            # A private server shows its creatures to members only.
            if self.access_code and not self._is_token_known_locked(hash_token(token)):
                raise RequestDenied(HTTPStatus.UNAUTHORIZED, "unknown_token", "Register first")
            self._prune_locked(now)
            players_online = len(self._peers)
            peers = self._format_peers_locked(exclude_id=clean_exclude, stage_filter=clean_stage)
            events = [dict(e) for e in self._events[-MAX_EVENT_RESPONSE:]]
        return {
            "ok": True,
            "players_online": players_online,
            "peers": peers,
            "world_events": events,
        }

    def announce_event(self, payload: dict[str, Any], token: str = "") -> dict[str, Any]:
        player_id = sanitize_player_id(payload.get("player_id"))
        if not player_id:
            raise ValueError("Missing or invalid 'player_id'")
        text = sanitize_text(payload.get("text"))
        if not text:
            raise ValueError("Missing or invalid 'text'")

        now = time.time()
        with self._lock:
            self._authorize_locked(player_id, token)
            self._event_limiter.check(player_id)
            self._prune_locked(now)
            peer = self._peers.get(player_id)
            default_handle = str(peer.get("handle", "@Gloop")) if peer else "@Gloop"
            default_species = str(peer.get("species_name", "Gloopito")) if peer else "Gloopito"
            default_stage = str(peer.get("stage", "cell")) if peer else "cell"

            handle = sanitize_handle(payload.get("handle"), fallback=default_handle)
            species_name = sanitize_name(payload.get("species_name"), fallback=default_species)
            stage = sanitize_allowlist(payload.get("stage"), VALID_STAGES, default_stage)

            if peer is not None:
                peer["stage"] = stage
                peer["last_seen_unix"] = now
                if payload.get("handle"):
                    peer["handle"] = handle
                if payload.get("species_name"):
                    peer["species_name"] = species_name

            event = self._append_event_locked(
                player_id=player_id,
                handle=handle,
                species_name=species_name,
                stage=stage,
                text=text,
                now=now,
            )

        return {"ok": True, "event": event}


class GloopWorldHTTPServer(ThreadingHTTPServer):
    allow_reuse_address = True
    daemon_threads = True

    def __init__(
        self,
        server_address: tuple[str, int],
        store: WorldStore,
        trust_proxy: bool = False,
        ip_rate: tuple[float, float] = IP_RATE,
    ) -> None:
        self.store = store
        self.trust_proxy = trust_proxy
        self.ip_limiter = RateLimiter(*ip_rate)
        self._slots = threading.BoundedSemaphore(MAX_CONCURRENT_REQUESTS)
        super().__init__(server_address, GloopWorldRequestHandler)

    def process_request(self, request: Any, client_address: Any) -> None:
        # Every request has its own thread, so their number needs an end.
        if not self._slots.acquire(blocking=False):
            self.shutdown_request(request)
            return
        try:
            super().process_request(request, client_address)
        except Exception:
            self._slots.release()
            raise

    def process_request_thread(self, request: Any, client_address: Any) -> None:
        try:
            super().process_request_thread(request, client_address)
        finally:
            self._slots.release()

    def server_close(self) -> None:
        super().server_close()
        self.store.close()


class GloopWorldRequestHandler(BaseHTTPRequestHandler):
    server: GloopWorldHTTPServer
    timeout: float = 5.0
    MAX_PATH_LEN: int = 512

    def log_message(self, format: str, *args: Any) -> None:  # noqa: A002
        return

    def _client_ip(self) -> str:
        raw = str(self.client_address[0])
        if self.server.trust_proxy:
            # Our proxy appends the address it saw; everything left of it comes from the client.
            forwarded = ",".join(self.headers.get_all("X-Forwarded-For") or [])
            raw = forwarded.split(",")[-1].strip() or raw
        try:
            address = ipaddress.ip_address(raw)
        except ValueError:
            return str(self.client_address[0])
        if address.version == 6:
            # One household usually owns a whole /64.
            return str(ipaddress.ip_network((address, 64), strict=False))
        return str(address)

    def _answer(self, action: Callable[[], dict[str, Any]]) -> None:
        """Run a store action and translate its errors into answers."""
        try:
            result = action()
        except ValueError as exc:
            self._send_json(HTTPStatus.BAD_REQUEST, {"ok": False, "error": str(exc)})
        except RequestDenied as exc:
            self._send_json(exc.status, {"ok": False, "error": str(exc), "code": exc.code})
        except RateLimited as exc:
            self._send_json(
                HTTPStatus.TOO_MANY_REQUESTS,
                {"ok": False, "error": str(exc), "code": "rate_limited"},
                retry_after=max(1, min(3600, math.ceil(exc.retry_after))),
            )
        except sqlite3.Error as exc:
            print(f"Storage error: {exc}", file=sys.stderr, flush=True)
            self._send_json(HTTPStatus.SERVICE_UNAVAILABLE, {"ok": False, "error": "Storage unavailable"})
        else:
            self._send_json(HTTPStatus.OK, result)

    def _send_json(self, status: int, body: dict[str, Any], retry_after: int = 0) -> None:
        encoded = json.dumps(body, allow_nan=False, ensure_ascii=False).encode("utf-8")
        try:
            self.send_response(status)
            self.send_header("Content-Type", "application/json; charset=utf-8")
            self.send_header("Content-Length", str(len(encoded)))
            self.send_header("Cache-Control", "no-store")
            self.send_header("X-Content-Type-Options", "nosniff")
            if retry_after > 0:
                self.send_header("Retry-After", str(retry_after))
            self.end_headers()
            self.wfile.write(encoded)
        except (BrokenPipeError, ConnectionResetError, TimeoutError, OSError):
            pass

    def _read_json_body(self) -> tuple[dict[str, Any] | None, int, str]:
        raw_len = self.headers.get("Content-Length")
        if raw_len is None:
            return None, HTTPStatus.BAD_REQUEST, "Missing Content-Length header"
        try:
            content_length = int(raw_len.strip())
        except ValueError:
            return None, HTTPStatus.BAD_REQUEST, "Invalid Content-Length header"
        if content_length < 0:
            return None, HTTPStatus.BAD_REQUEST, "Negative Content-Length"
        if content_length > MAX_BODY_BYTES:
            return None, HTTPStatus.REQUEST_ENTITY_TOO_LARGE, f"Payload exceeds {MAX_BODY_BYTES} bytes"
        if content_length == 0:
            return None, HTTPStatus.BAD_REQUEST, "Empty request body"
        try:
            raw_body = self.rfile.read(content_length)
        except (BrokenPipeError, ConnectionResetError, TimeoutError, OSError):
            return None, HTTPStatus.REQUEST_TIMEOUT, "Timed out or connection closed while reading body"
        if len(raw_body) > MAX_BODY_BYTES:
            return None, HTTPStatus.REQUEST_ENTITY_TOO_LARGE, f"Payload exceeds {MAX_BODY_BYTES} bytes"
        try:
            parsed = parse_json_object(raw_body)
        except (UnicodeDecodeError, ValueError, RecursionError) as exc:
            return None, HTTPStatus.BAD_REQUEST, f"Invalid JSON: {exc}"
        return parsed, HTTPStatus.OK, ""

    def _token(self) -> str:
        return (self.headers.get("X-Gloop-Token") or "").strip()

    def do_GET(self) -> None:  # noqa: N802
        if len(self.path) > self.MAX_PATH_LEN:
            self._send_json(HTTPStatus.REQUEST_URI_TOO_LONG, {"ok": False, "error": "URI too long"})
            return
        parsed = urlparse(self.path)
        route = parsed.path.rstrip("/") or "/"
        store = self.server.store
        if route == "/v1/health":
            self._answer(store.health)
            return
        if route == "/v1/world/snapshot":
            qs = parse_qs(parsed.query, keep_blank_values=False)
            stage = qs.get("stage", [""])[0][:32]
            exclude = qs.get("exclude", [""])[0][:64]

            def snapshot() -> dict[str, Any]:
                self.server.ip_limiter.check(self._client_ip())
                return store.snapshot(stage_filter=stage, exclude_id=exclude, token=self._token())

            self._answer(snapshot)
            return
        self._send_json(HTTPStatus.NOT_FOUND, {"ok": False, "error": "Not found"})

    def do_POST(self) -> None:  # noqa: N802
        if len(self.path) > self.MAX_PATH_LEN:
            self._send_json(HTTPStatus.REQUEST_URI_TOO_LONG, {"ok": False, "error": "URI too long"})
            return
        parsed = urlparse(self.path)
        route = parsed.path.rstrip("/") or "/"
        if route not in ("/v1/presence/sync", "/v1/events/announce", "/v1/trace/sync", "/v1/encounters", "/v1/register", "/v1/forget", "/v1/raid/sync", "/v1/raid/report", "/v1/raid/visit", "/v1/duel/report", "/v1/duel/list", "/v1/dance/report", "/v1/dance/list", "/v1/swim/sync", "/v1/swim/news", "/v1/town/sync", "/v1/town/report", "/v1/home/sync", "/v1/home/gift", "/v1/bond", "/v1/crate"):
            self._send_json(HTTPStatus.NOT_FOUND, {"ok": False, "error": "Not found"})
            return

        payload, status, error = self._read_json_body()
        if payload is None:
            self._send_json(status, {"ok": False, "error": error})
            return

        def handle() -> dict[str, Any]:
            store = self.server.store
            client_ip = self._client_ip()
            token = self._token()
            # Checked after reading the body, otherwise closing the socket may swallow the answer.
            self.server.ip_limiter.check(client_ip)
            if route == "/v1/register":
                return store.register(payload, client_ip)
            if route == "/v1/presence/sync":
                return store.sync_presence(payload, token)
            if route == "/v1/trace/sync":
                return store.sync_trace(payload, token)
            if route == "/v1/encounters":
                return store.report_encounter(payload, token)
            if route == "/v1/forget":
                return store.forget(payload, token)
            if route == "/v1/raid/sync":
                return store.raid_sync(payload, token)
            if route == "/v1/raid/report":
                return store.report_raid(payload, token)
            if route == "/v1/raid/visit":
                return store.report_visit(payload, token)
            if route == "/v1/duel/report":
                return store.report_duel(payload, token)
            if route == "/v1/duel/list":
                return store.list_duels(payload, token)
            if route == "/v1/dance/report":
                return store.report_dance(payload, token)
            if route == "/v1/dance/list":
                return store.list_dances(payload, token)
            if route == "/v1/swim/sync":
                return store.sync_swim(payload, token)
            if route == "/v1/town/sync":
                return store.sync_town(payload, token)
            if route == "/v1/town/report":
                return store.report_town(payload, token)
            if route == "/v1/home/sync":
                return store.sync_home(payload, token)
            if route == "/v1/home/gift":
                return store.report_gift(payload, token)
            if route == "/v1/crate":
                return store.crate(payload, token)
            if route == "/v1/bond":
                return store.bond(payload, token)
            if route == "/v1/swim/news":
                return store.swim_news(payload, token)
            return store.announce_event(payload, token)

        self._answer(handle)

    def _send_method_not_allowed(self) -> None:
        encoded = json.dumps({"ok": False, "error": "Method not allowed"}, ensure_ascii=False).encode("utf-8")
        try:
            self.send_response(HTTPStatus.METHOD_NOT_ALLOWED)
            self.send_header("Allow", "GET, POST")
            self.send_header("Content-Type", "application/json; charset=utf-8")
            self.send_header("Content-Length", str(len(encoded)))
            self.send_header("Cache-Control", "no-store")
            self.send_header("X-Content-Type-Options", "nosniff")
            self.end_headers()
            self.wfile.write(encoded)
        except (BrokenPipeError, ConnectionResetError, TimeoutError, OSError):
            pass

    def do_PUT(self) -> None:  # noqa: N802
        self._send_method_not_allowed()

    def do_DELETE(self) -> None:  # noqa: N802
        self._send_method_not_allowed()

    def do_PATCH(self) -> None:  # noqa: N802
        self._send_method_not_allowed()

    def do_OPTIONS(self) -> None:  # noqa: N802
        self._send_method_not_allowed()


def create_server(
    host: str,
    port: int,
    seed_demo: bool = False,
    db_path: str = "",
    trust_proxy: bool = False,
    ip_rate: tuple[float, float] = IP_RATE,
    player_rate: tuple[float, float] = PLAYER_RATE,
    register_rate: tuple[float, float] = REGISTER_RATE,
    access_code: str = "",
) -> ThreadingHTTPServer:
    store = WorldStore(
        seed_demo=seed_demo,
        db_path=db_path,
        player_rate=player_rate,
        register_rate=register_rate,
        access_code=access_code,
    )
    return GloopWorldHTTPServer((host, port), store, trust_proxy=trust_proxy, ip_rate=ip_rate)


def main() -> int:
    parser = argparse.ArgumentParser(description="Gloop shared-world multiplayer server")
    parser.add_argument("--host", default=os.environ.get("GLOOP_WORLD_HOST", "0.0.0.0"), help="Bind host")
    parser.add_argument(
        "--port",
        type=int,
        default=int(os.environ.get("GLOOP_WORLD_PORT", "8787")),
        help="Bind port",
    )
    parser.add_argument(
        "--db",
        default=os.environ.get("GLOOP_WORLD_DB", ""),
        help="SQLite file for creatures and encounters (default: memory only)",
    )
    parser.add_argument(
        "--seed-demo",
        action="store_true",
        help="Seed 4 persistent virtual players (@Kora, @Milo, @Zara, @Lukas)",
    )
    args = parser.parse_args()
    trust_proxy = os.environ.get("GLOOP_TRUST_PROXY", "") == "1"
    # Only from the environment: arguments show up in process lists.
    access_code = os.environ.get("GLOOP_ACCESS_CODE", "").strip()

    try:
        server = create_server(
            args.host,
            args.port,
            seed_demo=args.seed_demo,
            db_path=args.db,
            trust_proxy=trust_proxy,
            access_code=access_code,
        )
    except sqlite3.Error as exc:
        print(f"Cannot open database {args.db!r}: {exc}. Is the directory writable?", file=sys.stderr, flush=True)
        return 1

    def stop(_signum: int, _frame: Any) -> None:
        # shutdown() waits for serve_forever(), which runs in this very thread.
        threading.Thread(target=server.shutdown, daemon=True).start()

    signal.signal(signal.SIGTERM, stop)
    signal.signal(signal.SIGINT, stop)

    host, port = server.server_address[:2]
    print(
        f"Gloop world server listening on http://{host}:{port}"
        f" (seed_demo={args.seed_demo}, db={args.db or 'memory'}, trust_proxy={trust_proxy}, private={bool(access_code)})",
        flush=True,
    )
    try:
        server.serve_forever()
    finally:
        server.server_close()
    print("Gloop world server stopped", flush=True)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
