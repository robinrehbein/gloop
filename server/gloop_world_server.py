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
import signal
import sqlite3
import sys
import threading
import time
from typing import Any
import uuid
from urllib.parse import parse_qs, urlparse

PEER_TTL_SEC: int = 300
MAX_BODY_BYTES: int = 65536
MAX_EVENTS: int = 40
MAX_EVENT_RESPONSE: int = 20
MAX_PEERS: int = 256
WORLD_VERSION: int = 1

# Stored creatures: the least recently seen go first.
MAX_STORED_PLAYERS: int = 5000
MAX_STORED_AGE_SEC: int = 90 * 86400
PRUNE_INTERVAL_SEC: int = 3600
# The client rejects answers above 512 KiB, so the peer list stays well below.
MAX_PEER_RESPONSE: int = 40
MAX_PEER_BYTES: int = 380_000

DAY_SEC: int = 86400
ENCOUNTER_DNA: dict[str, int] = {"befriended": 10, "defeated": 3, "visited": 2, "gift": 10}
MAX_GIFT_DNA: int = 25
MAX_DNA_PER_DAY: int = 120
MAX_DNA_PER_INBOX: int = 300
MAX_PENDING_ENCOUNTERS: int = 200
MAX_SENT_PER_DAY: int = 100
MAX_INBOX_HANDLES: int = 5

# Requests per second and burst. One player sends about 6 live poses per second.
IP_RATE: tuple[float, float] = (120.0, 300.0)
PLAYER_RATE: tuple[float, float] = (15.0, 60.0)
NEW_PLAYER_RATE: tuple[float, float] = (60.0 / 3600.0, 60.0)
MAX_RATE_BUCKETS: int = 10_000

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
_TOKEN_RE = re.compile(r"^[A-Za-z0-9_-]{32,128}$")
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


LIVE_TTL_SEC = 6.0
MAX_LIVE_RESPONSE = 12


class AuthError(Exception):
    """The player ID belongs to someone else, or the token is missing."""


class RateLimited(Exception):
    """Too many requests."""


class RateLimiter:
    """Token buckets per key with a bounded table."""

    def __init__(self, rate: float, burst: float) -> None:
        self._rate = rate
        self._burst = burst
        self._lock = threading.Lock()
        self._buckets: dict[str, tuple[float, float]] = {}

    def allow(self, key: str) -> bool:
        now = time.monotonic()
        with self._lock:
            level, seen = self._buckets.pop(key, (self._burst, now))
            level = min(self._burst, level + (now - seen) * self._rate)
            allowed = level >= 1.0
            # Re-inserting keeps the table ordered by last use.
            self._buckets[key] = (level - 1.0 if allowed else level, now)
            if len(self._buckets) > MAX_RATE_BUCKETS:
                self._buckets.pop(next(iter(self._buckets)))
            return allowed


def hash_token(token: str) -> str:
    """Return the hash of a client token, or an empty string if none was sent."""
    if not token:
        return ""
    if not _TOKEN_RE.match(token):
        raise ValueError("Malformed token")
    return hashlib.sha256(token.encode("ascii")).hexdigest()


_SCHEMA = """
CREATE TABLE IF NOT EXISTS meta (key TEXT PRIMARY KEY, value TEXT NOT NULL);
CREATE TABLE IF NOT EXISTS players (
    player_id TEXT PRIMARY KEY,
    token_hash TEXT NOT NULL DEFAULT '',
    profile TEXT NOT NULL,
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
"""


class WorldStore:
    """Thread-safe store: online peers and events in memory, creatures and encounters in SQLite."""

    def __init__(
        self,
        seed_demo: bool = False,
        db_path: str = "",
        player_rate: tuple[float, float] = PLAYER_RATE,
        new_player_rate: tuple[float, float] = NEW_PLAYER_RATE,
    ) -> None:
        self._lock = threading.Lock()
        self._player_limiter = RateLimiter(*player_rate)
        self._new_player_limiter = RateLimiter(*new_player_rate)
        # Every access happens under the lock, so one connection serves all threads.
        self._db = sqlite3.connect(db_path or ":memory:", check_same_thread=False, isolation_level=None)
        self._db.execute("PRAGMA journal_mode=WAL")
        self._db.execute("PRAGMA synchronous=NORMAL")
        self._db.executescript(_SCHEMA)
        self._db.execute("INSERT OR IGNORE INTO meta VALUES ('world_id', ?)", (uuid.uuid4().hex,))
        self._world_id: str = self._db.execute("SELECT value FROM meta WHERE key = 'world_id'").fetchone()[0]
        self._next_prune: float = 0.0
        self._peers: dict[str, dict[str, Any]] = {}
        self._events: list[dict[str, Any]] = []
        # Clients skip event IDs they know, so a restarted server must not reuse them.
        self._next_event_id: int = int(time.time())
        self._live: dict[str, dict[str, Any]] = {}
        self._prune_db_locked(time.time())
        if seed_demo:
            self._seed_demo_data()

    def close(self) -> None:
        with self._lock:
            self._db.close()

    def _prune_db_locked(self, now: float) -> None:
        self._next_prune = now + PRUNE_INTERVAL_SEC
        cutoff = now - MAX_STORED_AGE_SEC
        self._db.execute("DELETE FROM players WHERE last_seen < ?", (cutoff,))
        self._db.execute(
            "DELETE FROM players WHERE player_id IN"
            " (SELECT player_id FROM players ORDER BY last_seen DESC LIMIT -1 OFFSET ?)",
            (MAX_STORED_PLAYERS,),
        )
        # Delivered encounters stay for a day, because the daily limits count them.
        self._db.execute(
            "DELETE FROM encounters WHERE created < ? OR (delivered = 1 AND created < ?)"
            " OR recipient NOT IN (SELECT player_id FROM players)",
            (cutoff, now - DAY_SEC),
        )

    def _authorize_locked(self, player_id: str, token_hash: str) -> tuple[bool, bool]:
        """Check the token of a player and return (is stored, is bound to a token)."""
        if player_id.startswith("demo_"):
            raise AuthError("Reserved player ID")
        row = self._db.execute("SELECT token_hash FROM players WHERE player_id = ?", (player_id,)).fetchone()
        bound = row is not None and bool(row[0])
        if bound and not hmac.compare_digest(row[0], token_hash):
            raise AuthError("Player ID is bound to another token")
        # Counted only now, so nobody can use up the limit of someone else.
        if not self._player_limiter.allow(player_id):
            raise RateLimited()
        return row is not None, bound

    def _stored_profile_locked(self, player_id: str) -> dict[str, Any] | None:
        row = self._db.execute("SELECT profile, last_seen FROM players WHERE player_id = ?", (player_id,)).fetchone()
        if row is None:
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
            "SELECT player_id FROM players ORDER BY last_seen DESC LIMIT ?",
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
        token_hash = hash_token(token)
        dna = ENCOUNTER_DNA[kind]
        if kind == "gift":
            dna = _safe_int(payload.get("dna"), dna, 1, MAX_GIFT_DNA)

        now = time.time()
        day_ago = now - DAY_SEC
        with self._lock:
            _, bound = self._authorize_locked(sender, token_hash)
            if not bound:
                raise AuthError("Sync presence with a token first")
            row = self._db.execute("SELECT token_hash FROM players WHERE player_id = ?", (recipient,)).fetchone()
            # Demo players and old clients without a token have no inbox.
            if row is None or not row[0]:
                return {"ok": True, "counted": False}
            if hmac.compare_digest(row[0], token_hash):
                raise ValueError("Encounters with yourself do not count")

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

    def health(self) -> dict[str, Any]:
        now = time.time()
        with self._lock:
            self._prune_locked(now)
            players_online = len(self._peers)
            players_known = int(self._db.execute("SELECT COUNT(*) FROM players").fetchone()[0])
        return {
            "ok": True,
            "players_online": players_online,
            "players_known": players_known,
            "world_version": WORLD_VERSION,
            "server_time": int(now),
        }

    def sync_presence(self, payload: dict[str, Any], token: str = "", client_ip: str = "") -> dict[str, Any]:
        """Store the creature of a player and return the others, plus what is in the inbox.

        With "observe" nothing is stored: a client whose savegame is not loaded yet only has a default creature.
        """
        player_id = sanitize_player_id(payload.get("player_id"))
        if not player_id:
            raise ValueError("Missing or invalid 'player_id'")
        token_hash = hash_token(token)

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
            stored, bound = self._authorize_locked(player_id, token_hash)
            self._prune_locked(now)
            if now >= self._next_prune:
                self._prune_db_locked(now)
            if payload.get("observe") is True:
                if stored:
                    self._revive_locked(player_id, now)
                    self._db.execute("UPDATE players SET last_seen = ? WHERE player_id = ?", (now, player_id))
            else:
                if not stored and not self._new_player_limiter.allow(client_ip):
                    raise RateLimited()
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
                    "INSERT INTO players (player_id, token_hash, profile, last_seen) VALUES (?, ?, ?, ?)"
                    " ON CONFLICT (player_id) DO UPDATE SET"
                    " token_hash = excluded.token_hash, profile = excluded.profile, last_seen = excluded.last_seen",
                    (player_id, token_hash, json.dumps(profile, ensure_ascii=False), now),
                )
                if not stored:
                    bound = bool(token_hash)
                    known = int(self._db.execute("SELECT COUNT(*) FROM players").fetchone()[0])
                    if known > MAX_STORED_PLAYERS:
                        self._prune_db_locked(now)
                self._evict_if_full_locked(player_id)
                self._peers[player_id] = {**profile, "is_demo": False, "last_seen_unix": now}
            inbox = self._inbox_locked(player_id, payload) if (stored and bound) else {}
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

    def sync_live(self, payload: dict[str, Any], token: str = "") -> dict[str, Any]:
        """Store one player's live pose and return the other poses of that stage."""
        player_id = sanitize_player_id(payload.get("player_id"))
        if not player_id:
            raise ValueError("Missing or invalid 'player_id'")
        token_hash = hash_token(token)
        now = time.time()
        stage = sanitize_allowlist(payload.get("stage"), VALID_STAGES, "cell")
        pose = {
            "player_id": player_id,
            "stage": stage,
            "room": _strip_control(payload.get("room"), 48),
            "pos": _safe_vec3(payload.get("pos"), (0.0, 0.0, 0.0), -500.0, 500.0),
            "yaw": _safe_float(payload.get("yaw"), 0.0, -7.0, 7.0),
            "emote": _strip_control(payload.get("emote"), 16),
            "emote_seq": _safe_int(payload.get("emote_seq"), 0, 0, 1_000_000),
            "seen": now,
        }
        with self._lock:
            self._authorize_locked(player_id, token_hash)
            # Only players known through presence sync may appear live.
            if not self._revive_locked(player_id, now):
                raise ValueError("Unknown player, sync presence first")
            self._live[player_id] = pose
            for pid in [p for p, v in self._live.items() if now - v["seen"] > LIVE_TTL_SEC or p not in self._peers]:
                self._live.pop(pid)
            players = [
                {**{k: v for k, v in other.items() if k != "seen"}, "handle": self._peers[pid]["handle"]}
                for pid, other in self._live.items()
                if pid != player_id and other["stage"] == stage and other["room"] == pose["room"]
            ]
        return {"ok": True, "players": players[:MAX_LIVE_RESPONSE]}

    def snapshot(self, stage_filter: str = "", exclude_id: str = "") -> dict[str, Any]:
        clean_stage = _strip_control(stage_filter, 32).lower()
        if clean_stage not in STAGE_ORDER:
            clean_stage = ""
        clean_exclude = sanitize_player_id(exclude_id)
        now = time.time()
        with self._lock:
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
        token_hash = hash_token(token)

        now = time.time()
        with self._lock:
            self._authorize_locked(player_id, token_hash)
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
        super().__init__(server_address, GloopWorldRequestHandler)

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

    def _send_rate_limited(self) -> None:
        self._send_json(HTTPStatus.TOO_MANY_REQUESTS, {"ok": False, "error": "Too many requests"})

    def _send_json(self, status: int, body: dict[str, Any]) -> None:
        encoded = json.dumps(body, allow_nan=False, ensure_ascii=False).encode("utf-8")
        try:
            self.send_response(status)
            self.send_header("Content-Type", "application/json; charset=utf-8")
            self.send_header("Content-Length", str(len(encoded)))
            self.send_header("Cache-Control", "no-store")
            self.send_header("X-Content-Type-Options", "nosniff")
            if status == HTTPStatus.TOO_MANY_REQUESTS:
                self.send_header("Retry-After", "5")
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

    def _send_storage_error(self, exc: sqlite3.Error) -> None:
        print(f"Storage error: {exc}", file=sys.stderr, flush=True)
        self._send_json(HTTPStatus.SERVICE_UNAVAILABLE, {"ok": False, "error": "Storage unavailable"})

    def do_GET(self) -> None:  # noqa: N802
        if len(self.path) > self.MAX_PATH_LEN:
            self._send_json(HTTPStatus.REQUEST_URI_TOO_LONG, {"ok": False, "error": "URI too long"})
            return
        if not self.server.ip_limiter.allow(self._client_ip()):
            self._send_rate_limited()
            return
        parsed = urlparse(self.path)
        route = parsed.path.rstrip("/") or "/"
        if route == "/v1/health":
            try:
                self._send_json(HTTPStatus.OK, self.server.store.health())
            except sqlite3.Error as exc:
                self._send_storage_error(exc)
            return
        if route == "/v1/world/snapshot":
            qs = parse_qs(parsed.query, keep_blank_values=False)
            stage = qs.get("stage", [""])[0][:32]
            exclude = qs.get("exclude", [""])[0][:64]
            try:
                self._send_json(HTTPStatus.OK, self.server.store.snapshot(stage_filter=stage, exclude_id=exclude))
            except sqlite3.Error as exc:
                self._send_storage_error(exc)
            return
        self._send_json(HTTPStatus.NOT_FOUND, {"ok": False, "error": "Not found"})

    def do_POST(self) -> None:  # noqa: N802
        if len(self.path) > self.MAX_PATH_LEN:
            self._send_json(HTTPStatus.REQUEST_URI_TOO_LONG, {"ok": False, "error": "URI too long"})
            return
        parsed = urlparse(self.path)
        route = parsed.path.rstrip("/") or "/"
        if route not in ("/v1/presence/sync", "/v1/events/announce", "/v1/live", "/v1/encounters"):
            self._send_json(HTTPStatus.NOT_FOUND, {"ok": False, "error": "Not found"})
            return

        payload, status, error = self._read_json_body()
        if payload is None:
            self._send_json(status, {"ok": False, "error": error})
            return
        # Checked after reading the body, otherwise closing the socket may swallow the answer.
        client_ip = self._client_ip()
        if not self.server.ip_limiter.allow(client_ip):
            self._send_rate_limited()
            return

        token = (self.headers.get("X-Gloop-Token") or "").strip()
        store = self.server.store
        try:
            if route == "/v1/presence/sync":
                result = store.sync_presence(payload, token, client_ip)
            elif route == "/v1/live":
                result = store.sync_live(payload, token)
            elif route == "/v1/encounters":
                result = store.report_encounter(payload, token)
            else:
                result = store.announce_event(payload, token)
        except ValueError as exc:
            self._send_json(HTTPStatus.BAD_REQUEST, {"ok": False, "error": str(exc)})
            return
        except AuthError as exc:
            self._send_json(HTTPStatus.FORBIDDEN, {"ok": False, "error": str(exc), "code": "token_mismatch"})
            return
        except RateLimited:
            self._send_rate_limited()
            return
        except sqlite3.Error as exc:
            self._send_storage_error(exc)
            return

        self._send_json(HTTPStatus.OK, result)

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
    new_player_rate: tuple[float, float] = NEW_PLAYER_RATE,
) -> ThreadingHTTPServer:
    store = WorldStore(
        seed_demo=seed_demo, db_path=db_path, player_rate=player_rate, new_player_rate=new_player_rate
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

    try:
        server = create_server(
            args.host, args.port, seed_demo=args.seed_demo, db_path=args.db, trust_proxy=trust_proxy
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
        f" (seed_demo={args.seed_demo}, db={args.db or 'memory'}, trust_proxy={trust_proxy})",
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
