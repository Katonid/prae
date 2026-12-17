# Arbeitsweise in diesem Repo

## Pull Requests & Merges

Wenn eine Arbeitseinheit fertig und auf den Arbeitsbranch gepusht ist:

1. **Immer direkt einen Pull Request nach `main` anlegen** (nicht nur den
   „pull/new"-Vergleichslink nennen).
2. Dem Nutzer den **direkten PR-Link** geben und in einem Satz erklären:
   grüner Knopf „Merge pull request" → „Confirm merge".

Hintergrund: Der Nutzer möchte sich keine GitHub-Schritte merken müssen.
Der Merge selbst bleibt immer beim Nutzer — nie selbst mergen.

## Merge-Rhythmus (kein Nachschieben — Race-Vermeidung)

Es kam mehrfach vor, dass der Nutzer einen PR mergte, während danach
noch Commits auf denselben PR gepusht wurden — die hingen dann fest
(ein gemergter PR nimmt nichts mehr an). Deshalb verbindlich:

- **Sobald ein PR-Link an den Nutzer herausgegeben wurde, ist dieser PR
  eingefroren** — es werden keine weiteren Commits darauf gepusht.
- Jede weitere Arbeit (auch kleine Nachzügler/Fixes) beginnt mit
  `git fetch origin main` + Rebase und endet mit einem **neuen** PR
  samt neuem Link.
- Vor jedem Push den PR-Stand prüfen: Ist der letzte PR gemerged,
  zuerst auf `origin/main` rebasen (`--force-with-lease`), dann neuen
  PR anlegen.
- Für den Nutzer gilt einfach: **Link bekommen → mergen → nächste
  Antwort mit dem nächsten Link abwarten.** Ein bereits gemergter PR
  ist nie ein Problem; alles Weitere kommt automatisch als neuer PR.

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
- **Alles gebaut wird trotzdem**, wenn sich am Übersetzen selbst etwas
  ändert: am macOS-Auftrag `build` in `ios-apps-build.yml` (Kommentare
  zählen nicht), an `.github/scripts/xcode-waehlen.sh` oder an
  `scripts/swift-quelltext-pruefen.py` —
  und immer dann, wenn sich nicht feststellen lässt, was sich geändert
  hat (gekürzte Historie). Ein Bau zu viel ist harmlos, ein Bau zu wenig
  nicht. Seit 12/2026 lösen Änderungen an Auswahl, Linux-Prüfung oder
  Läuferwache (auch an `welche-apps.py`) KEINEN Rundumbau mehr aus — sie
  übersetzen keine App anders, kosteten aber jedes Mal über zwanzig
  macOS-Aufträge. Beim ersten Push eines neuen Zweiges gibt es keinen Vorgänger;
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
  läuft danach — seit 12/2026 erst NACH dem Übersetzen, nicht mehr
  parallel — noch fünf bis sieben Minuten und sagt über Compiler-Fehler
  nichts aus.

## macOS-Läufer — Engpässe sind kein Programmfehler

Ansage des Nutzers, 12/2026. GitHub hat zu wenige macOS-Läufer; ein
Auftrag, der keinen bekommt, wird nach rund 15 Minuten mit „The job was not
acquired by Runner of type hosted even after multiple attempts" abgebrochen
und der Lauf steht ROT da. Gezählt im Dezember 2026: von 185 roten
Aufträgen waren 56 solche Engpässe — darunter der Merge-Bau auf `main`.
**Ein roter Bau beweist für sich allein keinen Fehler im Code.**

**Verbindliche Vorgehensweise bei jedem roten Bau:**

1. **Erst einordnen, dann handeln:**
   `python3 .github/scripts/laeufer.py pruefen <Lauf-Id>` (Lauf-Id aus der
   Adresse `…/actions/runs/<Id>`). Ergebnis je Auftrag: Programmfehler,
   Läufer-Engpass, Umgebungsfehler (Schritt „Quelltext holen", „Xcode
   wählen", „Simulator wählen" …), überholt (neuerer Push), Zeitgrenze,
   unklar. Woran es erkannt wird: die Anmerkungen des Auftrags
   (`check-runs/<Auftrag>/annotations`) — NICHT „kein Läufer, keine
   Schritte", denn so sehen auch von einem neueren Push abgelöste Aufträge
   aus.
2. **Engpass/Umgebung: keinen funktionierenden Code ändern.** Nichts
   „reparieren", nichts umbauen, keinen Commit nur zum Neuanstoßen. Die
   Läuferwache (unten) wiederholt selbst; von Hand genügt
   `gh api -X POST repos/Katonid/prae/actions/runs/<Id>/rerun-failed-jobs`.
3. **Nur bei „Programmfehler"** das Protokoll lesen
   (`gh api repos/Katonid/prae/actions/jobs/<Auftrag>/logs`, nach `error:`
   suchen) und den Code anfassen.
4. **Gescheitert auf einem ERSATZläufer** (Versuch 3 oder 4): vor jeder
   Codeänderung auf `macos-latest` gegenprüfen — `macos-15` hat höchstens
   Xcode 26.3, ein Fehler dort kann am älteren SDK liegen.
5. Dem Nutzer bei einem Engpass sagen, dass es ein Engpass war — nicht
   „der Bau ist fehlgeschlagen".

**Die Läuferwache** (Auftrag „Läuferwache" am Ende von `ios-apps-build`,
`tafelbild-build`, `galerie360app-test`, `insta360datum-test`,
`photolocator-test`; Logik in `.github/scripts/laeufer.py`): Läuft auf
Linux, nur wenn ein macOS-Auftrag rot ist. Bei Engpass oder
Umgebungsfehler wartet sie und stößt denselben Ablauf neu an (über
`workflow_dispatch` mit `versuch` und bei „iOS-Apps bauen" `apps` = nur die
betroffenen Apps). Höchstens drei Wiederholungen:

| Versuch | Pause davor | Läufer | Xcode |
|---|---|---|---|
| 1 | — | `macos-latest` (Apple Silicon, macOS 26) | 26.6 |
| 2 | 3 min | `macos-latest` | 26.6 |
| 3 | 6 min | `macos-26-intel` (Intel, eigener Pool) | 26.6 |
| 4 | 10 min | `macos-15` (Apple Silicon, macOS 15) | 26.3, gewählt von `xcode-waehlen.sh` |

Die Wache startet mit `always() && needs.X.result != 'success' &&
needs.X.result != 'skipped'` — NICHT mit `!cancelled()` und nicht mit
„`== 'failure' || == 'cancelled'`": Ein Auftrag ohne Läufer meldet keinen
dieser Werte, die Wache wurde 12/2026 so zweimal übersprungen. Ob ein
neuerer Lauf übernimmt, fragt sie nach Läufen DESSELBEN Ablaufs, nicht nach
dem Zweigkopf (ein Commit, der die Pfade nicht berührt, stößt den Ablauf
nicht an). Erprobt 12/2026: Engpass → Versuch 2 von selbst angestoßen;
Versuch 3 auf `macos-26-intel` bekam sofort Läufer, während Apple Silicon
über eine Stunde wartete — Tests, tvOS-Bau und -Start grün.

Programmfehler und Zeitgrenzen werden nie wiederholt (eine Zeitgrenze
kostet bis zu 45 macOS-Minuten je Versuch). Ist der Zweig inzwischen
weiter, wiederholt sie nicht — der neuere Push baut. Sie wirkt auf jedem
Zweig (Push-Läufe nehmen den Arbeitsablauf des Zweiges).
Läuferfolge und Pausen stehen NUR in `laeufer.py` (`LAEUFER`, `WARTEN`).
Stand der Läufer: <https://github.com/actions/runner-images> — ändert
GitHub dort etwas (neues `macos-latest`, Intel-Ende), dort nachziehen.

**Nur kostenlose Standardläufer.** Das Repo ist PRIVAT: Jede macOS-Minute
zählt zehnfach gegen das Freikontingent; ein Auftrag, der nie einen Läufer
bekam, kostet nichts. `-large`/`-xlarge`-Läufer (auch
`macos-latest-large`), Fremdanbieter-Läufer oder sonst Kostenpflichtiges
nur nach ausdrücklicher Zustimmung des Nutzers.

**Was kein macOS braucht, läuft auf Linux** — vor den macOS-Aufträgen,
damit ein Fehler dort gar keinen macOS-Läufer anfordert:
- Quelltext-Vorprüfung (`scripts/swift-quelltext-pruefen.py`) — früher in
  jedem macOS-Auftrag, wo ein Tippfehler 48 Aufträge auf einmal rot werden
  ließ.
- Tafelbilds Ressourcen-Dopplungsprüfung (`.github/scripts/tafelbild-ressourcen.py`).
- Prüfskripte unter `<App>/Tests/*.sh` mit der Zeile `# linux-pruefung`
  (Swift liegt auf `ubuntu-latest` bei), wenn ihre App gebaut wird. Neue
  Linux-taugliche Prüfungen so anmelden, nicht in einen macOS-Auftrag
  schreiben.
- Auswahl, Läuferwahl, Merge-Prüfung, Läuferwache.

**Keine unnötigen parallelen Aufträge:**
- Kein `pull_request`-Auslöser in „iOS-Apps bauen" — er baute beim
  Öffnen jedes PRs denselben Commit ein zweites Mal.
- **Merge auf `main`:** Trägt der Merge-Commit genau den Stand des Zweiges
  und wurde dieser dort grün gebaut, baut `main` ihn nicht noch einmal
  (je App bzw. je Ablauf geprüft; im Zweifel wird gebaut). Nachgeprüft an
  den letzten acht Merges: jeder davon war ein reiner Doppelbau.
  Voraussetzung: Der Zweig enthält den neuesten `main`. **Ist `main`
  weitergerückt, nachdem auf dem Zweig schon gebaut wurde, `main` per
  MERGE hereinholen, nicht per Rebase** — ein Rebase gibt allen Commits
  neue Kennungen, die grünen Bauten hängen dann an keinem davon, und
  `main` baut alles noch einmal. (Die Regel „Arbeit beginnt mit Rebase"
  oben gilt für den BEGINN einer Arbeit, wenn noch nichts gebaut ist.)
- Tafelbild, Galerie360, Insta360Datum und PhotoLocator übersetzt ihr
  eigener Ablauf; „iOS-Apps bauen" lässt sie bei gewöhnlichen Änderungen
  aus (`EIGENER_ABLAUF` in `welche-apps.py`). Beim Rundumbau und von Hand
  sind sie dabei.
- `max-parallel: 4` in der Matrix; Tafelbilds „Starten" wartet auf
  „Übersetzen", Galerie360s Apple-TV-Start auf die Apple-TV-Übersetzung.
- `concurrency` mit `cancel-in-progress` bleibt: Ein neuer Push löst
  Bauten des alten ab (auch wartende Wiederholungen).

**Neuer macOS-Arbeitsablauf:** Muster aus `photolocator-test.yml` nehmen —
Linux-„Vorprüfung" (Quelltext, `laeufer.py waehlen`), macOS-Aufträge mit
`runs-on: ${{ needs.vorpruefung.outputs.laeufer }}` und Schritt „Xcode
wählen", Eingabe `versuch` unter `workflow_dispatch`, „Läuferwache" am
Ende. Ausnahme: Abläufe nur auf Knopfdruck (`tafelbild-ansicht`,
`kalenderstudio-ansicht`) brauchen keine Wache — wer drückt, sieht es.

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
| Notfallalarm (Android) | `NotfallalarmAndroid/` | eigener Linux-Bau `notfallalarm-build.yml` |
| Wörterwerkstatt (Web) | `woerterwerkstatt/` | `js/version.js` + `FASSUNG` in `sw.js` |
| Terminkonverter (Web) | `terminkonverter/` | `FASSUNG` in `sw.js`, `einzeldatei.html` neu bauen |
| Textauszug (Web) | `textauszug/` | `FASSUNG` in `sw.js`, `einzeldatei.html` neu bauen |
| Kontaktwandler (Web) | `kontaktwandler/` | `FASSUNG` in `sw.js`, `einzeldatei.html` neu bauen |
| Klassenraum (Web) | `klassenraum/` | — |
| Container-Finder (Web) | `container-finder/` | `FASSUNG` in `sw.js` + `js/app.js` |
| Rufnummer-Detektiv (Web) | `rufnummer/` | `FASSUNG` in `sw.js` + `js/app.js` |
| Fehlerdetektive (Web) | `fehlerdetektive/` | Fassung in der Fußzeile von `index.html` |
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
