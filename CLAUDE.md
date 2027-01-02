# Arbeitsweise in diesem Repo

## Sprache — auch die Zwischenmeldungen

Ansage des Nutzers, 12/2026: **Alles, was der Nutzer zu sehen bekommt, ist
Deutsch** — nicht nur die Schlussantwort, sondern auch die Zwischenmeldungen
während der Arbeit (Sätze zwischen den Werkzeugaufrufen, die Beschreibungen
von Befehlen, Kapitelüberschriften, Fortschrittsnotizen). Englisch war dort
bisher die Regel und störte ihn.

## Pull Requests & Merges

Wenn eine Arbeitseinheit fertig und auf den Arbeitsbranch gepusht ist:

1. **Immer direkt einen Pull Request nach `main` anlegen** (nicht nur den
   „pull/new"-Vergleichslink nennen).
2. **Den eigenen PR danach selbst mergen** (Ansage des Nutzers, 29.12.2026:
   „Bitte auch mergen! Ändere die Regel" — vorher blieb der Merge bei ihm).
   Gilt für die PRs der eigenen Arbeitseinheit, nicht für fremde oder ältere
   offene PRs. Vorher prüfen: keine Konflikte, die Änderungen sind die
   erwarteten, und die Prüfungen, die für die Änderung zählen, sind grün.
   Schlägt etwas fehl: nicht mergen, sondern beheben oder nachfragen.
3. Dem Nutzer kurz sagen, dass es in `main` ist, mit dem direkten PR-Link.
4. Fehlt der Zugang zum Anlegen oder Mergen (keine Anmeldung bei GitHub),
   dem Nutzer den Link geben und in einem Satz erklären: grüner Knopf
   „Merge pull request" → „Confirm merge".

Hintergrund: Der Nutzer möchte sich keine GitHub-Schritte merken müssen.

## Merge-Rhythmus (kein Nachschieben — Race-Vermeidung)

Es kam mehrfach vor, dass ein PR gemerged wurde, während danach noch
Commits auf denselben PR gepusht wurden — die hingen dann fest (ein
gemergter PR nimmt nichts mehr an). Deshalb verbindlich:

- Erst mergen, wenn die Arbeitseinheit wirklich fertig ist. **Ist der PR
  gemerged oder sein Link an den Nutzer herausgegeben, ist er eingefroren**
  — es werden keine weiteren Commits darauf gepusht.
- Jede weitere Arbeit (auch kleine Nachzügler/Fixes) beginnt mit
  `git fetch origin main` + Rebase und endet mit einem **neuen** PR.
- Vor jedem Push den PR-Stand prüfen: Ist der letzte PR gemerged,
  zuerst auf `origin/main` rebasen (`--force-with-lease`), dann neuen
  PR anlegen.

## iOS-Apps — drei Dinge bei JEDER App, ohne Nachfrage

Gilt für alle iOS-Projekte dieses Repos, auch für künftige neue Apps
(Ansage des Nutzers, 08/2026). Alles einmal beim Anlegen setzen und
danach bei jeder Arbeitseinheit mitziehen:

1. **Keine eigene Verschlüsselung angeben.** In jedes Target gehört
   `ITSAppUsesNonExemptEncryption = NO` — als Build-Einstellung
   `INFOPLIST_KEY_ITSAppUsesNonExemptEncryption` (bei
   `GENERATE_INFOPLIST_FILE = YES`) oder als Schlüssel in der
   `Config/Info.plist`, je nachdem, wie das Projekt gebaut ist. Ohne
   das fragt App Store Connect bei **jedem** TestFlight-Build nach der
   Export-Compliance. Nie entfernen.
2. **Build-Nummer bei jeder neuen Fassung um eins hochsetzen.**
   Zusammen mit der Patch-Nummer, ohne Nachfrage, als Teil des PRs:
   `MARKETING_VERSION` +1 in der letzten Stelle und
   `CURRENT_PROJECT_VERSION` +1 — an allen Stellen im pbxproj (Debug
   und Release, und bei mehreren Targets in allen). Hintergrund: App
   Store Connect nimmt keinen Build an, dessen Nummer nicht höher ist
   als die des vorherigen.

   **Ausnahme:** Tagesspur und Tafelbild vergeben die Build-Nummer über
   die Skript-Bauphase „Build-Nummer setzen" (Anzahl der Git-Commits).
   Dort nur die Patch-Nummer heben und `CURRENT_PROJECT_VERSION` in
   Ruhe lassen.
3. **Team immer eintragen** (Ansage des Nutzers, 09/2026):
   `DEVELOPMENT_TEAM = F4989GSTWS` in jedem Target, Debug und Release —
   bei neuen Apps gleich beim Anlegen, nie `""` stehen lassen. Sonst
   muss der Nutzer es in Xcode jedes Mal von Hand wählen.

## Am Ende: App auf Geräte und Macs installieren

Ansage des Nutzers, 01.01.2027: Ist eine App fertig und **gemergt**, als
letzten Schritt ohne Nachfrage `scripts/app-installieren.sh <Projektordner>`
aufrufen. Es baut `main` und installiert auf iPad, iPhone, Mac mini und
MacBook, tvOS-Fassungen auch auf einem Apple TV (Zeile `tv <Kennung> <Name>` in
der Geräteliste).

- **Das Gerät „NM" nur auf ausdrückliche Ansage** für die jeweilige App
  (`--auch NM`), nie von selbst.
- Die Geräteliste liegt nur auf dem Mac (`~/.config/xcode-geraete.txt`);
  Gerätekennungen nie in Git (das Repo ist öffentlich).
- Mit „verteilen" meint er genau das — nicht TestFlight, App Store Connect
  oder den Organizer.
- Danach je Gerät sagen, was ankam. Ist eines nicht erreichbar, nennen und
  nicht endlos wiederholen.
- Scheitert das Signieren (neue App ohne Profil), das Projekt mit
  `open -a Xcode` öffnen und den Nutzer einmal ⌘R drücken lassen.
- Geht nur in einer Sitzung auf dem Mac mini, sonst kurz sagen, dass es
  entfällt.

## Automatische Bereitstellung auf Mac mini und MacBook — bei JEDEM Xcode-Projekt

Dauerhafte Ansage des Nutzers, 12/2026, für alle bestehenden, neuen und
wieder geöffneten Xcode-Projekte, unabhängig von Name und Speicherort. Bei
jeder Arbeit an einem Projekt ohne Nachfrage prüfen und ergänzen.

**Gebaut wird seit 30.12.2026 auf dem neuen Mac mini (M1)**, nicht mehr auf
dem MacBook (Ansage des Nutzers). Dort liegt das zentral verwaltete Skript
`$HOME/bin/xcode-macmini-deploy.sh` (der Name blieb, weil alle Schemes ihn
aufrufen). Es legt eine fertig gebaute Mac-App auf dem Mac mini ab und
überträgt danach eine Kopie per SSH auf das MacBook.

1. Prüfen, ob die App macOS unterstützt. iOS-/iPadOS-Apps nach Möglichkeit
   zusätzlich für **Mac Catalyst** einrichten; alle iPhone- und
   iPad-Funktionen bleiben erhalten.
2. Prüfen, ob das Scheme schon eine Build Post-Action zur Übertragung hat.
3. Fehlt sie, eine „Run Script Action" unter „Build → Post-actions" anlegen.
4. Shell `/bin/bash`; „Provide build settings from" = das App-Target.
5. Skriptaufruf, genau so:

   ```bash
   if [ -x "$HOME/bin/xcode-macmini-deploy.sh" ]; then
       "$HOME/bin/xcode-macmini-deploy.sh"
   fi
   ```
6. Direkt in der `.xcscheme` bzw. im Projekt eintragen — der Nutzer stellt
   in Xcode nichts von Hand ein.
7. Die tatsächlichen Target-Namen und -IDs verwenden und am Ende prüfen,
   ob Projekt und Scheme gültig sind.
8. Keine doppelten Post-Actions. Ein älteres, eingebettetes
   Übertragungsskript durch den zentralen Aufruf ersetzen.
9. Das zentrale Skript nie in Projekte kopieren. Keine privaten
   Netzwerkadressen, Zugangsdaten oder SSH-Schlüssel in Git.
10. Die Mac-Fassung soll nach Möglichkeit auf beiden Macs laufen;
    maßgeblich ist die ältere macOS-Version (12/2026: Mac mini 27,
    MacBook 27.3). Braucht das größere Änderungen am Quelltext, den Nutzer
    informieren.
11. Normale iOS-Builds, Archive und App-Store-Veröffentlichungen dürfen
    nicht beeinträchtigt werden.
12. **Auf beiden Macs installieren** (Ansage des Nutzers, 12/2026): Das
    Skript legt jede erfolgreich gebaute macOS-/Catalyst-App dauerhaft in
    `~/Applications` ab, erst auf dem Mac mini, dann auf dem MacBook.
    Anforderungen, die bei jeder Änderung am Skript erhalten bleiben:
    - Örtlich VOR der Netzwerkübertragung und unabhängig von ihr — auch
      wenn das MacBook aus oder nicht erreichbar ist.
    - Eine vorhandene Fassung DERSELBEN App wird aktualisiert (gleiche
      Bundle-Id); andere Programme werden nie verändert oder gelöscht.
    - Auf keinem der beiden Macs wird die Kopie gestartet, und laufende
      Apps werden nie beendet.
    - Beide Schritte stehen getrennt in der Protokolldatei.
    - Alle bisherigen Funktionen bleiben; nach jeder Änderung `bash -n`.

**In diesem Repo:**

- Eintragen mit `python3 scripts/macmini-postaction.py <Ordner>` (mehrfach
  ausführbar, ersetzt alte Aktionen), Stand aller Schemes mit
  `--pruefen`. Nicht von Hand in die XML schreiben.
- Umgestellt wird eine App, **sobald an ihr gearbeitet wird** — nicht alle
  auf einmal. Fertig (12/2026): Kopie & Ablage, Reisebuch, Kapitelweise,
  DocFinder, Wegzeit, Harz live.
- Vorlage für Catalyst: `UrlaubstagebuchiOS/CLAUDE.md` („DIE APP LÄUFT
  AUCH AUF DEM MAC") — eigene Rechte-Datei über
  `CODE_SIGN_ENTITLEMENTS[sdk=macosx*]`, `userInterfaceIdiom` ist `.mac`.
  Der Bau in GitHub Actions übersetzt die Mac-Fassung von selbst mit.
- **Kein Catalyst möglich:** Kamerablick (VLCKit hat dafür kein Framework),
  reine tvOS- und watchOS-Targets. Die früheren Vermerke „kein Mac
  Catalyst" bei Fotostandorte und Insta360Datum waren nur der damalige
  Stand und gelten nicht mehr als Verbot.
- Eine reine Scheme-Änderung ist keine neue Fassung (keine neue
  Build-Nummer); das Einschalten von Catalyst schon.
- Die Post-Action läuft nach JEDEM Bau des Schemes, auch für iPhone und
  beim Archivieren. Das zentrale Skript überspringt beides selbst
  (`PLATFORM_NAME`, `ACTION`; geprüft 30.12.2026).
- Punkt 12 ist eingebaut und auf beiden Macs geprüft (30.12.2026, mit
  Wegzeit aus Xcode). Das Ziel steht als Eintrag `macbook` in
  `~/.ssh/config` auf dem Mac mini, nicht im Skript. Protokoll (auf dem
  Mac mini): `~/Library/Logs/Xcode-MacMini-Deploy.log`, Zeilen
  `[Mac mini]`/`[MacBook]`. Eine Sitzung auf dem Mac mini kann das Skript
  selbst lesen und ändern; aus einer Cloud-Sitzung kommt niemand heran,
  dann bekommt der Nutzer die Änderung als Befehl zum Einfügen.
- Auf dem MacBook liegt noch das alte Skript mit der umgekehrten Richtung.
  Wer dort baut, kann auf dem Mac mini eine neuere Fassung überschreiben.
- Nennen Projektdateien „Mac mini mit macOS 15.7“ (DocFinder, Wegzeit),
  ist der alte Intel-Mac gemeint, den es nicht mehr gibt.
- `~/.claude/CLAUDE.md` überlebt in Cloud-Sitzungen nicht; deshalb steht
  die Regel hier noch einmal.

## Bau in GitHub Actions — nur bauen, was sich geändert hat

`.github/workflows/ios-apps-build.yml` baut **nicht mehr alle Apps bei
jedem Push** (Ansage des Nutzers, 08/2026). Vorher horchte er auf
`**/*.swift` und ließ eine Tafelbild-Änderung zehn fertige Apps neu
übersetzen — jede auf einem eigenen macOS-Läufer, von denen nur wenige
gleichzeitig laufen dürfen. Gemessen: 2,7 bis 5,7 Minuten Wartezeit je
Auftrag, für Bauten, die niemand angefordert hatte.

- Die Auswahl trifft `.github/scripts/welche-apps.py` in einem
  **Linux**-Auftrag (Sekunden, belegt keinen macOS-Läufer). Die Liste
  der Apps steht dort und NUR dort — eine neue App wird in `APPS`
  eingetragen und in die `options` des Arbeitsablaufs.
- **Alles gebaut wird trotzdem**, wenn sich der Arbeitsablauf selbst,
  das Auswahlskript oder `scripts/swift-quelltext-pruefen.py` ändert —
  und immer dann, wenn sich nicht feststellen lässt, was sich geändert
  hat (gekürzte Historie). Ein Bau zu viel ist harmlos, ein Bau zu wenig
  nicht. Beim ersten Push eines neuen Zweiges gibt es keinen Vorgänger;
  dann wird gegen `main` verglichen — sonst wäre der Rundumbau der
  Regelfall, denn Arbeit beginnt hier fast immer auf einem frischen
  Zweig.
- Von Hand: Reiter „Actions" → „iOS-Apps bauen" → „Run workflow" → App
  auswählen (oder „alle").
- **`tafelbild-ansicht.yml` läuft nur auf Knopfdruck** (Ansage des
  Nutzers, 08/2026). Es macht Bildschirmfotos in zwei Simulatoren und
  kostete damit zwei weitere macOS-Aufträge bei jeder Änderung unter
  `Views/` — für Bilder, die niemand ansah. Ob der Quelltext übersetzt,
  sagt `tafelbild-build.yml`. Nicht wieder an `push` hängen.
- **Beim Warten auf einen Bau den richtigen AUFTRAG beobachten, nicht
  den ganzen Lauf.** In `tafelbild-build.yml` ist „Übersetzen
  (iOS-Simulator)" nach gut einer Minute fertig; „Starten (Simulator)"
  läuft danach noch fünf bis sieben Minuten und sagt über
  Compiler-Fehler nichts aus.

## Wo die Projektregeln stehen

Jedes Projekt hat seine eigene `CLAUDE.md` in seinem Ordner (aufgeteilt
09/2026 — die Datei im Wurzelverzeichnis war auf über 12.000 Zeilen
gewachsen und belegte bei jeder Sitzung fast die Hälfte des Kontexts).
Claude Code lädt eine solche Datei, sobald in dem Ordner gelesen oder
gearbeitet wird. **Verbindlich: Vor der ersten Änderung an einem Projekt
dessen `CLAUDE.md` vollständig lesen** — dort stehen Versionierung,
Fallen und die Lehren aus früheren Fassungen. Neue Projektregeln gehören
in die Datei des Projekts, nicht hierher; hier steht nur, was für alle
gilt.

| Projekt | Ordner | Versionierung (Kurzfassung) |
|---|---|---|
| Tagesspur | `TagesspuriOS/` | Patch +1, Build per Skript-Bauphase |
| Kassenbuch (Reisekasse) | `ReisekasseiOS/` | Patch + Build je +1 |
| FlightMate AI | `FlightMateiOS/` | Patch + Build je +1 |
| Schulalarm | `AlarmiOS/` | Patch + Build je +1 (Sonderregel um 1.1.0) |
| Abfahrtstafel | `AbfahrtstafeliOS/` | Patch + Build je +1 |
| Routenplaner | `RoutenplaneriOS/` | Patch + Build je +1 |
| Urlaubstagebuch (Reisebuch) | `UrlaubstagebuchiOS/` | Patch + Build je +1 |
| Fernweh | `FernwehiOS/` | Patch + Build je +1 |
| Anstoß | `AnstossiOS/` | Patch + Build je +1 |
| Tafelbild | `TafelbildiOS/` | Patch +1, Build per Skript-Bauphase |
| Schreibspur | `SchreibspuriOS/` | Patch + Build je +1 |
| Kalenderstudio | `KalenderstudioiOS/` | Patch + Build je +1 |
| Kamerablick (IP-Kameras) | `KamerablickiOS/` | Patch + Build je +1 |
| Insta360Datum | `Insta360DatumiOS/` | Patch + Build je +1 |
| PhotoLocator (Fotostandorte) | `PhotoLocatoriOS/` | Patch + Build je +1 |
| Kapitelweise – Das Buch (Ziel „Chronik", Abwandlung des Reisebuchs) | `ChronikiOS/` | Patch + Build je +1 |
| Galerie 360 (iOS- und Apple-TV-App) | `Galerie360iOS/` | Patch + Build je +1, beide Projekte gleich |
| Posterdruck (Poster-PDF für die Druckerei) | `PosterdruckiOS/` | Patch + Build je +1 |
| Klangkulisse (Playlisten + Geräusche fürs Krimi-Dinner) | `KlangkulisseiOS/` | Patch + Build je +1 |
| Belegmappe (Arztrechnungen, Beihilfe + PKV) | `BelegmappeiOS/` | Patch + Build je +1 |
| Kopie & Ablage (Belege scannen, 1 : 1 drucken, OCR-PDF) | `KopieAblageiOS/` | Patch + Build je +1 |
| DocFinder (Dokumentensuche; iPhone, iPad und natives macOS) | `DocFinderiOS/` | Patch + Build je +1 |
| Wegzeit (GPX-Track auf der Karte zeitlich abfahren) | `WegzeitiOS/` | Patch + Build je +1 |
| Weißt du noch? (native App: Fotos vom selben Tag früherer Jahre, über iCloud verteilt) | `WeisstDuNochiOS/` | Patch + Build je +1 |
| Harz live (**ruht**, aufgegangen in Webcams live; App: Harz-Webcams und Fotoshow; iPhone, iPad und natives macOS) | `HarzLiveiOS/` | Patch + Build je +1 |
| Berlin live (**ruht**, aufgegangen in Webcams live; App: Webcams aus Berlin und Umland, Fotoshow; iPhone, iPad und natives macOS) | `BerlinLiveiOS/`, Quelltext in `OrteLiveKern/`, Liste in `berlin-webcams/` | Patch + Build je +1 |
| Ostsee live (**ruht**, aufgegangen in Webcams live; App: Webcams aus Ostholstein, von Fehmarn und aus Plön, Fotoshow; iPhone, iPad und natives macOS) | `OstseeLiveiOS/`, Quelltext in `OrteLiveKern/`, Liste in `ostsee-webcams/` | Patch + Build je +1 |
| **Webcams live** (alle Orte in einer App: Harz, Berlin, Ostsee, Berchtesgaden & Salzburg, Wagrain & Flachau, Toronto, Niagara, Kingston & Picton, Ottawa & Gatineau, Hamburg, München, Paris, London, Dortmund, Bodensee, Eifel & Mosel, Schwarzwald, Ostfriesland, New York, Bordeaux & Royan, Nürnberg & Franken, Prag, Südtirol, Köln, Zugspitzregion; neue Orte kommen hierher) | `WebcamsLiveiOS/`, Quelltext in `OrteLiveKern/`, Listen in den `…-webcams`-Ordnern | Patch + Build je +1 |
| Gemeinsamer Kern der „… live“-Apps | `OrteLiveKern/` | keine eigene; nur Webcams live heben |
| Schriftwechsel (alle Mails mit einer Person als durchgehender Verlauf; iPhone, iPad und natives macOS) | `SchriftwechseliOS/` | Patch + Build je +1 |
| Notfallalarm (Android) | `NotfallalarmAndroid/` | eigener Linux-Bau `notfallalarm-build.yml` |
| Wörterwerkstatt (Web) | `woerterwerkstatt/` | `js/version.js` + `FASSUNG` in `sw.js` |
| Terminkonverter (Web) | `terminkonverter/` | `FASSUNG` in `sw.js`, `einzeldatei.html` neu bauen |
| Textauszug (Web) | `textauszug/` | `FASSUNG` in `sw.js`, `einzeldatei.html` neu bauen |
| Kontaktwandler (Web) | `kontaktwandler/` | `FASSUNG` in `sw.js`, `einzeldatei.html` neu bauen |
| Weißt du noch? (Fotos vom selben Tag früherer Jahre; Python auf der DiskStation) | `weisst-du-noch/` | `FASSUNG` in `abholen.py`, `weisst-du-noch.zip` neu bauen |
| Klassenraum (Web) | `klassenraum/` | — |
| Harz live (Web, Webcams im Harz) | `harz-webcams/` | `FASSUNG` in `app.js` + `?v=` in `index.html`, `harz-live.zip` neu bauen |
| Container-Finder (Web) | `container-finder/` | `FASSUNG` in `sw.js` + `js/app.js` |
| Rufnummer-Detektiv (Web) | `rufnummer/` | `FASSUNG` in `sw.js` + `js/app.js` |
| Fehlerdetektive (Web) | `fehlerdetektive/` | Fassung in der Fußzeile von `index.html` |
| Vereinsverwaltung (PHP auf der DiskStation, DB „kermel") | `vereinsverwaltung/` | `FASSUNG` in `inc/start.php`, `vereinsverwaltung.zip` neu bauen |
| Galerie 360 (Web) | `galerie360/` | `FASSUNG` in `galerie/galerie.js` + `js/app.js` + `sw.js`, `galerie360-generator.html` neu bauen |

Bei Querverweisen („dieselbe Lehre wie bei Schulalarm", „Lehre aus
Tafelbild 1.4.5") steht die Stelle in der `CLAUDE.md` des genannten
Projekts.

## Was mehrere Projekte betrifft

- **GitHub Pages** läuft über „GitHub Actions" (`pages.yml`) und liefert
  alle Web-Apps und `docs/` aus; der Arbeitsablauf spiegelt `docs/`
  zusätzlich an die Wurzel, damit `/soundboard/` (App-Store-Links) und
  `/flightmate-ai/` gültig bleiben — nicht entfernen. Einzelheiten in
  `klassenraum/CLAUDE.md`.
- **Firebase-Datenbankregeln** stehen gemeinsam in `firebase-rules.json`
  im Wurzelverzeichnis (Klassenraum UND Wörterwerkstatt in einer Datei —
  die Konsole ersetzt beim Veröffentlichen alle Regeln). Wer die Regeln
  ändert, gibt sie dem Nutzer **immer als kopierbaren Text in der
  Antwort**, nie als Dateiverweis (er arbeitet am iPad). Einzelheiten und
  Prüfskript in `woerterwerkstatt/CLAUDE.md`.
- **Ein grüner Bau in GitHub Actions beweist nie, dass sich eine iOS-App
  signieren lässt** (`CODE_SIGNING_ALLOWED=NO`). Eine Entitlements-Datei
  nur mit Rechten ändern, die die App-Id nachweislich trägt — Einzelheiten
  in `UrlaubstagebuchiOS/CLAUDE.md` (1.0.44/1.0.45) und
  `AlarmiOS/CLAUDE.md`.

## Projekt Canada 2026 — entfernt

Der Ordner `Canada2026iOS/` wurde vom Nutzer aus `main` gelöscht (08/2026).
Die App wird nicht weiterentwickelt. **Nicht wiederherstellen**, keine
Vorschläge dazu, und den Eintrag im Bau-Arbeitsablauf nicht zurückholen.

## Klassenraum (iOS-Versuchsfassung) — abgeschlossen und gelöscht

Der Ordner `KlassenraumiOS/` war eine Kopie von Tafelbild 1.0.57, allein
dafür da, den Abgleich von der öffentlichen auf die **private**
iCloud-Datenbank umzubauen, ohne die veröffentlichte App anzufassen. Der
Umbau ist durch und mit **Tafelbild 1.0.58** zurückgewandert; der Ordner
und sein Bau-Arbeitsablauf sind gelöscht. **Nicht wiederherstellen.**

Was daraus bleibt, steht in `TafelbildiOS/CLAUDE.md`. Nicht verwechseln
mit `klassenraum/` (kleingeschrieben) — das ist die Web-App gleichen
Namens und lebt weiter.
