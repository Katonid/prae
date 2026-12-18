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
  1.0.2 (3): Apothekenbelege, Mahnungen, Doppelerkennung, bekannte
  Empfänger, Seiten bearbeiten, Ausdrucke je Person, Weitergeben,
  Datum ändern, sichtbarer iCloud-Ordner von Anfang an.
  1.0.3 (4): Ausdrucke je Rechnung einstellbar.
  1.0.4 (5): Face ID startet von selbst, auch nach der Rückkehr aus dem
  Hintergrund.
  1.0.5 (6): Papierformat je Beleg (Rezept, A5, A6, Bon, eigene Breite),
  Druck in echter Größe auch aus der Rechnung heraus.
  1.0.6 (7): Aufteilung je Rechnung (nur Beihilfe, Kasse direkt
  abgerechnet), Seitenart und Format JE SEITE.
  1.0.7 (8): Ausfertigungen — „auf Papier vorhanden" je Beleg, „benötigt"
  beim Drucken, gedruckt wird die Differenz (ersetzt Ausdrucke je
  Person/Rechnung).
  1.0.8 (9): Bankverbindung aus der Fußzeile (Spalten, Kontoinhaber ohne
  Doppelpunkt, Konto-Nr. + BLZ, umbrochene IBAN, zweiter Lesedurchgang).
  1.0.9 (10): Beidseitig drucken (`Bogenplan`), „Einreichen" mit Anzahl
  und Summe für den Antrag, Druckaufträge zurücknehmen.
  1.0.10 (11): Kranken- oder Pflegeversicherung je Beleg.
  1.0.11 (12): Dokumentansicht (Rechnung und Mahnung) bildschirmfüllend.
  1.0.12 (13): Übersicht neu — Gruppen nach nächstem Schritt, Karten mit
  Rechnungsdatum und Stand je Teil, vier Kennzahlen über die volle Breite.
  1.0.13 (14): Bescheid scannen, Steuer-Jahresübersicht, Teilen in die App.
  1.0.14 (15): Belege durchwischen (Blätterer) in der Reihenfolge der Übersicht.
  1.0.15 (16): Ausfertigungen je Person (eigene Vorgabe, sonst Standard).
  1.0.16 (17): Ordner „Zum Einreichen" für die Beihilfe- und Kassen-App.
  1.0.17 (18): Schwarz-weiß oder farbig drucken (Vorgabe schwarz-weiß).
  1.0.18 (19): Arzneimittel statt Arztstempel beim Apothekenbeleg,
  Namensvorschläge aus früheren Eingaben (mit „Vergessen").
  1.0.19 (20): Jedes Rezept auf ein eigenes Blatt (Sammelblätter abschaltbar,
  Vorgabe aus).
  1.0.20 (21): Ecken einer Seite nachträglich setzen und gerade ziehen.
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
  Grundtypen, Leser, Rechnung, Abgleich, Namensbuch, Viereck, Zeilenbau, Bogenplan, Einreichung, Steuerjahr, Bescheidleser und KILeser (ohne Modell) mit `Tests/LeserTest.swift` als
  Hauptprogramm (nachgebaute Belege: Internist, PVS, Zahnarzt, Labor mit
  OCR-Fehler in der IBAN, Privatrezept, Kassenbon, Mahnung; dazu
  Doppelerkennung, Empfängerbuch, Ausfertigungen, Papierformat, Aufteilung, Seitenarten, Bankverbindung in der Fußzeile, Bogenplan, Druckaufträge, Einreichsumme, Pflegeversicherung, Phasen, Bescheide, Steuerjahr, Ausfertigungen je Person, Einreichordner, Arzneimittel, Namensbuch und Viereck; 331 Prüfungen). Läuft mit jedem Swift-Compiler, auch unter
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
  iOS-Vorschau. Blatt „Rechnungen" (21 Spalten, zuletzt „Versicherung", Bänder „Krankenkasse" und
  „Beihilfe", farbige Stand-Zellen, Streifen, echte Datums- und Eurozellen,
  Summen als Formel mit hinterlegtem Wert, Filter, fixierter Kopf,
  Druck quer auf Seitenbreite) und Blatt „Übersicht" (Kennzahlen, je Jahr,
  je Person, Erstattungssätze). Die Reihenfolge von `Zellstil` MUSS zu
  `cellXfs` in `stilXML` passen. `ExportView` wählt aus (Alle/Offen/Archiv,
  Person, Rechnungsjahr), zeigt eine Mini-Vorschau, öffnet die fertige
  Datei gleich in QuickLook und legt sie auf Wunsch in
  `Arztrechnungen/Tabellen/` ab. **Prüfen ohne iPhone:**
  `sh BelegmappeiOS/Tests/tabelle-pruefen.sh` (Zip, XML, openpyxl;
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

## Seit 1.0.2 (Ansagen des Nutzers, 12/2026)

- **Belegart** (`Belegart` in `Grundtypen.swift`): `arztrechnung` oder
  `apotheke` (Privatrezept mit Taxe, Apothekenquittung, Kassenbon). Der
  Leser erkennt Apothekenbelege (`istApothekenbeleg`: „Apotheke" als Wort,
  PZN, Privatrezept, Abgabedatum, Gesamt-Brutto …); dann ist der Aussteller
  die Apotheke, der Arzt steht in `verordnetVon`. Ein Apothekenbeleg ist
  **beim Sichern bezahlt** (am Belegdatum), hat kein Zahlungsziel und keine
  Überweisung, wird aber bei Kasse und Beihilfe eingereicht wie jede
  Rechnung. Im Plus-Menü: „Apothekenbeleg scannen" wählt die Art vor.
- **Echte Papiergröße im PDF** (`PDFWerk.breite`): Arztrechnung 595 pt
  (A4), Apothekenbeleg 420 pt (Rezept DIN A6 quer) oder 227 pt (Kassenbon,
  Seitenverhältnis > 1,8). Bis 1.0.1 wurde alles auf A4-Breite gezogen —
  ein Rezept kam riesig aus dem Drucker.
- **Sichtbarer Ordner von Anfang an:** iCloud Drive zeigt den Ordner einer
  App erst, wenn in `Documents` eine DATEI liegt. Deshalb legt
  `Ablage.liesmichAnlegen` beim Start `Liesmich.txt` an, und
  `personenOrdnerAnlegen` je Person einen Unterordner. (Bis 1.0.1 suchte
  der Nutzer den Ordner nach dem Anlegen der Personen vergeblich.)
- **Ausfertigungen** (1.0.7, Ansage des Nutzers: „0/1/2 Ausdrucke ist
  nicht die richtige Herangehensweise"). Beim ERFASSEN wird angegeben, wie
  viele Exemplare auf Papier schon da sind (`Rechnung.papier`: 0 = nur
  digital, 1 = Original, 2 = Original + Duplikat; `PapierWahl`; vorbelegt
  1 beim Scan, 0 beim PDF; `nil` bei älteren = 1). Beim DRUCKEN wird
  eingestellt, wie viele Ausfertigungen je Beleg gebraucht werden
  (`Einstellungen.ausfertigungen`, je Gerät gemerkt, Vorgabe 2, Stepper oben
  im Sammeldruck `DruckView`; seit 1.0.15 nur noch der STANDARD für
  Personen ohne eigene Vorgabe, siehe unten). Gedruckt wird die Differenz:
  `fehlend(bei:)` = benötigt − (`papier` + `gedruckt`), nie unter 0.
  `Rechnung.gedruckt` zählt die Ausdrucke der App (`Belegwerk.drucken`
  zählt hoch; „Zurücksetzen", falls der Drucker nichts lieferte). Beispiel
  des Nutzers: 2 benötigt, Original + Duplikat → nichts; 3 → einer.
  Der Sammeldruck zeigt nur Belege, die nicht eingereicht, nicht im Archiv
  sind und denen etwas fehlt; je Zeile lässt sich „auf Papier" ändern.
  Beim Erfassen „Fehlende gleich drucken" (aus, wenn nichts fehlt).
  **Ersetzt** `Person.kopien` (aus der Oberfläche entfernt, wird nur noch
  gelesen) und `Rechnung.kopien` (nur noch zum Umrechnen alter Daten:
  „gedruckt am" ohne Zahl → `gedruckt = max(1, kopien ?? 1)`). Gedruckt
  wird auf A4: `Druckwerk.bogen` setzt große Belege ein Blatt je Seite,
  kleine in Originalgröße nebeneinander mit Schnittlinie; die Exemplare
  stecken IM PDF (`UIPrintInfo` kennt keine Anzahl). Mit gemerktem Drucker
  (Einstellungen → Drucker) ohne Dialog (`print(to:)`); auf dem iPad
  brauchen die Dialoge einen Anker (`Druckwerk.anker`). Im Sammeldruck je
  Zeile Haken und Menü als ZWEI Tippflächen — ein Menü in einem Knopf
  bekäme in der Liste keinen eigenen Tipp.
- **Papierformat** (1.0.5, Ansage des Nutzers: „ein Rezept in A6 wird
  flächenfüllend auf A4 gedruckt"). `Papierformat` in `Grundtypen.swift`
  (A4, A5, A6, Rezept = DIN A6 quer 148 × 105 mm/Muster 16, Kassenbon
  80 mm, eigene Breite), `Rechnung.format` (`nil` = wie die Datei — ältere
  Rechnungen, eingelesene PDFs mit passender Größe) und `formatBreiteMM`.
  `PDFWerk.formatieren` setzt jede Seite VERLUSTFREI auf die echte Größe
  (zeichnet die alte Seite skaliert, Textebene bleibt). Erkannt wird
  (`Papierformat.erkennen`): lang und schmal → Bon; eindeutige Rezeptmarke
  im Text („Muster 16", „aut idem", „Gebühr frei", „Privatrezept" … — NICHT
  „Rezept" allein, das steht als GOÄ 2 auf Arztrechnungen) → Rezept; quer →
  Rezept; sonst A4 bzw. A5 beim Apothekenbeleg. **A4 und A5 sind an der
  Form nicht zu unterscheiden** (beide 1 : 1,41) — dafür die Wahl beim
  Erfassen (Karte mit `BlattSkizze`) und in der Rechnung (`FormatView`,
  Menü und Karte „Ausdrucke"). Ältere Belege, deren PDF nicht zur
  erkannten Größe passt (`PDFWerk.passt`, 8 %), bekommen in der Rechnung
  den Hinweis „Wird blattfüllend gedruckt" mit einem Tipp zum Umstellen.
  Der Seiteneditor bringt neue/gedrehte Seiten in dasselbe Format.
  **Zwei Fehler bis 1.0.4:** „Drucken" in der Rechnung und in der
  Dokumentansicht gab das PDF unverändert an iOS, das jede Seite aufs Blatt
  zieht — jetzt `Druckwerk.einzeln` (über `bogen`). Und `Druckwerk.drucken`
  druckt über `Bogenrenderer` (`UIPrintPageRenderer`) im Maßstab 1 : 1
  statt als `printingItem` (iOS verkleinert auf den bedruckbaren Bereich,
  ein Rezept käme ein paar Prozent zu klein heraus); `Papierwahl` wählt A4.
  NICHT gemessen: ob der Renderer auf einem echten Drucker genau 148 mm
  liefert.
- **Aufteilung je Rechnung** (1.0.6, Ansage des Nutzers: Krankenhaus
  rechnet direkt mit der Kasse ab, nur der Rest geht an die Beihilfe).
  `Aufteilung` (`geteilt` | `nurBeihilfe` | `nurKasse`) in
  `Grundtypen.swift`, `Rechnung.aufteilung`. **Alle Rechnungen fragen
  `r.hatKasse(p)`, `r.hatBeihilfe(p)`, `r.beihilfeSatz(p)` — nie mehr
  `p.hatKasse` oder `p.beihilfeProzent` direkt**, sonst rechnet eine Stelle
  an der Aufteilung vorbei. `nurBeihilfe` = Beihilfe 100 %: der Kassenteil
  entfällt wie ein 0-%-Teil (zählt als erledigt) und wird als Station
  „Krankenkasse: direkt abgerechnet ✓" gezeigt (`kasseDirekt`), in der
  Tabelle „direkt". Es werden KEINE Kassen-Daten gesetzt — zurückstellen
  auf „geteilt" bringt die Schritte unberührt zurück. Einstellbar im
  Formular (nur wenn die Person Kasse UND Beihilfe hat) und im Menü der
  Rechnung. Erkannt (`Rechnungsleser.istDirektabrechnung`):
  „Direktabrechnung", „abzüglich Zahlung Ihrer privaten
  Krankenversicherung", „Beihilfeanteil", Klinik-Card …
- **Seitenart und Format JE SEITE** (1.0.6, Ansage des Nutzers: „ich scanne
  die Verordnung mit"). `Seitenart` (Rechnung, Rezept, Verordnung,
  Quittung/Bon, Befund/Arztbrief, Sonstiges) und `Blatt` (Art, Format,
  Breite) in `Grundtypen.swift`; `Rechnung.blaetter` (leer bei älteren —
  dann gilt `format` für alle Seiten, `Rechnung.blatt(i)`). Erkannt wird je
  Seite (`Seitenart.erkennen`): Rechnungsmerkmale zuerst (Rechnungsnummer,
  IBAN, GOÄ, Zwischensumme …), dann Rezept, Verordnung, Quittung, Befund,
  dann die Form; eine Seite ohne Merkmale setzt die vorige fort.
  `Papierformat.vorschlag`: Rezept → A6 quer, Verordnung/Quittung → A5,
  sonst A4, lang und schmal → Bon. Wer die Art ändert, bekommt das passende
  Format mit (`BlattZeile`). **Gelesen (Betrag, Datum, IBAN) werden nur
  Rechnungs- und Quittungsseiten** (`Blatt.lesetext`, gibt es keine: alle)
  — vorher machte ein mitgescanntes Privatrezept die ganze Arztrechnung zum
  Apothekenbeleg, und eine Verordnung konnte das Datum stellen.
  `Texterkennung.seiten` liefert Text je Seite. `PDFWerk.formatieren(_,
  blaetter:)` je Seite. Der Seiteneditor trägt die Angaben beim Umstellen
  mit und ordnet neue Seiten ein; `FormatView` heißt jetzt „Seiten und
  Formate".
- **Bankverbindung aus der Fußzeile** (1.0.8, Ansage des Nutzers: „steht
  Kontonummer und Empfänger explizit in der Fußzeile, warum wird das nicht
  übernommen?"). Ursachen bis 1.0.7 und was jetzt gilt:
  - Die Spalten einer Fußzeile kamen als EINE Zeile mit Leerzeichen an;
    „Kontoinhaber: Dr. Huber" lief in „IBAN …" der Nachbarspalte hinein,
    und der ganze Name wurde verworfen. Jetzt setzt `Zeilenbau` (eigene
    Datei, reine Foundation, mit Tests) zwischen weit auseinanderliegende
    Stücke einen TABULATOR (Lücke > 2,5 × Schrifthöhe, umgerechnet mit dem
    Seitenverhältnis). Für Regeln ist `\t` Leerraum wie ein Leerzeichen;
    wer an Leerzeichen trennt, trennt jetzt an beidem (Rechnungsnummer im
    Kopfblock). Zusätzlich endet ein Name vor „IBAN", „Bank", „Tel." …
  - Kontoinhaber nur mit Doppelpunkt — jetzt starke Marken
    (Kontoinhaber, Kto.-Inh., Zahlungsempfänger, Begünstigter) auch ohne.
    **Fehler bis 1.0.7:** „Leistungsempfänger:"/„Rechnungsempfänger:"
    (der PATIENT) passte auf „empfänger:" — jetzt per Rückschau
    ausgeschlossen.
  - IBAN-Suche als Vorausschau (`(?=(…))`): Jede Stelle ist ein Kandidat.
    Vorher schluckte „…CHEN IBAN DE89 …" als falscher Treffer die echte
    IBAN. Dazu: Punkte/Bindestriche zwischen Blöcken, über zwei Zeilen
    umbrochen, eine verlesene Prüfziffer (DEB9).
  - Nur „Konto-Nr. + BLZ": IBAN wird errechnet (`ibanAusKonto`) und am
    Feld als „errechnet – bitte vergleichen" markiert
    (`Lesevorschlag.ibanErrechnet`, Schlüssel `iban.errechnet`).
  - BIC auch ohne Beschriftung (`bicOhneMarke`: Großbuchstabenwort mit
    BIC-Aufbau und dem Land der IBAN, nur in Bankzeilen) und als „B1C".
  - `Texterkennung`: bis zu fünf Lesarten je Stück (`besteLesart` nimmt
    die erste mit gültiger IBAN), `minimumTextHeight` 0,004 für kleine
    Fußzeilen, und ein ZWEITER Durchgang ohne Sprachkorrektur, wenn
    „IBAN/Konto" dasteht, aber keine gültige IBAN gelesen wurde
    (`bankdatenNachlesen`); davon zählen nur Zeilen mit gültiger IBAN.
  NICHT gemessen: an echten Rechnungen auf dem Gerät.
- **Beidseitig drucken** (1.0.9, Ansage des Nutzers: „doppelseitige
  Rechnungen werden als zwei einzelne Ausdrucke geschickt"). Ursache:
  `info.duplex = .none`, und die Belege liefen ohne Rücksicht auf Blätter
  hintereinander. Jetzt plant `Dienste/Bogenplan.swift` (reine
  Foundation, mit Tests), `Druckwerk.bogen` zeichnet nur noch nach:
  `.seite` je Seite eines großen/mehrseitigen Belegs, `.sammel` für kleine
  einseitige (Regalprinzip wie bisher), `.leer` als Rückseite. Beidseitig
  bekommt jeder Beleg mit UNGERADER Seitenzahl und jedes Sammelblatt eine
  leere Rückseite — jeder Beleg beginnt auf einem neuen Blatt und lässt
  sich getrennt einreichen; Rezepte auf der Rückseite würde man beim
  Ausschneiden zerschneiden. Leere Seiten am Ende fallen weg.
  `info.duplex = .longEdge`. Schalter `Einstellungen.beidseitig`
  (Schlüssel „beidseitig", Vorgabe an) im Sammeldruck und unter
  Einstellungen → Drucker; `Druckwerk.beidseitig` liest denselben
  Schlüssel (für `einzeln`). NICHT gemessen: ob der Drucker des Nutzers
  über `print(to:)` wirklich beidseitig druckt und leere Seiten nicht
  überspringt.
- **Schwarz-weiß drucken** (1.0.17, Ansage des Nutzers: „keine Lust, für
  einen Farbdruck mehr Geld auszugeben, als es sein müsste").
  `Einstellungen.farbig` (Schlüssel „farbig", Vorgabe AUS = schwarz-weiß),
  Schalter „Farbig drucken" im Sammeldruck und unter Einstellungen →
  Drucker; `Druckwerk.farbig` liest denselben Schlüssel.
  `Druckwerk.drucken` setzt `info.outputType = .grayscale` (AirPrint:
  monochrom) bzw. `.general`. Gilt für ALLE Ausdrucke der App (Sammeldruck,
  Rechnung, Erfassen, Weitergeben, Blätterer), denn alle laufen über
  `Druckwerk.drucken`. Das PDF selbst bleibt farbig — die Farbe nimmt erst
  der Drucker weg. NICHT gemessen: ob der Drucker des Nutzers „monochrom"
  beachtet, auch über `print(to:)` ohne Dialog.
- **Jedes Rezept auf ein eigenes Blatt** (1.0.19, Ansage des Nutzers:
  „Rezepte werden zum Teil zu zweit auf ein A4-Blatt gedruckt — ich möchte
  für jedes Rezept einen eigenen Ausdruck"). `Bogenplan.planen(…,
  sammeln:)`: ohne Sammeln wird jeder kleine einseitige Beleg — auch jedes
  weitere Exemplar — zu `.seite(klein: true)` (Originalgröße oben links,
  Schnittlinie; beidseitig mit leerer Rückseite). Schalter „Rezepte und
  Bons zusammen auf ein Blatt" (`Einstellungen.kleineSammeln`, Schlüssel
  „kleineSammeln", **Vorgabe AUS** — die Sammelblätter von 1.0.5 bis
  1.0.18 waren die Vorgabe) im Sammeldruck und unter Einstellungen →
  Drucker; `Druckwerk.sammeln` liest denselben Schlüssel (für `einzeln`).
- **Druckaufträge zurücknehmen** (1.0.9, Ansage des Nutzers: „wäre der
  Druck fehlgeschlagen, müsste ich mühsam zusammensuchen, was noch gedruckt
  werden muss"). iOS meldet nur „abgeschickt", nie „Papier herausgekommen".
  `Druckauftrag` (`Model/Einreichung.swift`: Datum, Name, Posten je
  Rechnung mit Exemplaren, `zurueckgenommen`) merkt `Belegwerk.drucken` in
  `Einstellungen.druckauftraege` (UserDefaults als JSON, je Gerät, die
  letzten 20, höchstens 60 Tage — `Druckauftrag.aufraeumen`).
  `Belegwerk.auftragZuruecknehmen` zieht GENAU die Exemplare des Auftrags
  von `gedruckt` ab (nie unter 0, `gedrucktAm` weg bei 0) — die Belege
  stehen wieder in der Druckliste. Der Sammeldruck schließt nach dem Senden
  NICHT mehr, sondern fragt „Ist alles aus dem Drucker gekommen?"
  (Ja / Nein → Zurücknehmen); unten „Letzte Druckaufträge" — auch die aus
  der Rechnung, dem Erfassen und „Weitergeben" — mit „Zurücknehmen".
  `drucken` liefert jetzt den Auftrag (`Druckauftrag?`) statt `Bool`.
- **Einreichen: Anzahl und Summe** (1.0.9, Ansage des Nutzers: „für die
  Beihilfe muss ich eingeben, wie viele Belege und wie hoch die
  Gesamtsumme der Aufwendungen"). Papierflieger in der Übersicht →
  `EinreichungView`: Beihilfe/Krankenkasse, offene Belege (Teil vorhanden,
  dort weder eingereicht noch erstattet, nicht im Archiv —
  `Einreichung.offen`, respektiert die Aufteilung) zum An- und Abwählen,
  Karte mit Anzahl und Summe der VOLLEN Rechnungsbeträge (kopierbar, ohne
  €-Zeichen für Formulare), Warnung bei Belegen ohne Betrag, Aufteilung je
  Person, „Als eingereicht markieren" (alle auf heute,
  `Belegwerk.einreichen`), „Frühere Einreichungen" je Tag
  (`Einreichung.frueher`). Gilt für die gewählte Person bzw. alle.
- **Kranken- oder Pflegeversicherung** (1.0.10, Ansage des Nutzers: „bei
  künftigen Erfassungen einstellen, ob die Belege zur Krankenversicherung
  gehören oder zur Pflegeversicherung"). `Versicherung` (`kranken` |
  `pflege`) in `Grundtypen.swift`, `Rechnung.versicherung` (Vorgabe und
  bei älteren Rechnungen: `kranken`). Umschalter „Versicherung"
  (Krankheit | Pflege) im Formular, immer sichtbar; Menü in der Rechnung;
  Plakette im Kopf und Herzsymbol auf der Karte. Erkannt
  (`Rechnungsleser.istPflege` → `Lesevorschlag.pflege`): Pflegegrad,
  Pflegekasse, Pflegesachleistung, Verhinderungs-/Kurzzeit-/Tagespflege,
  Entlastungsbetrag, SGB XI … — aber NICHT „häusliche Krankenpflege",
  „Behandlungspflege" oder „SGB V": Das zahlt die KRANKENversicherung,
  auch wenn ein Pflegedienst abrechnet. Bei Pflege heißt die „Kasse"
  überall „Pflegekasse" (`Versicherung.kasse`: Stationen, Aufteilung,
  Vergleich, Weitergeben). Der Satz der Person (und die Aufteilung) gilt
  für beide — getrennte Sätze für Pflege gibt es NICHT. Einreichen hat
  einen zweiten Umschalter: Anzahl, Summe, Liste und frühere Einreichungen
  je Versicherung (`Einreichung.offen/frueher(…, versicherung:)`), weil
  beide getrennt eingereicht werden. Tabelle: Spalte „Versicherung".
- **Dokumentansicht bildschirmfüllend** (1.0.11, Ansage des Nutzers:
  „es öffnet sich nur ein kleines Fenster"). `DokumentView` (Rechnung und
  Mahnung) kommt als `fullScreenCover` statt `sheet` — auf dem iPad ist ein
  Blatt ein Formular in der Mitte. Fertig, Teilen und Drucken bleiben in
  der Leiste; Wegwischen gibt es im Vollbild nicht, also nie ohne
  „Fertig"-Knopf zeigen.
- **Übersicht neu gefasst** (1.0.12, Ansage des Nutzers mit Bildschirmfoto
  vom iPad: „nicht so übersichtlich, Rechnungsdatum und so weiter müssten
  da sein"). `Rechnung.phase(p)` (`zahlen` → `einreichen` → `erstattung`
  → `erledigt`; Zahlen geht vor, auch wenn schon eingereicht ist) und
  `kasseStand`/`beihilfeStand` (`Teilstand`: offen, eingereicht,
  erstattet, direkt, entfällt) — reine Foundation, mit Tests. Offen +
  Sortierung „Dringlichkeit" + keine Suche: Gruppen mit Kopf (Titel,
  Anzahl, Summe); sonst eine Liste wie bisher. `RechnungKarte`: Titel +
  Betrag, Infozeile (Person, „Rechnung vom", Nummer, bezahlt am bzw.
  zahlbar bis, Seiten), Standzeile (Fälligkeit oder „bezahlt", Mahnung,
  „Kasse/Pflegekasse …" und „Beihilfe …" als Marken). Der Ring „2/5" ist
  von der Karte verschwunden (in der Rechnung bleibt er) — er sagte nicht,
  WAS fehlt. Info- und Standzeile brechen mit `Fluss` (eigenes `Layout`)
  um. Kennzahlen: vier (neu „Einzureichen" = `Kennzahlen.anzahlEinzureichen`),
  per `ViewThatFits` auf dem iPad gleich hoch über die volle Breite, auf
  dem iPhone zum Wischen; Werte einzeilig mit `minimumScaleFactor` (vorher
  brach „21.228,60 €" auf dem iPad um).
- **Bescheid scannen** (1.0.13, vom Nutzer gewählt aus Vorschlägen).
  Plus-Menü → „Bescheid scannen / aus Dateien / aus Fotos" (`fuerBescheid`
  leitet Scanner, Fotos und Dateien über `weiter(_:)` an `BescheidView`
  statt an die Erfassung). `Dienste/Bescheidleser.swift` (reine
  Foundation, mit nachgebauten Bescheiden von Beihilfe und Versicherung):
  `ziel` (Beihilfe/Versicherung nach Stichworten), `pflege`, `datum`
  („Bescheid vom", „Datum:", sonst spätestes Datum oben), `gesamt`
  (Auszahlungsbetrag, festgesetzte Beihilfe …), `zuordnen`: je Zeile muss
  der RECHNUNGSBETRAG stehen, dazu Rechnungsdatum oder -nummer („sicher",
  grün) oder ein Namenswort des Ausstellers („bitte prüfen", orange). Der
  Betrag allein reicht NIE (zwei Rechnungen über 77,93 € sind häufig). Je
  Rechnung eine Zeile, je Zeile eine Rechnung, beste Wertung zuerst.
  Erstattet = LETZTER Betrag hinter dem Rechnungsbetrag, nicht größer als
  dieser; Prozente („70 %") werden vorher entfernt. Kandidaten: alle
  Personen (ein Bescheid deckt die Familie ab), Teil vorhanden, dort noch
  nicht erstattet. Ansicht: Ziel, Datum, Summe der Auswahl gegen „laut
  Bescheid" (grün/orange), Beträge änderbar, weitere offene Rechnungen von
  Hand dazu, Bescheid ansehen, ablegen unter `Bescheide/` (`Ablage.ablegen`).
  `Belegwerk.bescheidUebernehmen`: erstattet am = Bescheiddatum, Betrag,
  eingereicht mitsetzen (`Einreichziel.erstattetBetrag`). NICHT gemessen:
  an echten Bescheiden — Aufbau je Beihilfestelle verschieden.
- **Steuer-Jahresübersicht** (1.0.13). Tabellen-Knopf der Übersicht ist ein
  Menü (Excel-Tabelle | Jahresübersicht für die Steuer). `Model/Steuerjahr.swift`
  (reine Foundation, mit Tests): Jahr = Jahr der ZAHLUNG (`bezahltAm`),
  nur Rechnungen mit Betrag; Kasse/Beihilfe = eingetragene Erstattung,
  sonst mit dem Satz GESCHÄTZT und markiert (`kasseErwartet` …);
  Kasse direkt → Kassenteil 0, Beihilfe voll. Summen gesamt, je Person,
  davon Pflege. `SteuerView` (Vorgabe: Vorjahr, aktive Person) und
  `Dienste/Steuerbericht.swift` (PDF A4 quer, je Person Tabelle, * für
  geschätzt, Hinweis „keine Steuerberatung, zumutbare Belastung zieht das
  Finanzamt ab"). Teilen (dort auch Drucken) und Ablage unter `Steuer/`.
  Bewusst KEIN Knopf über `Druckwerk` — das druckt 1 : 1 auf A4 hoch.
- **Teilen in die App** (1.0.13). `CFBundleDocumentTypes` in
  `Config/Info.plist` (PDF und `public.image`, `LSHandlerRank` Alternate)
  — dadurch erscheint „Arztrechnungen" im Teilen-Blatt von Mail, Dateien,
  Safari. Keine Teilen-Erweiterung (eigenes Ziel, App Group, Entitlements)
  — absichtlich. `WurzelView.onOpenURL` → `annehmen`: liest sofort
  (Sicherheitszugriff gilt nur jetzt), löscht Kopien unter `Inbox/`, legt
  `Belegwerk.eingang` an. Die Übersicht fragt, sobald sie zu sehen ist
  (also nach Face ID und Personenwahl): „Rechnung oder Beleg erfassen" |
  „Bescheid einlesen". NICHT gesehen: wie das Teilen-Blatt die App zeigt.
- **Belege durchwischen** (1.0.14, Ansage des Nutzers: „Beleg suchen,
  dessen Datum ich ungefähr weiß — aufrufen und schnell weiterwischen").
  `BlaettererView` ersetzt in der Rechnung die Einzelansicht des Scans
  (Mahnungen zeigen weiter `DokumentView`): `TabView` im Seitenstil,
  seitwärts = nächster Beleg, die Seiten EINES Belegs scrollen senkrecht im
  `PDFView`. Reihenfolge = `Belegwerk.blaetterfolge`, die die Übersicht per
  `onChange(of: folgeIDs, initial: true)` aktuell hält (Offen/Archiv,
  Sortierung, Suche, Gruppen — genau wie sichtbar). Steht der Beleg nicht
  darin (etwa aus einer Erinnerung geöffnet), nur er allein. Leiste unten:
  Pfeile, Titel, Person · Datum · Betrag · „3 von 40", Schieber zum
  Springen (ab drei Belegen). Oben: Fertig, Teilen (mit gutem Dateinamen),
  Drucken (`Druckwerk.einzeln`), „Zur Rechnung" (über `werk.oeffnen` bzw.
  den Pfad der Übersicht). Scans werden erst beim Zeigen geladen
  (`BelegSeite`, `scanBereitstellen`). Auch direkt aus der Übersicht:
  Kontextmenü der Karte → „Beleg ansehen und durchwischen". NICHT gesehen:
  ob das seitliche Wischen mit dem Zoomen im PDF hakt.
- **Ausfertigungen je Person** (1.0.15, Ansage des Nutzers: „eine
  Vorgabe je Person"). `Person.ausfertigungen: Int?` (1…9, `nil` =
  Standard des Geräts `Einstellungen.ausfertigungen`), gelesen mit
  `wahlweise` — ältere `personen.json` bleiben lesbar und gleichen sich
  über iCloud mit ab (anders als der Standard, der je Gerät gilt).
  **Alle Stellen fragen `Belegwerk.benoetigt(r)` / `fehlend(r)` bzw. beim
  Erfassen `benoetigt(fuer: personID)` — nie mehr
  `einstellungen.ausfertigungen` direkt**, sonst rechnet eine Stelle an
  der Vorgabe der Person vorbei. Einstellbar im Personeneditor („Standard
  (n)" | 1…9), gezeigt in der Personenliste der Einstellungen. Der
  Sammeldruck heißt die Zahl oben „Standard je Beleg", sobald eine Person
  eine eigene hat, nennt die Vorgaben im Fuß und zeigt je Zeile „benötigt
  n". Beim Erfassen ersetzt bei eigener Vorgabe ein Hinweis den Stepper.
  `ausstehend(bei:)` entfällt; `ausstehendeAusdrucke` rechnet je Beleg.
- **Ordner „Zum Einreichen"** (1.0.16, Ansage des Nutzers: „in den
  beiden anderen Apps auf einen Ordner mit PDF-Dateien zugreifen"). Die
  Idee „Dateien mit dem heutigen Datum auswählen" trägt NICHT: Die Namen
  beginnen mit dem RECHNUNGSdatum, und die Kopien liegen nach Person/Jahr
  verteilt. Stattdessen hält die App `Arztrechnungen/Zum Einreichen/`
  selbst aktuell: je Empfänger und Person ein Unterordner („Beihilfe –
  Karin", „Krankenkasse – Karin", bei Pflege „Beihilfe Pflege – …" und
  „Pflegekasse – …" — getrennt eingereicht; je Person, weil jede Person
  über ihre eigene App/Servicenummer einreicht), darin GENAU die offenen
  Belege (`Einreichung.offen`, respektiert Aufteilung und Archiv), Namen
  wie im Personenordner, gleiche Namen mit „(2)". Als eingereicht
  markiert → die Kopie verschwindet. Plan: `Einreichordner.plan` (reine
  Foundation, mit Tests); Abgleich: `Ablage.einreichOrdnerAbgleichen`
  (Überzähliges weg, Fehlendes aus `Daten/Scans`, gleiche Größe wird
  nicht neu geschrieben, leere Unterordner weg, `Liesmich.txt`);
  `Belegwerk.einreichOrdnerAktualisieren` sammelt 1,5 s (viele Änderungen
  → ein Abgleich), aufgerufen nach `sichern`, `loeschen`, `neuLaden`,
  `personSichern`. Schalter `Einstellungen.einreichOrdner` (Vorgabe an;
  aus → Ordner weg) unter Einstellungen → Ablage. „Einreichen" zeigt
  „PDFs zum Hochladen" mit Knöpfen, die den Unterordner in der
  Dateien-App öffnen (`Ablage.einreichLink`, `shareddocuments://`).
  `Ablage.dateiname` ist aus `belegpfad` herausgelöst. Beide Geräte
  gleichen ab — idempotent, also harmlos. NICHT gesehen: ob der
  Dateiwähler der Beihilfe-/DBK-App mehrere Dateien auf einmal nimmt und
  ob `shareddocuments://` den Unterordner wirklich öffnet.
- **Apothekenbeleg: Arzneimittel statt Arztstempel** (1.0.18, Ansage des
  Nutzers: „bei Apothekenrezepten taucht immer Akupunktur auf — das steht
  im Stempel meines Hausarztes"). Ursache: `KILeser.vereinen` nahm die
  Leistung des Sprachmodells IMMER, auch beim Apothekenbeleg — das Modell
  liest jeden Beleg wie eine Arztrechnung und fand „Akupunktur" im Stempel.
  Jetzt bleibt beim Apothekenbeleg die Leistung der Regeln. Dazu:
  `Rechnungsleser.arzneimittel` liest die Zeilen hinter „Rp." (bis zum
  Arzt, zur Apotheke, PZN, „, den 10.12.") bzw. auf dem Bon die Zeilen mit
  Preis (ohne Summe, Betrag, Bar, Rückgeld, MwSt …), ohne Menge und
  N1/N2/N3, höchstens drei — sonst „Arzneimittel". `lesen(_, apotheke:)`:
  Hat der Nutzer „Apothekenbeleg scannen" gewählt, gilt der Beleg auch ohne
  erkannte Merkmale als Apothekenbeleg (vorher lief er dann durch die
  Arzt-Regeln samt Leistungsliste). `KILeser.swift` ist jetzt im
  Prüfskript (übersetzt unter Linux ohne `FoundationModels`).
- **Namensvorschläge** (1.0.18, Ansage des Nutzers: „nach den ersten
  Buchstaben einen Vorschlag aus den zuvor eingegebenen Daten; eine
  Fehleingabe soll sich löschen lassen"). `Model/Namensbuch.swift` (reine
  Foundation, mit Tests). Das Gedächtnis sind die RECHNUNGEN selbst (wie
  beim Empfängerbuch) — gleicht sich mit ab, keine Pflege. `Namensfeld`:
  Arzt (auch „verordnet von"), Apotheke, Abrechnungsstelle, Empfänger,
  Leistung, Arzneimittel. Gleich = `schluessel` (klein, ohne Akzente, ß→ss,
  Leerraum); Name = jüngste Schreibweise; häufigste zuerst. Vorschlag ab
  zwei Zeichen, jedes getippte Wort muss ANFANG eines Wortes sein („hub",
  „dr an"), nicht, was schon genau dasteht. Im Formular (`feld(…,
  namen:)`, Erfassen UND Bearbeiten) nur unter dem Feld mit Fokus, als
  violette Kapseln; Tippen übernimmt, Gedrückthalten → „Nicht mehr
  vorschlagen". **Vergessen** speichert nur den Schlüssel mit Datum
  (`Vergessen`, `Daten/namensbuch.json`, wird mit iCloud abgeglichen und
  vom `Wolkenwaechter` gesehen, weil `.json`); der Eintrag kommt zurück,
  wenn er in einem SPÄTER ERFASSTEN Beleg steht (`erfasstAm` > Datum) —
  nicht, wenn eine alte Rechnung mit dem Tippfehler nur neu gesichert
  wird. Die Rechnungen selbst ändern sich nicht. Einstellungen →
  Erfassen → „Gemerkte Namen" (`NamensbuchView`): je Feld, Suche, Anzahl
  der Belege, Wischen → „Vergessen".
- **Ecken nachträglich gerade ziehen** (1.0.20, Ansage des Nutzers:
  „nachträglich die Ecken eines Dokumentes noch einmal gerade ziehen
  lassen — einen Scan im Nachhinein bearbeiten"). Im Seiteneditor je Zeile
  der Knopf mit dem Zuschneide-Symbol (auch Wischen nach rechts → „Ecken")
  → `EckenView` (Vollbild): Vision sucht beim Öffnen den Blattrand
  (`Bildwerk.ecken`, ohne Flächengrenze — anders als `entzerrt`), sonst
  liegen die Ecken auf dem Bildrand. Vier Griffe zum Ziehen, Lupe (2,5×)
  in der gegenüberliegenden oberen Ecke, „Automatisch" und „Ganzes Bild".
  `Bildwerk.gerade` = `CIPerspectiveCorrection`. `Model/Viereck.swift`
  (reine Foundation, mit Tests): normiert mit Ursprung OBEN links,
  `ausVision` (Vision: unten links), `bildpunkte` (CoreImage: Bildpunkte,
  unten links), `konvex` verlangt Uhrzeigersinn — gekreuzte oder
  GESPIEGELTE Ecken sperren „Übernehmen". Die Seite wird in voller Größe
  geholt (bisherige Seite: `PDFWerk.bild` mit 2000 px Breite, Drehung
  schon eingerechnet, danach `drehung = 0`). Ein gerade gezogenes Bild
  einer BISHERIGEN Seite steht in `Seite.neu` UND behält `alt`
  (`zurechtgerueckt`, Zeile „gerade gezogen"): Beim Sichern behält sie ihre
  Angaben (`r.blatt(alt)`), wird NICHT neu gelesen und ergänzt nichts —
  nur `istNeu` (neu ohne alt) zählt als neue Seite. Kein Filter darüber:
  Das Bild ist schon gefiltert. NICHT gesehen: wie sich das Ziehen der
  Griffe und die Lupe auf dem Gerät anfühlen.
- **Mahnungen** (`Rechnung.mahnungen`, `Mahnung`): Stufe 0 =
  Zahlungserinnerung … 3 = letzte Mahnung. Die Frist der jüngsten Mahnung
  ersetzt das Zahlungsziel (`zahlenBis`) — für Dringlichkeit, Sortierung,
  Erinnerungen. Ohne erkannte Frist: eine Woche, als „angenommen"
  markiert. Gemahnte Rechnungen sind nie mehr „in Ruhe offen". **Der
  Nutzer überweist ohne Mahngebühr** (Entscheidung des Nutzers): Betrag und
  GiroCode bleiben beim Rechnungsbetrag, die Gebühr wird nur vermerkt.
  Gescannte Mahnungen liegen als eigenes PDF (`Daten/Scans/<mahnungId>.pdf`)
  und als Kopie neben der Rechnung im Ordner.
- **Doppelt erfasst?** (`Abgleich.doppelt`, reine Foundation): gleiche
  Rechnungsnummer (auch: alte Nummer steht im Text der Mahnung) — oder,
  NUR bei derselben Person, gleicher Absender + gleiches Datum + Betrag
  gleich oder bis `toleranz` (25 € bzw. 20 %) höher. Höherer Betrag oder
  erkannte Mahnung → Vorschlag „Als Mahnung ablegen". Andere Person ohne
  gleiche Nummer ist nie ein Duplikat (zwei Kinder, eine Impfung).
- **Bekannte Empfänger** (`Abgleich.empfaengerbuch`): aus den Rechnungen
  selbst gebildet, je gültiger IBAN ein Eintrag — keine eigene Datei, gleicht
  sich also mit ab. Beim Erfassen ergänzt `passend` eine fehlende IBAN
  (Feld mit Uhr-Symbol markiert); im Formular schlägt „Schon einmal
  überwiesen" vor, sobald oben ein bekannter Name steht (`vorschlaege`:
  jedes Wort Anfang eines bekannten Wortes, eins davon ≥ 4 Zeichen).
  Füllwörter wie „Praxis", „Facharzt", „Verrechnungsstelle" zählen nicht.
- **Seiten bearbeiten** (`SeitenEditorView`): hinzufügen (Scanner, Fotos,
  Dateien), löschen, drehen (das BILD wird gedreht, nicht die Seite),
  umstellen. Neue Seiten werden gelesen; nur LEERE Felder werden ergänzt.
  Beim Erfassen lässt sich eine falsch gescannte Seite gleich entfernen.
- **Datum ändern:** Tipp auf einen erledigten Schritt → „Datum ändern"
  oder „Zurücknehmen" (`HaltenSchalter.datumAendern`). Setzen bleibt
  geschützt (Gedrückthalten).
- **Weitergeben** (`WeitergebenView`, „Einreichen"): Teilen-Blatt (PDF),
  Anleitung „aus der Ziel-App holen" mit dem Ordnerpfad — die Beihilfe NRW
  App hat „PDF-Belege hochladen" —, Seiten als Fotos sichern
  (`NSPhotoLibraryAddUsageDescription`, nur Hinzufügen), Ausdruck, und die
  Häkchen „eingereicht". Eine App kann einer anderen nichts direkt
  hineinlegen. Beide Apps des Nutzers (Beihilfe NRW: „Einreichen |
  Sammeln", DBK: „Einreichen | Parken") haben „PDF-Beleg/PDF-Datei
  hochladen" — vom Nutzer mit Bildschirmfotos gezeigt, 12/2026.
- **Krankenkasse je Person** gab es seit 1.0.0 im Editor, aber
  unauffällig; jetzt als „Krankenkasse" beschriftet, in der Personenliste
  der Einstellungen gezeigt, und die Personenwahl hat „Bearbeiten" im
  Kontextmenü.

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
  beiden, bis sie auf einem abgeschaltet werden.
- **Sperren erst im HINTERGRUND, nicht bei „inaktiv"** — die Face-ID-Abfrage
  selbst macht die App kurz inaktiv; sonst sperrte sie sich beim Entsperren.
  Bei „inaktiv" deckt nur der Sichtschutz ab (App-Umschalter).
- **Face ID fragt von selbst** (1.0.4, Ansage des Nutzers: „nicht erst auf
  Entsperren tippen"). Falle bis 1.0.3: Die Sperre setzt im Hintergrund ein,
  `StartView` erscheint also, während die App HINTEN ist — die Abfrage aus
  `.task` scheiterte dort (`LAError.notInteractive`), und es blieb nur der
  Knopf. Jetzt fragt `StartView` bei jedem Wechsel nach `.active`, einmal je
  Vordergrund-Runde (`automatischGefragt`, zurückgesetzt bei `.background`
  — die Abfrage selbst macht die App kurz inaktiv/aktiv, sonst fragte sie
  nach „Abbrechen" endlos neu). `Sperre.Ergebnis.nichtJetzt` (notInteractive,
  systemCancel, appCancel) wird still wiederholt, `.abgebrochen` zeigt den
  Knopf. Beim Kaltstart läuft Face ID parallel zum Auftakt; weiter geht es
  erst, wenn beides fertig ist.
- **Beim Start wird immer nach der Person gefragt** (Ansage des Nutzers).
  Nach einer Rückkehr aus dem Hintergrund nicht — dann geht es dort weiter,
  wo man war.

## Einrichtung in Xcode (einmalig, vom Nutzer)

- Signing & Capabilities → iCloud → „iCloud Documents" an, Container
  `iCloud.de.familie.belegmappe` anhaken bzw. mit „+" anlegen. **Ein grüner
  Bau in GitHub Actions beweist nicht, dass sich die App signieren lässt.**

## Nicht gemessen (1.0.0–1.0.2)

Gebaut ohne Gerät. Gemessen sind die Leserregeln (49 Prüfungen an
nachgebauten Rechnungen). Nicht gesehen: wie die Erkennung an ECHTEN
Rechnungen trifft, wie Apple Intelligence antwortet, ob der iCloud-Abgleich
zwischen zwei Geräten rund läuft, wie der Auftakt auf einem Gerät wirkt und
ob die Banking-Apps des Nutzers den GiroCode lesen. Die Tabelle ist mit
openpyxl und LibreOffice geprüft, NICHT in Numbers oder Excel geöffnet.
1.0.2: nicht gesehen, wie echte Rezepte und Kassenbons erkannt werden,
wie `Druckwerk` auf einem echten Drucker aussieht (Ränder, Originalgröße),
ob `print(to:)` mit dem gemerkten Drucker ohne Dialog druckt, und ob die
Beihilfe NRW App bzw. die DBK-App im Teilen-Blatt erscheinen.
**Nicht als erledigt
darstellen.**
