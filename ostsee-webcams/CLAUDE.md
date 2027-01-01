# Kameraliste Ostsee live (Ostholstein, Fehmarn, Plön)

> Regeln für die Auswahl wie in `harz-webcams/CLAUDE.md`: keine Werbung vor
> den Bildern, Fotos höchstens etwa anderthalb Stunden alt, tote Kameras raus.

- `kameras.js` wird über GitHub Pages ausgeliefert; die App holt sie beim
  Start und alle sechs Stunden. Neue Felder nur freiwillig. Eine eigene
  Webseite gibt es nicht.
- Geprüft am 01.01.2027: Streams zweimal je rund 25 Sekunden mit AVPlayer,
  Standbilder angesehen; Fotos über eine Viertelstunde verfolgt.
- **Livebilder:** Heiligenhafen, Haffkrug, Scharbeutz über livespotting (Feld
  `source`, siehe Harz); Großenbrode eigener Server (`/memfs/<Kanal>.m3u8`);
  Dahme und Kellenhusen nordwind-ev.de; Grömitz ostseelive.tv
  (`osl7` bis `osl9`).
- **Pelzerhaken:** Der Player fragt den Server (`h056`) selbst ab, er kann
  also wechseln. Dann neue Adresse im Player ablesen; er ist der Rückfall.
- **Weissenhäuser Strand** (Dauerbild): `fps=5` senkt die Datenmenge von rund
  900 auf 130 KB je Sekunde. Nicht weglassen.
- **Feratel** 3370 bis 3373, **Panomax** 4353 (Burgtiefe) und 12890 (Malente):
  `recent_hd` 1080 Punkte hoch, `recent_reduced` klein.

## Geprüft und nicht aufgenommen (01.01.2027)

- **Eutin** (gipsprojekt.de): Bild vom 16.01.2024. **Flügger Strand**: steht
  seit 21.12.2026.
- **Grömitz Strandidyll** (stream.kbit.de): AVPlayer bleibt in drei Versuchen
  stehen, nur Link.
- **Travemünde**: Der Player verlangt den Aufruf von der Betreiberseite (403).
  Nicht umgehen, nur Link.
- **Neustadt Hafen**: nur SkylineWebcams mit Werbung; die eigene Kamera der
  ancora Marina zeigt den Hallenvorplatz.
- **Großenbrode Ferienpenthouse**: nur ohne HTTPS. **Heiligenhafen Utkiek**:
  nur ein Clip von 12 MB.
- Nichts Brauchbares gefunden: Orth, Puttgarden, Burgstaaken (nur im
  Rundblick), Sierksdorf, Oldenburg, Kellersee. Fehmarn hat kein Livevideo.
