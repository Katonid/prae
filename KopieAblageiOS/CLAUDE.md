# Projekt Kopie & Ablage (Belege scannen, in Originalgröße drucken, durchsuchbar ablegen)

> Die übergreifenden Regeln (PR-Rhythmus, iOS-Pflichten, Bau in GitHub
> Actions) stehen in der `CLAUDE.md` im Wurzelverzeichnis und gelten hier
> genauso.

- App-Code: `KopieAblageiOS/` (ein Target, iPhone + iPad, **iOS 26**,
  SwiftUI, keine Fremdbibliotheken). Projekt/Schema `KopieAblage`,
  Bundle-Id `de.familie.kopieablage` — nach dem ersten Signieren nicht
  mehr ändern.
- **Name:** „Kopie & Ablage" (vom Nutzer gewählt, 12/2026, aus den
  Vorschlägen Durchschlag, Kopierwerk, Kopie & Ablage, Abschrift).
  Homescreen über `INFOPLIST_KEY_CFBundleDisplayName`.
- **Versionierung:** Patch + Build je +1 bei jeder neuen Fassung
  (`MARKETING_VERSION` und `CURRENT_PROJECT_VERSION`, Debug und Release).
  Erste Fassung: 1.0.0 (1).
- Team `F4989GSTWS`, `INFOPLIST_KEY_ITSAppUsesNonExemptEncryption = NO`
  als Build-Einstellung, zusätzlich in `Config/Info.plist`.
- **Keine Entitlements, kein iCloud** (bewusst in 1.0.0): Die Ablage ist
  der Dokumentordner der App, in der Dateien-App sichtbar
  („Auf meinem iPhone › Kopie & Ablage", `UIFileSharingEnabled` +
  `LSSupportsOpeningDocumentsInPlace`). „In Dateien sichern …"
  (`fileExporter`) legt eine Kopie z. B. in iCloud Drive. Wer iCloud
  nachrüstet: erst die Lehre aus `UrlaubstagebuchiOS/CLAUDE.md`
  (1.0.44/1.0.45) lesen — ein grüner Bau beweist nicht, dass sich die App
  signieren lässt.

## Zweck (Ansage des Nutzers, 12/2026)

Belege scannen und meist sofort drucken — wie in der Belegmappe: Ecken
erkennen, auslösen, gerade ziehen, Bild verbessern (einstellbar).
Gedruckt wird möglichst in **Originalgröße**; vor dem Druck zeigt die App
das Blatt und lässt **Größe und Lage** der Seite anpassen. Danach, als
zweiter Schritt, die Wahl, ob abgelegt wird — dann **OCR** und ein PDF,
in dem der Text als Text vorliegt (markierbar, durchsuchbar), nicht nur
als Bild.

## Ablauf

Start → „Scannen" (`VNDocumentCameraViewController`: Ecken, Auslösen,
Entzerren macht Apples Scanner) oder „Aus Fotos" (`Bildwerk.entzerrt`,
`VNDetectDocumentSegmentationRequest` + `CIPerspectiveCorrection`) →
`BearbeitenView` (Druckvorschau) → Drucken → Frage „Als Dokument
ablegen?" (abschaltbar) → `AblegenView` (Name, OCR, PDF) → Ablage.
„Ablegen" geht auch ohne Drucken (Knopf oben).

## Fotos, Senden an die App, Text drucken (Ansage des Nutzers, 12/2026, noch vor dem ersten PR)

- **Fotos:** `Fotoleser.eingang` sucht ein Blatt (`Bildwerk.blatt(in:)`
  liefert `nil`, wenn keins da ist). Mit Blatt: gerade gezogen, das ganze
  Foto bleibt als `andereFassung` („Ganzes Foto zeigen" / „Blatt gerade
  ziehen" im Reiter „Bild"). Ohne Blatt: `foto = true` → Stil „Original",
  keine Schärfe (der Dokumentfilter machte den Himmel weiß), Größe wie ein
  Abzug 10 × 15. Fotoformate 9 × 13, 10 × 15, 13 × 18 nur im Menü
  (`Papierformat.istFoto`) — die Schätzung schlägt sie NIE vor (13 × 18
  sieht aus wie A4, 4 : 3 wie Letter).
- **Senden an die App:** `CFBundleDocumentTypes` (public.image,
  com.adobe.pdf, public.plain-text, „Alternate") in `Config/Info.plist`,
  angenommen in `StartView.onOpenURL` → `Eingangsleser` (liest sofort,
  Sicherheitszugriff, löscht `Inbox`-Kopien). PDF-Seiten kommen als Bild
  mit ihrer **echten Größe aus der Datei** (`groesseMM`, keine Schätzung,
  `Papierformat.passend` auf 2 mm). Text geht in den Textdruck; ist gerade
  eine Vorschau offen, wartet er, bis sie zu ist (`textDanach`).
  Keine Teilen-Erweiterung (eigenes Ziel + App Group = Entitlements).
  **Nicht gesehen:** ob die App im Teilen-Blatt der FOTOS-App erscheint —
  dort zeigt iOS meist nur Apps mit Teilen-Erweiterung. Sicher geht
  „Aus Fotos" in der App; aus Dateien/Mail/Safari sollte das Teilen gehen.
- **Text drucken** (`TextDruckView`, Ansage des Nutzers: „KI-generierten
  Text einfach und formlos zu Papier bringen, Schriftart und Größe
  ändern, Text hinzufügen"): Einsetzen (`PasteButton` — keine Rückfrage
  von iOS), Überschrift, `TextEditor`; Schrift (`Schriftwahl`: neun auf
  jedem Gerät vorhandene), Größe 8–24 pt, Zeilenabstand, Blocksatz, Rand,
  Papier, Datum, Seitenzahlen; Vorschau der echten Seiten; Drucken,
  Ablegen, Teilen. Der Entwurf bleibt in `@AppStorage("textEntwurf")`.
  `Model/Textsatz.swift` (reine Foundation, mit Tests) zerlegt Markdown,
  wie KI-Chats es schreiben: Überschriften, Aufzählungen (Ebenen,
  nummeriert, Aufgaben ☐/☑), Zitat, Code, Trennlinie, `**fett**`,
  `*kursiv*`, `` `code` ``, Links → Text. Nachsichtig: „5 * 3",
  „Fußnote*", „**unvollständig" bleiben wörtlich. Abschaltbar
  („Markdown umsetzen"). `Dienste/Textdruck.swift` setzt daraus
  `NSAttributedString`; den Umbruch macht `UISimpleTextPrintFormatter`
  in einem `UIPrintPageRenderer` (`paperRect`/`printableRect` per KVC,
  weil es ohne Drucker kein Papier gibt), gerendert als PDF mit echtem
  Text; Seitenzahl im unteren Rand, nicht an der Papierkante. Gedruckt
  wird das PDF über `Druckwerk` 1 : 1 — Ränder wie in der Vorschau.

## Aufbau

- `Model/Format.swift` — `Papierformat` (A4, A5, A6, Letter, Bon 80/58 mm,
  eigene Größe) und **`Formatschaetzung`** (reine Foundation, mit Tests):
  1. Höhe > 1,8 × Breite → Kassenbon; 58 mm, wenn die Schrift dafür spricht.
  2. Formate, deren Seitenverhältnis bis auf 6 % passt (hoch und quer).
  3. Unter diesen entscheidet die **Schrifthöhe**: Fließtext 9–11 pt ist
     als erkannte Zeile rund 4 mm hoch (`zeilenhoeheMM`, Bon 3 mm) — aus
     der mittleren Zeilenhöhe folgt die Blatthöhe. A4/A5/A6 haben dasselbe
     Seitenverhältnis und liegen um √2 auseinander; damit lassen sie sich
     überhaupt unterscheiden (die Belegmappe kann das nicht und fragt).
     „Sicher" erst unter 12 % Abstand, sonst „bitte prüfen" (orange).
  4. Unter vier Textzeilen: hochkant A4, quer A6.
  5. Kein Normformat: eigene Größe aus der Schrift, höchstens A4-breit.
  Der Scan wird NIE verzerrt — er wird so groß, dass er ins Format passt.
  **Die 4 mm sind geschätzt, nicht gemessen** (siehe unten).
- `Model/Seitenlage.swift` — `Bogen` (A4, A5, Letter), `Lage` (mm, oben
  links) und die Rechnerei der Vorschau (reine Foundation, mit Tests):
  Anfang in Originalgröße mittig (größer als das Blatt → eingepasst),
  Einpassen in den Druckrand (4 mm), Skalieren um die Mitte, Verschieben
  mit Haltebereich (12 mm bleiben immer auf dem Papier), Einrasten an
  Mitte/Kante/Druckrand (2,5 mm), „angeschnitten"-Warnung, Maßstab in %.
- `Model/Bildeinstellung.swift` — `Bildstil` (Automatisch =
  `CIDocumentEnhancer`, Farbe, Graustufen, Schwarzweiß, Original) plus
  Helligkeit, Kontrast, Schärfe. Liest sich **nachsichtig** (`init(from:)`
  mit Vorgaben) — ein neues Feld darf den gemerkten Standard nicht
  unlesbar machen.
- `Model/Textwerkzeuge.swift` — `Textzeile` (Vision-Koordinaten: relativ,
  von UNTEN links), Wörter trennen, **Namensvorschlag** (größte Zeile im
  oberen Teil; übergeht Ziffernzeilen, Anschriften mit PLZ, Tel./Fax/
  USt-Id/IBAN — als WORTANFANG, Lehre aus dem ersten Testlauf: „ust" als
  Teilwort warf „MUSTERSTADT" hinaus), Dateiname „2026-12-18 Name",
  freier Name „(2)".
- `Model/Sitzung.swift` — `Scanseite` (@Observable: Original ≤ 3000 px,
  Kleinbild 1400 px für die Regler, Anzeige, Einstellung, Originalgröße
  in mm, Format, Lage, Schnelltext) und `Sitzung`; `Einstellungen`
  (UserDefaults, je Gerät: Standard-Bild als JSON, Bogen).
- `Dienste/Bildwerk.swift` — aus der Belegmappe, erweitert.
- `Dienste/Texterkennung.swift` — Vision; `genau: false` (schnell) gleich
  nach dem Scan für die Größenschätzung und den Namen, `genau: true` beim
  Ablegen mit **Wortrahmen** (`boundingBox(for:)`). Sprachen nur setzen,
  wenn die Stufe sie kann (sonst scheitert die Anfrage). Gelesen wird am
  UNGEFILTERTEN Bild.
- `Dienste/PDFBau.swift` — **durchsuchbares PDF**: Bild als JPEG, darüber
  jedes Wort als unsichtbarer Text (`setTextDrawingMode(.invisible)`,
  CoreText, waagerecht auf die Wortbreite gestaucht, Leerzeichen hinter
  jedem Wort für sauberes Kopieren). Seitengröße = **Originalgröße** der
  Seite (nicht der Druckmaßstab) — ein abgelegter Bon druckt später
  wieder 80 mm breit.
- `Dienste/Druckwerk.swift` — Bögen bauen (jede Seite an ihrer `Lage`,
  ein Bogen je gescannter Seite), abgelegte PDFs mittig in ihrer Größe,
  Druck über `Bogenrenderer` im **Maßstab 1 : 1** (Lehre Belegmappe 1.0.5:
  als `printingItem` verkleinert iOS auf den bedruckbaren Bereich),
  `Papierwahl` wählt das Papier des Bogens, farbig/schwarz-weiß
  (`outputType`). Immer MIT Druckdialog (Exemplare, Drucker).
- `Dienste/Ablage.swift` — PDFs im Dokumentordner, Suche in Name UND
  erkanntem Text (`PDFDocument.string`, im Hintergrund gelesen), Fundstelle.
- Views: `StartView` (Aktionskarte, Ablage, Suche), `Scanner`
  (Dokumentscanner, Fotoleser), `BearbeitenView` (Vorschau, Seitenleiste,
  Reiter „Größe & Lage" / „Bild"; auf breiten Schirmen nebeneinander),
  `Bogenvorschau` (Ziehen, zwei Finger, Doppeltipp, Maßzeile mit %),
  `AblegenView`, `DokumentView` (PDFKit, Treffer gelb), `EinstellungenView`.

## Tests ohne iPhone

`sh KopieAblageiOS/Tests/pruefen.sh` übersetzt Format, Seitenlage,
Bildeinstellung, Textwerkzeuge und Textsatz mit `Tests/ModellTest.swift` als
Hauptprogramm (98 Prüfungen, mit Textsatz). Läuft mit jedem Swift-Compiler, auch unter
Linux (`SWIFTC=/pfad/zu/swiftc`). **Wer eine Regel ändert, lässt die Tests
laufen.**

## Nicht gemessen (1.0.0)

Gebaut ohne Gerät. Nicht gesehen: ob die **4 mm Zeilenhöhe** an echten
Belegen trifft (Vision-Rahmen können größer oder kleiner ausfallen — dann
`zeilenhoeheMM` an echten Scans nachstellen und hier vermerken), wie gut
`CIDocumentEnhancer` aussieht, ob die unsichtbare Textebene in Vorschau,
Dateien und Acrobat genau über den Wörtern liegt, und ob ein echter
Drucker 1 : 1 druckt; beim Textdruck nicht gesehen, ob der Umbruch per
KVC-Papier genau der Vorschau entspricht. **Nicht als erledigt darstellen.**
