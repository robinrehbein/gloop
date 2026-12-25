# Gloop

Clean-Room 3D-Mobile-Evolutionsspiel in **Godot 4.8** (GDScript, Forward Mobile Renderer) für Android Phones, Android Tablets, iOS und iPadOS.

## Features

- **5 vollständige Evolutionsphasen:**
  1. **Zellphase** — 3D-Tiefen-Ursuppe mit Parallax-Ebenen, Nahrungsökologie, Teilen & Wachstum.
  2. **Kreaturenphase** — 3D-Biom-Inselwelt, Rudel, fremde Spezies, Rhythmus-Sozialsystem & Kampf.
  3. **Stammesphase** — Dorf-RTS mit Hütten, Werkzeugen, Musikinstrumenten, Domestizierung & 5 rivalisierenden Stämmen.
  4. **Zivilisationsphase** — Drehbare 3D-Planetenkugel mit Stadtplaner, Land-/See-/Luft-Fahrzeugen, Glimmersalz-Schloten & Diplomatie.
  5. **Weltraumphase** — Nahtloser Zoom (Planet ↔ Sonnensystem ↔ Galaxie aus leuchtenden Adern), Terraforming, Kolonien, Missionen, Ränge & dem Finale „Das Erste Leuchten“.
- **Einheitlicher 3D-Editor (6 Modi):** Zell-, Kreaturen-, Stammes-Outfit-, Fahrzeug-, Gebäude- und Raumschiff-Editor mit Drehteller, Spiegel-Symmetrie, Bemalung, Telemetrie & Testlauf.
- **Live-Mitspieler:** In allen fünf Phasen sind andere Spieler mit Namen und Position in Echtzeit sichtbar, in der Kreaturenphase auch mit Emotes. Im Weltraum trifft man sich im selben Sternsystem (`src/net/live_presence.gd`, Route `/v1/live`).
- **Optionaler Shared-World-Multiplayer:** Synchronisation mit anderen Spielern über einen leichten Python-Server, mit nahtlosem Fallback auf lokale KI-Bots im Offline-Modus.
- **Prozedurale 3D-Kreaturen & Audio:** Verformbare Wirbelsäule, modulare Rigblocks, JSON-DNA-Format und prozedurale Audio-Synthese.

## Shared-World-Server starten

```bash
python3 server/gloop_world_server.py --host 0.0.0.0 --port 8787 --seed-demo
```

- **Desktop / Editor:** `http://127.0.0.1:8787`
- **Android-Emulator:** `http://10.0.2.2:8787`

## Tests ausführen

### Godot Headless Tests

```bash
godot --headless --path . --script res://tests/run_tests.gd
```

### Python Shared-World-Server Tests

```bash
python3 -m unittest server/test_world_server.py
```

## Design

Gloop ist ein eigenständiges Spiel mit eigener Welt, eigenen Begriffen und eigenem Look. Ziele und Umfang stehen in `docs/superpowers/specs/2026-12-25-gloop-overhaul-design.md`.

## Projektstruktur

- `src/` — Autoloads, Phasen (`cell`, `creature`, `tribal`, `civ`, `space`), Editor, UI & Shader
- `assets/` — Fonts, Icons, 3D-Modelle (`.glb`) & Texturen
- `server/` — Shared-World-Multiplayer-Server (`gloop_world_server.py`) & Unit-Tests
- `tests/` — Automatisierte Godot-Headless-Test-Suite (`run_tests.gd`)
- `project.godot` / `export_presets.cfg` — Godot-4.8-Konfiguration & Android-/iOS-Export-Presets
