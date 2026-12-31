# Projekt Harz live (Web-App, Webcams im und am Harz)

> Die übergreifenden Regeln (PR-Rhythmus usw.) stehen in der `CLAUDE.md`
> im Wurzelverzeichnis und gelten hier genauso.

- Statische Seite ohne Bauschritt, ausgeliefert über GitHub Pages:
  https://katonid.github.io/prae/harz-webcams/
- Kameras stehen nur in `kameras.js`. Vorgabe des Nutzers (12/2026):
  **nur echte Livestreams, keine Werbung davor.**
- Neue Fassung: `FASSUNG` in `app.js` und die drei `?v=` in `index.html`.
  Kein Service Worker, die Seite ist ohne Netz ohnehin nutzlos.

## Woher die Streams kommen

- wetter.com zeigt fremde Kameras. Die eigenen Adressen dort tragen ein
  Token, das nach 8 Stunden abläuft, und taugen nicht für eine statische
  Seite. Deshalb die Quelle beim **Betreiber** der Kamera suchen.
- **livespotting:** Einbettung auf der Betreiberseite suchen
  (`alias=…&ch=…`), dann
  `https://player.livespotting.com/v2/livesource/<ch>?type=customer`
  abfragen. Das Feld `source` ist die offene HLS-Adresse (ohne Token, CORS
  offen). `type=hub` liefert eine kleinere Auflösung.
- Der livespotting-Player brauchte bei Schierke 12 bis 22 Sekunden bis zum
  ersten Bild, das direkte `<video>` rund eine. Darum `stream` vor
  `player`; der Player ist nur der Rückfall.
- **Bad Harzburg nur über `…_720.m3u8`:** Die 360p-Spur in der gemischten
  Playlist (auch in `_hub`) lädt, spielt aber nie los. Eine neue Kamera
  deshalb mindestens 20 Sekunden laufen lassen und `currentTime` prüfen;
  `readyState` allein täuscht.
- Den allgemeinen Alias `PS_67c7a` nicht nehmen: Er schaltet Werbung ein.

## Geprüft und bewusst nicht aufgenommen (31.12.2026)

- **Alle Feratel-Kameras** (Brocken, Schloss Wernigerode, Schierke
  Parkhaus, St. Andreasberg, Thale, Quedlinburg, Wurmberg-Alm, Hohegeiß,
  Goslar, Hahnenklee): liefern aufgezeichnete MP4-Clips, bei wetter.com an
  `playbackMode: vod` zu erkennen.
- **Hahnenklee Kurpark (YouTube `D7jxNJvJ6G0`)**: gilt bei YouTube als live,
  zeigte morgens aber eine Nachtszene mit Stempel 30.12.2020.
- **Hahnenklee Feriendorf (livespotting `irs610ys`)**: leere Playlist.
- **Goslar Marktkirche, Tanne (SkylineWebcams)**: nur mit Werbung und
  Sitzungstoken, deshalb bloß als Link.
- Standbilder (Wurmbergseilbahn, Bocksberg, HSB, Altenau, Osterode).
