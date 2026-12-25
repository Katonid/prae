# Projekt DocFinder (Dokumentensuche für Mac, iPhone, iPad)

> Die übergreifenden Regeln (PR-Rhythmus, iOS-Pflichten, Bau in GitHub
> Actions) stehen in der `CLAUDE.md` im Wurzelverzeichnis und gelten hier
> genauso.

- `DocFinderiOS/`, ein Target für **drei Plattformen**: iOS/iPadOS 18 und
  **natives macOS 15** (kein Mac Catalyst — gebraucht werden Menüleiste,
  Finder, Anmeldeobjekt). `SDKROOT = auto`, `SUPPORTED_PLATFORMS` mit
  `macosx`; daran erkennt `ios-apps-build.yml`, dass auch für den Mac
  übersetzt wird. Projekt/Schema `DocFinder`, Bundle-Id
  `de.familie.docfinder` — nach dem ersten Signieren nicht mehr ändern.
- **Name:** „DocFinder“ ist vorläufig (Vorschlag aus dem Auftrag, 12/2026).
- **Versionierung:** Patch + Build je +1, Debug und Release. Erste Fassung
  1.0.0 (1).
- **Bereitstellung auf dem Mac mini** (macOS 15.7) über die Post-Action im
  Scheme. Deshalb: Mindestversion macOS 15 nicht anheben, und auf dem Mac
  auch im Debug-Bau für BEIDE Prozessorarten übersetzen
  (`ONLY_ACTIVE_ARCH[sdk=macosx*] = NO`) — gebaut wird auf dem MacBook.
- Keine Fremdbibliotheken (auch kein MSAL).
- Der Auftrag (12/2026) kam als langer Text aus ChatGPT; Fragen nach
  Entwicklerkonto usw. waren darin hinfällig.

## Aufbau

- `DocFinder/Kern/` — alles ohne Oberfläche, nur Foundation + SQLite + zlib;
  PDFKit/Vision hinter `canImport`. **Läuft auch unter Linux** und wird dort
  getestet: `cd Kernpruefung && swift test`. `Kernpruefung/Sources/Kern` ist ein
  Verweis (Symlink) auf denselben Ordner, keine Kopie. In der Cloud-Sitzung
  gibt es Swift als Tarball von download.swift.org.
- `DocFinder/Dienste/` — Apple-Seite: `Zentrale` (Zustand, Warteschlange,
  Abgleich), `Suchmodell`, `Lesezeichen`, `ICloudOrdner`, `Microsoft`.
- `DocFinder/Views/`.
- Neues Format: Leser in `Kern/Formate`, Eintrag in `Formate.leser` UND
  `Formatgruppe`. Neue Quelle: `Quellenart` + Umsetzung von
  `Quellenanbieter` + Zweig in `Zentrale.anbieter`.
- **Ein neues Format liest auch alte Bestände nach:** `laufVorbereiten` stellt
  Dokumente wieder an, die mit genau dem Hinweis „Format … wird nicht gelesen“
  liegen. Wortlaut von `formatHinweis` deshalb nicht ändern, ohne das
  mitzuziehen.
- **Original mit Fundstellen** (`Views/Fundansicht.swift`, 1.0.3): PDF und
  Bilder über PDFKit mit Marken NUR in der Anzeige; gesucht wird in einem
  eigenen `PDFDocument` abseits des Hauptfadens und nur auf Seiten, die der
  Index nennt. Gemessen 12/2026: `WKWebView` öffnet Word und PowerPoint nur auf
  iOS, Excel steckt dort in Unterfenstern ohne Zugriff. Auf dem Mac liest
  `NSAttributedString` DOCX/DOC/ODT, ohne Bilder. In der Web-Ansicht ist alles
  Nachladen aus dem Netz gesperrt — so lassen.
- **Laden nie mit `.task` an einer Ansicht, die beim Laden verschwindet.** Das
  brach das Bereitstellen des Originals ab (bis 1.0.2, jeder erste Versuch).
- **Reihenfolge der Quellen = `Zentrale.quellen`** (gespeichert, verschiebbar).
  `Kern/Laufplan.swift` wählt danach; `vorziehen` unterbricht und stellt das
  Unterbrochene wieder an. Die Automatik beginnt erst, wenn die Statistik
  ALLER Quellen geladen ist — sonst gewinnt nach einem Neustart der Zufall
  (Meldung des Nutzers, 1.0.1).
- **E-Books** (`EBuch.swift`): EPUB auch als Ordner (Apple Bücher), darum in
  `Ordnerquelle.dokumentpakete`. Kopierschutz wird genannt, nie umgangen;
  `encryption.xml` allein heißt noch nichts (verschleierte Schriften). Nicht
  gelesen: KFX und die HUFF/CDIC-Packung. Proben `buch.*` stammen aus Calibre
  (`ebook-convert buch.html buch.epub`; MOBI mit `--mobi-file-type both`).
- Testproben erzeugt `Kernpruefung/Tests/proben-erzeugen.py` (LibreOffice).
  Nur Erfundenes, nie echte Dokumente.

## Entscheidungen, die man nicht versehentlich umkehren darf

- **Der Mac-Sandkasten hat nur `files.user-selected.read-only`.** Damit
  verhindert das System selbst, dass ein Original verändert wird. Eine
  Abgleichvariante über einen frei gewählten Ordner bräuchte Schreibrecht und
  wurde deshalb weggelassen; der iCloud-Behälter der App genügt.
- **Eine Datenbank je Quelle.** Entfernen, Neubau, Größe und Freigabe gelten
  je Quelle; die Suche fragt alle parallel.
- **Nie eine offene Datenbank abgleichen.** `Indexaustausch`: Basis
  (`VACUUM INTO`, gzip) + Änderungspakete, unveränderliche Namen, Prüfsumme,
  Manifest zuletzt. Nur das Hauptgerät schreibt. Beim Gerätewechsel und beim
  Neuaufbau bekommt die Datenbank eine neue `instanz` → alle holen die Basis
  neu. Rückzug hinterlässt ein leeres Manifest mit `entfernt`, damit auch ein
  lange ausgeschaltetes Gerät löscht; offene Rückzüge stehen in
  `rueckzuege.json` und werden wiederholt.
- **Noch nie gelesene Quellen werden angekündigt** (1.0.4,
  `Indexaustausch.ankuendigen`: leere Basis). Vorher fehlten sie auf dem iPhone,
  solange eine große Quelle davor lief. Nie ankündigen, wenn schon ein Manifest
  liegt — beim Neuaufbau würde sonst der volle Index anderswo geleert.
- **Die Liste sagt auch auf anderen Geräten, was noch aussteht** („vollständig“
  nur bei 0 ausstehend UND abgeschlossenem Durchgang, `durchgesehen`).
- **Senden nie vom iCloud-Beobachter auslösen** (1.0.5): Er meldet auch die
  eigenen Ablagen. Bis 1.0.4 löste so jedes Paket das nächste aus, solange eine
  Quelle lief, und die Leitung war dauernd belegt. Beobachter → nur
  `empfangen`/`standHolen`; gesendet wird nach Zeitplan und auf Anlass.
- **Empfangen: erst alle Quellen eintragen, dann kleine Indexe vor großen.**
- **Der Lauf-Stand reist getrennt vom Index** (`stand.json`, `Laufstand`, etwa
  jede Minute): nur Zahlen, nie Dateinamen. Eigener Beobachter — hinge er an
  dem des Manifests, löste jede Meldung einen ganzen Abgleich aus.
- **`Suchfelder` (Maske „Verknüpfen“) erzeugt nur Suchtext**; neue Verknüpfungen
  gehören in `Suchausdruck`.
- **Freigabe je Quelle ist aus, bis der Nutzer sie einschaltet.**
- **Teilwortsuche über die Tabelle `woerter`**, nicht über Trigramme: erst
  alle Wörter suchen, die das Gesuchte enthalten, dann FTS nach genau diesen
  fragen. Ein Trigramm-Index wäre ein Mehrfaches so groß und müsste mit
  übertragen werden. Grenze 4000 Wortformen; darüber sagt die Liste, dass das
  Ergebnis unvollständig ist — diese Meldung nie weglassen.
- **`Textfaltung.fassung` erhöhen**, wenn sich die Faltung ändert — der
  Volltext wird dann aus den gespeicherten Texten neu gebaut. Sonst passen
  Löschbefehle nicht mehr zum Index (FTS5 ohne eigenen Inhalt braucht zum
  Löschen den genauen alten Text).
- `Indexdatenbank.schema` ändern heißt: Übergang schreiben. Andere Geräte
  können noch die alte App haben.
- **Leerer Ordner ≠ alles gelöscht** (abgehängtes NAS), gesperrte Unterordner
  ebenso. Nichts davon löscht den Index.
- Status je Dokument steht in der Datenbank; „Fortsetzen“ ist ein neuer Lauf.
  Dreimal mitten im Lesen abgestürzt → Datei wird ausgelassen und genannt.
- Microsoft: nur `Files.Read`, Token nur an `graph.microsoft.com`, nur im
  Schlüsselbund dieses Geräts. Die Anwendungs-ID trägt der Nutzer ein.

- **Ordner wählen nur über `.ordnerwahl`** (`Views/Ordnerwahl.swift`), nie
  direkt `fileImporter`; je Ansicht EIN `.sheet(item:)`. Fehler beim
  Hinzufügen stehen im Blatt selbst: In 1.0.0 schloss es sich, und die Meldung
  der Hauptansicht kam vermutlich nicht an („es passiert nichts“). Welcher
  Ordner beim Nutzer scheiterte, ist offen; Testordner und externe Platte
  gingen auf macOS 15 auch in der Nachstellung.
- **Microsoft-Anmeldung getrennt nach Kontoart** (`consumers` /
  `organizations`), nicht `common`. Private Konten setzen zusätzlich
  `signInAudience = AzureADandPersonalMicrosoftAccount` in der Registrierung
  voraus — das kann die App nicht heilen, nur erklären.
- **NAS über SMB des Systems**, kein eigener SFTP-/WebDAV-Zugang: Finder
  verbindet, danach ist es ein gewöhnlicher Ordner.

- **iCloud Drive im Finder ist eine Zusammenschau.** Unter
  `com~apple~CloudDocs` liegen „Schreibtisch“/„Dokumente“ nur als Verweise
  (werden übersprungen, der Sandkasten gäbe sie ohnehin nicht frei),
  App-Ordner liegen daneben. Das Blatt „Neue Quelle“ sagt das — nicht streichen.

- **Auf einem echten Mac nachstellen** (12/2026): Ein vorübergehender
  Arbeitsablauf auf `macos-15-intel` startete sofort, während Läufer mit
  Apple-Chip stundenlang fehlten. App ad hoc mit Sandkasten signieren (ohne
  iCloud), Bildschirm mit Vision lesen, per CGEvent klicken — die
  Bedienungshilfen liefern für SwiftUI-Knöpfe keine Namen.

## Nicht gemessen (Stand 1.0.5)

Beim Nutzer laufen Mac- und iPhone-Fassung, der Abgleich über iCloud kommt an (25.12.2026, 49.390 und 221.505 Dateien). Offen: echte Microsoft-Anmeldung, `evictUbiquitousItem`
unter reinem Leserecht, Öffnen aus dem Lese-Sandkasten in Word/Vorschau
(könnte dort schreibgeschützt ankommen — Ausweg „Im Finder zeigen“),
Lesezeichen auf NAS nach Neustart, echte Pages/Numbers/Keynote-Dateien,
E-Books aus anderer Quelle als Calibre, das Teilen-Blatt für E-Books.
