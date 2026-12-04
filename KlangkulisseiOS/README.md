# Klangkulisse (native iOS-App)

Hintergrundmusik und Geräusche für einen Krimi-Dinner-Abend – für iPhone und iPad.

## Musik

- Beliebig viele **Playlisten**, umschaltbar über die Leiste oben
- Musik laden: einen **ganzen Ordner** wählen (z. B. in iCloud Drive) oder
  einzelne Dateien (MP3, M4A, AAC, WAV, AIFF, FLAC …). Die Titel werden in die
  App kopiert und spielen danach auch ohne Internet.
- **Titelbild:** Ist in der MP3/M4A ein Cover gespeichert, wird es angezeigt
  (groß im Player, klein in der Titelfolge und auf dem Sperrbildschirm)
- Abspielen/Pause, Stopp (weich ausgeblendet), Titel vor/zurück, Spulen
- **Titelfolge** auf Wunsch ein- und ausblenden; Antippen startet einen Titel
- **Zufällige Wiedergabe je Playliste** ein/aus; sonst gilt die festgelegte
  Reihenfolge – schnell zu ordnen über „Reihenfolge“ in der Titelfolge (Titel
  am Griff ziehen, einmal mischen, nach Titel/Dateiname sortieren, umkehren)
- Wiederholen der Playliste, Lautstärkeregler
- Steuerung auch über Sperrbildschirm und Kontrollzentrum
- **AirPlay-Knopf** im Player und in der Musik-Leiste: HomePod & Co. wählen;
  der Player zeigt, worüber gerade gespielt wird (Hinweis: über AirPlay kommt
  der Ton etwas verzögert an)

## Geräusche (Oberfläche der Soundboard-App)

- Boards mit je 16 frei belegbaren Feldern, Farben, Emojis, Sortieren per Ziehen
- Gesten je Feld (Tipp, Doppeltipp, langes Drücken) wie im Soundboard
- **Musik weicht dem Geräusch:** Startet ein Geräusch, blendet die Musik aus.
  Ist es zu Ende oder gestoppt, blendet die Musik an derselben Stelle wieder ein.
  Wahlweise wird die Musik nur leiser statt angehalten. Je Feld abschaltbar
  (z. B. für Regen, der über der Musik liegen soll); Felder können endlos wiederholen.
- **Nach dem Geräusch** je Feld wählbar: bisherige Musik weiterspielen, eine
  andere Playliste von vorn beginnen oder die Musik bleibt aus
- Unten eine Musik-Leiste: aktueller Titel, zurück · abspielen/pause · weiter

## Alle Geräte mit demselben Stand

- In den Einstellungen einen **gemeinsamen Ordner** verbinden (z. B. in iCloud
  Drive) – auf jedem Gerät einmal denselben
- Musik und Geräusche werden direkt aus diesem Ordner gewählt; Playlisten,
  Felder und Einstellungen legt die App als „Klangkulisse.json“ dort ab
- Jedes Gerät hält eine Kopie der Dateien bei sich (nicht in iCloud) und
  frischt sie auf, wenn sich im Ordner etwas ändert – am Abend läuft alles
  ohne Internet
- **Neue Stücke kommen von selbst dazu:** Eine Playliste, die per „Ganzen
  Ordner hinzufügen“ entstand (oder unter „Playliste bearbeiten → Ordner
  verfolgen“ verknüpft ist), bekommt beim Abgleich alle neuen Dateien aus
  diesem Ordner hinten angehängt
- **Gleiche Lautstärke:** Die App misst jeden Titel und jedes Geräusch und
  spielt lautere leiser (Einstellungen → „Gleiche Lautstärke“, Zielpegel
  wählbar)
- Fehlen Titel auf dem Gerät, holt **„Alle laden“** über der Titelfolge
  (oder im Playlisten-Editor) die ganze Playliste auf einmal

## Projekt öffnen und bauen

1. `KlangkulisseiOS/Klangkulisse.xcodeproj` in Xcode 16 (oder neuer) öffnen
2. Team ist eingetragen; auf iPhone/iPad (iOS 17+) oder im Simulator starten

Keine Entitlements nötig – iCloud-Drive-Dateien kommen über den Dateiwähler.
