# Gloop: Überarbeitung von Grafik, UI/UX und Multiplayer

Stand: 25.12.2026. Bisherige Doku: nur `README.md` und die Beschreibung in `project.godot`.

## Absicht

Gloop wird ein hochwertig wirkendes, eigenständiges Evolutionsspiel mit gemeinsamer Online-Welt.
Es ist kein Nachbau eines bestehenden Spiels. Name, Welt, Wesen, Begriffe, Oberfläche, Musik und
Finale sind eigene Entwürfe. Das setzt den „Clean-Room“-Anspruch der README fort.

## Eigene Identität

- **Welt:** Alles Leben entsteht aus leuchtendem Gloop. Biolumineszenz ist das Leitmotiv und wird
  von Phase zu Phase stärker sichtbar.
- **Farben:** Petrol und Tinte als Grund, warmes Bernstein für Belohnungen, Koralle für Gefahr.
- **Begriffe:** Entlehnte Namen für Währung, Rohstoff, Werkzeuge und Finale werden ersetzt.
- **Kein Bestandteil:** Namen, Figuren, Texte, Layouts, Musik oder Szenen aus anderen Spielen.

## Ansätze

1. **Gemeinsames Fundament, dann Phase für Phase (gewählt).** Ein Look-Modul und ein UI-Baukasten
   wirken überall. Der Aufwand bleibt überschaubar, und die vorhandenen Tests schützen das Spiel.
2. **Jede Phase einzeln neu bauen.** Mehr Freiheit, aber uneinheitlich und sehr teuer.
3. **Wechsel auf den Forward+-Renderer.** Mehr Effekte, schließt aber viele Mobilgeräte aus.

## Umfang

- **Grafik:** einheitliches Licht, Tiefennebel, Glow, weiche Ufer, belebtere Planetenkugel.
- **UI/UX:** ruhige Statusleiste, ein klares Ziel pro Phase, Aktionen nach Zusammenhang gruppiert.
- **Multiplayer:** gemeinsame Welt laut README. Mitspieler sind in jeder Phase erkennbar, der
  Verbindungsstatus ist eindeutig, offline übernehmen Bots.

## Rahmen

- Der mobile Renderer bleibt. Effekte zählen erst, wenn sie im Screenshot sichtbar sind.
- Speicherstände bleiben lesbar.
- Tests werden nur bewusst geändert, nie stillschweigend entfernt.

## Fertig, wenn

1. Vorher-Nachher-Bilder aller fünf Phasen, des Menüs und des Editors eine klare Verbesserung zeigen.
2. Kein sichtbarer Text mehr entlehnte Begriffe enthält.
3. Zwei Spielinstanzen sich über den echten Server gegenseitig sehen.
4. Godot- und Server-Tests grün sind.

## Nachtrag: zweite Runde

- **Augen:** `gloop_eye.gdshader` zeichnet dunkle Augen mit leuchtender Iris und Tropfenpupille. Die Glanzpunkte entstehen im Shader.
- **Haut:** `clay_skin.gdshader` setzt eine Leuchtpunktreihe auf die Flanken. `glow_marks` regelt die Stärke.
- **Galaxie:** `gloop_galaxy.gdshader` ersetzt das Foto. Die Galaxie ist ein ausgelaufener Lichttropfen mit Adern, ohne Spiralarme.
- **Strömungen:** Die zehn Spielweisen haben eigene Namen und Kräfte. Die internen IDs blieben gleich, alte Spielstände laden weiter.
- **Galaxiekarte:** Sie zeigt nur Reisewerkzeuge. Beim Zurückzoomen kommt die vorherige Kategorie wieder.
- **Schrift:** „Gloop Tropfen“ (`assets/fonts/GloopTropfen.ttf`) entsteht aus `tools/ui_art/make_font.py`. Striche werden nach unten schwerer, alle Punkte sind Tropfen. Nunito bleibt für Fließtext.
- **Icons:** 43 eigene SVGs aus `tools/ui_art/make_icons.py`, gerastert mit `rasterize_icons.gd`. Farben: Creme, Türkis, Bernstein, Koralle.
- **Knöpfe:** `gloop_gel.gdshader` zeichnet jeden Knopf. Eigene Knöpfe bekommen den Look über `UITheme.set_gel()`.
- **Steuerung:** Joystick-Knauf und Radar-Marke sind Tropfen, deren Spitze die Richtung zeigt.

## Nachtrag: dritte Runde

- **Fortschritt:** Jede Phase legt ihren Stand über `store_run` in `GameState.stage_runs` ab. Das Pausenmenü sperrt Phasen, die noch nicht erreicht sind.
- **Ziele:** Jede Phase zeigt das nächste Ziel. Der Übergang zur nächsten Phase hängt an Bedingungen statt nur an einem Knopf.
- **Kampf:** Biss, Hieb, Spucken und Sturm haben eigene Wirkung und Abklingzeit. Jäger schleichen sich an, Singen beruhigt sie.
- **Einsatz:** Dörfer verteidigen sich, Städte außer der Hauptstadt können fallen, der Galaxiekern wird in drei Wellen verteidigt.
- **Schwierigkeit:** Schaden 0,6 / 1 / 1,45, Lebenspunkte 0,8 / 1 / 1,3.
- **Lesbarkeit:** Verletzte Gegner zeigen einen Lebensbalken. Pflanzen zwischen Kamera und Kreatur blenden im Shader aus, ihr Schatten bleibt.
- **Raumschiff:** Das Startschiff „Erster Tropfen“ und das Schiff-Icon folgen der Tropfenform.
- **Klang:** 77 Effektdateien und 7 Musikstücke mit je zwei Ebenen, D-Dur-Pentatonik, gemeinsames Leitmotiv. `AudioSynth.set_music_intensity()` hebt die zweite Ebene an, etwa in der Kernschlacht.
- **Gemeinsame Welt:** SQLite hält Kreaturen und Begegnungen (5000 Spieler, 90 Tage). Begegnungen zählen pro Paar und Art einmal am Tag, höchstens 120 DNA am Tag pro Empfänger.
- **Anmeldung:** Der Server vergibt ID und Token und speichert nur dessen Hash. Alte, öffentlich bekannte IDs übernimmt er nicht.
- **Spielstandschutz:** Im Menü wird erst gespeichert, wenn ein Spiel geladen ist. Studio und Phasensprung laden vorher den Spielstand. „Fortsetzen“ führt in die zuletzt gespielte Phase.
- **Fliegen:** Mit Flügeln ist jeder Druck in der Luft ein Flügelschlag, Halten gleitet. Die Flügelkraft reicht je nach Flügeln für rund 6 bis 8 Sekunden und lädt sich am Boden auf. Fünf Aufwinde tragen bis 15 m hoch, oben wartet Lichtpollen (8 DNA, alle 45 s). Werte stehen in `creature_flight.gd`.
- **Zeichenlast:** `mesh_fuse.gd` verschmilzt starre Teile mit gleichem Material. Zeichenaufrufe pro Bild: Zelle 4171 → 801, Stamm 3823 → 1505, Kreatur 1702 → 1068. Der Editor nutzt weiter einzelne Teile.
- **Requisiten:** Kristalle, Fossilien und Kiesel entstehen in `flora_kit.gd`. Kristalle sind geschliffene Tropfen in Petrol und Bernstein. Fossilien zeigen ein halb versunkenes Skelett mit Tropfenschädel.
- **Steuerung:** Der Stick ist analog und folgt dem Daumen, ein zweiter Finger dreht die Kamera gleichzeitig. Kamera lässt sich neigen und schwenkt beim Laufen langsam hinter die Kreatur. Dauerlauf bringt bis zu 35 % mehr Tempo. Stämme und Felsen sind fest.
- **Insel:** `WORLD_SCALE` in `island_world_builder.gd` streckt alle Orte (Radius 58 → 110). Elf statt sieben Begegnungen, neun Aufwinde, echte Lagune. Kleine Pflanzen werden bis 75 m gezeichnet, Kreaturen bis 80 m.

## Kreaturenphase: Antippen und Hinlaufen

- `tap_walk.gd` deutet einen Tipp: Boden → hinlaufen, Futter oder Fossil → hinlaufen und fressen, Tier → auswählen mit „Biss“ und „Singen“ daneben. Tiere und Futter gewinnen gegen den Boden dahinter.
- Der Stick beendet jeden Weg sofort. Eine kurze Berührung auf der Stickseite ohne Schieben gilt als Tipp, in allen Phasen mit Stick.
- Der Weg wird Bild für Bild gesucht (neun Richtungen, Stämme, Felsen und Steilwände kosten). Kommt die Kreatur vier Sekunden nicht näher, gibt sie auf.

## Kreaturphase: Lernen und Träumen

- **Lernen:** Das Gehirn wächst in fünf Stufen. Freunde, Jagd, Fossilien, Wunder, Biome, Tänze und Duelle lehren etwas. Wer in einer Stufe immer dasselbe tut, lernt jedes Mal weniger. Alle Zahlen stehen in `creature_rules.gd`.
- **Traum am Nest:** Am Ende jeder der ersten vier Stufen ist der Kopf voll. Ein Traum am eigenen Nest kostet DNA und bringt einen von zwei Instinkten. Nach dem ersten und dritten Traum zieht das Rudel um.
- **Bogen:** Mit jedem Traum werden die anderen Arten zäher, beißen härter und wollen länger besungen werden. In der letzten Stufe muss man einen Alpha besiegen oder als Freund gewinnen.
- **Sicheres Nest:** Wer sich ans Heimatnest rettet und nicht angreift, wird in Ruhe gelassen.
- **Alte Spielstände:** Fällige Träume gelten als geträumt, das Gehirn bleibt, wie es war.
- **Messen:** `tests/tools/creature_playthrough.gd` spielt die Phase. Vorher 0,5 bis 1,5 Minuten, jetzt 6,3 bis 10,5 Minuten.

## Zellphase: Tempo und Nahrungskette

- Regeln und Zahlen stehen in `src/stages/cell/cell_ecology.gd`, die Wasserschichten in `cell_layers.gd`.
- Fünf Schichten: Schimmertropfen, Algengarten, Laternenriff, Glutschlote, Brandungslicht. Jede braucht mehr Nahrung als die vorige und endet mit einem Wächter, der ab 60 % auftaucht. Ohne Sieg über ihn geht es nicht weiter.
- Der Rang einer Zelle ist die Stufe, ab der man sie fressen kann. Größere Zellen tragen einen roten Ring. Frühere Riesen werden so zur Beute, neue rücken nach. Jäger fressen auch untereinander.
- Pflanzenmäuler gewinnen aus Beute wenig, Gift und Schock brauchen das passende Teil, Kapseln mit Teilen verteilen sich über die Schichten.
- Wer gefressen wird, verliert 15 % einer Stufe, nie die Stufe selbst.
- Messen: `godot --headless --path . -s tests/tools/cell_playthrough.gd -- --runs=2 --skill=0.6 --diet=herbivore`. Der Testspieler ist etwa 2,6-mal schneller als ein Mensch (alte Fassung: 0,6–0,9 min gegen 2 min). Stand: 7–11 min, also grob 17–30 min.

## Welt-Grafik: Meer, Himmel, Strand, Wiese, Wald

Gilt für Insel und Stamm, die Zwischensequenzen nutzen Wasser- und Bodenshader ohne Karten.

- **Eine Wahrheit:** `ShoreKit.bake()` rastert die Höhenfunktion in zwei Karten (Höhe über Wasser und Uferabstand, Wiesenfarbe und Bewuchs). Meer, Brandung, nasser Sand, Boden und Gras lesen dieselben Karten.
- **Himmel:** `WorldSky.set_light()` schreibt Nacht, Abend und Tag in globale Shader-Werte. Kuppel, Spiegelung, Dunst und Licht passen deshalb immer zusammen.
- **Meer:** Die Farbe folgt der echten Tiefe über hellem Sand. Wellen laufen am Strand hoch, lassen Schaumnetze und nassen Sand zurück.
- **Wiese:** Ein Grasteppich je 12-m-Feld, der Shader setzt jedes Büschel auf den Boden. Nah gebogene Halme, ab 17 m einfache Dreiecke, ab 46 m nur Bodenfarbe. Halme weichen der Kreatur aus. Wo viel gelaufen wird, zeigt sich Erde.
- **Pflanzen:** Kronen, Farne und Palmwedel sind Karten mit gemaltem Atlas. Adern in Rinde, Fels und Boden leuchten nur nachts.
- **Texturen:** `tools/world_art/make_world_art.py` erzeugt alles unter `assets/textures/world/` selbst, es gibt keine fremden Vorlagen im Repo.
- **Ansehen:** `tests/tools/look_capture.gd` macht Standbilder und Bildfolgen, `tests/tools/film_capture.gd` rendert die Szenen des Weltfilms.

## Inselwelt der Kreaturphase

- **Karte:** `tools/world_art/make_continent.py` rechnet Kontinent und sechs Inseln, `pack_continent.gd` packt sie nach `assets/world/`. `continent.gd` liest Höhe, Biom und Farben daraus.
- **Aufbau:** Boden (`land_tiles.gd`), Gras (`meadow_carpet.gd`) und Pflanzen (`wild_flora.gd`) entstehen in Kacheln um die Kamera. `wild_life.gd` setzt Tiere, `wonders.gd` 14 Wunder, `world_map.gd` zeigt sie und erlaubt Reisen.
- **Grenze:** Weit draußen im Meer jagt `deep_hunter.gd`, statt dass eine unsichtbare Wand steht.

## Zellphase: Wasser, Welt und Steuerung

- **Welt:** Radius 170 mit fünf Regionen und Strudeln (`cell_regions.gd`). Nahrung und Zellen leben in einem Kasten, der mitwandert. Jede neue Region gibt einmal 8 DNA.
- **Wasser:** `cell_water.gd` legt Tiefendunst, Schwebeteilchen, Blasentrauben, unscharfe Riesen und eine Linse mit Kielwelle aus Ringen über milchigen Wolken, `cell_garden.gd` pflanzt den Grund.
- **Steuerung:** Die Zelle schwimmt zum Finger, gleitet aus und legt sich in die Kurve. Doppeltipp gibt Schub, zwei Finger zoomen.

## Grafikstufen und Leistung

- `gfx.gd` hält die Stufen Niedrig bis Ultra, `graphics.gd` wendet sie an. „Automatisch“ passt die Auflösung jede Sekunde an die Bildrate an. Werkzeuge mit `--script` laufen fest auf Hoch, `--gfx=0..3` ändert das.
- **Ohne Einbußen:** `slim.gd` gibt im Code gebauten Modellen gröbere Stufen, die erst greifen, wenn der Unterschied unter einem Pixel liegt. `still_sky.gdshader` hängt nicht am Sonnenstand, daher wird die Spiegelung nicht in jedem Bild neu berechnet. Kreaturen hinter der Kamera ruhen, weit entfernte bewegen sich in jedem zweiten Bild.

## Gewürfelte Arten

- `species_maker.gd` würfelt zuerst einen Bauplan (an Land elf, etwa Raptor, Langhals, Watvogel, Drache; bei Zellen sieben), dann Wirbelsäule, Teile und Farben dazu. Neue Baupläne kommen in `LAND_PLANS` oder `CELL_PLANS` und bekommen einen Zweig in `_make_land` oder `_cell_plan`.
- Beine werden so groß, dass die Füße den Boden berühren (`LEG_REACH`). Maul, Augen und Beine sind immer dabei, der Rest richtet sich nach dem DNA-Budget im Editor.
- Der gleiche Startwert ergibt immer dieselbe Art. Gespeicherte Kreaturen bleiben unverändert.
- Auf der Insel stammen rund zwei Drittel der Nester aus dem Generator, der Rest aus der Gloopedia (`POLLEN_SHARE`).
- `mouth_kit.gd` baut alle Münder: Kiefer mit Rachen, Zunge und Zähnen, Schnäbel, Zangen, Rüssel und Trichter. Sie sitzen am Ursprung, schauen nach +z und passen bei Größe 1 auf einen Kopf mit Radius 0,33.
- Der Unterkiefer hängt an einem Knoten, dessen Name auf `Joint` endet, damit er beim Zusammenfassen beweglich bleibt. Er trägt `jaw_rest`, `jaw_shut` und `jaw_wide`, `procedural_animator.gd` öffnet ihn beim Beißen, Fressen, Spucken und Singen.
- `detail_kit.gd` baut Beine, Arme und Schmuck, `sculpt.gd` die Schläuche und Häute dafür. Gelenkpunkte und Beinlängen sind fest.
- `Sculpt.limb` kennzeichnet Arme und Beine per Vertexfarbe. Der Haut-Shader lässt dort Bauch, Rückenschatten und Leuchtpunkte weg, sonst bekäme jedes Beinstück einen Ring.

## Stammesphase: Tempo und Feuerfeste

- **Bogen:** Mit jedem vereinten Dorf werden die übrigen zäher und anspruchsvoller. Alle Zahlen stehen in `tribal_rules.gd`.
- **Feuerfest:** Nach jedem der ersten vier Dörfer kostet ein Fest Nahrung und eine Mindestgröße des Stammes. Es bringt eines von zwei Talenten. Bis dahin hört kein weiteres Dorf zu.
- **Konzert, Gaben, Kampf:** Summen und Gaben allein reichen nicht, spätere Dörfer verlangen Instrumenten-Hütten. Gaben werden teurer und wirken schwächer.
- **Nahrung:** Haine und Stege leeren sich und wachsen nach. Das Rathaus kostet Nahrung.
- **Alte Spielstände:** Ohne gespeicherte Feste gelten die fälligen als gefeiert.
- **Messen:** `tests/tools/tribal_playthrough.gd` spielt die Phase. Vorher 2,1 bis 2,3 Minuten, jetzt 7,2 bis 9,2 Minuten.

## Zivilisationsphase: Tempo und Weltrat

- **Bogen:** Mit jeder gewonnenen Stadt werden die übrigen stärker, bauen Türme und reparieren sich. Alle Zahlen stehen in `civ_rules.gd`.
- **Offenheit:** Jede Stadt ist für einen Weg besonders offen und für ihren eigenen kaum: Militärstädte für Glauben, Handelsstädte für Militär, Glaubensstädte für Handel. Der Einsatzknopf zeigt es an.
- **Weltrat:** Nach jeder der ersten vier Städte kostet ein Rat Lumen und verlangt zufriedene Städte. Er bringt eines von zwei Gesetzen. So bekommt der Stadtplaner einen Zweck.
- **Geld:** Schlote zahlen nur noch einmal, nicht je Stadt. Einheiten werden teurer, und nur eine begrenzte Zahl ist gleichzeitig unterwegs.
- **Diplomatie:** Ein Pakt gewinnt keine Stadt mehr allein. Verbündete treten nach einer Bündniszeit bei. Pakte schützen vor Grenzstreit.
- **Superkräfte:** Sie helfen, entscheiden die Phase aber nicht mehr allein.
- **Alte Spielstände:** Ohne gespeicherte Räte gelten die fälligen als abgehalten.
- **Messen:** `tests/tools/civ_playthrough.gd` spielt die Phase. Vorher 2,2 bis 3,9 Minuten, jetzt 7,2 bis 9,3 Minuten.

## Raumfahrtphase: Lied des Leuchtens

- **Bogen:** Das Erste Leuchten im Kern antwortet auf ein Lied aus vier Strophen: Leben, Freundschaft, Weite und Mut. Jede Strophe hat drei Töne. Der Kern öffnet sich ab Rang 5 mit zehn der zwölf Töne, darunter mindestens einer je Strophe. Die Reihenfolge ist frei. Alle Zahlen stehen in `space_rules.gd`.
- **Leben:** Welten, die der Spieler selbst belebt hat. **Freundschaft:** verbündete Völker, und ein Volk verbündet sich erst nach einem erfüllten Gefallen. **Weite:** besuchte Systeme und Kolonien. **Mut:** befreite Bollwerke des Eisenschwarms, das sind Gefechte in mehreren Wellen.
- **Belohnung:** Jeder Ton stärkt das Schiff: Hülle, Geleitschutz, Frachtraum oder Waffen.
- **Geld:** Ein Markt, der viel Glimmersalz gekauft hat, zahlt weniger und erholt sich langsam. Kolonien und Geschenke werden mit der Zahl teurer.
- **Gefallen:** Jedes Volk bietet zwei Missionen an, die zu ihm passen und mit der Zeit größer werden. Den Dank gibt es bei dem Volk, das gefragt hat.
- **Alte Spielstände:** Der Rang bleibt erhalten. Wer Rang 5 schon hatte, kommt ohne Lied in den Kern.
- **Gefechte:** Gegner halten auf ein fahrendes Schiff vor, ein Haken nach ihrem Schuss weicht aus. Vorher zielten sie dorthin, wo das Schiff gerade war, und trafen in zehn Minuten sechsmal. Wachen an Bollwerken und Kern sind zäher und schießen härter als Piraten.
- **Messen:** `tests/tools/space_playthrough.gd` spielt die Phase. Vorher 1,9 bis 2,3 Minuten, jetzt 10,7 bis 17,9 Minuten. Bei schwachem Können kann der Kern einen zweiten Anlauf brauchen.
