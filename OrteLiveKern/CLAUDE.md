# Gemeinsamer Kern der „… live“-Apps

> Übergreifende Regeln stehen in der `CLAUDE.md` im Wurzelverzeichnis.

- Quelltext für alle Orts-Apps (Ansage des Nutzers, 01.01.2027). Jede App ist ein
  eigenes Xcode-Projekt und bindet diesen Ordner als synchronisierte Gruppe
  `../OrteLiveKern` ein: `WebcamsLiveiOS` (alle Orte, die Haupt-App),
  `BerlinLiveiOS`, `OstseeLiveiOS`. **Harz live hat noch eigenen, unabhängigen Quelltext.**
- **Orte stehen in `Orte/`** als `static let` in `extension Ort` (Kennung, Name,
  Listenadresse, Farben, Silhouette, freiwillig `bewegt` und `zeitzone`). Welche
  eine App zeigt, sagt `Ort.alle` in ihrer `Orte.swift`. Bei mehreren erscheinen
  Umschalter und Mac-Menü „Ort“ (⌘1, ⌘2 …) von selbst.
- **Länder:** Orte mit gleichem `land` („Kanada“, „Städte“ und „Alpen & Bodensee“; Wunsch des Nutzers,
  01.01.2027: sonst zu unübersichtlich) teilen sich einen Knopf; darunter steht dann
  eine zweite Reihe. Das Land öffnet den dort zuletzt gewählten Ort (`ort.<Land>`).
- `Ortswahl` merkt sich den Ort unter dem Schlüssel `ort`. `Ort.hier` ist der
  gewählte Ort und beobachtbar. **Kennungen von Orten und Kameras nie ändern**:
  Daran hängen die gemerkte Wahl und die Auswahl für die Show. Kamerakennungen
  müssen über alle Orte eindeutig sein.
- **Neuer Ort:** Datei in `Orte/`, Liste in einem `…-webcams`-Ordner, in
  `scripts/webcam-listen.py` eintragen und ausführen, `Ort.alle` ergänzen.
  **Keine neue App** dafür anlegen (Ansage des Nutzers: alles in einer App).
- **Nur noch Webcams live wird weiterentwickelt** (Ansage des Nutzers, 02.01.2027):
  Harz live, Berlin live und Ostsee live ruhen. Nach Änderungen hier nur
  Webcams live bauen, heben und installieren. GitHub Actions übersetzt Berlin und
  Ostsee weiter mit; das genügt als Kontrolle.
- **iPad: höchstens drei Kameras nebeneinander** (`HauptView.spalten`; Wunsch des
  Nutzers, 02.01.2027). iPhone, Mac und Apple TV richten sich nach dem Platz.

## Apple TV (`#if os(tvOS)`, seit Webcams live 1.0.1)

- Wunsch des Nutzers, 01.01.2027. Nur `WebcamsLive` hat die Plattform; die
  Einzel-Apps bleiben ohne. Maße, Auswahlrahmen und die große Ansicht (`BuehneTV`)
  stehen in `Views/Fernsehen.swift`, sonst gemeinsamer Quelltext.
- **tvOS hat kein WebKit:** YouTube und fremde Player entfallen (`Kamera.zeigbar`),
  28 von 199 Kameras (01.01.2027, vor den Städten), vor allem Niagara (2 von 9 bleiben) und Toronto
  (6 von 12). Nicht über inoffizielle YouTube-Adressen umgehen.
- Fernbedienung: links/rechts blättern, Klick vergrößert (2-, 4-fach, dann
  zurück), Pfeile verschieben den Ausschnitt, Wiedergabetaste Show/Anhalten, Zurück.
- Die große Ansicht ist ein `fullScreenCover`: So steht die Auswahl danach wieder
  auf derselben Kachel. **Kein `GeometryReader` um die Ebenen:** Darin blieb das
  erste Bild schwarz, bis sich etwas anderes änderte.
- **Einstellungen ohne Unterseiten:** Aus einer Unterseite schließt „Zurück“ den
  ganzen `fullScreenCover`. Ein Klick schaltet den Wert weiter.
- Beendet man die laufende App im Simulator hart (`--terminate-running-process`),
  liegt danach der Startbildschirm davor; noch einmal starten. Kein Absturz.

## Kameraliste

`<Kennung>.js.txt` in der App, Quelle im `…-webcams`-Ordner, mit `KAMERAS` und `EXTERN`, Aufbau wie bei Harz live, dazu freiwillig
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
  `-ort toronto -show.autostart YES -show.dauer 5 -show.inhalt videos`.

- **Wisch vom linken Rand = eine Ebene zurück** (Ansage des Nutzers, 02.01.2027: „Wischen
  vom Rand aus“; `Views/Randwisch.swift`, nur iPhone und iPad). Gilt in der großen Ansicht
  (auch vergrößert), in der Fotoshow und in den Einstellungen. Aus der **Kameraübersicht**
  führt er in die Ortsauswahl (`Views/Ortsauswahl.swift`, seit Webcams live 1.0.9): Der Nutzer
  will den Ort wechseln, ohne erst nach oben zu scrollen. Nur wer in den ersten
  32 Punkten beginnt, geht zurück; jedes andere Wischen blättert wie bisher.
- **Bilder in JSON** (Stadt Prag: `contentBase64`) packt `Bildholer.ausgepackt` aus. Das
  Hinweisbild „KAMERA NENÍ K DISPOZICI“ erkennt es an genau 66 854 Byte.
- **Widget angetippt, während schon eine Kamera groß offen ist:** `Buehne.zeige` blendet über und
  räumt nicht ab; sonst blieb die Ansicht schwarz (behoben in Webcams live 1.0.11).
