# Projekt Webcams live (App für iPhone, iPad, Mac und Apple TV)

> Übergreifende Regeln: `CLAUDE.md` im Wurzelverzeichnis. Quelltext und Fallen:
> `OrteLiveKern/CLAUDE.md`. Kameras: `harz-`, `berlin-`, `ostsee-`,
> `alpen-`, `ontario-`, `staedte-` und `regionen-webcams/CLAUDE.md`.

- Bündelt alle Orte in einer App (Ansage des Nutzers, 01.01.2027): Harz, Berlin,
  Ostsee, Berchtesgaden & Salzburg, Wagrain & Flachau, Toronto, Niagarafälle (beide Seiten), Kingston & Picton, Ottawa &
  Gatineau; seit 1.0.3 Hamburg, München und Umgebung, Paris, London; seit 1.0.4
  Dortmund, Bodensee, Eifel & Mosel; seit 1.0.6 Schwarzwald, Ostfriesland, New York
  (nicht auf dem Apple TV, dort gibt es kein YouTube); seit 1.0.7
  Bordeaux & Royan mit Médoc und Arcachon; seit 1.0.8 Nürnberg & Franken, Prag,
  Südtirol; seit 1.0.11 Köln & Umgebung, Zugspitzregion. Der zuletzt gewählte Ort bleibt beim Neustart.
- Hier liegt nur: `Orte.swift` (Reihenfolge), Icon, die beigelegten Listen
  `<Ort>.js.txt`, Xcode-Projekt. Ein natives SwiftUI-Target für iOS 18, macOS 15 und tvOS 18
  (kein Catalyst). Projekt/Schema `WebcamsLive`, Bundle-Id
  `de.familie.webcamslive` — nach dem ersten Signieren nicht mehr ändern.
- **Versionierung:** Patch + Build je +1, Debug und Release; auch dann, wenn sich
  nur `OrteLiveKern/` geändert hat.
- Bei jeder neuen Fassung: `python3 scripts/webcam-listen.py`. Neue Kameras in
  den Listen kommen auch ohne neue Fassung an (alle sechs Stunden von Pages).
- Neue Orte gehören hierher, nicht in eine eigene App. Die drei Einzel-Apps
  ruhen (Ansage des Nutzers, 02.01.2027): nicht heben, nicht installieren. Ihre Ordner
  bleiben, bis er sie ausdrücklich entfernen lässt.
- Die Ontario-Orte zeigen die Ortszeit (sechs Stunden hinter uns; nachts ist es
  dort dunkel, das ist kein Fehler).
- `Config/Info.plist` erlaubt unverschlüsselte Abrufe nur für `skyone.at`: die
  einzige Kamera über Hallein gibt es nicht über HTTPS.
- **Nur Sammelknöpfe, fünf Stück** (seit 1.0.6): „Mittelgebirge“ (Harz, Eifel & Mosel,
  Schwarzwald), „Städte“ (Berlin, Hamburg, München, Paris, London, Dortmund, New York,
  Nürnberg & Franken, Prag, Köln & Umgebung),
  „Küste“ (Ostsee, Ostfriesland, Bordeaux & Royan), „Alpen & Bodensee“ (Berchtesgaden, Wagrain,
  Bodensee, Südtirol, Zugspitzregion) und „Kanada“.
- Tastenkürzel ⌘1 bis ⌘9 sind ausgeschöpft; weitere Orte hinten anfügen, sie bekommen keines.
- Icon: Weltkugel als Objektiv mit Ortsnadel, Vorlage `webcams-live/icon.svg`.
- Apple TV: Symbol als Ebenenbild `App Icon & Top Shelf Image.brandassets`.
  GitHub Actions baut die tvOS-Fassung **nicht** mit; vor jedem PR örtlich bauen:
  `xcodebuild build -scheme WebcamsLive -destination 'generic/platform=tvOS Simulator'`.
- Im Auswahlmenü von `ios-apps-build.yml` fehlt `WebcamsLive`: Der Zugang auf dem
  Mac mini darf keine Arbeitsabläufe ändern. Automatisch gebaut wird trotzdem.

## Widget (seit 1.0.10)

- Wunsch des Nutzers, 02.01.2027. Target `WebcamsLiveWidget` (Bundle-Id
  `de.familie.webcamslive.widget`), iPhone, iPad und Mac; **nicht** tvOS (`platformFilters`
  an Einbettung und Abhängigkeit). Zeigt ein Foto; Ort und Kamera wählt man im Widget,
  Vorgabe ist „Alle Orte“ und „Abwechselnd“. Livevideos kann ein Widget nicht, deshalb stehen nur
  Fotokameras zur Wahl und Orte ganz ohne Fotos fehlen.
- Mitübersetzt werden `OrteLiveKern/Kern`, `OrteLiveKern/Orte` und `Orte.swift`. **Jede
  neue Datei in `Kern/` oder `Orte/` zusätzlich in die Ausnahmeliste
  `5B640000000000000000002E` im pbxproj eintragen**, sonst fehlt sie dem Widget.
  Dort darf nichts stehen, was `Views/` oder `Dienste/` braucht.
- Die Kameralisten liegen nur in der App; `Kameraliste.app` findet sie vom Widget aus.
- Antippen öffnet `webcamslive://<Ort>/<Kamera>` (`Kern/Verweis.swift`).
- Bilder werden auf die Widgetgröße zugeschnitten: Ein Widget hat wenig Speicher, zu große
  Bilder zeigt das System nicht. Neues Foto etwa alle 25 Minuten; den genauen Takt
  bestimmt das System. Der runde Knopf (ab mittlerer Größe) holt sofort eines.
- Zwei `EntityQuery`-Typen dürfen nicht gleich heißen, auch nicht verschachtelt.
