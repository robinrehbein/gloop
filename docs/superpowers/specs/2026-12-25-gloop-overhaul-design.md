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
