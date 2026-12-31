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
  Erste Fassung: 1.0.0 (1); iCloud und neue Gestaltung: 1.0.1 (2);
  Ecken nachträglich anpassen: 1.0.2 (3); Messkamera + Originalfotos:
  1.0.3 (4); Teilen über eine Kopie: 1.0.4 (5);
  Seitenübersicht: 1.0.5 (6); Ordner: 1.0.6 (7); Schärfe, Kanten,
  große Seitenübersicht, Teilen neu: 1.0.7 (8); Datum aus dem
  Dokument + Fragesuche (KI), Bildschirm bleibt beim Scannen an,
  Umbenennen per langem Druck: 1.0.8 (9); Mac-Fassung (Catalyst):
  1.0.9 (10); geteilte Ordner: 1.0.10 (11);
  Einladen statt Kopie: 1.0.11 (12).
- Team `F4989GSTWS`, `INFOPLIST_KEY_ITSAppUsesNonExemptEncryption = NO`
  als Build-Einstellung, zusätzlich in `Config/Info.plist`.
- **iCloud seit 1.0.1** (Ansage des Nutzers, 12/2026: „iCloud-Abgleich ist
  mir bei allen Apps wichtig", Dokumente in einem iCloud-Ordner).
  `Config/KopieAblage.entitlements` trägt GENAU die drei Rechte der
  Belegmappe: `icloud-container-identifiers`, `icloud-services =
  CloudDocuments`, `ubiquity-container-identifiers`, Container
  `iCloud.de.familie.kopieablage`. **Kein** Schlüssel-Wert-Speicher (KVS),
  keine App Group, kein CloudKit — nur Rechte, die die App-Id nachweislich
  trägt (Lehre `UrlaubstagebuchiOS/CLAUDE.md` 1.0.44/1.0.45). Einmalig in
  Xcode: Ziel → Signing & Capabilities → iCloud → „iCloud Documents" und
  den Container anhaken/anlegen. **Ob das Signieren klappt, ist nicht
  geprüft** (Bau läuft mit `CODE_SIGNING_ALLOWED=NO`).
  `NSUbiquitousContainers` in `Config/Info.plist` (öffentlich, Name
  „Kopie & Ablage") macht den Ordner in iCloud Drive sichtbar.

## iCloud (1.0.1)

- **Dokumente:** `Ablage` sucht den Behälter im Hintergrund
  (`url(forUbiquityContainerIdentifier:)` blockiert). Gefunden →
  `Documents/` im Behälter = „iCloud Drive › Kopie & Ablage". Lokale PDFs
  aus 1.0.0 zieht `umziehen` per `setUbiquitous` hinüber (Namenskonflikt →
  „(2)"). Nicht gefunden → `ort = .geraet(grund:)`, alles bleibt im
  lokalen Dokumentordner; die Einstellungen sagen warum.
- `NSMetadataQuery` (UbiquitousDocumentsScope, `*.pdf`) meldet fremde
  Änderungen; neu geladen wird 500 ms verzögert. Noch nicht geladene
  Dateien liegen als `.Name.pdf.icloud` da → `Ablagedokument.geladen =
  false`, Download wird angestoßen; `DokumentView` wartet über
  `bereitstellen` (höchstens eine Minute). **Jede Stelle, die eine Datei
  öffnet, prüft `geladen`.**
- Schreiben, Löschen, Umbenennen über `NSFileCoordinator`.
- **Einstellungen** (`Einstellungsabgleich`): ohne KVS-Recht reisen sie
  als Plist `Daten/einstellungen.plist` im Behälter (außerhalb von
  `Documents`, also unsichtbar). Abgeglichen werden die Schlüssel in
  `Einstellungsabgleich.schluessel` (farbig, bogen, nachDruckFragen,
  datumVoran, standardBild, textGestaltung, textEntwurf). Neuer Stand
  gewinnt (`_geaendert`); geschrieben 1,5 s verzögert und nur bei echter
  Änderung, damit es kein Pingpong gibt. Ein neuer abzugleichender
  `@AppStorage`-Schlüssel gehört in diese Liste.

## Gestaltung (1.0.1)

Ansage des Nutzers: „Der Wow-Effekt hat sich noch nicht eingestellt."
`Views/Gestaltung.swift` hält die Bausteine: `Farbe` (Tinte/Nacht/Blau,
Bernstein als Gegenfarbe), `Buehne` (langsam fließender `MeshGradient`
hinter dem Kopf der Startseite), `Markenzeichen` (Original + Kopie fallen
in die Bernstein-Schublade — dasselbe Bild wie das App-Symbol),
`Papierblatt` (Vorschauen als Blatt mit Schatten, Stapel bei mehreren
Seiten), `Scanstrahl` (läuft über die Seite, solange gelesen/geschätzt
wird), `Funkenregen` (nach dem Ablegen, mit Erfolgs-Haptik), `Kachel`
(Glaskachel mit `.glassEffect`). Startseite: Bühne mit Gruß, Markenzeichen
und drei Kacheln, darunter die Ablage als Raster aus Blättern nach
Monaten (umschaltbar auf Liste, `@AppStorage("ablageAlsListe")`, wird
bewusst NICHT abgeglichen — iPad und iPhone dürfen verschieden sein).

## Ecken nachträglich anpassen (1.0.2)

Ansage des Nutzers, 12/2026: „Momente, in denen es sinnvoll ist,
nachträglich die Ecken eines Dokumentes noch einmal gerade ziehen zu
lassen — einen Scan im Nachhinein noch bearbeiten."

- `Model/Viereck.swift` (reine Foundation, mit Tests): vier Ecken
  relativ, Ursprung OBEN links (Vision zählt von unten — Umrechnung im
  `init(visionObenLinks:…)`). `mitEcke` hält die Ecke im Bild und lehnt
  verdrehte/winzige Vierecke ab, `zielgroesse` (Pixel nach dem
  Geradeziehen), `gedreht` (passend zu `Bildwerk.gedreht`, 90° rechts).
- `Scanseite` merkt sich das UNGESCHNITTENE Ausgangsbild `quelle` und
  `ecken`. Gerade gezogen wird **immer aus `quelle`**, nie aus dem schon
  beschnittenen `original` — sonst ginge mit jedem Versuch Rand verloren.
  Beim Scanner ist `quelle` Apples Ergebnis (das Rohfoto gibt
  `VNDocumentCameraViewController` nicht heraus) — man kann dort also
  nachschneiden und nachentzerren, aber keinen Rand zurückholen, den
  Apples Scanner schon weggeschnitten hat. Bei Fotos ist es das ganze Foto.
  Drehen dreht `quelle` und `ecken` mit.
- Bekannte Größe (PDF-Seite, `quelleMM`) wird beim Beschneiden ANTEILIG
  übernommen (mm je Pixel der Quelle), nicht neu geschätzt.
- `Bildwerk.ecken(in:)`: erst `VNDetectDocumentSegmentationRequest`, dann
  `VNDetectRectanglesRequest`; `geradeGezogen(_:ecken:)` mit
  `CIPerspectiveCorrection` (CoreImage zählt von unten, in Pixeln).
- `Views/EckenView.swift`: Vollbild, dunkel, vier Griffe (Trefferfläche
  56 pt, Ziehen relativ zum Gestenanfang), außen abgedunkelt, **Lupe**
  (3×) in der dem Finger gegenüberliegenden oberen Ecke; Erkennen,
  Ganzes Bild, Zurück. „Übernehmen" schließt sofort, Geradeziehen und
  Schätzung laufen weiter (Scanstrahl in der Vorschau). Erreichbar über
  den Glasknopf „Ecken" oben rechts in der Vorschau, den Reiter „Bild"
  und das Kontextmenü der Seitenleiste.
- **Abgelegte Dokumente:** `DokumentView` → „Seiten nachbearbeiten": die
  PDF-Seiten als Bild in echter Größe (`Eingangsleser.pdfSeiten`), Stil
  „Original" (`Eingangsbild.einstellung` — sonst doppelt gefiltert), in
  die Druckvorschau. Beim Ablegen „„Name“ ersetzen" (vorgewählt):
  `Ablage.ersetzen` schreibt koordiniert in DIESELBE Datei (in iCloud
  bleibt es dasselbe Dokument), neuer Name danach per `umbenennen`. Die
  Texterkennung läuft neu. Ohne Haken entsteht ein neues Dokument.

## Messkamera und Originalfotos (1.0.3)

Ansage des Nutzers, 12/2026: „Ich möchte, dass die Größe standardmäßig
bestimmt wird und ich es nicht extra anstoßen muss … Ich muss [Apples
Scanner] nicht verwenden. Mir ist nur wichtig, dass ich eine Funktion
habe, die zuverlässig die Ecken gerade zieht." Vorher wollte er Scans
„im Nachhinein komplett bearbeiten" können, Originalfotos aber NICHT in
der Mediathek („nur in der App").

- **Warum eine eigene Kamera:** `VNDocumentCameraViewController` gibt
  das Rohfoto nie heraus und lässt sich nicht erweitern — weder messen
  noch den abgeschnittenen Rand zurückholen. Der vom Nutzer
  vorgeschlagene Zweischritt (erst messen, dann Apples Scanner) wurde
  verworfen: jedes Blatt zweimal aufnehmen, Zuordnung bei mehreren Seiten.
- `Dienste/Messkamera.swift` (@Observable, eine `ARView` von RealityKit
  ohne Inhalte, `automaticallyConfigureSession: false`): Takt rund 9 Hz
  über `session.currentFrame` (KEIN Delegate — vermeidet Ärger mit der
  Isolation). Je Takt `VNDetectDocumentSegmentationRequest` am
  Kamerapuffer (Orientierung `.up` = Sensor), Ecken → Raycast
  (`frame.raycastQuery(from:allowing: .estimatedPlane)`, normierte
  Bildkoordinaten, oben links) → `Vermessung.kanten` → `Messreihe`.
  Ausgelöst wird automatisch, wenn die Ecken 0,7 s auf 1,5 % ruhig liegen
  UND die Messung ruhig ist — oder nach 3,5 s ohne Messung (dann wird die
  Größe wie bisher geschätzt). Dasselbe Blatt wird nicht zweimal
  aufgenommen (Viereck wie bei der letzten Aufnahme → gesperrt, bis das
  Blatt weg oder deutlich anders ist).
- Aufnahme über `captureHighResolutionFrame` (Videoformat
  `recommendedVideoFormatForHighResolutionFrameCapturing`), Fallback das
  Videobild. Puffer → `CIImage.oriented(...)` (Hochformat = `.right`) →
  ≤ 3000 px. Ecken am großen Bild neu gesucht; weichen sie über 10 % vom
  Live-Bild ab (anderes Rechteck im Hintergrund), gilt das Live-Bild
  (`Messkamera.aufrecht` dreht die Sensor-Ecken mit `Viereck.gedreht`).
  Breite/Höhe: die längere gemessene Kante dahin, wo das gerade gezogene
  Bild länger ist (`Vermessung.ausgerichtet`).
- `Model/Vermessung.swift` (reine Foundation, mit Tests): Kanten in mm;
  zählt nur, wenn gegenüberliegende Kanten, Diagonalen und Pythagoras auf
  8 % stimmen (sonst lag eine Ecke auf der Hand/am Tischrand), 20–600 mm.
  `Messreihe`: Median der letzten 15, Ergebnis erst ab 5 Werten mit
  höchstens 4 % Spannweite. `Formatschaetzung.gemessen`: rastet auf ein
  Format, wenn kurze UND lange Seite auf 3 % bzw. 5 mm passen (hier auch
  Fotoformate — gemessen sind sie von A4 klar zu unterscheiden); Bon:
  nur die Breite rastet.
- `Scanseite`: `mmJePx` (statt der Größe der ganzen Quelle) — gilt für
  gemessene UND PDF-Seiten; neue Ecken → Größe anteilig. `Groessenherkunft`
  (pdf, gemessen, abgelegt) bestimmt den Grund in der Vorschau. Auch mit
  fester Größe wird der Text schnell gelesen (Namensvorschlag).
- `ScanAnsicht` wählt: `@AppStorage("scanner")` = `messkamera` (Vorgabe)
  oder `apple`; ohne ARKit immer Apple. Bewusst NICHT abgeglichen (iPad
  ohne LiDAR, iPhone mit).
- **Originalfotos** (`Dienste/Originale.swift`): beim Ablegen
  `Daten/Originale/<Kennung>/seite-NN.jpg` + `angaben.json` (Ecken,
  Bildeinstellung, Größe) — im iCloud-Behälter außerhalb von `Documents`,
  also unsichtbar und NICHT in der Mediathek. Die Kennung steht als
  PDF-Stichwort `kopieablage:<Kennung>` (übersteht Umbenennen). Ersetzen
  behält die Kennung; Löschen des PDFs löscht die Originale.
  „Seiten nachbearbeiten" nimmt die Originale (holt sie aus iCloud,
  höchstens 30 s), sonst wie in 1.0.2 die PDF-Seiten. Ohne iCloud liegen
  sie unter Application Support; sie ziehen NICHT nach, wenn iCloud
  später dazukommt (dann wird aus dem PDF nachbearbeitet).

## Teilen (Lehre 1.0.7 — ersetzt 1.0.4)

Bildschirmfoto des Nutzers (iPad, 1.0.6): Auch mit `TeilbaresPDF`
(`Transferable` + `FileRepresentation`) zeigte `ShareLink` nur die
Kopfzeile (Symbol + Name) und KEINE Apps. SwiftUI legt die Datei erst an,
wenn das Blatt schon offen ist; auf dem iPad bleibt die Auswahl dann leer.
Seit 1.0.7: `Dienste/Teilen.swift` — erst koordiniert kopieren (tmp/Teilen/
<UUID>/Name.pdf), DANN `UIActivityViewController` mit der fertigen
Datei-URL, vom obersten ViewController aus, Popover am Teilen-Knopf
(`.obenRechts`) oder mittig. **Kein `ShareLink` für Dateien mehr.**

## Teilen (Lehre 1.0.4, überholt)

Bildschirmfoto des Nutzers (iPad, 1.0.3): Das Teilen-Symbol öffnete nur
die Kopfzeile „Kopie senden" (Zusammenarbeiten-Wahl), aber **keine Apps**.
Ursache: `ShareLink(item: url)` mit der URL einer Datei in iCloud Drive —
iOS behandelt sie als gemeinsam bearbeitbar. Seit 1.0.4 teilt jede Stelle
`TeilbaresPDF` (`Dienste/TeilbaresPDF.swift`): `FileRepresentation`, die
beim Teilen koordiniert eine Kopie in `tmp/Teilen/<UUID>/Name.pdf`
anlegt. **Nie wieder eine Ablage-URL direkt an `ShareLink` geben.**
(Der Textdruck teilte schon immer eine eigene Datei in `tmp`.)

## Seitenübersicht (1.0.5)

Ansage des Nutzers, 12/2026: „eine Ansicht, in der ich die Reihenfolge
der Seiten ändern, einzelne Seiten löschen und weitere Scans zu einer
Datei hinzufügen kann."

- `Views/SeitenView.swift` (Sheet über `BearbeitenView`): Raster aus
  `Papierblatt`-Karten mit Nummer und Größe; **Ziehen** (lange drücken)
  sortiert um — `onDrag` + `DropDelegate` `Umsortieren`, das schon beim
  Überfahren (`dropEntered`) verschiebt (`Sitzung.bewegen(_:an:)`), damit
  man die neue Reihenfolge vor dem Loslassen sieht. Je Karte ein Menü:
  Nach vorn/hinten, An den Anfang/Ans Ende, Ecken anpassen, Drehen,
  Löschen (mit Rückfrage). Letzte Karte: Scannen (`ScanAnsicht`) und Aus
  Fotos. Antippen zeigt die Seite in der Vorschau.
- Rückgabe an `BearbeitenView` über `SeitenView.Ergebnis`, ausgeführt im
  `onDismiss` des Sheets (`nachUebersicht`) — ein Vollbild (Ecken) oder
  das Ablegen-Sheet darf erst NACH dem Schließen aufgehen.
- Erreichbar: Knopf „Seiten" links in der Seitenleiste der Vorschau und
  in der Dokumentansicht unter „Mehr" → „Seiten ordnen, löschen,
  hinzufügen" (`BearbeitenView(seitenZuerst: true)`, öffnet die Übersicht
  gleich). Bei einem abgelegten Dokument steht oben „Sichern" → Ablegen
  mit vorgewähltem Ersetzen (Originalfotos + neue Texterkennung).

## Ordner (1.0.6)

Ansage des Nutzers, 12/2026: „eine Möglichkeit, die eingescannten Belege
zu sortieren … innerhalb der App eine Ordnerstruktur anlegen … du kannst
mir gegebenenfalls noch etwas Besseres mitteilen." Entscheidung: **echte
Ordner** im Dateisystem (in iCloud Drive/Dateien/Finder genauso sichtbar)
plus ein **gelernter Ordnervorschlag** beim Ablegen. Schlagwörter (Tags)
bewusst nicht — außerhalb der App unsichtbar; wäre eine spätere Ergänzung.

- `Model/Ordnung.swift` (reine Foundation, mit Tests): `Ordnerpfad` —
  Ordner als Pfad relativ zur Ablage, `""` = oberste Ebene ("Steuer/2026");
  `liegt(_:in:)` vergleicht ganze Teile („Steuerberater" liegt nicht in
  „Steuer"); `bereinigt` (kein `/`, `:`, kein Punkt vorn).
- **`Ordnervorschlag`**: Wörter ab 4 Buchstaben ohne Allerweltswörter
  (`stopp`). Gewichtet wird nach der Zahl der ORDNER, in denen ein Wort
  steht (1 ÷ Ordnerzahl; in mehr als einem Drittel der Ordner → 0) —
  **nicht** nach der Zahl der Dokumente. Lehre aus dem ersten Testlauf:
  Nach Dokumenten gewichtet, schwächt ein Absender mit vielen Belegen
  im selben Ordner sich selbst, obwohl er das beste Zeichen ist. Je Ordner
  zählt das ähnlichste Dokument; vorgeschlagen ab 2,0 Punkten und 1,4 ×
  Vorsprung vor dem zweiten Ordner, sonst nichts (lieber kein Vorschlag
  als ein falscher). Die Wurzel wird nie vorgeschlagen. Gelernt wird aus
  `Ablage.texte` (Name + erkannter Text) — nichts wird extra gespeichert.
- `Ablage`: `Ablagedokument.ordner`; `neuLaden` geht rekursiv durch
  (`durchsuchen`, versteckte Ordner aus, Platzhalter `.Name.pdf.icloud`
  an); `ordnerListe` (auch leere Ordner — die iCloud-Abfrage meldet dafür
  auch `public.folder`). `namen(in:)` je Ordner, Dokumente UND
  Unterordner (teilen sich im Dateisystem die Namen). `umbenennen` bleibt
  im eigenen Ordner (vorher baute es das Ziel an der Wurzel — mit Ordnern
  wäre das ein Verschieben gewesen). `verschieben`, `ordnerAnlegen`,
  `ordnerUmbenennen`, `ordnerVerschieben`, **`ordnerAufloesen`**: der
  Inhalt kommt eine Ebene höher, gelöscht wird nie ein Dokument (noch
  nicht geladene werden erst geholt). Alles koordiniert; `bewegen` hängt
  die gelesenen Texte mit um. Ohne iCloud angelegte Ordner ziehen beim
  Umzug ganz mit.
- `Views/OrdnerAnsicht.swift`: `AblageInhalt` (Startseite und jeder
  Ordner): Mappen (`OrdnerKarte`) oben, Dokumente nach Monaten darunter;
  ein Dokument auf eine Mappe **ziehen** legt es hinein (`draggable` mit
  der URL als Text, `dropDestination`); Kontextmenüs „Verschieben nach …",
  Umbenennen, Ordner auflösen. Die Suche geht über den Ordner und alle
  Unterordner und zeigt, wo ein Treffer liegt. `OrdnerView` = Ordner als
  Bildschirm (schließt sich, wenn der Ordner verschwindet). `OrdnerWahl`
  = Baum aller Ordner als Sheet, mit „Neuer Ordner" (auch per Wischen als
  Unterordner).
- `AblegenView`: Zeile „Ordner" mit Vorschlag (Marke „Vorschlag", Fußnote
  „wie andere Belege mit „finanzamt" …"); wird neu berechnet, solange die
  Texte der Ablage noch gelesen werden und man nicht selbst gewählt hat.
  Beim Ersetzen ausgeblendet (das Dokument bleibt, wo es ist).
  `DokumentView` → Mehr → „Verschieben nach …".
- Die Ansicht (Raster/Liste) gilt für alle Ordner gleich.

## Schärfe, Kanten, Seitenübersicht (1.0.7)

Rückmeldung des Nutzers, 12/2026 (Bildschirmfoto iPad): Scans könnten
schärfer sein (der Schärfe-Regler half), der Rahmen schießt oft über das
Blatt hinaus (Hintergrund bleibt stehen), die Miniaturen der
Seitenübersicht sind zu klein, um Seiten zu erkennen, und in der
Miniaturleiste möchte er per Ziehen umsortieren.

- **Schärfe:** Kamerabild bleibt ganz (bis 4200 px statt 3000;
  `Scanseite.quellkante`), Arbeitsbild 3400 px (`arbeitskante`, A4 ≈
  290 dpi). Die Vorschau zeigt nach 250 ms Ruhe dieselbe Einstellung auf
  `fein` (2400 px) — 1400 px wirkten auf dem großen iPad weich.
  Schärfe = `unsharpMask`, Radius wächst mit der Bildgröße (2,4 px bei
  3400), Stärke = Regler × 1,6 — Vorschau und Druck sehen gleich aus;
  `sharpenLuminance` wirkte in festen Bildpunkten und war im großen
  Druckbild kaum zu sehen. PDF-JPEG 0,86 (vorher 0,78), Originalfotos 0,9.
  Quelle und Original liegen als JPEG im Speicher (`Bildwerk.gepackt`) —
  sonst rund 100 MB je Seite. Hinweis: Ein Dokument OHNE Originalfotos
  („Größe wie abgelegt") wird aus dem PDF nachbearbeitet und ist schon
  einmal komprimiert — das wird nicht schärfer.
- **Kanten:** `Model/Kantenschliff.swift` (reine Foundation, mit Tests,
  `Graubild`): je Kante 48 Querprofile, 6 % nach innen, 2,5 % nach außen
  (für die Prüfung 10 px weiter gemessen); gesucht wird der Sprung hell →
  dunkel, dessen Außenseite dunkel BLEIBT (Textzeilen am Rand fallen so
  heraus; Lehre aus dem ersten Testlauf: ohne die 10 px Zusatzmessung
  blieb die Kante an einer dicken Textzeile hängen), der äußerste
  gewinnt; Gerade mit Ausreißer-Abwurf; Ecken aus den Schnittpunkten.
  Nicht gefunden (heller Tisch, Bildrand) → Kante bleibt. Eingebaut in
  `Bildwerk.ecken(in:)` (Fotos, Messkamera, „Erkennen") und für die
  Live-Ecken der Messkamera (`Bildwerk.verfeinert`). Graubild ≤ 1600 px.
- **Seitenübersicht** jetzt Vollbild; Kartenbreite 140–620 pt
  (`@AppStorage("seitenKachel")`, Lupe ±, zwei Finger). Antippen →
  `Grossansicht` (TabView zum Blättern, `ZoomBild` = UIScrollView mit
  Zoom und Doppeltipp, Pfeile rücken die Seite, Menü). Das Kontextmenü
  der Karten ist weg (langes Drücken = Ziehen); alles steht im •••-Menü.
- **Seitenleiste** der Vorschau: größere Miniaturen (66 pt), Ziehen
  sortiert um (`onDrag` + derselbe `Umsortieren`-Delegate).

## Datum aus dem Dokument (1.0.8)

Wunsch des Nutzers, 12/2026: „automatisch das Absendedatum eines
Dokumentes als Datum der Speicherung übernehmen."

- `Model/Belegdatum.swift` (reine Foundation, mit Tests): alle Daten im
  Text (26.11.2026, 6.1.26, 26. November 2026, 2026-11-26), je Datum
  Punkte — „Datum"/„…datum" in der Zeile +4, „Ort, den" +3, „den"/„vom"
  +1, weit oben auf Seite 1 bis +2, Folgeseiten −1; „ab", „bis", „seit",
  „fällig", „zahlbar", „gültig", „geboren", „…zeitraum", Frist, Termin,
  Liefer-/Leistungsdatum −5; Zukunft (> 1 Woche) und vor 1990 zählen
  nicht. Unter 0 Punkten kein Ergebnis. Beispiel aus dem Bildschirmfoto
  des Nutzers: Bescheid mit „ab 28.10.2026" — das ist NICHT das Datum.
- `Sitzung.belegdatum` aus dem Schnelltext aller Seiten. `AblegenView`:
  Datumswähler unter „Datum voranstellen", vorbelegt mit dem erkannten
  Datum („aus dem Dokument gelesen"), sonst heute; bleibt, sobald man
  selbst wählt. Beim Ersetzen nicht (der alte Name trägt sein Datum).
- `Ablage`: Steht ein Datum vorn im Dateinamen
  (`Textwerkzeuge.datumImNamen`), gilt es als Datum des Dokuments —
  Sortierung und Monatsgruppen folgen dem Datum des SCHREIBENS. Ältere,
  von Hand so benannte Dateien ordnen sich damit auch um. Die Liste zeigt
  deshalb keine Uhrzeit mehr.

## Fragesuche mit KI (1.0.8)

Wunsch des Nutzers, 12/2026: „eine Art KI-Suchfunktion … Finde alle
Dokumente, in denen es um Simons Krankenversicherung geht. Oder finde
alle Nachrichten vom Naturfreundeverein Witten."

- **Alles auf dem Gerät:** `Dienste/KISuche.swift` nutzt Apples
  Sprachmodell (`FoundationModels`, Apple Intelligence) — kein Text
  verlässt das Gerät, kein Schlüssel, kein Netz. 1) `plan`: Frage →
  Begriffsgruppen mit Synonymen (`@Generable KIPlan`, höchstens 4
  Gruppen); 2) `pruefen`: die besten 12 Treffer als kurze Ausschnitte
  (Name + 160 Zeichen Anfang + Fundstelle) → Nummern der passenden
  (`KIAuswahl`). Bestätigte stehen unter „Passt (von der KI geprüft)",
  abgelehnte rutschen nach „teilweise" — es verschwindet nichts.
- `Model/Fragesuche.swift` (reine Foundation, mit Tests): `Plan` =
  Gruppen von Alternativen; `bewerten` sucht in Name UND erkanntem Text
  (klein, ohne Akzente, ß → ss); genau = alle Gruppen, teilweise = einige.
  `planOhneKI` (ohne Apple Intelligence): Wörter ohne Füllwörter,
  „Simons" auch als „simon", Wörter ab 12 Zeichen auch als Wortanfang
  (60 %) — „Naturfreundeverein" findet so „NaturFreunde".
- `Views/KISucheView.swift` („Frag die Ablage"): Eingabe, Beispiele,
  „So hat die KI die Frage verstanden" (Gruppen sichtbar — man sieht,
  warum etwas gefunden wurde), Ergebnisse mit Fundstelle und Ordner.
  Erreichbar über das Funkel-Lupe-Symbol oben auf der Startseite und
  über ein Angebot unter der Suche, sobald dort drei Wörter stehen.
- Durchsucht werden nur Dokumente, deren Text schon gelesen ist
  (`Ablage.texte`); die Zahl der übrigen steht unter den Ergebnissen.

## Kleinigkeiten (1.0.8)

- Wunsch des Nutzers: Beim Scannen soll der Bildschirm nicht dunkel
  werden. `ScanAnsicht` schaltet `isIdleTimerDisabled` beim Erscheinen
  an und beim Verschwinden aus — jeder Weg zum Scannen (Start, Vorschau,
  Seitenübersicht) geht über `ScanAnsicht`; ein neuer Weg muss das auch.
- Wunsch des Nutzers: „Umbenennen … wenn ich in der Browseransicht lange
  auf den Dateinamen tippe." Das Kontextmenü der Dokumente in
  `AblageInhalt` (Raster UND Liste) hat „Umbenennen" ganz oben.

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
- `Dienste/Ablage.swift` — PDFs in iCloud Drive (sonst im Dokumentordner),
  Suche in Name UND erkanntem Text (`PDFDocument.string`, im Hintergrund
  gelesen), Fundstelle. `Dienste/Einstellungsabgleich.swift` — siehe iCloud.
- Views: `Gestaltung` (Bausteine, siehe oben), `StartView` (Bühne mit
  Kacheln, Ablage nach Monaten, Suche), `Scanner`
  (Dokumentscanner, Fotoleser), `BearbeitenView` (Vorschau, Seitenleiste,
  Reiter „Größe & Lage" / „Bild"; auf breiten Schirmen nebeneinander),
  `Bogenvorschau` (Ziehen, zwei Finger, Doppeltipp, Maßzeile mit %),
  `AblegenView`, `DokumentView` (PDFKit, Treffer gelb), `EinstellungenView`.

## Mac-Fassung (Mac Catalyst, 1.0.9)

Ansage des Nutzers, 12/2026: Apps sollen auch auf dem Mac laufen und nach
dem Bau von selbst auf den Mac mini kommen (Regel in der `CLAUDE.md` im
Wurzelverzeichnis).

- Braucht **macOS 26** — folgt aus dem Mindeststand iOS 26 (Glasflächen,
  `FoundationModels`). Ein Mac mini mit älterem macOS startet die App nicht.
- **Kein Scannen auf dem Mac:** ARKit gibt es dort nicht, `Messkamera` ist
  hinter `targetEnvironment(macCatalyst)` nur ein Platzhalter,
  `VNDocumentCameraViewController.isSupported` ist falsch. „Scannen" zeigt
  einen Hinweis. Eingang auf dem Mac: „Aus Fotos" und „Öffnen mit" im
  Finder.
- **`Eingangsleser` löscht auf dem Mac nichts.** Geöffnet wird dort das
  Original; die `Inbox`-Regel hätte Dateien des Nutzers aus einem Ordner
  dieses Namens gelöscht.
- Eigene Rechte-Datei `Config/KopieAblage-Mac.entitlements` (Sandkasten,
  gewählte Dateien, Drucken, dieselben drei iCloud-Rechte). Kein Netz,
  keine Kamera — die App braucht dort beides nicht.
- **Nicht gemessen:** Signieren mit iCloud auf dem Mac, Aussehen, Bedienung
  mit der Maus, ob der Druckdialog von macOS 1 : 1 druckt.

## Geteilte Ordner (1.0.10)

Wunsch des Nutzers, 12/2026: „Ordner innerhalb der App anlegen, die ich
mit anderen Personen teile, beziehungsweise diese Ordner mit mir teilen."

- **Geteilt wird über iCloud Drive selbst** (Ordnerfreigabe wie in der
  Dateien-App) — KEIN CloudKit/`CKShare`: das bräuchte ein Recht, das die
  App-Id nicht nachweislich trägt. Ein geteilter Ordner liegt im iCloud
  Drive des Teilenden bzw. Eingeladenen, NICHT im App-Behälter „Kopie &
  Ablage" (ob Unterordner eines App-Behälters teilbar sind, ist nicht
  sicher — deshalb dieser Weg).
- Die App **verbindet** solche Ordner: Dateiauswahl (`fileImporter`,
  `.folder`), Lesezeichen in `UserDefaults` (`geteilteOrdner`, JE GERÄT —
  Lesezeichen gelten nur dort; bewusst nicht abgeglichen),
  `startAccessingSecurityScopedResource` bleibt offen. Mac: Lesezeichen
  `.withSecurityScope` + Recht `com.apple.security.files.bookmarks.app-scope`
  (Sandkasten-Recht, keine Fähigkeit der App-Id). „Neuer geteilter
  Ordner": man wählt den ORT, die App legt den Ordner darin an und merkt
  sich den gewählten Ort + `unterpfad` — für einen selbst angelegten
  Unterordner gibt iOS kein eigenes Zugriffsrecht heraus.
- **Pfade:** `Ordnerpfad` — geteilte Ordner heißen ":Name" (`geteiltZeichen`;
  `bereinigt` lässt ":" in echten Namen nie stehen), `istGeteilt`,
  `istGeteilteWurzel`, `geteilteWurzel`; `name`/`anzeige` ohne Doppelpunkt.
  Damit funktionieren Ablegen, Verschieben (auch zwischen eigener Ablage
  und geteiltem Ordner), Unterordner, Suche, Fragesuche, Ordnervorschlag
  ohne Sonderwege. `Ablage.url(fuer:)` übersetzt; nicht verbundene →
  versteckter Ort, Schreiben wirft `nichtVerbunden` (`erreichbar`). Die
  Wurzel eines geteilten Ordners lässt sich in der App nicht umbenennen,
  verschieben, auflösen (`Ordnerfehler.geteilt`) — nur trennen. Die eigene
  Ablage (oder etwas darin/darum) lässt sich nicht verbinden (`inDerAblage`).
- **Abgleich:** Die iCloud-Abfrage sucht zusätzlich in
  `NSMetadataQueryAccessibleUbiquitousExternalDocumentsScope`; weil
  ungewiss ist, ob sie Änderungen anderer in fremden Ordnern meldet, lädt
  die Ablage alle 30 s neu, solange Ordner verbunden sind.
- **Anzeige:** Mappe mit `folder.fill.badge.person.crop`, Unterzeile aus
  `ubiquitousItemIsShared`/`…CurrentUserRole`/`…OwnerNameComponents`
  („von dir geteilt", „geteilt von Anna", „noch nicht geteilt").
  Ordner-Symbol der Startseite = Menü (Neuer Ordner, Neuer geteilter
  Ordner, Verbinden, Hilfe `TeilenHilfe`). Einladen: `Teilen.datei` mit der
  ORDNER-URL — iOS bietet dann „Zusammenarbeiten" an. Einstellungen →
  „Geteilte Ordner" zeigt auch unerreichbare Verbindungen zum Trennen.
- Originalfotos bleiben im eigenen Behälter; ein Dokument, das jemand
  anderes in den geteilten Ordner gelegt hat, wird aus dem PDF
  nachbearbeitet.

## Einladen statt Kopie (Lehre 1.0.11)

Rückmeldung des Nutzers zu 1.0.10: „Das Teilen scheint zu funktionieren,
aber das Annehmen nicht. Über WhatsApp kommt eine ZIP-Datei an … über
Nachrichten lässt sich der Anhang nicht speichern … AirDrop fehlgeschlagen."
Ursache: Das Teilen-Fenster steht bei einer iCloud-Drive-Ordner-URL oben
auf **„Kopie senden"** — dann geht der Ordner als Kopie (ZIP) hinaus, nicht
als Einladung. „Zusammenarbeiten" lässt sich über öffentliche Schnittstellen
NICHT vorwählen (ohne CloudKit). Seit 1.0.11:

- „Personen einladen" öffnet erst `Views/EinladenView.swift`: Schritte
  („Kopie senden" antippen → „Zusammenarbeiten", Freigabe, für WhatsApp
  „Link kopieren"), Hinweis „eine Einladung ist immer ein Link", Knopf
  „Teilen-Fenster öffnen" und „In der Dateien-App zeigen"
  (`shareddocuments://` des Elternordners; Mac: Finder), Schritte für die
  eingeladene Person.
- Ein Ordner „Auf meinem iPhone" ist nicht teilbar: „Neuer geteilter
  Ordner" lehnt einen Ort außerhalb von iCloud ab
  (`Ordnerfehler.nichtInICloud`, `isUbiquitousItem`); die Mappe sagt
  „nicht in iCloud – nicht teilbar", der Einladen-Knopf ist dann grau.
- Nicht gesehen: ob „Zusammenarbeiten" für Ordner in diesem Fenster
  überhaupt erscheint (in der Dateien-App gibt es das sicher) und ob
  `shareddocuments://` mit einem iCloud-Drive-Pfad den richtigen Ordner
  öffnet.

## Tests ohne iPhone

`sh KopieAblageiOS/Tests/pruefen.sh` übersetzt Format, Seitenlage,
Bildeinstellung, Textwerkzeuge, Textsatz, Viereck, Vermessung, Ordnung, Kantenschliff, Belegdatum und Fragesuche mit `Tests/ModellTest.swift` als
Hauptprogramm (185 Prüfungen, mit Textsatz, Ecken, Vermessung, Ordnern samt geteilten, Kantenschliff, Datum und Fragesuche). Läuft mit jedem Swift-Compiler, auch unter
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

## Nicht gemessen (1.0.1)

Ohne Gerät gebaut. Nicht gesehen: ob sich die App mit dem iCloud-Recht
signieren lässt, ob der Ordner in iCloud Drive erscheint (das kann nach
dem ersten Start dauern), ob der Umzug aus 1.0.0 sauber läuft, ob der
Einstellungsabgleich zwischen zwei Geräten ankommt, wie Bühne und
Glaskacheln auf dem iPhone im Hell- und Dunkelmodus wirken.

## Nicht gemessen (1.0.2)

Nicht gesehen: wie sich die Griffe und die Lupe am iPhone anfühlen, ob
`VNDetectRectanglesRequest` als zweiter Versuch hilft, ob die PDF-Seiten
beim Nachbearbeiten scharf genug sind (rund 250 dpi gerendert) und ob
iCloud das ersetzte Dokument sauber auf andere Geräte bringt.

## Nicht gemessen (1.0.3)

Ohne Gerät gebaut — die Messkamera ist der unsicherste Teil der App.
Nicht gesehen: ob der Raycast mit `.estimatedPlane` auf dem Tisch trifft
(ohne LiDAR erst nach Bewegen), wie genau das Maß wirklich ist (die
Toleranzen 3 % / 5 mm / 8 % sind Annahmen), ob der Umriss genau über dem
Blatt liegt (`displayTransform`, Ansicht inkl. Sicherheitsränder), ob
`captureHighResolutionFrame` auf jedem Gerät liefert, ob die Ausrichtung
im Querformat stimmt und ob das automatische Auslösen zu früh/zu spät
kommt. Wenn es am Gerät hakt: zuerst hier nachstellen, `ruhezeit`,
`ruheweg`, `geduldOhneMessung` und die Toleranzen in `Vermessung`/
`Messreihe`.

## Nicht gemessen (1.0.5)

Nicht gesehen: ob das Ziehen im Raster am iPhone und iPad flüssig geht
(SwiftUI-Drag-and-Drop in `LazyVGrid`) und ob eine abgebrochene
Ziehbewegung die Karte halb durchsichtig zurücklässt (`gezogen` wird beim
Ablegen und beim Loslassen neben den Karten zurückgesetzt).

## Nicht gemessen (1.0.6)

Nicht gesehen: ob iCloud Ordner und verschobene Dateien sauber auf andere
Geräte bringt (Verschieben = koordiniertes `moveItem`; noch nicht
geladene Dokumente lassen sich in der App nicht verschieben, das Menü ist
dann grau), ob die iCloud-Abfrage mit `public.folder` wirklich leere
Ordner meldet, ob das Ziehen eines Dokuments auf eine Mappe neben dem
Kontextmenü (beides langes Drücken) gut zu treffen ist, und wie gut der
Ordnervorschlag an echten Belegen trifft (`mindestens`, `vorsprung` und
die `stopp`-Liste sind Annahmen — bei falschen Vorschlägen dort
nachstellen und die Tests ergänzen).

## Nicht gemessen (1.0.7)

Nicht gesehen: ob der Kantenschliff an echten Belegen trifft (Schatten,
gewellte Ränder, Tisch mit Maserung — Stellschrauben `schwelle`, die 6 %/
2,5 %, `stellen`), wie scharf 4200/3400 px wirklich drucken, ob der
Speicher bei 20+ Seiten reicht, ob das Teilen-Blatt jetzt auf iPad UND
iPhone die Apps zeigt (Popover-Anker oben rechts geschätzt), ob die
Zwei-Finger-Geste in der Übersicht mit dem Rollen streitet und ob das
Ziehen in der waagerechten Leiste gut geht.

## Nicht gemessen (1.0.8)

Nicht gesehen: wie oft das Belegdatum an echten Briefen und Bons trifft
(der Schnelltext liest Ziffern ungenauer als die genaue Erkennung; die
Punkte und Wortlisten in `Belegdatum` sind Annahmen — bei Fehlgriffen
dort nachstellen und einen Prüffall ergänzen). Bei der Fragesuche nicht
gesehen: wie gut Apples Modell die Begriffsgruppen bildet und prüft, wie
lange es dauert, und ob `@Generable` mit verschachtelten Gruppen sauber
antwortet; ohne Apple Intelligence greift `planOhneKI`.

## Nicht gemessen (1.0.10)

Ohne Gerät und ohne zweiten Apple-Account gebaut. Nicht gesehen: ob das
Teilen-Fenster mit einer Ordner-URL wirklich „Zusammenarbeiten" anbietet
(sonst Dateien-App, steht in `TeilenHilfe`), ob die Lesezeichen einen
Neustart überstehen (iOS `.minimalBookmark`, Mac `.withSecurityScope`),
ob die Dateiauswahl einen Ordner direkt in „iCloud Drive" anlegen lässt,
ob die Angaben zur Freigabe (Besitzer, Name) ankommen, und wie schnell
Dokumente anderer erscheinen (30-s-Takt oder iCloud-Abfrage).
