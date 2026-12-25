#!/usr/bin/env python3
"""Lightweight shared-world multiplayer server for Gloop (pure Python 3 stdlib)."""

from __future__ import annotations

import argparse
from http import HTTPStatus
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import math
import os
import re
import threading
import time
from typing import Any
from urllib.parse import parse_qs, urlparse

PEER_TTL_SEC: int = 300
MAX_BODY_BYTES: int = 65536
MAX_EVENTS: int = 40
MAX_EVENT_RESPONSE: int = 20
MAX_PEERS: int = 256
WORLD_VERSION: int = 1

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

_CONTROL_CHAR_RE = re.compile(r"[\x00-\x1f\x7f]")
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


class WorldStore:
    """Thread-safe in-memory store for online peers and world events."""

    def __init__(self, seed_demo: bool = False) -> None:
        self._lock = threading.Lock()
        self._peers: dict[str, dict[str, Any]] = {}
        self._events: list[dict[str, Any]] = []
        self._next_event_id: int = 1
        self._live: dict[str, dict[str, Any]] = {}
        if seed_demo:
            self._seed_demo_data()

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
        peers = [dict(p) for pid, p in self._peers.items() if pid != exclude_id]
        if stage_filter in STAGE_ORDER:
            target_rank = STAGE_ORDER[stage_filter]

            def sort_key(peer: dict[str, Any]) -> tuple[int, int, float, str]:
                peer_rank = STAGE_ORDER.get(str(peer.get("stage", "")), 0)
                bucket = 0 if peer_rank >= target_rank else 1
                dist = abs(peer_rank - target_rank)
                return (bucket, dist, -float(peer.get("last_seen_unix", 0.0)), str(peer.get("player_id", "")))

            peers.sort(key=sort_key)
        else:
            peers.sort(key=lambda p: (-float(p.get("last_seen_unix", 0.0)), str(p.get("player_id", ""))))
        return peers

    def health(self) -> dict[str, Any]:
        now = time.time()
        with self._lock:
            self._prune_locked(now)
            players_online = len(self._peers)
        return {
            "ok": True,
            "players_online": players_online,
            "world_version": WORLD_VERSION,
            "server_time": int(now),
        }

    def sync_presence(self, payload: dict[str, Any]) -> dict[str, Any]:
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
            self._prune_locked(now)
            self._evict_if_full_locked(player_id)
            existing = self._peers.get(player_id)
            is_demo = bool(existing.get("is_demo")) if existing else False
            self._peers[player_id] = {
                "player_id": player_id,
                "handle": handle,
                "species_name": species_name,
                "planet_name": planet_name,
                "stage": stage,
                "trait": trait,
                "diet": diet,
                "city_style": city_style,
                "dna_bundle": dna_bundle,
                "is_demo": is_demo,
                "last_seen_unix": now,
            }
            players_online = len(self._peers)
            peers = self._format_peers_locked(exclude_id=player_id)
            events = [dict(e) for e in self._events[-MAX_EVENT_RESPONSE:]]

        return {
            "ok": True,
            "players_online": players_online,
            "peers": peers,
            "world_events": events,
        }

    def sync_live(self, payload: dict[str, Any]) -> dict[str, Any]:
        """Store one player's live pose and return the other poses of that stage."""
        player_id = sanitize_player_id(payload.get("player_id"))
        if not player_id:
            raise ValueError("Missing or invalid 'player_id'")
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
            # Only players known through presence sync may appear live.
            if player_id not in self._peers:
                raise ValueError("Unknown player, sync presence first")
            self._peers[player_id]["last_seen_unix"] = now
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

    def announce_event(self, payload: dict[str, Any]) -> dict[str, Any]:
        player_id = sanitize_player_id(payload.get("player_id"))
        if not player_id:
            raise ValueError("Missing or invalid 'player_id'")
        text = sanitize_text(payload.get("text"))
        if not text:
            raise ValueError("Missing or invalid 'text'")

        now = time.time()
        with self._lock:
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

    def __init__(self, server_address: tuple[str, int], store: WorldStore) -> None:
        self.store = store
        super().__init__(server_address, GloopWorldRequestHandler)


class GloopWorldRequestHandler(BaseHTTPRequestHandler):
    server: GloopWorldHTTPServer
    timeout: float = 5.0
    MAX_PATH_LEN: int = 512

    def log_message(self, format: str, *args: Any) -> None:  # noqa: A002
        return

    def _send_json(self, status: int, body: dict[str, Any]) -> None:
        encoded = json.dumps(body, allow_nan=False, ensure_ascii=False).encode("utf-8")
        try:
            self.send_response(status)
            self.send_header("Content-Type", "application/json; charset=utf-8")
            self.send_header("Content-Length", str(len(encoded)))
            self.send_header("Cache-Control", "no-store")
            self.send_header("X-Content-Type-Options", "nosniff")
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
        except (UnicodeDecodeError, ValueError) as exc:
            return None, HTTPStatus.BAD_REQUEST, f"Invalid JSON: {exc}"
        return parsed, HTTPStatus.OK, ""

    def do_GET(self) -> None:  # noqa: N802
        if len(self.path) > self.MAX_PATH_LEN:
            self._send_json(HTTPStatus.REQUEST_URI_TOO_LONG, {"ok": False, "error": "URI too long"})
            return
        parsed = urlparse(self.path)
        route = parsed.path.rstrip("/") or "/"
        if route == "/v1/health":
            self._send_json(HTTPStatus.OK, self.server.store.health())
            return
        if route == "/v1/world/snapshot":
            qs = parse_qs(parsed.query, keep_blank_values=False)
            stage = qs.get("stage", [""])[0][:32]
            exclude = qs.get("exclude", [""])[0][:64]
            self._send_json(HTTPStatus.OK, self.server.store.snapshot(stage_filter=stage, exclude_id=exclude))
            return
        self._send_json(HTTPStatus.NOT_FOUND, {"ok": False, "error": "Not found"})

    def do_POST(self) -> None:  # noqa: N802
        if len(self.path) > self.MAX_PATH_LEN:
            self._send_json(HTTPStatus.REQUEST_URI_TOO_LONG, {"ok": False, "error": "URI too long"})
            return
        parsed = urlparse(self.path)
        route = parsed.path.rstrip("/") or "/"
        if route not in ("/v1/presence/sync", "/v1/events/announce", "/v1/live"):
            self._send_json(HTTPStatus.NOT_FOUND, {"ok": False, "error": "Not found"})
            return

        payload, status, error = self._read_json_body()
        if payload is None:
            self._send_json(status, {"ok": False, "error": error})
            return

        try:
            if route == "/v1/presence/sync":
                result = self.server.store.sync_presence(payload)
            elif route == "/v1/live":
                result = self.server.store.sync_live(payload)
            else:
                result = self.server.store.announce_event(payload)
        except ValueError as exc:
            self._send_json(HTTPStatus.BAD_REQUEST, {"ok": False, "error": str(exc)})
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


def create_server(host: str, port: int, seed_demo: bool = False) -> ThreadingHTTPServer:
    store = WorldStore(seed_demo=seed_demo)
    return GloopWorldHTTPServer((host, port), store)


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
        "--seed-demo",
        action="store_true",
        help="Seed 4 persistent virtual players (@Kora, @Milo, @Zara, @Lukas)",
    )
    args = parser.parse_args()

    server = create_server(args.host, args.port, seed_demo=args.seed_demo)
    host, port = server.server_address[:2]
    print(f"Gloop world server listening on http://{host}:{port} (seed_demo={args.seed_demo})", flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        server.server_close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
