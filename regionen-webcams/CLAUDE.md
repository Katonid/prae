# Kameralisten Regionen (Bodensee, Eifel & Mosel, Dortmund, Schwarzwald, Ostfriesland, New York, Bordeaux & Royan, Nürnberg & Franken, Prag, Südtirol, Köln)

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
  Dornumersiel Hafen (YouTube `QfOEaDVbLaU`): gilt dort als live, ist aber offline.

## Bordeaux & Royan (Wunsch vom 02.01.2027: „Bordeaux, Médoc, Royan“)

`bordeaux.js`, mit Arcachon. Fast alles kommt von **Viewsurf**:

- `FEST(ordner)`: Livekameras, Standbild `media.jpg` unter fester Adresse, alle 10 Minuten
  neu. Das Livevideo selbst gibt es nur mit wechselndem Schlüssel; nicht nachbauen.
- `SUCHE(pfad, ordner)`: Der Bildname enthält die Aufnahmezeit. Die App liest die Seite
  `bildseite` und nimmt das neueste `media_<Zeit>.jpg` aus `bildordner`
  (`OrteLiveKern/Kern/Bildsuche.swift`, erst ab Webcams live 1.0.7).

Nicht aufgenommen: Royan Hafen, Grande Conche, Saint-Palais Centre (Standbild Monate alt,
Livevideo nur beim Anbieter), Andernos und La Salie (ohne aktuelles Bild), Montalivet Plage
und Plage Nord (Bild aus der Nacht), ältere Bordeaux-Kameras (von 2021). Der offene Stream
„Royan Pontaillac“ von vision-environnement ist eine **Aufzeichnung aus Bourcefranc vom
September 2025**. Le Verdon, Pauillac, Cap Ferret, Dune du Pilat: nichts Freies gefunden.

## Nürnberg & Franken, Prag, Südtirol (Wunsch vom 02.01.2027, geprüft am selben Tag)

`nuernberg.js`, `prag.js`, `suedtirol.js` (Kennungen `nb-`, `pr-`, `sr-`).

- **Stadt Prag** (`STADT(nr)`): Bilder stecken als Base64 in JSON, ohne Zeitstempel. Das kann
  die App erst ab 1.0.8. Nummern stehen auf bezpecnost.praha.eu/mapy/kamery.
- **SlowTV** (Prag, Hauptbahnhof): blendet gelegentlich eine eigene Werbetafel ein.
- **Südtirol:** Feratel-Nummern je Region auf suedtirol.info (Wetter und Webcams);
  `LAND(nr, name)` ist suedtirolerland.it, `RAS` der Südtiroler Rundfunk.

Nicht aufgenommen:

- **Franken:** Flughafen Nürnberg, Rothenburg, Bamberg Altstadt (Player nur beim Betreiber,
  deshalb Link). Zirndorf Marktplatz (zu klein), Laufamholz (Dunst mit Wetterkarte), Weißenburg
  (Falkennest), bnv-bamberg und bvor (veraltet).
- **Prag:** SkylineWebcams (Werbung, nur Link), Autobahnkameras, 500046 und 101046 (Rotstich),
  500073, 500507, 410027, 117004 (nicht verfügbar), Feratel 2127 (kein Bild).
- **Südtirol:** suedtirolerland 268 (Selfie-Punkt am Reschensee, Personen erkennbar), 20, 223
  (Wochen alt), 1, 83 (defekt), 172 (Nachtbild); Foto-Webcam Kalterer See, Olang, Niederdorf,
  Gummer, St. Jakob (außer Betrieb); Feratel 6217, 6226, 6238, 6245 (kein Bild); vereiste
  Gletscherkameras (Becherhaus, Ridnaun, Rieserferner).

## Köln & Umgebung (Wunsch vom 02.01.2027, geprüft am selben Tag)

`koeln.js` (Kennungen `kl-`), mit Flughafen, Bonn, Königswinter, Bergisch Gladbach, Monheim.

- **Flughafen Köln/Bonn** (`FLUGHAFEN(kennung)`): offene HLS-Adressen von der Seite des Flughafens.
- **koeln.de** (`PLATZ(nr)`): 24 Verkehrskameras, 01 bis 24; Namen auf koeln.de/verkehr/verkehrskameras.
  Aufgenommen sind nur die bekannten Plätze und Brücken, keine reinen Kreuzungen.
- **Lanxess-Turm**: ipcamlive, Alias `towercamcologne`.

Nicht aufgenommen:

- **DOMRADIO** (YouTube `u3pwYYYeDKE`, „Kölner Dom: Live-Webcam“): gilt als live, zeigt aber ein
  **Standbild** (strahlender Mittag, während es dämmerte). Laufender Stream beweist kein Livebild.
- **wetter.com** (KölnTurm, Bonn Kennedybrücke, Düsseldorf, Wuppertal): Adresse nur mit wechselndem
  Schlüssel. Nicht umgehen, nur Link.
- „Rhein live“ (`PJZCHw45YWA`): nicht einbettbar. Siegburg, bonncam, Uni Bonn, Roncalliplatz,
  Sünner-Terrasse: tot oder leer. Bergische Orte bei Windy: nur mit dessen Einbettung.
