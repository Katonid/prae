# Kameralisten Regionen (Bodensee, Eifel & Mosel, Dortmund, Schwarzwald, Ostfriesland, New York)

> Regeln für die Auswahl wie in `harz-webcams/CLAUDE.md`: keine Werbung vor den
> Bildern, Fotos höchstens etwa anderthalb Stunden alt, tote Kameras raus.

- `bodensee.js`, `eifel.js` (mit Koblenz, Mosel und Lahn), `dortmund.js` (mit
  Ruhrtal und Sauerland); Wunsch des Nutzers vom 01.01.2027. Ausgeliefert über
  GitHub Pages, benutzt von „Webcams live“. Nach Änderungen
  `python3 scripts/webcam-listen.py`. Geprüft in der Nacht zum 02.01.2027.

## Quellen

- **Ruhrverband** (`RUHR(name)`): rund eine Stunde alte Bilder, 640 × 480.
- **livespotting**: wie in `berlin-webcams/CLAUDE.md`.
- **Feratel**: viele Kameras ruhen nachts, letztes Bild aus der Dämmerung. Ebenso
  **Bad Schachen**; **Menden** stand nachts auf 22 Uhr.
- **ipcamlive** (Rorschach, Nordhelle): Einzelbild über `player/snapshot.php?alias=…`.
- **schleifenpics** (`RING(id)`, stefanfliss.de): kein Zeitstempel; Bilder wechseln im
  Abstand von einigen Minuten bis etwa einer Viertelstunde (durch Vergleich geprüft).
- **sauerland.camera**: gleiche Adressform wie foto-webcam.eu.

## Nicht aufgenommen (01.01.2027)

- **Stadt Dortmund** (Friedensplatz, Alter Markt, Phoenix-See): Die Stadt zeigt ihre
  Webcams nach einer Datenschutzprüfung nicht mehr. SkylineWebcams: Werbung.
- **mosel-webcams.de** (Zell, Traben-Trarbach, Bernkastel …): Bilder nur für die eigene
  Seite freigegeben, deshalb nur als Link.
- livespotting **Nonnenhorn** (Pausentafel), **Sipplingen** (steht auf einem Bild vom Tag),
  **Eriskirch** (kein Bild).
- **schleifenpics** Start/Ziel (nachts nichts zu erkennen) und Adenauer Forst (Bild
  abgeschnitten). **Trier** (tnw.eu): eine Woche alt.
- **Deutsches Eck der BfG**: Bot-Abfrage. **Limburg**: nicht erreichbar.
- Nur unverschlüsselt: **Kröv**, **Burg Altena**, **Seehotel Friedrichshafen**.
- **Kronenburg, Heimbach, Meinerzhagen, Plettenberg, Stockach**: veraltet.

## Schwarzwald, Ostfriesland, New York (Wunsch vom 02.01.2027, geprüft am selben Tag)

`schwarzwald.js`, `ostfriesland.js` (mit Dangast und JadeWeserPort), `newyork.js`.

- **Schwarzwald:** die meisten Adressen stehen auf schwarzwald-tourismus.info/webcams
  und liftverbund-feldberg.de. Bad Wildbad kommt über livespotting.
- **Norderney** (`NORDERNEY(nr)`): offene Videoadresse der Stadtseite; 1 Wasserturm,
  3 Nordstrand, 4 Weststrand.
- **New York gibt es nur über YouTube**, deshalb fehlt der Ort auf dem Apple TV
  (`WebcamsLive/Orte.swift`). Bricht ein Livestream ab, bekommt er meist eine neue Kennung.

Nicht aufgenommen:

- **New York:** 1560/1515 Broadway und Duffy Square (nur Reklametafeln oder Gerüst),
  `VGnFLdQW39A` (wechselnde Kameras), Upper East Side (Hinterhof), zwei nicht einbettbare
  Skylines. Verkehrskameras von 511NY (offene HLS `R11_…`): Autobahnen ohne Namen.
  NYC DOT nicht erreichbar, hazecam.net seit Jahren alt, nyharborwebcam mit Werbung.
- **Schwarzwald:** Belchen-Panorama (Bild fehlerhaft siebenmal wiederholt), Schweighausen
  und Hohtann-Belchen (viel Werbung im Bild), Feldbergblick (abgeschnitten), Grindehütte
  (vereist). Veraltet: Badenweiler, Hausach, Forbach, Hundseck, Lahr, Oberkirch, Schönau.
  Titisee, Schluchsee, Mummelsee: nur als Link, keine freie Bildadresse.
- **Ostfriesland:** Leuchtturm Campen (Pausentafel), Borkum Seehundbank (kein Bild),
  Feratel 3257, 3262 und 43011 (leer). Veraltet: Atelier am Meer Langeoog, Pavillon
  Südbrookmerland. Neuharlingersiel und Juist nur als Link. Ditzum: Seite leitet im Kreis.
  Baltrum, Wangerooge: nichts gefunden.
