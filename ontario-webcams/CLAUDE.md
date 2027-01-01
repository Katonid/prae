# Kameralisten Ontario (Toronto, Niagara, Kingston & Picton, Ottawa & Gatineau)

> Regeln für die Auswahl wie in `harz-webcams/CLAUDE.md`: keine Werbung vor den
> Bildern, Fotos höchstens etwa anderthalb Stunden alt, tote Kameras raus.

- `toronto.js`, `niagara.js`, `kingston.js`, `ottawa.js`; ausgeliefert über GitHub
  Pages, benutzt von „Webcams live“. Nach Änderungen `python3 scripts/webcam-listen.py`.
- Geprüft am 01.01.2027.

## Quellen

- **511 Ontario** (`MTO(nr)`, `511on.ca/map/Cctv/<nr>`): alle paar Minuten neu;
  Bilder mit Wetterstempel (RWIS) etwa 20 Minuten alt. Einzige brauchbare
  Quelle rund um **Picton** (Glenora-Fähre, Adolphustown, Bloomfield, Sandhurst).
- **Ottawa** (`traffic.ottawa.ca/camera?id=`): Als `id` zählt die Kamera**nummer**
  (`number` in der Liste), nicht deren `id`. Bei jedem Abruf neu.
- **Parliament Hill** (tpsgc-pwgsc.gc.ca): etwa minütlich.
- **Kingston** (Ozolio): bei jedem Abruf neu. Waaban Crossing seltener.
- **YouTube**: Einige Streams beginnen eingebettet zwölf Stunden in der
  Vergangenheit; nach dem Sprung ans Ende sind sie 30 bis 60 Sekunden alt. Das
  macht `YoutubeSteuerung` von selbst.
- **Maid of the Mist**: Player von Verkada (amerikanischer Aussichtsturm), deshalb
  nicht in der Fotoshow.

## Nicht aufgenommen

- **Québec 511** (Gatineau): sperrt automatische Abrufe. Nicht umgehen, nur Link.
  Aus Gatineau bleiben die Stadtkamera in Hull und der Blick über den Fluss.
- **Camp Fortune**: nur Link. **511 New York**: Liste nicht abrufbar.
- „Niagara Falls Live“ (`7gBzLGlJnwk`) war offline; 511-Kamera 1367 beschädigt.
