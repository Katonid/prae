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

## Nicht gemessen (Stand 1.0.0)

Kein Gerät hat die App bisher gesehen: Signieren mit iCloud-Behälter auf
iOS UND macOS, echter Abgleich, echte Microsoft-Anmeldung, `evictUbiquitousItem`
unter reinem Leserecht, Öffnen aus dem Lese-Sandkasten in Word/Vorschau
(könnte dort schreibgeschützt ankommen — Ausweg „Im Finder zeigen“),
Lesezeichen auf NAS nach Neustart, echte Pages/Numbers/Keynote-Dateien.
