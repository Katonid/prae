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
- **Mac und iPad laden gleichzeitig** (1.0.3, am Gerät des Nutzers aufgetreten): CloudKit lehnt
  dann mit Fehler 23 ab („Sync zone CAS Op-Lock failed"), oft ohne `retryAfterSeconds` und oft
  erst im Ergebnis je Datensatz. Jeder CloudKit-Aufruf im Verteiler geht deshalb durch
  `Geduld.mit`, Ergebnisse je Datensatz durch `Geduld.pruefe`. Bleibt es dabei, geht es nach zwei
  Minuten weiter statt nach einer Stunde. Merkt ein iPhone/iPad, dass jemand mitlädt, macht es
  vom Jahresende her weiter. Während das Einladungsblatt offen ist, ruht das Hochladen auf diesem
  Gerät. `laufeBald` darf nie einen laufenden Durchgang abbrechen.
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
  des Verteilers ist frei. Das Widget lässt sich nicht schützen und bleibt trotzdem (Entscheidung
  des Nutzers, 30.12.2026). In die eigene
  Ansichtssteuerung reicht die SwiftUI-Umgebung nicht hinein: `Empfang` und das Schließen
  werden ausdrücklich übergeben (`dismiss` nicht benutzen).
  `simctl io screenshot` greift von außen ab und zeigt die Fotos trotzdem. Geprüft wurde per
  lldb, dass `disableUpdateMask` der Fläche 18 ist (gewöhnliche Flächen: 0).
- **Widget auch beim Verteiler** (Wunsch des Nutzers, 1.0.4): dasselbe Widget, mit „Widget
  bearbeiten" → Person; ohne Wahl die erste. Die Namen liest es aus `Einstellungen.personen`
  (App-Gruppe), die Fotos holt es selbst in `Widget-<Bereich>`, ohne Filme. Welches Bild gerade
  dran ist, hängt an der Stunde und ist deshalb dasselbe wie beim Empfänger, solange dort alle Bilder
  des Tages angekommen sind.
- **Welches Foto ist das?** (Wunsch des Nutzers, 1.0.5; `JahrView.swift`): Info-Knopf in der großen
  Ansicht, nur beim Verteiler (`Fotosuche` in der Umgebung). Das Widget des Verteilers öffnet per
  `widgetURL` genau das gezeigte Foto. Liegt in der App noch ein Blatt offen, erschiene darüber nichts;
  `VerteilerView.zeige` schließt es deshalb zuerst, nur eine offene Einladung nicht.
- **Nicht geladene Aufnahmen** (1.0.6; beim Nutzer klemmte dauerhaft eine): Die Seite der Person nennt
  jede mit Bild, Datum und Grund und nimmt sie auf Wunsch aus dem Album (`Empfaenger.sorgen`), nie aus
  der Mediathek. Nachstellen: Startargument `-stoere <Dateiname>` zusätzlich zu `-probe`.
- **Flackernder Hintergrund in der großen Ansicht** (1.0.7): `Licht` blendet über, sobald es ein neues
  `UIImage` bekommt, auch bei gleichem Inhalt. Jedes im Hintergrund ankommende Foto (`empfang.stand`)
  löste das aus. Das kleine Bild wird deshalb je Foto nur EINMAL berechnet und behalten.
  Außerdem blendet das neue Bild ÜBER das alte; vorher ging jeder Wechsel durchs Schwarze.
  Nachstellen: `-probe -rolle empfangen -langsam 2` (Sekunden je Foto).
- **Jahresübersicht** (1.0.5; `Kern/Jahr.swift`): alle 366 Tage mit Anzahl, Fotos je Tag, Lücken
  zusammengefasst. Liest das Album auf dem Gerät, nicht die iCloud.
- **Eigener Rückblick** (1.0.5; `Eigen.swift`): ein Album des Nutzers für ihn selbst. Kommt über
  `Mediathekquelle` direkt aus den Fotos, nichts wird hochgeladen; die Wahl gilt je Gerät. Das Widget
  kommt nicht an die Mediathek, deshalb legt die App Bilder für 14 Tage bereit. In der Personenliste
  des Widgets steht er zuletzt, damit ein Widget ohne Wahl nicht umspringt.
- **Mac: „iCloud-Fehler 1, Client went away"** (30.12.2026): Ein neuer Bau ersetzt die App in
  `~/Applications`, während sie läuft. Beenden und neu öffnen hilft; `Fehlertext` sagt das seit 1.0.5.
- Einladung: Lehren aus Tafelbild (`Freigabe.swift`). War die App beendet, kommt die
  Einladung nur in `configurationForConnecting` an.
- Gestaltung wie Web-App 1.2.0: Nachtviolett, Glasblau, Rosa; kein Orange, kein Petrol.

## CloudKit-Umgebung

**Seit 1.0.3 überall `Production`** (beide Dateien `Config/*.entitlements`), auch für Bauten aus
Xcode. So reden Mac, iPad und TestFlight miteinander, und nichts muss doppelt hochgeladen werden:
Development und Production haben getrennte Daten, ein Umzug ist nicht möglich. Nicht zurückstellen,
sonst scheinen alle Personen verschwunden.

Production nimmt nur an, was im Schema steht. **Neue Felder oder Datensatztypen** müssen erst in
Development entstehen und dann in der CloudKit-Konsole mit „Deploy Schema Changes" übertragen
werden. Deshalb Neues lieber in das Feld `daten` (JSON) legen. Nötig sind `Eintrag` mit `daten`,
`bild`, `film` und `cloudkit.share` (entsteht erst beim ersten gelungenen „Einladung senden").

## Ausprobieren ohne iCloud

Simulator, Debug: Startargumente `-probe -rolle verteilen`, danach `-probe -rolle empfangen`.
Ein Ordner ersetzt die iCloud (`Ordnerwolke`), aus allen Fotos wird ein Album.

Live-Fotos lassen sich mit `simctl addmedia <Gerät> bild.jpg film.mov` einspielen, wenn beide
dieselbe Inhaltskennung tragen (1.0.1 mit einem erzeugten Paar geprüft).

**Nicht gemessen (1.0.5):** der eigene Rückblick im Widget (Vorrat geprüft, Anzeige nicht) und auf dem Mac, ein echtes Bildschirmfoto und eine Bildschirmaufnahme am iPhone,
Einladung und Annahme, die Wiederholung bei Fehler 23 gegen die echte iCloud (nur nachgestellt),
Live-Fotos aus einer echten Kamera, das Widget mit echter iCloud. Das Hochladen in die
echte iCloud läuft beim Nutzer (30.12.2026).

## Offen

- In `.github/workflows/ios-apps-build.yml` fehlt `WeisstDuNoch` in den `options` (nur für
  „Run workflow" von Hand). Der GitHub-Zugang auf dem Mac darf Arbeitsabläufe nicht ändern
  (12/2026, Recht `workflow` fehlt). Automatisch gebaut wird die App trotzdem.
