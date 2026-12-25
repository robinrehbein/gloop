#!/usr/bin/env python3
"""Unit tests for Gloop shared-world multiplayer server."""

from __future__ import annotations

import json
import os
import sys
import threading
import unittest
from typing import Any
from urllib.error import HTTPError
from urllib.request import Request, urlopen

SERVER_DIR = os.path.dirname(os.path.abspath(__file__))
if SERVER_DIR not in sys.path:
    sys.path.insert(0, SERVER_DIR)

import gloop_world_server as gws  # noqa: E402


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

    def _post_raw(self, path: str, body: bytes) -> tuple[int, dict[str, Any]]:
        req = Request(
            self.base_url + path,
            data=body,
            headers={"Content-Type": "application/json"},
            method="POST",
        )
        try:
            with urlopen(req, timeout=5.0) as resp:
                return resp.status, json.loads(resp.read().decode("utf-8"))
        except HTTPError as err:
            return err.code, json.loads(err.read().decode("utf-8"))

    def _post_json(self, path: str, payload: Any) -> tuple[int, dict[str, Any]]:
        return self._post_raw(path, json.dumps(payload).encode("utf-8"))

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

    def test_live_pose_is_shared_within_a_stage(self) -> None:
        for pid in ("live_a", "live_b", "live_c"):
            self._post_json("/v1/presence/sync", {"player_id": pid, "handle": "@" + pid, "stage": "creature"})
        self._post_json("/v1/live", {"player_id": "live_c", "stage": "cell", "pos": [0, 0, 0]})
        self._post_json(
            "/v1/live",
            {"player_id": "live_a", "stage": "creature", "pos": [3.5, 1, -2], "yaw": 0.5, "emote": "Tanz", "emote_seq": 1},
        )
        status, body = self._post_json("/v1/live", {"player_id": "live_b", "stage": "creature", "pos": [0, 0, 0]})
        self.assertEqual(status, 200)
        self.assertEqual([p["player_id"] for p in body["players"]], ["live_a"])
        self.assertEqual(body["players"][0]["pos"], [3.5, 1.0, -2.0])
        self.assertEqual(body["players"][0]["emote"], "Tanz")

    def test_live_pose_is_separated_by_room(self) -> None:
        for pid in ("room_a", "room_b"):
            self._post_json("/v1/presence/sync", {"player_id": pid, "handle": "@" + pid, "stage": "space"})
        self._post_json("/v1/live", {"player_id": "room_a", "stage": "space", "room": "1:sol", "pos": [0, 0, 0]})
        _, other = self._post_json("/v1/live", {"player_id": "room_b", "stage": "space", "room": "1:vega", "pos": [0, 0, 0]})
        self.assertEqual(other["players"], [])
        _, same = self._post_json("/v1/live", {"player_id": "room_b", "stage": "space", "room": "1:sol", "pos": [0, 0, 0]})
        self.assertEqual([p["player_id"] for p in same["players"]], ["room_a"])

    def test_live_pose_requires_known_player(self) -> None:
        status, _ = self._post_json("/v1/live", {"player_id": "stranger", "stage": "cell", "pos": [0, 0, 0]})
        self.assertEqual(status, 400)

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


if __name__ == "__main__":
    unittest.main(verbosity=2)
