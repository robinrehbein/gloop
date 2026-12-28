# Gloop

Clean-Room 3D-Mobile-Evolutionsspiel in **Godot 4.8** (GDScript, Forward Mobile Renderer) für Android Phones, Android Tablets, iOS und iPadOS.

## Features

- **5 vollständige Evolutionsphasen:**
  1. **Zellphase** — 3D-Tiefen-Ursuppe mit Parallax-Ebenen, Nahrungsökologie, Teilen & Wachstum.
  2. **Kreaturenphase** — 3D-Biom-Inselwelt, Rudel, fremde Spezies, Rhythmus-Sozialsystem, Kampf & zeitweises Fliegen mit Flügeln.
  3. **Stammesphase** — Dorf-RTS mit Hütten, Werkzeugen, Musikinstrumenten, Domestizierung & 5 rivalisierenden Stämmen.
  4. **Zivilisationsphase** — Drehbare 3D-Planetenkugel mit Stadtplaner, Land-/See-/Luft-Fahrzeugen, Glimmersalz-Schloten & Diplomatie.
  5. **Weltraumphase** — Nahtloser Zoom (Planet ↔ Sonnensystem ↔ Galaxie aus leuchtenden Adern), Terraforming, Kolonien, Missionen, Ränge & dem Finale „Das Erste Leuchten“.
- **Einheitlicher 3D-Editor (6 Modi):** Zell-, Kreaturen-, Stammes-Outfit-, Fahrzeug-, Gebäude- und Raumschiff-Editor mit Drehteller, Spiegel-Symmetrie, Bemalung, Telemetrie & Testlauf.
- **Fährten:** In Zelle und Kreatur ziehen andere Spieler durch deine Welt, auf Wegen, die sie irgendwann gegangen sind, mit leuchtenden Spuren hinter sich. Sing oder tanz in ihrer Nähe (als Zelle: berühr sie), dann grüßen sie zurück, und der andere bekommt Post. Nie in Echtzeit; offline spazieren Stammgäste (`src/net/traces.gd`, Route `/v1/trace/sync`).
- **Asynchroner Multiplayer:** Deine Kreatur bleibt in der gemeinsamen Welt, auch wenn du offline bist. Andere können sie befreunden, beschenken, besuchen oder besiegen; beim nächsten Start siehst du das im Menü und bekommst DNA dafür. Ohne Server übernehmen lokale Bots.
- **Ziele & Einsatz:** Jede Phase zeigt das nächste Ziel. Kämpfe können verloren gehen, drei Schwierigkeitsgrade ändern Schaden und Lebenspunkte. Der Fortschritt jeder Phase bleibt beim Wechseln und Speichern erhalten.
- **Prozedurale 3D-Kreaturen:** Verformbare Wirbelsäule, modulare Rigblocks und JSON-DNA-Format.
- **Wettschwimmen:** In jedem Gewässer der Zellphase steht ein goldenes Startzeichen. Schwimm hin, tippe auf „Wettschwimmen“ und folge den Ringen. Offline treten Stammgäste an, online die gespeicherten Bahnen anderer, und deine Bestzeit schwimmt mit. Wer dich unterbietet, steht später an deinem Startzeichen.
- **Besuch am Nest:** Wer deinen Gruß erwidert, führt dich zu seinem Nest mit Familie. Dort zeigt er Tanzschritte, und du machst sie aus dem Kopf nach, drei Runden lang. Für jeden Freund blühen Blumen an deinem Nest. Online sieht der andere deinen Tanz später an seinem Nest; offline laden Stammgäste ein und kommen zum Gegenbesuch (`src/stages/creature/nest_visit.gd`, Routen `/v1/dance/report` und `/v1/dance/list`). Wird ein Kampf gegen Alpha, Einzelgänger oder Urgigant ernst, läuft ein Freund herbei, lenkt den Gegner ab und teilt danach sein Futter (`src/stages/creature/friend_help.gd`); online steht es später in der Post der anderen Seite.
- **Zweikampf:** Tipp in der Kreaturenphase ein Tier an und wähl „Duell“. Dein Gegner deutet an, was er vorhat, und du suchst den passenden Konter. Wer gewinnt, wird respektiert und schließt schneller Freundschaft. Online sehen andere den Kampf später an ihrem Nest, und du siehst dort, wer deine Kreatur herausgefordert hat.
- **Städte anderer:** In der Zivilisation stehen online die Hauptstädte anderer auf deinem Planeten, gebaut wie bei ihnen zu Hause. Du gewinnst sie wie jede Stadt durch Handel, Glaube oder Militär. Der andere behält seine Stadt und kann sich später ansehen, wie du es gemacht hast; eine Blase über deiner Hauptstadt zeigt dir, wer bei dir war.
- **Reisekiste:** Vor deiner Hauptstadt landen Kisten anderer. Drück einen Stempel hinein und schieb sie weiter, oder schick selbst eine los und sieh später, wer sie gefunden hat. Übertragen werden nur Bildstempel, keine Texte; eine eigene Kiste ist gleichzeitig unterwegs. Offline machen ferne Küsten mit (`src/stages/civ/crate_beach.gd`, Route `/v1/crate`).
- **Heimatplaneten anderer:** Im Weltraum liegen online die Heimatplaneten anderer in deiner Galaxie, mit Klima, Wäldern, Kolonien und Raumschiff wie bei ihnen zu Hause. Lass auf jedem ein Geschenk da: einen Wunderbaum, einen Leuchtstein oder ein Tier von dir. Geschenke an dich bleiben auf deinem Heimatplaneten stehen, und ein kurzer Film zeigt, wie das fremde Schiff sie bringt. Offline freuen sich die Völker der Galaxie.
- **Bund der Sterne:** Wem du ein Geschenk gebracht hast, dem kannst du einen Bund anbieten; die Antwort kommt, wenn der andere wieder spielt. Bis zu fünf speisen zusammen ein Leuchtfeuer mit Glimmersalz (höchstens 60 je Woche und Person), jede Stufe bringt allen Lumen. Die hellsten Feuer der Woche stehen nebeneinander, montags beginnt es neu. Den Namen gibt der Server. Offline verbünden sich die Völker der Galaxie (`src/stages/space/star_bond.gd`, Route `/v1/bond`).
- **Dorfüberfall:** Greif mit deinem Stamm Dörfer in 10 Stufen an, im Hauptmenü unter „Dorf überfallen“ oder in der Stammesphase mit dem Boot am Ufer. Jeder Kampf lässt sich genau so noch einmal ansehen. Geht ohne Server. Unter „Mein Dorf“ stellst du dein eigenes auf. Wer online spielt und auf „Mitmachen“ tippt, greift Dörfer anderer an und sieht Angriffe auf das eigene als Wiederholung. Auf jeden Angriff darfst du einmal mit „Rache“ antworten. Statt anzugreifen kannst du jedes Dorf auch besuchen: Erfüll den Bewohnern ihre Wünsche, feiere mit ihnen am Feuer und lass online ein Geschenk da.
- **Eigene Klänge & Musik:** Effekte, Stimmen und zweilagige Musik je Phase, komplett selbst erzeugt mit `tools/audio/make_audio.py`.

## Shared-World-Server starten

```bash
python3 server/gloop_world_server.py --host 0.0.0.0 --port 8787 --db gloop.db --seed-demo
```

Ohne `--db` liegt die Welt nur im Arbeitsspeicher. Zwei Spieler auf einem Rechner: das zweite Spiel mit `-- --profile=b` starten.

- **Desktop / Editor:** `http://127.0.0.1:8787`
- **Android-Emulator:** `http://10.0.2.2:8787`

### Mit Docker oder Coolify

- **Quelle:** Branch `main`, Base Directory `/server`, Build Pack `Dockerfile`, Port `8787`.
- **Dauerhafter Speicher:** Volume auf `/data` anlegen, sonst ist die Welt nach jedem Deployment leer. Bei einem Bind-Mount muss der Ordner UID 65534 gehören.
- **Port 8787 nicht direkt veröffentlichen**, nur über den Proxy. Der Server vertraut dessen `X-Forwarded-For`.
- **Prüfen:** `https://<deine-domain>/v1/health` antwortet mit `"ok": true`.
- **Ins Spiel einbauen:** `online/server_url="https://<deine-domain>"` im Abschnitt `[gloop]` von `project.godot` und neu exportieren. Eine selbst eingetragene Adresse in den Einstellungen hat Vorrang.

| Variable | Im Dockerfile | Zweck |
|---|---|---|
| `GLOOP_WORLD_DB` | `/data/gloop.db` | Datenbankdatei |
| `GLOOP_TRUST_PROXY` | `1` | Echte IP aus `X-Forwarded-For` lesen, nur hinter einem Proxy |
| `GLOOP_ACCESS_CODE` | leer | Zugangscode für neue Geräte, leer heißt offen |

Jedes Gerät meldet sich beim ersten Kontakt selbst an und bekommt ein geheimes Token, ohne Passwort und persönliche Daten. Anfragen sind pro Gerät und pro IP begrenzt. Geht das Token verloren, bekommt das Gerät eine neue Identität; der lokale Spielstand bleibt.

## Tests ausführen

### Exportieren
Der Export übersetzt die Shader vorab, damit das Handy es beim ersten Start nicht tun muss. Das geht nur mit einem Bildschirm, also im Editor oder auf einem Server über `xvfb-run -a godot --editor --path . --export-release Android gloop.apk`; mit `--headless` fehlen die Shader im Paket.

Neue Materialarten meldet der Test R266. Dann das Shader-Buch neu erzeugen:
```bash
godot --headless --path . -s res://tools/shader_book/collect.gd
```

### Godot Headless Tests

```bash
godot --headless --path . --script res://tests/run_tests.gd
# Schneller in zwei Hälften nebeneinander, jede mit eigenem Speicherordner:
for h in a b; do XDG_DATA_HOME=$(mktemp -d) godot --headless --path . --script res://tests/run_tests.gd -- $h & done; wait
```

### Einzeltests

`tests/checks/` enthält kleine eigenständige Tests je Thema, jeder endet mit einer Zusammenfassung:

```bash
for f in tests/checks/*.gd; do XDG_DATA_HOME=$(mktemp -d) godot --headless --path . --script res://$f; done
```

### Python Shared-World-Server Tests

```bash
python3 -m unittest server/test_world_server.py
```

## Design

Gloop ist ein eigenständiges Spiel mit eigener Welt, eigenen Begriffen und eigenem Look. Ziele und Umfang stehen in `docs/superpowers/specs/2026-12-25-gloop-overhaul-design.md`.

## Projektstruktur

- `src/` — Autoloads, Phasen (`cell`, `creature`, `tribal`, `civ`, `space`), Editor, UI & Shader
- `assets/` — Fonts, Icons, Klänge, 3D-Modelle (`.glb`) & Texturen
- `tools/` — Generatoren für Schrift, Icons (`ui_art/`) und Klang (`audio/`)
- `server/` — Shared-World-Multiplayer-Server (`gloop_world_server.py`), Nachrechnung der Überfälle (`raid_battle.py`), Prüfung der Schwimmrennen (`swim_course.py`) & Unit-Tests
- `tests/` — Automatisierte Godot-Headless-Test-Suite (`run_tests.gd`)
- `project.godot` / `export_presets.cfg` — Godot-4.8-Konfiguration & Android-/iOS-Export-Presets
