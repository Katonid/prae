# Kameralisten Alpen (Berchtesgaden & Salzburg, Wagrain & Flachau)

> Regeln für die Auswahl wie in `harz-webcams/CLAUDE.md`: keine Werbung vor den
> Bildern, Fotos höchstens etwa anderthalb Stunden alt, tote Kameras raus.

- `berchtesgaden.js` (mit Ramsau, Schönau, Bischofswiesen, Bad Reichenhall,
  Salzburg, Hallein, Golling) und `wagrain.js` (mit Kleinarl, Flachau,
  Flachauwinkl, St. Johann, Alpendorf); Wunsch des Nutzers vom 01.01.2027.
- Ausgeliefert über GitHub Pages, benutzt von „Webcams live“. Nach Änderungen
  `python3 scripts/webcam-listen.py`. Geprüft am 01.01.2027 abends.

## Quellen

- **blickfix** (vier Livestreams in Berchtesgaden und Schönau): offene
  HLS-Adresse, ohne Werbung. Die Kennung steht im Player
  `https://tech.blickfix.eu/player/v1/index.php?c=<Nr>`.
- **Feratel**, **Panomax**: siehe Harz und Ostsee. Die Panomax-Nummer steht als
  `camId` im Quelltext der Panoramaseite.
- **foto-webcam.eu**: `/webcam/<Name>/current/1920.jpg`, klein `720.jpg`. Alle
  Kameras mit Koordinaten: `/webcam/include/metadata.php`.
- **Shuttleberg** (`cam1` bis `cam5`): `cam5` zeigt Kleinarl. Die Uhr im Bild von
  `cam4` geht eine Stunde vor.
- **Hallein** (`te-hallein`): nur ohne HTTPS, siehe `WebcamsLiveiOS/CLAUDE.md`.
- **Nachts stehen viele Kameras still** (ein Teil von Feratel und Panomax,
  Shuttleberg): letztes Bild aus der Dämmerung. Die App zeigt die Uhrzeit,
  die Show lässt Bilder über drei Stunden aus. Nicht als tot aussortieren.

## Nicht aufgenommen (01.01.2027)

- **Königssee, Bootshütten** (livespotting): Der Player verlangt den Aufruf von
  der Betreiberseite. Nicht umgehen, nur Link.
- **Wagrain, Ortspanorama und Zentrum** (wagrain24.at): liefert fremden Aufrufern
  nur eine Hinweistafel. Nicht umgehen, nur Link.
- **blickfix** Ramsau, Obersalzberg, Oberau, Edelweiß-Dachterrasse: abgeschaltet (404).
- **Feratel** 3181, 3086, 5287: „kein aktuelles Bild“. 75xxx sind Drohnenflüge,
  Wochen alt. **Gotzenalm**: Bild vom September 2026.
