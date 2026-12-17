# Projekt Belegmappe (Arztrechnungen für Privatpatienten, native iOS-App)

> Die übergreifenden Regeln (PR-Rhythmus, iOS-Pflichten, Bau in GitHub
> Actions) stehen in der `CLAUDE.md` im Wurzelverzeichnis und gelten hier
> genauso.

- App-Code: `BelegmappeiOS/` (ein Target, iPhone + iPad, **iOS 26**,
  SwiftUI, keine Fremdbibliotheken). Bundle-Id `de.familie.belegmappe`,
  iCloud-Behälter `iCloud.de.familie.belegmappe` — nach dem ersten Signieren
  nicht mehr ändern.
- **Name:** Homescreen **„Arztrechnungen"** (`INFOPLIST_KEY_CFBundleDisplayName`,
  Ansage des Nutzers 12/2026 zu 1.0.1), ebenso der sichtbare iCloud-Ordner
  (`NSUbiquitousContainerName`). Im App Store „Belegmappe – Arztrechnungen"
  (vom Nutzer bestätigt). Projekt, Ziel, Bundle-Id und Behälter heißen
  weiter „Belegmappe" — nicht umbenennen. Der Auftakt und die Begrüßung
  zeigen „Belegmappe" als Marke.
- **Versionierung:** Patch + Build je +1 bei jeder neuen Fassung
  (`MARKETING_VERSION` und `CURRENT_PROJECT_VERSION`, Debug und Release).
  Erste Fassung: 1.0.0 (1). 1.0.1 (2): Tabellenexport, Name „Arztrechnungen".
- Team `F4989GSTWS`, `INFOPLIST_KEY_ITSAppUsesNonExemptEncryption = NO`
  als Build-Einstellung, zusätzlich in `Config/Info.plist`.
- Zweck (Ansage des Nutzers, 12/2026): Arztrechnungen als Privatpatient mit
  Beihilfe verwalten. Scannen wie Scanner Pro (Ränder finden, gerade ziehen,
  verbessern), Texterkennung (Arzt bzw. Abrechnungsstelle, Rechnungsdatum,
  Leistung), Liste sortierbar nach Name, Rechnungsdatum und Zahlungsziel,
  Drucken, gegen versehentliches Setzen geschützte Häkchen (eingereicht und
  erstattet je Kasse und Beihilfe), Erstattungsbeträge mit Vergleich gegen
  den Satz der Person (50:50, 70:30, 80:20, einstellbar), Erinnerung vor dem
  Zahlungsziel, Archiv für Erledigtes, mehrere Personen mit Auswahl beim
  Start, Face ID, Abgleich über iCloud und ein iCloud-Ordner mit gut
  benannten PDFs.

## Aufbau

- `Model/Grundtypen.swift` — `Kalendertag` (ein Tag aus drei Zahlen,
  gespeichert als „2026-12-03", nie als `Date` — ein Rechnungsdatum darf auf
  einem Gerät in anderer Zeitzone nicht auf den Vortag rutschen), `Geld`
  (Beträge in **Cent**, deutsches Lesen und Schreiben), nachsichtiges
  Lesen (`wert`, `wahlweise`).
- `Model/Rechnung.swift` — `Person` (Beihilfesatz, Farbe, Kasse,
  Beihilfestelle) und `Rechnung`. Ein Schritt (bezahlt, eingereicht,
  erstattet) gilt als erledigt, sobald sein ZEITPUNKT gesetzt ist. Archiv =
  `archivVonHand ?? vollstaendig`. Beide Typen lesen sich **von Hand**
  (`init(from:)` mit Vorgaben) — ein neues Feld darf keine gesicherte
  Rechnung unlesbar machen (Lehre aus dem Reisebuch 1.0.3/1.0.12).
  `Sortierung` sortiert.
- `Model/Belegwerk.swift` — `Belegwerk` (@Observable, alles im Speicher,
  sichert je Rechnung eine Datei), `Einstellungen` (dieses GERÄT, in
  `UserDefaults` mit `didSet` — kein `@AppStorage` im Modell),
  `Wolkenwaechter` (`NSMetadataQuery`, lädt neu, wenn ein anderes Gerät
  etwas geändert hat).
- `Dienste/Ablage.swift` — iCloud Drive oder Gerät. Unsichtbar:
  `Daten/Rechnungen/<id>.json`, `Daten/Scans/<id>.pdf`,
  `Daten/personen.json`. Sichtbar (`Documents` = „Belegmappe" in iCloud
  Drive): `Person/Jahr/2026-12-03 – Arzt – Leistung – 77,93 €.pdf`.
  **Der sichtbare Ordner ist eine KOPIE**; das Original liegt unter
  `Daten/Scans`, „Ordner neu aufbauen" legt alle Kopien wieder an.
  Koordiniert gelesen und geschrieben (`NSFileCoordinator`), Konflikte nach
  `geaendert`. Ohne iCloud lokal; sobald iCloud da ist, zieht das Lokale um
  (`setUbiquitous`, ohne zu überschreiben).
- `Dienste/Rechnungsleser.swift` — **feste Regeln**, reine Foundation.
  Rechnungsdatum (Schlüsselwort → „Ort, den Datum" → „Datum" → spätestes
  plausibles Datum, nie aus einer Geburtszeile), Zahlungsziel (Datum hinter
  „zahlbar/fällig/bis zum", sonst Frist „innerhalb von n Tagen", sonst
  **angenommen** 30 Tage — steht dann orange dabei), Betrag (starke
  Schlüsselwörter vor schwachen, jeweils das letzte Vorkommen), Nummer
  (auch im Kopfblock nach Spalte), IBAN mit Prüfsumme und Rückdrehen
  typischer OCR-Verwechslungen bei DE-IBANs, BIC, Abrechnungsstelle (PVS,
  medas, Unimed …), Arzt (ausdrücklicher Hinweis wie „Leistungserbringer",
  sonst bewertete Zeile mit Arztmarke, nie die Anschrift des Patienten),
  Leistung (Fachgebiet + erkannte Leistungsarten), Behandlungszeitraum,
  Patient (ordnet die Person automatisch zu).
- **Tests ohne iPhone:** `sh BelegmappeiOS/Tests/pruefen.sh` übersetzt
  Grundtypen und Leser mit `Tests/LeserTest.swift` als Hauptprogramm (vier
  nachgebaute Rechnungen: Internist, PVS, Zahnarzt, Labor mit OCR-Fehler in
  der IBAN; 49 Prüfungen). Läuft mit jedem Swift-Compiler, auch unter
  Linux (`SWIFTC=/pfad/zu/swiftc`). **Wer eine Regel ändert, lässt die
  Tests laufen; wer eine echte Rechnung findet, an der eine Regel
  scheitert, baut sie (anonymisiert) als Fall nach.**
- `Dienste/KILeser.swift` — Apple Intelligence (`FoundationModels`,
  `@Generable`) als zweite Meinung. Genommen wird das Modell nur für Arzt
  (wenn er mit dem Regelergebnis kein Wort teilt), Leistung (Kurzfassung)
  und für Felder, die die Regeln leer ließen — und nur, was im Text auch
  vorkommt. Datum, Betrag und IBAN bleiben bei den Regeln.
- `Dienste/Texterkennung.swift` — Vision (`.accurate`, de-DE). Stücke
  werden nach ihrer senkrechten Mitte zu ZEILEN zusammengesetzt, sonst
  stünden „Rechnungsbetrag" und „77,93 €" nicht beisammen. PDFs mit
  Textebene werden direkt gelesen, gescannte PDFs gerendert und erkannt.
- `Dienste/Bildwerk.swift` — Filter (Farbe, Graustufen, Schwarzweiß,
  Original), Verkleinern auf 2400 px, **Entzerren von Fotos aus der
  Mediathek** (`VNDetectDocumentSegmentationRequest` +
  `CIPerspectiveCorrection`; der Dokumentscanner der Kamera entzerrt
  selbst). Erkannt wird am UNGEFILTERTEN Bild.
- `Dienste/Tabellenexport.swift` — **Excel-Arbeitsmappe (.xlsx)**, reine
  Foundation, selbst geschrieben (Zip „gespeichert" ohne Kompression +
  SpreadsheetML). Warum .xlsx (Frage des Nutzers, 12/2026): Das
  Numbers-Format ist nicht offengelegt und nicht schreibbar, CSV kennt
  keine Formatierung; .xlsx öffnen Numbers, Excel, Google Tabellen und die
  iOS-Vorschau. Blatt „Rechnungen" (20 Spalten, Bänder „Krankenkasse" und
  „Beihilfe", farbige Stand-Zellen, Streifen, echte Datums- und Eurozellen,
  Summen als Formel mit hinterlegtem Wert, Filter, fixierter Kopf,
  Druck quer auf Seitenbreite) und Blatt „Übersicht" (Kennzahlen, je Jahr,
  je Person, Erstattungssätze). Die Reihenfolge von `Zellstil` MUSS zu
  `cellXfs` in `stilXML` passen. `ExportView` wählt aus (Alle/Offen/Archiv,
  Person, Rechnungsjahr), zeigt eine Mini-Vorschau, öffnet die fertige
  Datei gleich in QuickLook und legt sie auf Wunsch in
  `Arztrechnungen/Tabellen/` ab. **Prüfen ohne iPhone:**
  `sh BelegmappeiOS/Tests/tabelle-pruefen.sh` (Zip, XML, openpyxl; läuft
  dank `# linux-pruefung` auch im Bau auf Linux;
  rendert mit LibreOffice ein PDF zum Ansehen). Lehre: Bitschiebereien mit
  `??` in EINEM Ausdruck bringen den Swift-Compiler an seine Zeitgrenze —
  in Zwischenwerte mit Typangabe zerlegen.
- `Dienste/PDFWerk.swift`, `GiroCode.swift` (EPC069-12, Fassung 002),
  `Sperre.swift` (`deviceOwnerAuthentication` — Gerätecode als Rückfall),
  `Erinnerungen.swift` (bei jeder Änderung alle neu planen; `vorlauf` Tage
  vorher und am Tag, höchstens 60; Kennzahl am Symbol = überfällige).
- Views: `StartView` (Auftakt + Sperre in einem: Blätter fächern auf,
  Scanstrahl, Häkchen, Name Buchstabe für Buchstabe; Face ID läuft schon
  währenddessen), `PersonenView` (Wahl beim Start, Einrichtung, Editor mit
  Aufteilungsbalken), `UebersichtView` (Kennzahlen, Offen/Archiv,
  Jahresbilanz im Archiv, Karten, Scanleiste), `ErfassungView` (Scanner,
  Lesestand mit Strahl, Formular mit Funken an erkannten Feldern),
  `RechnungDetailView` (Stationen, Erstattungsvergleich, Drucken, Teilen
  mit gutem Dateinamen), `UeberweisungView`, `EinstellungenView`,
  `Bausteine` (`HaltenSchalter`, `BetragFeld`, `DatumFeld`, `KopierZeile`),
  `Gestaltung` (Farben, `Aurora`, `Markenzeichen`, `Avatar`,
  `Fortschrittsring`, Meldung mit Funkenregen).

## Regeln, die nicht verloren gehen dürfen

- **Geschützte Häkchen** (`HaltenSchalter`): Setzen nur durch 0,8 s
  Gedrückthalten mit sich füllendem Ring, Zurücknehmen nur über eine
  Rückfrage. Ein kurzer Tipp erklärt nur. Nicht auf einen gewöhnlichen
  `Toggle` zurückbauen — das war die ausdrückliche Anforderung.
- **„Erstattet" setzt „eingereicht" mit**, wenn das noch fehlt
  (`Belegwerk.schritt`). Wer den Bescheid in der Hand hat, hat eingereicht.
- **Ein Teil mit 0 % entfällt** (Beihilfe 0 % oder 100 %): Seine Schritte
  werden nicht gezeigt und zählen als erledigt.
- **Überweisen kann die App NICHT selbst** — iOS hat dafür keine
  Schnittstelle, PSD2-Zahlungsauslösung braucht eine BaFin-Zulassung. Der
  Weg ist GiroCode + Kopierknöpfe + „bezahlt" bestätigen. Nicht als lösbar
  versprechen.
- **Erinnerungen sind je Gerät.** Wer iPhone und iPad hat, bekommt sie auf
  beiden, bis er sie auf einem abschaltet.
- **Sperren erst im HINTERGRUND, nicht bei „inaktiv"** — die Face-ID-Abfrage
  selbst macht die App kurz inaktiv; sonst sperrte sie sich beim Entsperren.
  Bei „inaktiv" deckt nur der Sichtschutz ab (App-Umschalter).
- **Beim Start wird immer nach der Person gefragt** (Ansage des Nutzers).
  Nach einer Rückkehr aus dem Hintergrund nicht — dann geht es dort weiter,
  wo man war.

## Einrichtung in Xcode (einmalig, vom Nutzer)

- Signing & Capabilities → iCloud → „iCloud Documents" an, Container
  `iCloud.de.familie.belegmappe` anhaken bzw. mit „+" anlegen. **Ein grüner
  Bau in GitHub Actions beweist nicht, dass sich die App signieren lässt.**

## Nicht gemessen (1.0.0/1.0.1)

Gebaut ohne Gerät. Gemessen sind die Leserregeln (49 Prüfungen an
nachgebauten Rechnungen). Nicht gesehen: wie die Erkennung an ECHTEN
Rechnungen trifft, wie Apple Intelligence antwortet, ob der iCloud-Abgleich
zwischen zwei Geräten rund läuft, wie der Auftakt auf einem Gerät wirkt und
ob die Banking-Apps des Nutzers den GiroCode lesen. Die Tabelle ist mit
openpyxl und LibreOffice geprüft, NICHT in Numbers oder Excel geöffnet.
**Nicht als erledigt
darstellen.**
