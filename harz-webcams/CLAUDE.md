# Projekt Harz live (Web-App, Webcams im und am Harz)

> Die übergreifenden Regeln (PR-Rhythmus usw.) stehen in der `CLAUDE.md`
> im Wurzelverzeichnis und gelten hier genauso.

- Statische Seite ohne Bauschritt, ausgeliefert über GitHub Pages:
  https://katonid.github.io/prae/harz-webcams/
- Kameras stehen nur in `kameras.js`. Vorgabe des Nutzers (12/2026):
  **keine Werbung davor.** Fotos sind ausdrücklich auch erlaubt, sofern sie
  **nicht älter als etwa anderthalb Stunden** sind (Ansage vom 31.12.2026,
  „nicht so pingelig“, Hauptsache nicht 10 Stunden oder Wochen alt;
  ersetzt „nur Livestreams“ und „wenige Minuten“).
- Neue Fassung: `FASSUNG` in `app.js` und alle `?v=` in `index.html`
  (sieben) und `manifest.webmanifest` (drei; iPhones merken sich Icons lange).
  Kein Service Worker, die Seite ist ohne Netz ohnehin nutzlos.
- `harz-live.zip` ist das Paket für den eigenen Webspace des Nutzers. Bei
  jeder neuen Fassung mit `./zip-bauen.sh` neu bauen.

## Gestaltung

- Ansage des Nutzers (12/2026): **kein Grün**, dafür „Wow-Effekt" mit
  Schatten und weichen Übergängen. Grundton Dämmerungsblau, Akzent Kupfer.
- Umgebungslicht: `<video>` wird auf eine 32×18-Leinwand gemalt und per CSS
  weichgezeichnet. Klappt nur bei `stream`, nicht bei fremden Playern; dort
  gelten `farben` aus `kameras.js`.
- Beim Wechsel zwischen den Ansichten wandert das laufende `<video>` mit
  (View Transitions, ohne Unterstützung einfacher Umbau).
- „Live" steht nur da, wenn ein eigenes `<video>` oder `mjpeg` wirklich
  läuft. Fotos nennen stattdessen ihren gemessenen Takt (`neu`).
- In „Alle zugleich" öffnet ein Tipp auf Bild ODER Text die Kamera groß
  (Wunsch des Nutzers). Darum dort keine Videosteuerung und
  `pointer-events: none` auf den Playern.
- „Alle zugleich" lädt nur, was im Bild ist (`waechter`), und leert den Rest.
- **Bildrate nicht im verdeckten Browserfenster messen:** Dort fällt jede
  Seite auf 1 bis 3 Bilder je Sekunde, sobald irgendeine CSS-Animation
  lief, auch eine nackte Testseite. Ohne Animation waren es 51.

- **Icon:** Brocken mit Sendemast vor der Sonne als Objektiv, roter
  Live-Punkt. `icon.svg` ist die Vorlage für 180/192/512, `icon-klein.svg`
  für `favicon.ico`. Umrechnen: `qlmanage -t -s 1024` und `sips -z`. Die
  Vorlage muss dafür ohne runde Ecken sein, sonst werden sie weiß.
- **Vollbild** (Wunsch des Nutzers): Tipp aufs große Bild, Knopf, Wischen
  und Pfeiltasten. CSS-Hülle, weil das iPhone Vollbild nur für `<video>`
  kennt. Die Videos haben deshalb keine eigene Steuerung mehr. Fremde
  Player schlucken den Tipp, dort bleibt der Knopf.
- **Fotoshow** (`show.js`, Wunsch des Nutzers für den Mac): eigene Ebene
  `#show`, zufällige Reihenfolge, nächstes Bild lädt unsichtbar vor. Eine
  Kamera ohne Bild nach 15 Sekunden wird übersprungen. Fremde Player
  (Braunlage) fehlen darin, weil sich nicht feststellen lässt,
  ob sie ein Bild zeigen. Der Bildschirm bleibt nur über HTTPS wach (Wake
  Lock), auf der DiskStation zeigt der Dialog einen Hinweis.
- Die native App liegt in `HarzLiveiOS/` (seit 31.12.2026) und liest
  **diese** `kameras.js` von GitHub Pages. Aufbau und Feldnamen deshalb nicht
  ändern, neue Felder nur freiwillig.
- Entfernte Bilder immer über `leere()` abräumen: Nur dort enden die
  Zeitgeber der Fotos, sonst laden sie unsichtbar weiter.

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
- **Wernigerode** (video-stream-hosting) und **Blankenburg** (Ant Media,
  `/LiveApp/streams/<name>.m3u8`) laufen ebenfalls direkt. Der Player von
  Wernigerode blieb schwarz, weil er mit Ton starten wollte; als Rückfall
  braucht er `mute=1`. Nur noch Braunlage (rtsp.me, Token) hängt
  am fremden Player.
- **Bad Harzburg nur über `…_720.m3u8`:** Die 360p-Spur in der gemischten
  Playlist (auch in `_hub`) lädt, spielt aber nie los. Eine neue Kamera
  deshalb mindestens 20 Sekunden laufen lassen und `currentTime` prüfen;
  `readyState` allein täuscht.
- Den allgemeinen Alias `PS_67c7a` nicht nehmen: Er schaltet Werbung ein.

## Fotos

- `foto` + `takt` (Sekunden bis zum Neuladen) + `neu` (Text zum gemessenen
  Takt). `takt` ist nur unser Abrufen, nicht die Erneuerung der Kamera.
- **Das Alter kann die Seite selbst nicht prüfen** (kein CORS bei den
  Betreibern). Eine stehengebliebene Kamera fällt nur am Zeitstempel im
  Bild auf. Vor der Aufnahme deshalb `Last-Modified` über zehn Minuten
  verfolgen; eine einzelne Messung reicht nicht.
- **Feratel:** Das „Livevideo“ dort ist ein aufgezeichneter Clip
  (wetter.com: `playbackMode: vod`), das Foto dagegen aktuell und ohne
  Token: `https://wtvpict.feratel.com/picture/<Größe>/<cam>.jpeg`, 36 = bis
  4K, 37 = 720 Pixel. Die Uhrzeit steht unten rechts im Bild. Weil ein Bild
  2 MB hat, nimmt „Alle zugleich“ die kleine Fassung (`klein`).
- `mjpeg` (Miniaturenpark): Dauerbild des Servers, zum Beenden `src` weg.

## Geprüft und bewusst nicht aufgenommen (31.12.2026)

- **Luchsgehege Rabenklippe** (zwei Livestreams): auf Wunsch des Nutzers
  wieder entfernt. Das Foto „Rabenklippe" mit Brockenblick bleibt.
- **Bad Sachsa (ipcamlive `badsachsa`)**: seit der ersten Fassung „nicht
  verfügbar“, auf Wunsch des Nutzers am 31.12.2026 entfernt.
- **Brocken-Panorama (Roundshot)**: blieb als `iframe` im Test schwarz
  (allein geöffnet geht es, nur unter `/public/`), deshalb Link.
- **Livevideo vom Brocken**: gibt es nicht, nur Fotos und das Panorama.
- **Wurmbergseilbahn**: nur Abfahrt und Hexenlift aufgenommen (morgens
  Bilder von 09:41 und 10:22, also rund alle 40 Minuten). Seilbahn, Brocken, Braunlage,
  Wasserwelt und Ziegengehege zeigten den Vortag im Dunkeln.
- **Thale (Seilbahn), Schloss Wernigerode, alte Bocksberg-Kamera bei
  Goslar**: Bilder von 2023/2024. **St. Andreasberg**: nur ohne HTTPS und
  nicht erreichbar.
- **Feratel 3247 und 3257** (Hohegeiß, Wurmberg-Alm): „Derzeit ist kein
  aktuelles Bild verfügbar“.
- **Hahnenklee Kurpark (YouTube `D7jxNJvJ6G0`)**: gilt bei YouTube als live,
  zeigte morgens aber eine Nachtszene mit Stempel 30.12.2020.
- **Hahnenklee Feriendorf (livespotting `irs610ys`)**: leere Playlist.
- **Goslar Marktkirche, Tanne (SkylineWebcams)**: nur mit Werbung und
  Sitzungstoken, deshalb bloß als Link.
