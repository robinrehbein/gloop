# Ziel: Das ganze Spiel wirkt wie aus einem Guss und auf dem Niveau von Spore

Arbeitsziel für die Politur aller Phasen. Es gilt so lange, bis alle Punkte abgehakt sind.

## Woran man erkennt, dass es erreicht ist

- [ ] Menü, Editor, Zelle, Kreatur, Stamm, Zivilisation und Weltraum sind mit Bedienelementen angesehen, keine Phase fällt gegen die anderen ab.
- [ ] Man wählt und trifft Dinge, indem man sie sieht und antippt, nicht über Textlisten.
- [ ] Jedes Körperteil ist von vorn, von der Seite und von oben erkennbar und geht ohne Kante in den Körper über.
- [ ] Bewegungen und Übergänge sind im laufenden Spiel angesehen, nicht nur in Einzelbildern.
- [x] Eine Kreatur ist im Mittel in höchstens 10 ms aufgebaut und hat höchstens 20 Meshes (gemessen am Entwicklungsrechner).
- [ ] Alle Tests bestehen, alte Spielstände bleiben lesbar.

## Ablauf je Runde

1. Alle Phasen ansehen, die schwächste auswählen.
2. Ursache suchen, beheben, mit dem alten Bild vergleichen.
3. Tests und Kosten prüfen, Liste nachführen.

## Grenzen

- Ähnliches Gefühl, aber eigene Formen, Namen und Zeichen. Nichts wird aus anderen Spielen übernommen.
- Vor größeren Änderungen an Stamm, Zivilisation und Weltraum `main` holen, dort arbeitet auch eine andere Sitzung.
- Gemergt wird der eigene PR jeder Runde, sofort, wenn Tests grün sind und nichts offen ist (so gewünscht), sonst nur auf Bitte.
- Multiplayer ist asynchron und freiwillig. Offline bleibt alles spielbar, niemand kann sich Vorteile kaufen, übertragen wird nur das Nötige.

## Liste: ganzes Spiel

- [x] Editor: Bilder der Teile in den Farben der Kreatur statt Textliste
- [x] Zivilisation: Küsten mit Buchten, klare Wolken, sauberer Rand, größerer Planet
- [x] Sonnensystem: Sonnenlicht, Staub, durchgehende Bahnen, Planeten nicht unter dem Werkzeugfeld
- [x] Steuerung: Boden, Futter und Tiere auf der Insel antippen, der Stick bleibt
- [x] Editor: kleine Tropfen statt gelber Kegel als Griffe, rechte Karte endet mit ihrem Inhalt
- [x] Weltraum: Planeten mit eigenen Meeren, Küsten und Bergen, größer im Bild; Terraforming verändert sie sichtbar
- [x] Weltraum: Galaxieansicht angesehen
- [x] Fledermausflug im laufenden Spiel angesehen (Steigflug)
- [x] Übergänge: Ladebildschirm in den Farben der nächsten Phase mit Tipp, blendet weich ein und aus
- [x] Beine im Flug: vorn angezogen, hinten gestreckt; Gleitflug im laufenden Spiel angesehen
- [x] Stamm: Kamera näher und flacher, Mitglieder sitzen ums Feuer, tanzen, singen und wechseln die Plätze
- [x] Zivilisation: weiße statt bräunliche Wolken
- [x] Gloopedia: Sammelkarten mit Porträt statt Textliste, auch für Stamm, Fahrzeuge, Gebäude und Schiffe
- [x] Malen: neun Muster und sechs fertige Looks als Bild der eigenen Kreatur
- [x] Filme angesehen: erste Stadt, Weltraumstart, Meteor
- [x] Filme angesehen: erstes Feuer, Landgang
- [x] Maschinenteile ausgeformt statt roher Zylinder und Kästen (MachineKit), 20 Bauarten für Fahrzeuge, Gebäude und Schiffe (MachineMaker)
- [x] Zivilisation: Einheiten in Bewegung angesehen; sie schaukeln, neigen sich und ziehen Bugwelle, Staub oder Kondensstreifen
- [x] Weltraum: Kolonien und Geysire stehen an Land, auf belebten Planeten wachsen Wälder
- [x] Weltraum: Piraten, Eisenschwarm, Händler und Verbündete fliegen eigene Schiffe, Kolonien sind echte Gebäude
- [x] Zivilisation: Rivalen fahren echte Fahrzeuge statt roter Kästen, eigene Einheiten haben Bootsrumpf und Flügel
- [x] Leistung: einfache Farben eines Teils teilen sich eine Fläche (`paint_box.gdshader`), Flächen im Bild im Stamm 702 → 570, auf der Kreatureninsel 996 → 909, gleiches Aussehen
- [x] Stamm: Tiergehege mit Zaun, Heu, Stroh und Tränke statt flacher gelber Scheibe
- [x] Stamm: Baumkronen dicht vor der Kamera werden durchsichtig
- [x] Controller: Laufen, Kamera, Zoom, Aktionen, alle Menüs und der Editor samt Ziehen von Teilen (`pad_input.gd`)
- [x] Editor: Die Kamera passt sich dem Körper an. Mund, Schwanz und Ziehtropfen bleiben frei zwischen den Leisten, auch bei acht Wirbeln, von der Seite und hochkant; das Zoomen mit den Fingern zählt obendrauf. Hochkant stehen drei statt zwei Teile nebeneinander
- [ ] Controller mit einem echten Gerät am Handy ausprobieren
- [x] Leistung: das Radar zeichnet nur noch seine Punkte neu, etwa 4 ms → 0,1 ms Rechenzeit je Bild (am Entwicklungsrechner), übrige Phasen im echten Fenster nachgemessen
- [x] Stadtplanet: Bergketten und Haine statt einzelner großer Nadelbäume, weiche Küsten
- [x] Licht am PC wie auf dem Handy: „Burley" verlor mit Schatten das Sonnenlicht, Prüfbilder waren deshalb zu dunkel
- [x] Nachtseite des Stadtplaneten: Mondlicht und Lichter rund um die Städte
- [x] Kreaturphase: Kamera näher und mit engerem Blickwinkel, Rudel läuft neben statt hinter der Kreatur
- [x] Kreaturphase mit der neuen Kamera: vor dem Riesen (Kamera geht zurück), in der Luft und beim Schwimmen angesehen
- [x] iOS-Bau: Export und Übersetzung ohne Signatur laufen fehlerfrei durch (Xcode 27)
- [ ] iOS: auf einem echten iPhone starten (braucht ein Apple-Konto zum Signieren)
- [x] Kreaturphase: Warnung steht mittig unter der Kreatur und zeigt mit einem Pfeil zur Gefahr, auch bei Jägern und Alphas (`threat_pill.gd`)
- [x] Kreaturphase: Rudel kleiner und in anderen Tönen, die eigene Kreatur ist sofort erkennbar
- [x] Weltraum: sechs Arten Gasriesen mit eigenen Wolkenbändern, Sturm, Ringen und Schatten; in einem System gleicht keiner dem anderen
- [x] Weltraum: Jede Ansicht zeigt nur Werkzeuge, die dort wirken, im System und in der Galaxie als eine flache Zeile; bei Gegnern liegen die Waffen bereit
- [x] Weltraum: Im Hochformat zeigt die Infotafel nur den nächsten Schritt (Antippen öffnet den Rest), das Werkzeugfeld ist knapp ein Drittel flacher
- [x] Weltraum: Planeten im Systemblick zeigen klare Kontinente statt flimmernder Punkte, Bahnen ziehen einen Schweif, die Sonne brodelt
- [x] Weltraum: Im Systemblick sind Planeten größer, benannt und gut verteilt; die Zieltafel ist quer halb so breit und klappt per Tipp auf
- [x] Weltraum: Raumstation und Händler sind gut zu erkennen, ein Tipp auf die Station „Handel“ öffnet den Verkauf
- [x] Weltraum: Jeder Stern hat einen eigenen Namen (Planeten: Name + römische Zahl), die nächsten stehen in der Galaxie; alte Spielstände werden beim Laden umbenannt
- [x] Kreaturphase: Lebensbalken des Riesen steht als feste Leiste oben am freien Platz (`boss_bar.gd`)
- [x] Kreaturphase: Im Hochformat weicht die Kamera neben dem Riesen weiter zurück und nimmt ihn mit in die Bildmitte
- [ ] Klang anhören (die Überblendung der Musik ist nur im Code geprüft)
- [ ] Bildrate auf einem echten Handy (kann nur dort gemessen werden)

## Liste: Multiplayer

- [x] Online ist aus, bis man auf dem Gerät zustimmt; das Fenster nennt, was übertragen wird
- [x] Eigene Daten auf dem Server löschen (`/v1/forget`)
- [ ] Öffentlicher Server: läuft bald auf dem eigenen Coolify-Server (Anleitung im README). Danach die Adresse als `gloop/online/server_url` in `project.godot` eintragen
- [x] Dörfer anderer als Gast besuchen: Wünsche der Bewohner erfüllen, Fest am Feuer, Geschenk dalassen; offline in Bot-Dörfern (`raid_visit.gd`)
- [x] Überfall auf gespeicherte Dörfer mit genauer Wiederholung, offline gegen Bot-Dörfer in 10 Stufen (`src/stages/raid`)
- [x] Eigenes Dorf aufstellen und auf dem Server ablegen, Dörfer anderer angreifen, Angriffe auf das eigene als Wiederholung ansehen (`raid_home.gd`, `/v1/raid/sync`, `/v1/raid/report`)
- [x] Überfall: Rache-Taste nach einem Angriff auf das eigene Dorf, je Angriff einmal, +5 DNA (braucht die neue Serverversion)
- [x] Überfall: Dörfer werden berühmt. Sterne und gehaltene Angriffe bringen Ruhm, sieben Ränge stapeln sich als bemalte Köpfe zum Ruhmespfahl neben dem Dorf, und eine Rangliste zeigt den eigenen Platz. Der Server sucht Gegner nach Stufe und Ruhm, offline gibt es eine Bot-Liga, und nach zwei Niederlagen kommt ein leichteres Dorf. Wer überfallen wird, verliert nichts (`raid_fame.gd`, braucht die neue Serverversion)
- [x] Überfall: Der Server rechnet jeden Kampf aus den Befehlen nach (`server/raid_battle.py`), behauptete Sterne zählen nicht mehr. `tests/data/raid_fights.json` hält 19 Kämpfe fest, die Spiel und Server gleich beenden müssen. Wer eine Kampfregel ändert, ändert sie auf beiden Seiten, erhöht `VERSION` und lässt `tools/raid/make_fights.gd` laufen
- [x] Wettschwimmen: Der Server prüft die mitgeschickte Bahn, bevor eine Bestzeit zählt
- [x] Überfall: Eingang aus der Stammesphase, ein Boot am eigenen Ufer bringt den Häuptling zu fremden Dörfern und wieder heim (mehr Truppenarten sind zurückgestellt)
- [x] Stamm: Jedes Dorf trägt ein Schild mit dem Gesicht seines Häuptlings und seiner Stimmung statt der Textleiste oben; was außer Sicht ist, zeigt ein Pfeil am Rand. Erst schauen, zweiter Tipp schickt den Stamm los
- [x] Zivilisation: Städte sind aus der Ferne lesbar: heller Platz, Stadtmauer mit Türmen, alle Dächer in der Farbe des Besitzers, Rathaus als höchster Bau
- [x] Zivilisation: Jede sichtbare Stadt hat ein scharfes, antippbares Schild mit Name, Stimmung und Fortschritt, am Planetenrand steht es neben den Türmen
- [x] Weltraum: Planeten, Handelsstation und Sterne tragen scharfe Schilder mit Art der Welt, Glimmersalz-Vorrat oder Name des Mitspielers. Sie verdecken weder Knöpfe noch einander, und ein Tipp darauf fliegt hin
- [x] Weltraum: Planeten, Handelsstation und in der Galaxie die Heimat warten als Schild mit Pfeil am Rand, wenn sie außerhalb des Bildes liegen; ein Tipp fliegt hin. Randpfeile zu Feinden stehen nebeneinander statt aufeinander
- [x] Zivilisation: Befehle stehen erst nach dem Antippen direkt um die fremde Stadt oder den Schlot, ein Tipp schickt die Einheit; der günstigste Weg ist vorgewählt, Superkräfte erscheinen erst, wenn es sie gibt, und Orte hinter dem Planeten lassen sich nicht mehr treffen
- [x] Zivilisation: Gebaut wird in der Stadt selbst. Die Kamera fliegt hin, Gebäude zieht man auf leuchtende Plätze oder von Platz zu Platz, Zahlen zeigen vorher die Wirkung, Lichtbögen verbinden gute Nachbarn
- [ ] Zivilisation: Stadt drehen und bauen mit Finger und Controller am Gerät ausprobieren
- [x] Zivilisation aus der Nähe: Berge mit Graten, Gesteinsschichten und Schnee nach Höhe, dichte Haine aus Laubbäumen und Tannen mit Schatten am Boden, Schlote auf Sinterhügeln mit heißen Quellen
- [x] Zivilisation: Inselketten und Atolle füllen die leeren Meere, an allen Küsten sieht man Flachwasser, Riffe und Brandung (`ISLES` in `civ_globe_nav.gd`, `spherical_water.gdshader`); Landwege bleiben gleich, Schiffe fahren um die Inseln herum
- [x] Zivilisation: Der eigene Stadtkern hat Silhouette. Selbst gebaute Gebäude bekommen Reihen beleuchteter Fenster, Kuppeln Rippen und Gauben, und rund ums Rathaus wächst mit jeder eroberten Stadt eine Altstadt (`CityKit.make_court`)
- [x] Licht: `RIM` und `BACKLIGHT` zusammen verloren mit Schatten das Sonnenlicht, Rathäuser wurden dadurch schwarz; `clay_skin.gdshader` kommt ohne `RIM` aus
- [x] Zivilisation: Auf acht Inseln liegen Fundstücke (Wrack, Tempel, Riesenknochen, Himmelsmaschine). Ein Fragezeichen verrät sie, eine Expedition per Schiff oder Luft gräbt sie aus, und der Befehl entscheidet, ob Lumen, stärkere Angriffe oder stärkere Predigten herauskommen (`civ_finds.gd`)
- [x] Zivilisation: Reisekisten treiben von Strand zu Strand. Wer eine findet, drückt einen von sechs Bildstempeln hinein und schickt sie weiter; an der eigenen sieht man später, wer sie gefunden hat. Nach acht Stempeln ist sie voll. Offline stempeln ferne Küsten nach der Uhr (`crate_beach.gd`, `crate_rules.gd`, Route `/v1/crate`)
- [x] Zivilisation: Rivalen wetteifern um Fundstücke. Nach dem ersten Fund oder der zweiten Stadt schickt alle zwei Minuten eine Stadt eine Expedition los, das rote Schild zählt 28 Sekunden herunter. Wer schneller ist, bekommt Fund und Preis; sonst liegt der Schatz in der fremden Stadt und gehört dem, der sie gewinnt (`find_race.gd`)
- [x] Zivilisation: Den Wettlauf sieht man. Beide Seiten haben eine Bahn aus Pfeilen, die hinter dem Gefährt verlischt, die Gefährte sind größer, und sobald die eigene Expedition startet, fährt die Kamera mit. Die Uhr nennt beide Zeiten, ein Tipp führt zurück in die Umlaufbahn (`race_show.gd`)
- [x] Zivilisation: Nach dem Schließen der Befehle blieben ihre Flächen für Finger und Schilder gesperrt
- [x] Klang: Fahrten hört man. Beim Mitfahren in der Zivilisation tuckert der Motor, rauscht die Bugwelle oder brummt der Propeller, auf dem Grummhorn hört man Hufe und Wind, in den Nachbardörfern Steinschlag und Graben (`AudioSynth.travel()`, alles aus `tools/audio/make_audio.py`)
- [x] Klang: Was fliegt, hört man. Kreatur: Absprung, Flügelschlag, Gleitwind und Landung (vorher klang ein Hüpfer wie ein Knopf). Weltraum: Antrieb zwischen den Sternen, gedrosselter Flug über Planeten, eigener Sternensprung
- [x] Klang: Schritte der Kreatur sind zu hören, im Takt der Beine: Gras, Sand, Fels, Schnee, Waten und Schwimmzüge klingen verschieden, Schleichen leiser als Rennen. Wasserringe entstehen jetzt mit jedem Schritt. Der Urgigant ist schon von Weitem zu hören (`play_step`, `ProceduralAnimator.stepped`)
- [x] Klang: Auch im Stamm und im eigenen Rudel hört man Schritte. Höchstens acht je Sekunde, die nächsten zuerst; sie verdrängen nie ein wichtigeres Geräusch; auf dem Steg klingt es nach Holz
- [x] Stamm: Nach einem Überfall auf das eigene Dorf wartet ein Bote des Angreifers am Boot, zwei Tipps führen direkt zum Film und von dort zur Rache. Ohne Netz schlägt höchstens einmal am Tag ein selbst überfallenes Bot-Dorf zurück, und jeder abgewehrte Stern bringt einmal 4 DNA
- [x] Stamm: Freundliche Besuche sieht man im eigenen Dorf: Der Gast legt mit dem Boot an, singt und tanzt am Feuer, wird mit einem Tipp begrüßt, stellt seinen Korb ab, und das Boot fährt zum Gegenbesuch; offline kommt der Häuptling eines Bot-Dorfs nach einem Fest (`village_guest.gd`, `village_guests.gd`, Route `/v1/raid/visit`)
- [x] Stamm: Sammeln sieht man. Früchte hängen so viele am Baum, wie es Ladungen gibt, werden heruntergeschüttelt und aufgelesen; gefischt wird mit dem Speer auf dem Steg, Fischschatten ziehen darum herum. Wer weiter tippt, hilft mit (`tribe_work.gd`), Erträge bleiben gleich
- [x] Stamm: Gemeinsam ein großes Tier jagen: Das Grummhorn grast im Tal und tut keinem etwas. Tippt man es an, umzingelt der Stamm es; bäumt es sich auf, springen auf einen Tipp alle zurück, der Schlag geht ins Leere und es ist benommen. Danach tragen alle die Beute heim, und ein Hörnertor schmückt den Weg (bis zu vier, bleibt im Spielstand; `tribe_hunt.gd`)
- [x] Zeitlupe nach schweren Treffern blieb nach einem Ruckler für immer an (alle Phasen, `game_feel.gd`)
- [x] Stamm: Ein Tipp aufs Grummhorn fragt „Jagen“ oder „Singen“. Beim Singen brummt es drei Melodien aus drei Tönen vor, die man nachspielt; es gräbt danach genauso viel Nahrung aus, wie die Jagd bringt, und zieht als Freund mit Blumenkranz ins Dorf. Dort kann man auf ihm reiten, mit dem Stick oder per Tipp (`tribe_song.gd`, `horn_friend.gd`)
- [x] Stamm: Früchte direkt vor der Kamera standen riesig im Bild, jetzt blenden sie mit dem Laub aus
- [x] Stamm: Der Ritt hat einen Zweck. In jedem Nachbardorf laufen alle zusammen und staunen, ein Kind klettert auf. Nach drei Herzen Galopp bringt man es heim, und ein misstrauisches Dorf ist freundlich und überfällt nicht mehr; Nahrung und Bündnis gibt es dafür nicht (`ride_visit.gd`)
- [x] Stamm: Das Grummhorn blieb auf getippten Wegen am Bach stecken (19 von 120 Zufallswegen). Jetzt watet es hindurch, das Meer bleibt tabu
- [ ] Stamm: Anhören, ob die drei Töne des Grummhorns am Handy gut zu unterscheiden sind
- [x] Stamm: Beim Besuch mit dem Grummhorn suchen sich die Nachbarn Plätze, an denen weder Hütte noch Tier sie verdecken, auch hochkant
- [ ] Stamm: Ob 1,35 Sekunden zum Zurückspringen am Handy passen, muss jemand mit dem Finger ausprobieren
- [x] Stamm: Jedes Nachbardorf hat ein sichtbares Handwerk. Es pflückt Obst, fischt mit dem Speer, zieht Rüben aus dem Beet oder bricht Steine, trägt alles heim und stapelt es; ist der Stapel voll, wird gefeiert. Vorher standen die Sammler in vier von fünf Dörfern dauerhaft vor einem Baumstamm fest (`rival_work.gd`, nur Optik)
- [x] Stamm: Die Häuptlinge der Nachbardörfer leben. Mit Federstab rühren sie im Kessel, prüfen den Vorrat und schauen bei der Arbeit zu. Deinem Stamm gehen sie entgegen, je nach Stimmung freundlich oder drohend, zu Musik tanzen sie immer wilder, und im Überfall kommen die Gegenschläge sichtbar von ihnen (`rival_chief.gd`, nur Optik)
- [x] Stamm: Ein Nachbardorf stand mit Feuer, Banner und Hütte im Bach, Dörfer suchen sich jetzt trockenen Boden
- [x] Stamm: Hochkant gleitet der Blick sanft zum Steg, wenn ein Gast anlegt; wer selbst steuert, wird nicht gestört
- [ ] Bündnisse und Ranglisten auch außerhalb des Weltraums, falls sie zu einer Phase passen
- [x] Live-Anzeige anderer Spieler (Position in Echtzeit) durch asynchrone Spuren ersetzt, die Route `/v1/live` gibt es nicht mehr

### Multiplayer je Phase

Vorgabe: Jede Phase bekommt einen eigenen Multiplayer, der zu ihrem Spiel passt. Erreichbar ist er aus der Phase heraus, nicht nur aus dem Hauptmenü. Immer asynchron, Opt-in und offline mit Bots spielbar.

Clash of Clans ist nur ein Sinnbild für „asynchron“: Man trifft auf das, was andere gespeichert haben, und sie sehen später, was geschah. Kein Nachbau mit Basisbau, Truppenlisten und Überfällen in jeder Phase. Der Multiplayer folgt dem, was man in der Phase ohnehin tut.

Heute tauchen Kreaturen, Stämme, Städte und Reiche anderer in den Phasen auf, und Begegnungen kommen beim anderen als Post an. Eine eigene Aufgabe hat bisher nur der Stamm.

- [x] Zelle: Wettschwimmen gegen gespeicherte Bahnen anderer, Bestzeiten je Gewässer, offline gegen Stammgäste
- [x] Zelle: Das Wasser ist ruhig mit Lichtschächten statt fleckig, Pflanzen und Steine zeigen Farbe und Form, die eigene Zelle hebt sich in jedem Gebiet ab
- [x] Zelle: Fressen sieht man. Passendes Futter wird vor dem Maul eingesogen und in drei Bissen verschluckt, Beute zerfällt in Brocken ihrer Farbe und zwei Augen, auch zwischen fremden Zellen. Wer gefressen wird, verschwindet im Maul und schlüpft aus einem Ei; die Riesen wechseln dabei unsichtbar den Ort (`cell_feast.gd`)
- [x] Zelle: Der Aufstieg in die nächste Wasserschicht ist ein Ereignis. Die Kamera hält kurz den Atem an, die Zelle wächst in drei Schüben, Wasser rauscht vorbei, die Kleinen sinken in die Tiefe, und zwei Schatten steigen als neue Riesen auf (`cell_rise.gd`); solange tut niemand der Zelle weh
- [ ] Wettschwimmen: mit dem Finger auf einem Handy testen, ob Tempo und Torgröße stimmen; bisher nur mit gelenkter Testzelle geschwommen
- [x] Wettschwimmen: Bestzeiten gehören zum Gerät und überstehen einen neuen Spielstand (`user://swims.json`). Der Server prüft die ganze Bahn: Start, alle Tore der Reihe nach, Höchsttempo (`server/swim_course.py`; nach Änderungen an der Strecke `tools/swim/make_races.gd` laufen lassen)
- [x] Kreatur: Zweikampf in Runden mit jeder Kreatur am Nest, der andere sieht ihn später an seinem eigenen Nest als Wiederholung
- [x] Kreatur: Wer den Gruß erwidert, führt zum eigenen Nest mit Familie und tanzt Schritte vor, die man nachmacht; Freunde lassen Blumen am eigenen Nest, der andere sieht den Tanz später als Rückblick. Offline laden Stammgäste ein und kommen zurück
- [x] Zweikampf: Der Bericht wartet auf dem Gerät, bis der Server ihn hat
- [x] Stamm: Dörfer besuchen, überfallen und rächen, mit dem Boot direkt aus der Stammesphase
- [x] Zivilisation: Die Stadt anderer steht mit ihrem echten Bauplan und Rathaus auf dem eigenen Planeten und lässt sich durch Handel, Glaube oder Militär gewinnen; der andere sieht später den Verlauf an seiner Hauptstadt und behält sie
- [x] Zivilisation: Der Stadtplan schützt auf allen drei Wegen. Türme halten Angriffe aus, Fabriken bremsen Handel und Parks bremsen Glauben (acht davon: 1,5-mal so lange). Das gilt für jede Stadt; die Baukarten zeigen, wovor ein Gebäude schützt (`TownRules.guard_mult`)
- [x] Zelle und Kreatur: Andere ziehen auf ihren gespeicherten Wegen durch die Welt, mit Pfotenabdrücken oder Ringen hinter sich. Singen, Tanzen oder Berühren wird erwidert, der andere bekommt Post. Offline spazieren Stammgäste. Im Stamm übernimmt das Boot diese Rolle
- [x] Kreatur: Freunde vom Tanz kommen in harten Kämpfen zu Hilfe, werfen den Gegner um, lenken ihn ab und teilen danach Beeren; Angreifer bleiben vor ihrer Beute stehen statt in ihr
- [x] Kreatur: Kämpfe sind lesbar. Gegner holen sichtbar aus, eine Gefahrenzone am Boden zeigt die Reichweite, wer hinausläuft, weicht aus; Name, Lebensbalken und Krone liegen nicht mehr übereinander
- [ ] Kreatur: Ob 0,6 Sekunden zum Ausweichen am Handy passen, muss jemand mit dem Finger ausprobieren
- [x] Stufenstart: Die lange Pause beim ersten Betreten einer Phase ist fast weg (Kreatur im Software-Renderer 14,7 → 1,6 Sekunden). Die Engine bereitete Materialien für die falsche Kantenglättung vor und baute alles doppelt; das Spiel wärmt jetzt im Hintergrund die nächste Phase vor (`shader_warmth.gd`), und der Export liefert übersetzte Shader mit (`shader_book.tres`, neu erzeugen mit `tools/shader_book/collect.gd`)
- [x] Stufenstart: Auf langsamen Geräten baut eine Phase nach jedem Bild so lange weiter, wie das Bild gedauert hat. Vorher bestand das Laden dort fast nur aus Pausen (Stamm im überlasteten Emulator fast zwei Minuten)
- [ ] Stufenstart: Auf einem echten Handy messen, wie lange der erste Start nach dem Installieren dauert und ob das Vorwärmen unbemerkt bleibt
- [x] Stufenstart: Skript, Modelle, Bilder und Shader der nächsten Phase laden jetzt nebeneinander im Hintergrund, während sich das Ladebild bewegt und ein Balken wächst; bei Zwischenszenen schon während der Geschichte. Der Stillstand danach ist nur noch der Aufbau selbst (ohne Grafik gemessen: Weltraum 1140 → 285 ms, Zelle 1004 → 355, Zivilisation 1194 → 538, Kreatur und Stamm rund 1,8 → 0,9 s). Liste neu erzeugen, wenn Phasen neue Dateien brauchen: `python3 tools/stage_stock/collect.py` (`stage_stock.gd`)
- [x] Stufenstart: Kreatur, Stamm und Zivilisation bauen sich hinter dem Ladebild in kleinen Portionen auf, Bild und Balken laufen weiter. Längster Stillstand beim Aufbau ohne Grafik gemessen: Kreatur 950 → 84 ms, Stamm 1090 → 78, Zivilisation 590 → 116 (`stage_breath.gd`; neue lange Schritte mit `await StageBreath.pause()` trennen)
- [ ] Stufenstart: Der erste gezeichnete Frame einer Phase dauert im Software-Renderer bei kaltem Shader-Cache noch 6 bis 10 Sekunden; auf einem echten Handy messen, bevor daran gearbeitet wird
- [x] Stufenstart: Auch Zelle und Überfall bauen sich in kleinen Portionen auf, längster Stillstand ohne Grafik gemessen 102 → 25 ms und 99 → 39 ms
- [x] Stufenstart: Auch der Weltraum baut sich in Portionen auf, längster Stillstand ohne Grafik gemessen 440 → 31 ms
- [ ] Die APK wächst durch die übersetzten Shader von 108 auf 134 MB; x86_64 weglassen würde sie wieder kleiner machen
- [x] Weltraum: Heimatplaneten anderer liegen in der eigenen Galaxie, man lässt ein Geschenk da, und der andere sieht im Film, wie es gebracht wird. Die Live-Positionen sind hier weg
- [x] Weltraum: Bund mit bis zu fünf Reichen. Wer beschenkt hat, fragt an, der andere antwortet später; zusammen speist man ein Leuchtfeuer mit Glimmersalz, die hellsten der Woche stehen als Lichtsäulen nebeneinander. Offline machen Völker der Galaxie mit
- [x] Weltraum: Jeder Bund hat einen Festplaneten. Jede neue Stufe des Leuchtfeuers gibt einen Bauplatz, jeder setzt am Tag höchstens eins von sechs Dingen (Hain, Brunnen, Laterne, Statue, Bühne, Bogen), und was die anderen gebaut haben, steigt beim nächsten Besuch vor den Augen auf. Offline bauen die Völker der Galaxie mit (`fest_rules.gd`, `fest_planet.gd`)
- [x] Weltraum: Das Schiff fliegt mit Stick oder Tipp rund um den Planeten, holt über Schloten Glimmersalz hoch, die Nachtseite liegt im Mondlicht
- [x] Weltraum: Schnee und Eis haben blaue Schatten, Falten und Risse statt weißer Flecken, Gebirge und Wüsten haben feines Relief und Dünen; der Planeten-Shader rechnet dabei etwas weniger als vorher
- [x] Weltraum: Statt der Zahlenzeile zeigt eine gezeichnete Tafel das Klima als Zielscheibe (ein Pfeil zeigt, wohin das gewählte Werkzeug schiebt), Pflanzen und Tiere je Stufe und in Worten, was fehlt. Gesät wird Stufe für Stufe
- [x] Weltraum: Jede Waffe hat ihr eigenes Geschoss (Bolzen, Lanze, Rakete mit Schweif, dunkle Kugel mit Ringen), Schüsse folgen der Rundung des Planeten, Schiffe zerbrechen in Funken und Trümmer, der Schild leuchtet an der Trefferstelle, gezielt wird auf den nächsten Feind
- [x] Weltraum: Ein Tipp auf einen Feind markiert ihn, das Schiff schießt mit dem Laser weiter, bis alle besiegt sind, die Waffen öffnen sich von selbst, und Pfeile am Rand zeigen Feinde außerhalb des Bildes
- [x] Weltraum: Angriffe und Klimakatastrophen kommen etwa einmal in der Minute statt alle 32 Sekunden, nie zwei auf einmal und nicht während der ersten Ernte. Das Tempo der Testspieler bleibt bei 11 bis 12 Minuten
- [ ] Weltraum: Zielen durch Antippen mit Finger und Controller am Gerät ausprobieren
- [x] Weltraum: Terraforming geschieht dort, wo das Schiff schwebt. Ein neues Klima läuft als Welle um den Planeten, der Vulkan-Zünder lässt einen rauchenden Kegel aufsteigen (im Meer eine Insel), der Eis-Asteroid schlägt einen Kratersee (im Meer ein Atoll), Gesätes begrünt den Boden ringsum, und Tierherden sind zu sehen. Alles bleibt im Spielstand (`planet_work.gd`)
- [x] Weltraum: Herden ziehen in weiten Runden umher, bleiben stehen und grasen. Der Leuchtfaden fliegt zur nächsten Herde, hebt zwei Tiere taumelnd an Bord (die übrigen erschrecken, nach einer Weile wächst Nachwuchs nach) und setzt sie auf jungen Welten eins nach dem anderen ab; die Kamera senkt sich dabei. Mengen und Preise sind gleich geblieben (`life_beam.gd`)
- [x] Weltraum: Ein Tipp auf eine Herde holt genau diese Tierart, und der Laderaum zeigt jedes Tier, jeden Setzling und jeden Tropfen. Ein Ring zeigt, wer hier als Nächstes abgesetzt würde; passt die Art genau, gibt es ein paar XP (`life_hold.gd`)
- [x] Weltraum: Große Gebäude auf dem Heimatplaneten werden durchscheinend, solange sie Herde oder Leuchtfaden verdecken
- [x] Weltraum: Der Heimatplanet anderer hat jetzt dieselben Küsten, Vulkane, Seen, Haine und Herden wie bei ihnen selbst. Was seit dem letzten Besuch neu ist, steigt vor den Augen des Besuchers auf; offline bauen die Völker der Galaxie höchstens ein Ding am Tag
- [x] Weltraum: Der Name am Schiff eines anderen blendet hinter Knöpfen und Hinweistext aus
- [x] Tests: Der Lauf geht in zwei Hälften nebeneinander und braucht so noch rund 50 Sekunden (siehe README)

## Liste: Kreaturen

- [x] Kiefer klappen beim Beißen und Fressen
- [x] Fledermausflügel: Haut steht aufrecht, gebogene Finger
- [x] Beine ohne Ringe an den Gelenken
- [x] Federflügel von der Seite sichtbar
- [x] Kauen und Flügelschlag im laufenden Spiel angesehen
- [x] Insektenflügel von der Seite sichtbar
- [x] Flossen an Landtieren von der Seite
- [x] Knick am Knie weicher, wenn das Bein gestreckt ist
- [x] Schwanzfedern von der Seite
- [x] Laufen und Schwimmen als Bildfolge geprüft
- [x] Laufen und Schwimmen im laufenden Spiel ansehen
