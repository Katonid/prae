# Projekt „Weißt du noch?" (iPhone, iPad, Mac)

> Die übergreifenden Regeln (Sprache, PR-Rhythmus, iOS-Pflichten, Mac mini) stehen in
> der `CLAUDE.md` im Wurzelverzeichnis und gelten hier genauso.

- **Auftrag** (12/2026): Die Web-App `weisst-du-noch/` als native App, ohne DiskStation und
  Tailscale. Der Nutzer verteilt je Person ein Album, die Empfänger sehen täglich die
  Aufnahmen vom selben Tag früherer Jahre. Die Web-App bleibt daneben bestehen.
- Ordner `WeisstDuNochiOS/`, Projekt/Schema `WeisstDuNoch`, Bundle-Id
  `de.familie.weisstdunoch` (Widget: `.widget`), App-Gruppe `group.…`, Container
  `iCloud.…`. iOS 18, Mac Catalyst. Patch + Build je +1. Erste Fassung 1.0.0 (1).
- **Keine Namen der Empfänger ins Repo.** In Tests heißt die Person „Alex".

## Festlegungen des Nutzers

- **Kein geteiltes Album:** In „Fotos" könnten die Empfänger sofort alles ansehen.
- **Sperre:** sichtbar sind nur heute und höchstens 10 Tage zurück, nie etwas Kommendes.
- **ALLE Fotos liegen vorab in der Cloud** („Stromausfall im Urlaub"). Ein kleines Fenster
  war vorgeschlagen und wurde ausdrücklich abgelehnt. Die Tagesblätter reichen 366 Tage voraus.
- Verteilt wird vom Mac (immer an), vom iPhone muss es aber auch gehen.
- Leerer Tag: die letzte Erinnerung DAVOR, nie eine spätere (anders als die Web-App,
  sonst wäre es ein Vorgriff).

## Aufbau

- `Gemeinsam/Kern/`: Tagesrechnung, Fenster, Zusammenführen. Ohne Fotos und CloudKit,
  geprüft mit `Kernpruefung/pruefen.sh`. Nach jeder Änderung laufen lassen.
- `Wolke.swift`: eine Zone je Person (`person-<UUID>`) in der privaten Datenbank, als ganze
  Zone nur lesend geteilt. EIN Datensatztyp `Eintrag` (`daten`, `bild`, `film`); Namen:
  `person`, `tag-2026-12-30`, `foto-<Kennung>`. Gelesen wird nur über Namen, kein Index nötig.
- `Verteiler.swift`: Tag für Tag erst Fotos, dann Tagesblatt. Stündlich, nach Änderungen in
  der Mediathek und beim Öffnen. Mac und iPhone schreiben beide: Jedes nimmt nur weg, was es
  selbst beigetragen hat, der Mac übernimmt, was er auch kennt (`Plan.vereint`).
- Foto- und Albumkennung kommen aus `PHCloudIdentifier`, sonst lüde jedes Gerät alles
  doppelt hoch. Ohne iCloud-Fotos gilt die Kennung nur für das eine Gerät.
- `Abholer.swift` (App und Widget): holt nur die 11 erlaubten Tage und räumt ältere vom
  Gerät. Welcher Tag ist, entscheidet das Frühere von Geräte- und Serveruhr; Vorstellen der
  Uhr öffnet nichts. Die Sperre sitzt trotzdem in der App: Die Freigabe umfasst die ganze Zone.
- Verschickt wird verkleinert (Foto 2600 Punkte, Video 1080p) und ohne Ortsangaben.
- Bildtexte aus „Fotos" und die Zeitzone der Aufnahme gibt es erst ab iOS/macOS 27 bzw. 27.3.
  **Neue Texte zu schon verteilten Fotos** kommen mit dem nächsten Tagesblatt mit.
- **Bewegung auf der Tagesseite** (Wunsch des Nutzers, 1.0.1; `Vorschaufilm` in `Bilder.swift`):
  stumm, sobald 40 % der Kachel zu sehen sind; Videos in Schleife, Live-Fotos einmal. Still bei
  „Bewegung reduzieren", im Stromsparmodus, hinter der großen Ansicht und bis die Auftaktblende
  offen ist. Tonsitzung `.ambient`, damit Musik weiterläuft; die große Ansicht stellt auf
  `.playback` um.
- **Aufnahmeschutz** (Wunsch des Nutzers, 1.0.2; `Schutz.swift`): Bei den Empfängern liegen
  Tagesseite und große Ansicht (jede für sich, sie sind getrennte Ebenen) in der Zeichenfläche
  eines Passwortfelds; bei laufender Aufnahme oder Übertragung (`isSceneCaptured`) wird der
  Inhalt ganz entfernt. `contentCaptureProtected` gibt es nur für visionOS. Der Weg ist nicht
  zugesichert: **nach jeder großen iOS-Fassung am Gerät ein Bildschirmfoto machen.** Die Vorschau
  des Verteilers ist frei, das Widget lässt sich nicht schützen. In die eigene
  Ansichtssteuerung reicht die SwiftUI-Umgebung nicht hinein: `Empfang` und das Schließen
  werden ausdrücklich übergeben (`dismiss` nicht benutzen).
  `simctl io screenshot` greift von außen ab und zeigt die Fotos trotzdem. Geprüft wurde per
  lldb, dass `disableUpdateMask` der Fläche 18 ist (gewöhnliche Flächen: 0).
- Einladung: Lehren aus Tafelbild (`Freigabe.swift`). War die App beendet, kommt die
  Einladung nur in `configurationForConnecting` an.
- Gestaltung wie Web-App 1.2.0: Nachtviolett, Glasblau, Rosa; kein Orange, kein Petrol.

## CloudKit-Umgebung — vor dem ersten TestFlight lesen

Development und Production sind getrennt: Eine vom Mac aus Xcode verteilte Person gibt es
für eine TestFlight-App nicht. Reihenfolge:
1. Mit `icloud-container-environment` = `Development` (Stand 1.0.0) eine Person anlegen, das
   Hochladen beginnen lassen und EINMAL „Einladung senden" öffnen. Erst dabei entstehen
   `Eintrag` mit allen drei Feldern (für `film` braucht es ein Video oder Live-Foto) und
   `cloudkit.share`.
2. CloudKit-Konsole: „Deploy Schema Changes to Production".
3. In BEIDEN Dateien `Config/*.entitlements` auf `Production` stellen, neue Fassung. Danach
   reden Xcode-Bau, Mac und TestFlight miteinander. Die Person neu anlegen.

## Ausprobieren ohne iCloud

Simulator, Debug: Startargumente `-probe -rolle verteilen`, danach `-probe -rolle empfangen`.
Ein Ordner ersetzt die iCloud (`Ordnerwolke`), aus allen Fotos wird ein Album.

Live-Fotos lassen sich mit `simctl addmedia <Gerät> bild.jpg film.mov` einspielen, wenn beide
dieselbe Inhaltskennung tragen (1.0.1 mit einem erzeugten Paar geprüft).

**Nicht gemessen (1.0.2):** ein echtes Bildschirmfoto und eine Bildschirmaufnahme am iPhone, alles mit echter iCloud (Hochladen, Einladung, Annahme, zwei
Geräte zugleich), Live-Fotos aus einer echten Kamera, das Widget auf dem Home-Bildschirm und die Mac-Fassung im Betrieb
(nur übersetzt).

## Offen

- In `.github/workflows/ios-apps-build.yml` fehlt `WeisstDuNoch` in den `options` (nur für
  „Run workflow" von Hand). Der GitHub-Zugang auf dem Mac darf Arbeitsabläufe nicht ändern
  (12/2026, Recht `workflow` fehlt). Automatisch gebaut wird die App trotzdem.
