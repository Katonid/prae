# Gemeinsamer Kern der „… live“-Apps

> Übergreifende Regeln stehen in der `CLAUDE.md` im Wurzelverzeichnis.

- Quelltext für mehrere Orts-Apps (Ansage des Nutzers, 01.01.2027: die App „für
  andere Orte“ benutzen). Jede App ist ein eigenes Xcode-Projekt und bindet diesen
  Ordner als synchronisierte Gruppe `../OrteLiveKern` ein. Benutzt von:
  `BerlinLiveiOS`, `OstseeLiveiOS`. **Harz live hat noch eigenen, unabhängigen Quelltext.**
- Der Kern kennt keinen Ort. Was eine App ausmacht, steht in ihrem Ordner:
  `extension Ort { static let hier = Ort(…) }` (Name, Listenadresse, Farben,
  Silhouette), `Assets.xcassets`, `PrivacyInfo.xcprivacy`, `kameras.js.txt`.
- **Neuer Ort:** `BerlinLiveiOS/` als Vorlage kopieren, Namen, Bundle-Id und
  Objekt-Kennungen (`4A53…`) ersetzen, `Ort.hier` und Liste schreiben, in
  `welche-apps.py` bei `APPS` **und** `KERNE` eintragen.
- **Eine Änderung hier betrifft alle Apps des Kerns:** alle bauen und bei jeder
  die Fassung heben.

## Kameraliste

`kameras.js` mit `KAMERAS` und `EXTERN`, Aufbau wie bei Harz live, dazu freiwillig
`youtube` (Kennung), `gruppe` (eigener Abschnitt am Ende) und `rundblick`
(sehr breites Foto, zieht in der großen Ansicht langsam vorbei, hält beim Zoomen an). Neue Felder immer
freiwillig. Die App lädt die Liste alle sechs Stunden von GitHub Pages.

## Verhalten und Fallen

Alles aus `HarzLiveiOS/CLAUDE.md` gilt auch hier (Wachhalten, Zoom, `stopp()`,
AVPlayer nie im Hauptfaden befragen). Neu:

- **YouTube (`YoutubeSteuerung`)**: Eingebettet beginnen manche Streams zwölf
  Stunden in der Vergangenheit. Der Player meldet je Bild `ingestionTime`; als
  laufend zählt nur, was jünger als drei Minuten ist, sonst springt die App 20 Sekunden
  vor das Live-Ende. **Nicht genau ans Ende springen:** Dort blieb der Player im
  Zustand „puffert“ hängen, die Kacheln fielen nach 24 Sekunden aus (in der Show
  unsichtbar, weil kürzer). Puffert er sieben Sekunden, wird neu gesprungen. Deshalb laufen YouTube-Kameras auch in der Show. Die einbettende
  Seite braucht eine Herkunft (`baseURL`), sonst verweigert YouTube das Bild.
- **Verdecktes Mac-Fenster:** macOS hält den YouTube-Player dann phasenweise an.
  Diese Zeit zählt nicht als Ausfall (`verdeckt`). Beim Messen nicht täuschen
  lassen: Jede regelmäßige Abfrage der Seite hält den Player wach.
- **Pausentafel (`Pausentafel`)**: livespotting sendet bei ausgefallener Kamera
  ein altes Bild mit blauer Blase „Wir sind bald zurück“ weiter. Erkannt an
  sechs festen Farbpunkten; gilt als ausgefallen.
- Prüfen im Protokoll: `/usr/bin/log show --last 2m --predicate 'subsystem ==
  "<Bundle-Id>"'` zeigt je Kamera `da`/`ausgefallen` und die Wechsel der Show.
  Startargumente überstimmen Einstellungen, ohne sie zu ändern:
  `-show.autostart YES -show.dauer 5 -show.inhalt videos`.
