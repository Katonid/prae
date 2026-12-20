# Projekt Kapitelweise – Das Buch (Ordner/Ziel „Chronik", native iOS-App)

> Die übergreifenden Regeln (PR-Rhythmus, iOS-Pflichten, Bau in GitHub
> Actions) stehen in der `CLAUDE.md` im Wurzelverzeichnis und gelten hier
> genauso.

## Was diese App ist: eine Abwandlung des Reisebuchs

**Ab 1.0.2 ist Kapitelweise eine KOPIE des Reisebuchs** (`UrlaubstagebuchiOS/`,
Stand Reisebuch 1.0.128). Ansage des Nutzers 11/2026: „Die Reisebuch-App ist
mittlerweile perfekt für die Gestaltung von Urlaubstagebüchern. Aber diese App
hier soll ja eigentlich gar nicht so viel anders sein. Die Quelle der Daten ist
halt eine andere und es soll nicht nach Tagen, sondern nach anderen Zeiträumen
sortiert werden. … Hier habe ich das Gefühl, als ob wir wieder bei Null
anfangen würden. … Modifiziere die Reisebuch-App nur dahingehend, dass der
Import von Daten so stattfinden kann, wie ich es dir anfangs beschrieben habe."

1.0.0–1.0.1 waren ein Neubau von Grund auf (eigener Seitensatz, eigene
Vorschau). Er ist verworfen: In der Seitenübersicht ließ sich nichts machen,
eine Seite öffnete sich nicht groß, Blöcke ließen sich nicht anfassen — alles,
was das Reisebuch in 128 Fassungen gelernt hat. **Nicht wieder neu bauen.**

**Deshalb gilt `UrlaubstagebuchiOS/CLAUDE.md` hier vollständig** — jede Lehre,
jede Falle, jede Regel (Tagesdatum aus drei Zahlen, Seite und PDF aus einem
Setzer, wortlautSichern, Handarbeit, Druck …). Vor jeder Änderung dort lesen.
Wo ein Name „Tag" sagt, ist hier ein Kapitel gemeint.

**Was das Reisebuch später lernt, wird NICHT automatisch übernommen.** Die
beiden Apps sind getrennte Ordner. Eine Verbesserung dort hierher zu holen
heißt, die betreffenden Dateien zu vergleichen — die Abweichungen unten sind
klein und stehen alle mit „KAPITELWEISE" im Quelltext.

## Die Abweichungen vom Reisebuch (alle mit „KAPITELWEISE" markiert)

- **Ein „Tag" ist ein KAPITEL** (`Reisetag`, Feld `datum` = Beginn des
  Abschnitts). Das Zeitraster steht in `Reise.zeitraster`
  (`Model/Zeitraster.swift`): Einheit × Anzahl ab einem Beginn, Vorgaben
  Kalenderjahr (**Grundeinstellung**), Schuljahr (1. August), Halbjahr,
  Quartal, Monat, Woche, eigenes Raster. Gerechnet mit dem Kalender, jeder
  Kapitelbeginn vom Beginn aus (nicht vom Vorgänger).
- **Die Zuordnung geschieht an EINER Stelle: `Reise.tagIndex(fuer:)`.** Darüber
  laufen Fotoeinfuhr, Texteinfuhr, Spureinfuhr, Fernweh und „Kapitel anlegen".
  Ein neues Kapitel bekommt die Überschrift aus dem Raster („2009",
  „1. Quartal 2024"), den Zeitraum als Datumszeile (`datumstext`) und
  `karteZeigen = false` (ein Jahr mit Fotos von überall ergäbe ein Knäuel).
- **Texte sind EINTRÄGE mit Zeitstempel** (`Model/Texteintrag.swift`,
  `Reise.eintraege`). Der Kapiteltext wird daraus zusammengesetzt
  (`Reise.kapiteltext`: je Eintrag eine Kopfzeile „Überschrift – Datum", dann
  der Text). **`wortlautSichern` holt bei einem Kapitel mit Einträgen nichts
  von der Seite zurück**, sondern setzt den Text aus den Einträgen neu —
  sonst überschriebe der alte Wortlaut der Seite jeden geänderten Eintrag.
  Folge: Text wird über die Einträge bearbeitet, nicht im Textblock.
- Die Texteinfuhr aus einer Datei (`textVerteilen`) macht aus jedem
  Datumsabschnitt einen Eintrag (früher: Text eines Tages).
- `Dienste/Kapitelwerk.swift`: `eintragSichern`/`eintragLoeschen` (setzen das
  Kapitel neu, außer bei Handarbeit — dann eine Meldung), `rasterSetzen` und
  `kapitelNeuEinteilen` (Fotos nach Aufnahmetag, Einträge nach Zeitstempel;
  alle Seiten neu, Handarbeit fällt weg — steht vorher in der Oberfläche,
  „Widerrufen" holt zurück), `pdfEinfuegen`.
- **PDF-Dateien** gehen über „Bild oder PDF aus Dateien": jede PDF-Seite wird
  eine eigene, von Hand angelegte Buchseite mit der Seite als Bild (2400 px,
  ~300 dpi auf A4) im Satzspiegel. Freie Seiten an beliebiger Stelle gibt es
  über die Seitenliste des Reisebuchs (`seiteEinfuegen`).
- **Sprachliche Überarbeitung** (`Dienste/Sprachhilfe.swift`,
  `Views/EintragView.swift`): vier Arten; Apple Intelligence auf dem Gerät
  (`FoundationModels`, iOS 26, hinter `#if canImport` + `#available`, Texte in
  Stücken ≤ 1800 Zeichen) oder über einen KI-Chat per Zwischenablage. Erst
  Vorschlag, dann „Übernehmen"; die vorige Fassung bleibt (`vorfassung`).
- **Fotos aus einem ALBUM der Galerie** (ab 1.0.5, Ansage des Nutzers 11/2026):
  „Fotos aus der Mediathek…" hat neben dem Zeitraum einen Abschnitt „Alle
  Fotos eines Albums" (`Albumeinfuhr` in `Dienste/Zeitraumeinfuhr.swift`):
  eigene Alben und Favoriten, leere nicht; eingelesen über denselben Weg wie
  der Zeitraum (`Zeitraumeinfuhr.rohbild` → `fotosAufnehmen`), also mit
  Kapitel nach Aufnahmedatum. Braucht den Mediathekszugriff. Doppelt
  eingelesene Fotos findet „Doppelte Fotos" (aus dem Reisebuch).
- Oberfläche: „Kapitel" statt „Tage" in Kapitelliste und Kapitelinhalt,
  Plusmenü „Neuer Text… / Alle Texte… / Texte aus einer Datei…", „Ganzes
  Buch → Kapitel und Zeitraster…". Handbuch und Aufbau-Assistent sprechen
  noch vom Reisebuch (nicht angepasst).

## Das Lebensbuch (ab 1.0.4)

Vorlage des Nutzers 11/2026 (PDF „Simon 18", sechs Seiten, ein Buch zum 18.
Geburtstag des Sohnes): „Für jeden seiner Geburtstage die Titelseite einer
lokalen Tageszeitung … einzelne Meldungen zur Weltgeschichte an diesem Tag …
dann Fotos aus diesem Lebensjahr … relativ groß, aber doch leicht
überlappend angeordnet." Umgesetzt — alles über gewöhnliche Blöcke, also mit
allem, was das Reisebuch an Bearbeitung, Prüfung und PDF kann:

- **Zeitraster „Lebensjahr (ab Geburtstag)"** (`Zeitraster.Vorgabe.lebensjahr`,
  Beginn = Geburtsdatum, dazu `Reise.person`). Ein Kapitel heißt nach dem Jahr
  des Geburtstags („2019", nicht „2019/20"), die zweite Überschrift sagt
  „Simon wird 10 Jahre alt" (`Reise.alterszeile`), die Datumszeile ist der
  Geburtstag, die Zeitungsüberschrift „Der Tag deines 10. Geburtstags".
- **Stil „Lebensbuch"** (`Buchstil.lebensbuch`, erster in der Liste und
  Vorgabe neuer Bücher, dazu Kopfzeile an und A4 hoch): Cremepapier, Didot
  fett in Nachtblau, Gold als Akzent, Iowan kursiv, Unterschriften in
  Handschrift, Fotos mit weißem Rand, Schatten, gedreht.
- **Kopfzeile „KAPITEL 2019"** mittig, gesperrt, in der Akzentfarbe
  (`Seitenbeiwerk`) — für jeden Stil, sobald die Kopfzeile an ist.
- **Je Kapitel** (`Reisetag.zeitung`, `.zeitungstitel`, `.zeitungstext`,
  `.meldungen`, Oberfläche `KapitelseitenView`, erreichbar im Kapitelinhalt):
  die Zeitungsseite (Titelseite groß rechts, −1,2° gedreht; links Goldstrich,
  Überschrift, Text) und „Was an diesem Tag geschah" (2×2 je Seite: Bild,
  Goldbalken, Überschrift, Text). Die Bilder sind GRAFIKEN (`Foto.grafik`), aus
  Mediathek oder Dateien; aus einer PDF zählt die erste Seite.
- **Satz im Lebensbuch** (`Layoutautomat.lebensseiten`, Erweiterung am Ende von
  `Layoutautomat.swift`): Zeitung → Meldungen → Fotoseiten → Text. Fotos und Texte
  seit 1.0.10 als frei aufgeteilter Fluss (siehe unten). Trägt ein Kapitel ein
  eigenes Seitenmuster, setzt es wie im Reisebuch; Zeitung und Meldungen kommen
  in JEDEM Stil vor die Seiten.
- **Die große Jahreszahl steht NUR auf der Geburtstagsseite** (ab 1.0.6,
  Ansage des Nutzers zu Bildschirmfotos: „Die große Jahreszahl muss nicht auf
  jeder Seite stehen. Dort steht ja bereits kleiner ‚Kapitel [Jahreszahl]'.").
  Geburtstagsseite = die Zeitungsseite, sonst die erste Fotoseite. Meldungen
  und Kapiteltext tragen eine Überschrift ohne Jahr (`seitenueberschrift`),
  weitere Fotoseiten gar keine.
- **Doppelseiten-Ansicht folgt dem Produkt** (ab 1.0.6, Frage des Nutzers:
  „Das von mir eingestellte Format will eigentlich Doppelseiten. Warum werden
  trotzdem Einzelseiten angezeigt?"). Die Ansicht war eine eigene Einstellung
  (`@AppStorage("doppelseiten")`, Umschalter unten links). Verlangt
  `Druckprodukt.produkt(format.vorlage)` Doppelseiten, schaltet `ReiseView`
  beim Öffnen und beim Wechsel des Produkts auf Doppelseiten
  (`ansichtNachProdukt`); zurück geht es unten links.
- **Zeitung und Meldungen sind direkt erreichbar** (ab 1.0.7, Rückmeldung
  des Nutzers: „Ja, das ist zu versteckt."): oben im Kapitel-Menü (Knopf unten
  rechts) und im Plusmenü, je als `Blatt.kapitelseiten`. Der Kapitel-Knopf
  heißt „Kapitel 2026" statt eines Datums.
- **Fotos und Texte in EINEM Fluss, FREI aufgeteilt** (ab 1.0.10).
  Vorgeschichte: 1.0.8 gab jedem Text eine eigene Textseite („Nein! Nur der
  Text! Als Textfeld. Dessen Größe hängt vom Inhalt ab … möglichst wenig leere
  Flächen!"), 1.0.9 setzte deshalb starre Spalten („‚Spalten' finde ich starr …
  Ich möchte, dass so etwas wie im Bild weiterhin möglich ist" — mit einem
  Bild der freien, überlappenden Felder aus 1.0.4). **Weder Textseiten noch
  Spalten wieder bauen.**
  - Folge: Fotos und Einträge in ihrer Zeitfolge (`zeitfolge`: Foto nach
    `aufnahme`, Eintrag nach `zeit`, bei Gleichstand der Text zuerst, Fotos
    ohne Zeit ans Ende); ohne Einträge läuft ein freier Kapiteltext als
    letztes Stück mit. Lange Texte werden vorher geteilt (höchstens halbe
    Seitenbreite × 78 % Höhe).
  - Je Seite (`flussseiten`): Stückzahl aus dem Rhythmus 4, 3, 5, 4, 3, 5 ± 1
    (notfalls weniger). Für diese Stücke werden ALLE Teilungen der Fläche in
    zwei Hälften — nebeneinander oder übereinander, rekursiv, Reihenfolge
    bleibt — durchprobiert (`Teilung`, bei 6 Stücken 1344). Ein Foto darf
    dabei beschnitten werden (Verzug ≤ 1,45), ein Textfeld muss seinen
    GEMESSENEN Text fassen (`Textmass`, mit Vorrat je Breite); was im
    Textfeld frei bleibt, zählt als verschenkt, der Beschnitt im Mittel als
    Strafe. Unter fast gleich guten (± 0,02) wechselt die Form mit der
    Seitennummer.
  - Danach Album: Fotos 4 % größer und gedreht (`drehwinkel` × 0,7), Ebene
    steigend; Textfelder gerade, mit Goldstrich und Kopfzeile „Überschrift –
    Datum" (fett). Simuliert (Python, je 200 Zufallsseiten): für 3–6 Fotos
    findet sich immer eine Teilung, für 2 in gut der Hälfte der Fälle.
- **Nachladen ohne Doppel und Erinnerungen zum Foto** (ab 1.0.11, Ansage des
  Nutzers 11/2026: „regelmäßig in ein bestehendes Projekt neue Fotos
  hineinladen … Vorhandene Fotos werden automatisch nicht importiert. …
  auf ein Foto tippen und … einen Text einsprechen, der dann neben dieses Foto
  sortiert wird").
  - `fotosAufnehmen` überspringt Vorhandenes: gleicher Mediathekseintrag
    (`Foto.mediathek`, ab 1.0.11 gemerkt) ODER gleiche Aufnahmesekunde und
    gleiche Maße (`fingerabdruck`, für ältere Fotos und Dateien). Fotos in der
    Ablage zählen mit. Der Bericht nennt die Zahl.
  - Ist ein Foto gewählt, steht unten „Erinnerung einsprechen" (nicht bei
    Grafiken). Es öffnet `EintragView` mit dem Foto oben und startet das Diktat
    sofort (`sofortDiktieren`). Der Eintrag trägt `Texteintrag.foto` und die
    Aufnahmezeit + 1 s (fürs Kapitel). Im Satz steht er DIREKT hinter seinem
    Foto (`zeitfolge`), ohne Datumszeile (nur Überschrift, wenn eine da ist),
    und wird nicht von ihm auf die nächste Seite getrennt (Strafe 0,5 in
    `flussseiten`).
- **Automatische Textpflege, „fertig" schützt** (ab 1.0.12, Ansage des
  Nutzers 11/2026: „Texte automatisch mittels KI korrigieren … offensichtliche
  Tippfehler und vor allem … doppelte Leerzeichen oder Leerzeichenfehler bei
  Satzzeichen … automatisch … einen bereits überarbeiteten Text als fertig
  markieren, sodass er bei erneuten Prüfungen nicht mehr berücksichtigt
  wird"). `Dienste/Textpflege.swift`: Stufe 1 feste Regeln (`aufraeumen`:
  Mehrfach-Leerzeichen, Leerzeichen vor/nach Satzzeichen und Klammern,
  Leerzeichen nach , ; ! ? und nach Wortende-Punkt vor Großbuchstaben — NICHT
  in „z.B.", „3.5", Adressen; doppelte Kommas/Punkte, Leerzeilen), unter Linux
  an Beispielsätzen geprüft. Stufe 2 Apple Intelligence „Nur korrigieren",
  Ergebnis VERWORFEN bei mehr als 10 % Längenänderung. Ausgelöst beim Sichern
  eines Eintrags (`eintragSichern`), nach der Texteinfuhr und mit „Alle Texte
  prüfen" in der Textliste (`texteAutomatischPruefen`). Übersprungen: `fertig`
  (Schalter im Editor, Wischgeste in der Liste, Siegel in der Zeile) und
  `geprueft == text` (seit der letzten Prüfung unverändert; auch nach
  bewusstem Wechsel zur anderen Fassung). Die alte Fassung landet in
  `vorfassung`.
- **Sicherungsdateien eines oder aller Bücher** (ab 1.0.13, Ansage des
  Nutzers 11/2026). Im Regal: Knopf oben rechts „Alle Bücher sichern", je
  Buch Wischgeste nach rechts „Sichern" und Kontextmenü. `RegalView.sichern`
  schreibt Buch für Buch eine `.kapitelweise`-Datei (`Buchdatei.schreiben`,
  abseits des Hauptfadens, abbrechbar über `Haltesignal`) und bietet alle über
  das Teilen-Blatt an („In Dateien sichern"). Eingelesen wird eine Datei wie
  im Reisebuch (antippen/öffnen). Im offenen Buch bleibt „Buch als Datei
  sichern…" unter „Mehr". Die Textliste zeigt bei geprüften, unveränderten
  Texten ein graues Häkchen (die Prüfung überspringt sie von selbst, seit
  1.0.12). Abgleich über iCloud: Einstellungen im Regal → „Über iCloud
  abgleichen", je Gerät einschalten (aus dem Reisebuch, Vorgabe aus).
- **„Ab der gewählten Seite neu verteilen"** (ab 1.0.14, Ansage des Nutzers
  11/2026: nach Handarbeit an einer Seite — Foto verkleinert und Text daneben,
  oder Foto vergrößert — sollen die folgenden Fotos neu angeordnet bzw. auf
  spätere Seiten verteilt werden). Seine Wahl: **auf Knopfdruck** (Kapitel-Menü),
  und **frei gewordener Platz auf der bearbeiteten Seite bleibt frei**.
  `Reisewerk.abHierNeuVerteilen` (Kapitelwerk): Auf der gewählten Seite
  fliegen Fotos heraus, die zu mehr als 50 % von darüberliegenden Blöcken
  verdeckt sind oder zu mehr als 25 % außerhalb der Seite liegen (samt
  Bildunterschrift). Fest bleiben die Seiten bis zur gewählten und jede
  spätere Seite mit Handarbeit; der Rest des Kapitels (Fotos nach Kennung,
  Texte nach Wortlaut, die auf keiner festen Seite stehen) wird mit
  `Layoutautomat.restseiten` neu gesetzt und HINTER die gewählte Seite
  gestellt, spätere Handarbeitsseiten folgen danach. Nur im Stil Lebensbuch.
  Ein Foto eine Seite zurück holt das Blockmenü des Reisebuchs („Eine Seite
  zurück"); seit 1.0.14 geht dabei die Bildunterschrift mit
  (`blockVerschieben`).
- **Vorwort** (ab 1.0.15, Ansage des Nutzers 11/2026: „einen einleitenden
  Text dem eigentlichen Chronikbuch voranstellen … persönliche Worte …
  mindestens 7 Seiten … einzelne Fotos … zweispaltig … dass der Text sie
  umfließt"). Ein besonderes Kapitel (`Reisetag.vorwort`, Datum 1.1.1900,
  immer vorn; `Reise.vorwortIndex`), bearbeitet in `Views/VorwortView.swift`
  (Plusmenü und „Ganzes Buch → Vorwort…": Überschrift, Text aus der
  Zwischenablage, Aufräumen nach Textpflege, Fotos aus Mediathek/Dateien in
  fester Reihenfolge). Es zählt nicht zum Zeitraum, `kapitelNeuEinteilen`
  lässt es stehen, die Kopfzeile sagt seine Überschrift. Satz:
  `Layoutautomat.vorwortseiten` — zwei Spalten, Blocksatz mit Trennung, Fotos
  gleichmäßig auf die geschätzten Seiten verteilt, je eins in einer Spalte
  oben oder unten (≤ 42 % der Höhe, Lage wechselt reihum), der Text füllt die
  freien Stücke jeder Spalte darüber/darunter (`Textmass.teilen`). Übrige
  Fotos nach dem Text auf eine Albumseite.
- **Vorwort wie in einer Textverarbeitung** (ab 1.0.16, Ansage des Nutzers
  11/2026: „dass die App sich an dieser Stelle wirklich wie eine
  Textverarbeitung verhält … ein Foto, das ich irgendwo einfüge oder
  hinschiebe, bewirkt, dass der Text es umfließt"). Nach JEDER Änderung an
  einer Vorwortseite fließt der Text neu (`Reisewerk.vorwortNachfuehren` →
  `Layoutautomat.vorwortUmflossen`): beim Loslassen nach Schieben, Drehen,
  Größe ändern (`SeitenflaecheView.gestenendeAufraeumen`, nicht je
  Bildpunkt — CoreText-Messung), nach Einfügen, Löschen, Kopieren,
  Verschieben auf eine andere Seite, Bild einsetzen (je ein `defer` in den
  Funktionen von `Reisewerk`), nach Textänderung auf der Seite
  (`textSchreiben` → `vorwortWortlaut` ersetzt das Stück im Vorworttext).
  Alles außer dem Fließtext bleibt stehen und wird umflossen. Fließtext =
  `.text`-Kasten höchstens eine Spalte breit, dessen Wortlaut im Vorworttext
  steht (`imVorwortfluss`); die Überschrift und eigene Kästen bleiben.
  Umflossen wird „rechteckig": jede Spalte in Bänder an den Kanten der
  Hindernisse, je Band das breiteste freie Stück (mindestens 38 % der
  Spalte), so läuft der Text auch NEBEN einem schmalen oder überstehenden
  Foto. Seiten kommen dazu oder fallen am Ende weg; die Kennungen der
  Textkästen werden der Reihe nach wiederverwendet (gleicher Stand → gleiche
  Seiten). `wortlautSichern` lässt das Vorwort aus (`fliesstexte` läse über
  beide Spalten quer und nähme die Überschrift mit — mit 1.0.15 hätte ein
  zweites Sichern im Vorwort-Blatt den neuen Text so überschrieben).
  Erneutes Sichern im Vorwort-Blatt lässt die Fotos stehen, neue kommen auf
  die Seite mit den wenigsten Fotos (`vorwortFoto`). Kapitel-Menü:
  „Vorwort bearbeiten…", „Text neu umfließen lassen" (nach Änderungen im
  Inspektor). „Automatisch neu verteilen" setzt alles neu.
- **Eigene Schrift fürs Vorwort** (ab 1.0.17, Ansage des Nutzers 11/2026:
  „Ich möchte die Schriftart des Vorwortes auch einstellen können").
  `Reisetag.vorwortschrift: Schriftbild?`, `nil` = Fließtext des Buches,
  gerade, Blocksatz, Trennung (`Layoutautomat.vorwortbild(tag)`, von
  `vorwortseiten` und `vorwortUmflossen` benutzt). Im Vorwort-Blatt Abschnitt
  „Schrift": Schalter „Eigene Schrift", Schriftart (`SchriftwahlView`, also
  auch selbst installierte), Größe, Zeilen- und Absatzabstand, Ausrichtung,
  kursiv, Trennung, Farbe, Probe in Druckgröße. Beim Sichern fließt der Text
  neu, die Fotos bleiben stehen. Die Überschrift behält die Titelschrift.
- **Fotos im Vorwort-Blatt über `photosPicker`** (ab 1.0.17, gemeldet
  11/2026: „Fotos, die ich auswähle, werden leider nicht ins Vorwort
  eingefügt"). Vorher `Fotowahl` (UIKit) in einem `.sheet`: Der Wähler
  schließt sich selbst (`picker.dismiss`), dazu `mediathek = false` — in einem
  Blatt IM Blatt kann der zweite Befehl das Vorwort-Blatt mitschließen, und
  mit ihm geht die Fotoliste verloren. **Ursache nicht auf einem Gerät
  bestätigt**, nur aus dem Quelltext geschlossen. Dieselbe Bauweise steht noch
  in `KapitelseitenView` (Zeitung, Meldungen; dort je ein Bild) — klemmt es
  dort auch, genauso umbauen. Nach dem Hinzufügen sagt ein Hinweis, dass erst
  „Sichern" die Fotos ins Buch bringt.
- **Textänderung im Vorwort-Blatt kam nicht an** (behoben 1.0.17, gemeldet
  11/2026: „Wenn ich dies im Menüfenster tu, dann werden die Änderungen nicht
  übernommen"). `imVorwortfluss` erkannte Fließtext daran, dass sein
  Wortlaut im Vorworttext steht — nach dem Ändern im Blatt stand er dort
  nicht mehr, die alten Kästen galten als eigene Kästen und blieben, der neue
  Text floss um sie herum. Jetzt: `vorwortNachfuehren(_:frueher:)` prüft auch
  den alten Text, und jeder Kasten mit `vonHand == false` zählt als Fließtext
  (eigene Kästen tragen `vonHand`, `blockHinzufuegen`) — das räumt auch Reste
  aus 1.0.16 weg.
- **Schrift und Absätze immer sichtbar** (ab 1.0.17, Ansage des Nutzers
  11/2026: „Schriftfarbe und Absatzformatierungen … nach jedem Absatz eine
  Reihenhöhe Abstand … Das möchte ich nicht"). Kein Schalter „Eigene Schrift"
  mehr: gleich der Buchschrift → `nil` gesichert. Abschnitt „Absätze":
  Ausrichtung, Zeilenabstand, Abstand nach jedem Absatz (0–24 pt),
  „Leerzeilen zwischen Absätzen behalten" (Vorgabe AUS: beim Sichern werden
  Leerzeilen zu einem Zeilenwechsel — **seit 1.0.75 nicht mehr**, siehe
  unten —, `VorwortView.ohneLeerzeilen`, unter
  Linux geprüft). Die Zeile Abstand war eine leere Zeile im eingefügten
  Text — im Satz ein leerer Absatz. Einen Erstzeileneinzug gibt es nicht
  (`Schriftbild` kennt keinen; bräuchte `Seitensatz` und Abweichung).
- **Schriftwahl des Vorworts als eigenes Blatt** (ab 1.0.18, gemeldet
  11/2026: „Die App stürzt ab, wenn ich eine andere Schriftart für das
  Vorwort wählen möchte."). **Ursache nicht gefunden** — kein Absturzbericht,
  aus dem Quelltext nicht abzulesen. 1.0.17 schob `SchriftwahlView` per
  `NavigationLink` in den Stapel des Vorwort-Blatts, direkt an `schrift`
  gebunden (jede Wahl zeichnete das Blatt mit dem langen Textfeld neu).
  Jetzt wie im `BlockInspektor`: eigenes Blatt mit eigenem Stapel, Entwurf
  (`schriftEntwurf`), übernommen mit „Fertig". Dazu `Absturzspur`-Marken
  („Vorwort: Schriftwahl öffnen …", „… übernehmen …"): Stürzt es wieder ab,
  nennt die App beim nächsten Start den Schritt und den freien Speicher —
  danach fragen, bevor weiter geraten wird.
- **Der Wähler von iOS schloss sich doppelt** (behoben 1.0.19, gemeldet
  11/2026: „Offenbar ist es immer wieder ein Problem, tatsächlich eine
  Schrift auszuwählen, die ich per Profil auf dem Gerät installiert habe …
  wann immer ich eine solche Schrift auswählen möchte, funktioniert es
  nicht."). `Schriftwahl` (`Views/Waehler.swift`, aus dem Reisebuch) rief im
  Delegaten `waehler.dismiss(animated:)`, und `SchriftwahlView` schloss
  dasselbe Blatt zusätzlich über `waehlerOffen = false`. Der zweite Befehl
  traf das Blatt DARUNTER — die Schriftwahl oder gleich das Vorwort-Blatt —,
  und die eben gewählte Schrift ging mit ihm verloren (im Vorwort in 1.0.17
  wohl auch der Absturz). In der Typografie fiel es nicht auf, weil die Wahl
  dort sofort ins Buch schreibt. Jetzt schließt NUR SwiftUI; die
  Schriftwahl im Vorwort ist direkt an `schrift.familie` gebunden (der
  Entwurf aus 1.0.18 ist weg). **Dieselbe Bauweise steht noch im
  Reisebuch** (`UrlaubstagebuchiOS/Urlaubstagebuch/Views/Waehler.swift`) und
  in `Fotowahl` hier (dort schließen `GrafikEinfuehrView` und
  `FotoeinfuhrView` NICHT selbst — nur `KapitelseitenView` doppelt). **Nicht
  gemessen:** auf einem Gerät.
- **Vorwortfotos der Zeit nach** (ab 1.0.19, Wunsch des Nutzers 11/2026:
  „dass die eingefügten Fotos im Vorwort in chronologischer Reihenfolge
  erscheinen"). `grafikAblegen` merkt jetzt `Foto.aufnahme` aus dem
  Bildbefund (OHNE `tagesschluessel` — eine Grafik gehört keinem Kapitel);
  ältere Vorwortfotos lesen sie beim Öffnen des Vorwort-Blatts einmal aus der
  abgelegten Datei nach. Die Liste im Blatt wird nach jedem Hinzufügen und
  beim Öffnen sortiert (`VorwortView.zeitlichOrdnen`, ohne Zeit ans Ende,
  sonst stabil). Beim Sichern bleiben stehende Fotos, wo sie sind; ein neues
  kommt zwischen die Seite seines Vorgängers und die seines Nachfolgers in
  der Liste, dort auf die mit den wenigsten Fotos (`vorwortSichern`). Alles
  der Reihe nach von vorn: Kapitel-Menü → „Automatisch neu verteilen".
- **Foto und Erinnerung sind EIN Stück** (ab 1.0.20, Ansage des Nutzers
  11/2026: „Der Text soll auf jeden Fall mit dem Foto verbunden werden, also
  bei Verschiebungen immer an ihm haften bleiben … links oder rechts daneben
  … oder darunter … Es muss aber jeweils klar sein, zu welchem Foto der Text
  gehört … Ein Text aus einem Satz bestehend darf nicht dazu führen, dass ein
  anderes Foto … auf die nächste Seite wandert und eine Riesenlücke
  hinterlässt."). Bis 1.0.19 war eine Erinnerung ein eigenes Feld der
  Aufteilung: Ein Satz kostete ein Feld und verdrängte ein Bild.
  - `flussseiten`: Eine Erinnerung (`Fluss.text(zu:)`) direkt hinter ihrem
    Foto wird an dessen `Stueck` gehängt (`notizKopf`/`notizRumpf`), solange
    sie bei halber Breite höchstens 36 % der Satzhöhe braucht; sonst bleibt
    sie ein eigenes Feld (wie bisher, mit Trennstrafe). Das Stück zählt in
    der Aufteilung mit dem Seitenverhältnis von Foto PLUS Text.
  - `notizteilung`: Im Feld gibt das Foto der Erinnerung einen Streifen ab —
    darunter (wenn der Text < halbe Feldhöhe braucht) oder daneben in 30/38/46 %
    der Breite, und zwar zur AUSSENKANTE der Seite (die Nachbarbilder greifen
    im Album über). Gewählt wird der kleinste Verzug des Fotos (≤ 1,45 wie
    sonst) plus frei bleibender Textstreifen. Daneben steht der Text unten
    bündig zum Bild, links davon rechtsbündig.
  - `notizbloecke`: Foto 3 % größer, halbe Drehung; Text ohne Goldstrich,
    Ebene + 50 (über übergreifenden Nachbarn), mit dem Bild mitgedreht
    (`angelegt`) und mit `Block.zuFoto` = Kennung des Fotos.
  - **`Block.zuFoto` hält zusammen** (`Reisewerk.anhaengsel`: Unterschrift
    UND Erinnerung): `schiebeMitUnterschrift`, `drehe`, `blockVerschieben`,
    `blockAufNeueSeite` nehmen alles mit; `blockLoeschen` eines Fotos nimmt
    die Erinnerung von der Seite (der Eintrag bleibt); `abHierNeuVerteilen`
    zählt sie nicht als Verdeckung und nimmt sie mit dem Foto heraus.
  - Auf der Seite geänderte Erinnerung geht in den EINTRAG zurück
    (`textSchreiben` → `erinnerungSchreiben`, Kapitelwerk) — sonst setzte das
    nächste Neuanordnen den alten Wortlaut ein.
  - **Nicht gemessen:** wie die Felder aussehen; die Varianten sind
    gerechnet, nicht angesehen.
- **Einzelne Wörter formatieren** (ab 1.0.20, Ansage des Nutzers 11/2026:
  „in allen Bereichen … einzelne Wörter oder Abschnitte anders zu
  formatieren. Also Schriftgröße, Schriftart, fett oder unterstrichen").
  - **Gespeichert wird Text mit Marken** (`Model/Auszeichnung.swift`):
    `[b]…[/b]`, `[i]…[/i]`, `[u]…[/u]`, `[gr=14]…[/gr]`,
    `[schrift=Hoefler+Text]…[/schrift]` (`+` statt Leerzeichen — das Teilen
    sucht rückwärts ein Leerzeichen und darf nie in einer Marke landen).
    Kein zweites Format im Modell: Jeder Weg (Einträge, Vorwort, Teilen,
    Wiederfinden am Wortlaut, Buchdatei, iCloud) rechnet mit Text.
  - Gesetzt an EINER Stelle: `Schriftbild.gesetzt` → `Auszeichnung.gesetzt`
    (Schrift je Lauf, Unterstreichung, größere Zeilenhöhe im Absatz eines
    größeren Wortes). Damit messen, teilen und zeichnen Seite und PDF
    gleich. `Textmass.passtBis` rechnet die sichtbare Länge über
    `Zerlegt.quelle` in den Urtext zurück und nie in eine Marke
    (`ausserhalbMarke`); `teilenMitArt` schließt offene Marken im Kopf und
    öffnet sie im Rest wieder (`ausgleichen`) — unter Linux geprüft.
  - **Text mit Marken wird nicht getrennt** (Silbentrennung rechnet mit einer
    Schrift; mit fetten/größeren Wörtern stünden Striche mitten in der
    Zeile). Betrifft nur Kästen, in denen eine Marke steht.
  - **Unterstrichen zeichnet CoreText nicht** — `Seitensatz.unterstreichen`
    zieht die Linie selbst (Lage/Stärke aus der Schrift des Laufs).
  - Bearbeiten: `Views/Formatfeld.swift` — `Formatwerkzeug` (Leiste über der
    Tastatur: Fett, Kursiv, Unterstrichen, kleiner, größer, Schrift mit den
    Schriften des Buches und „Weitere Schriften…" = Wähler von iOS, von
    UIKit dargestellt, schließt sich selbst EINMAL; „Normal"; dazu
    `allowsEditingTextAttributes`). Nach jeder Änderung zurück in Marken
    (`auszeichnen`, verglichen mit der Grundschrift des Blocks) und aus
    ihnen neu gezeigt. Eingebaut in den Text auf der Seite
    (`TextflaecheBruecke`), den Eintrag (`EintragView`), das Vorwort und den
    Textkasten im Inspektor (`Formatfeld`).
  - Texte mit Marken gehen NICHT ans Sprachmodell (`Textpflege.pruefen`).
    Listen zeigen den Text ohne Marken (`Auszeichnung.ohne`).
  - **Nicht gemessen:** auf einem Gerät; ob iOS bei „Format" im
    Bearbeiten-Menü dieselben Attribute setzt, die `auszeichnen` erkennt.
- **Erinnerung erscheint sofort, lässt sich direkt bearbeiten und löschen**
  (ab 1.0.21, gemeldet 11/2026: Erinnerung zu einem Foto am unteren
  Seitenrand eingesprochen — nichts zu sehen, ein zweites Mal — wieder
  nichts; erst „Alles neu verteilen" zeigte beide; einen Textkasten gelöscht,
  nach erneutem Neuverteilen waren beide wieder da; „Ich brauche eine direkte
  Zugriffsmöglichkeit auf den eingesprochenen Text.").
  - Ursache 1: `kapitelAuffrischen` setzt ein Kapitel mit Handarbeit NICHT
    neu (nur Meldung). Jetzt: `eintragSichern`/`eintragLoeschen` rufen bei
    einer Erinnerung in einem Kapitel mit Handarbeit
    `erinnerungEinhaengen(fotoID)` — nur dieses Foto wird umgebaut: Feld =
    Foto ∪ bisherige Erinnerung (so schrumpft das Foto bei wiederholtem
    Aufruf nicht), darin `Layoutautomat.fotoMitNotiz` (drei Lagen wie im
    Fluss plus 55 % daneben; passt nichts, unter das Feld). Das Foto behält
    Ausschnitt, Drehung, Wirkung; alles neu Gesetzte ist `vonHand`.
  - Ursache 2: `blockLoeschen` nahm nur den Kasten weg, der Eintrag blieb.
    Jetzt löscht das Löschen eines Erinnerungskastens (`zuFoto`) den/die
    Einträge, deren Text darin steht (oder deren Überschrift er ist); sonst
    alle des Fotos. „Zurück" holt sie wieder (`merken` vorher).
  - Zugriff: Foto gewählt → unten „Erinnerungen (n)" (Menü: jede Erinnerung
    zum Bearbeiten, „Weitere Erinnerung einsprechen"); Erinnerungstext
    gewählt → „Erinnerung bearbeiten". Beides öffnet `EintragView` über
    `Blatt.eintrag(id)` (dort ändern, nachdiktieren, löschen). Daneben
    weiter Plusmenü → „Alle Texte…".
- **Ein gelöschtes Foto kommt nicht zurück** (ab 1.0.22, gemeldet 11/2026:
  „Wenn ich ein Foto lösche, dann bleibt es im Hintergrund trotzdem immer
  noch gespeichert. Wenn ich auf Seiten neu verteilen gehe, wird dieses Foto
  wieder eingefügt."). `blockLoeschen` nahm nur den Block; das Foto blieb in
  `tag.fotos`, und daraus setzt jedes Neuverteilen. Jetzt: Steht das Foto
  danach auf keiner Seite des Kapitels mehr, geht es auch aus `tag.fotos` —
  in die Fotoablage („Fotos ohne Kapitel", `Reise.heimatlose`, Plusmenü →
  Fotoablage), NICHT von der Platte; von dort lässt es sich einem Kapitel
  zurückgeben, „Zurück" holt es sofort. Eine Kopie auf einer anderen Seite
  hält es im Kapitel. Die Bildunterschrift geht mit dem Foto von der Seite.
  `AblageView` spricht von „Kapitel" statt „Tag".
- **Kein aufgeblasenes Kapitelende** (ab 1.0.22, Befund des Nutzers
  11/2026: „Ich habe den Eindruck, dass [ein neues Kapitel] immer nur zu
  Beginn einer Doppelseite beginnen kann. Daraus resultiert, dass … Fotos am
  Ende des vorangegangenen Kapitels unsinnig groß gezogen werden müssen.").
  **Ein Kapitel beginnt NICHT an einer Doppelseite** — es beginnt immer auf
  der nächsten Seite, links oder rechts; nirgends im Quelltext wird auf
  einen Bogen ausgerichtet (geprüft: `doppelseiten`, `Bogenlage`,
  `sonderseiten`). Was er sah: Jede Seite eines Kapitels gehört nur ihm, und
  `flussseiten` füllt die letzte immer ganz — ein oder zwei übrige Fotos
  wurden zum Poster. Jetzt: Strafe 0,3/0,15, wenn nach einer Seite nur 1/2
  Stücke übrig blieben (lieber eines weniger oder alle); und hat die letzte
  Seite nur 1–2 Stücke, bekommen sie die oberen 60 % (sonst 80 %) der Fläche.
  **Zwei Kapitel auf EINER Seite gibt es nicht** — eine Seite gehört einem
  `Reisetag`; geteilte Seiten hießen, Neuverteilen, Handarbeit, Kopfzeile und
  „Ab hier neu verteilen" über Kapitelgrenzen hinweg zu bauen.
- **„Ab hier neu aufbauen" ab einem Foto oder Text** (ab 1.0.23, Ansage des
  Nutzers 11/2026: „wenn ich Fotos auf einer Seite lösche … eine schnelle
  Möglichkeit …, die folgenden Fotos hochzuziehen, ohne dass ich erst mühsam
  von der folgenden Seite zurück verschieben muss … ein Foto markiere oder
  eine Textstelle und dann … ab hier neu aufbauen"). Unterschied zu „Ab der
  gewählten Seite neu verteilen" (1.0.14): dort bleibt frei gewordener Platz
  FREI, hier wird er gefüllt. `Reisewerk.abHierNeuAufbauen(block:)`
  (Kapitelwerk): Rang jedes Blocks in der Zeitfolge des Kapitels (Foto,
  Erinnerung und Unterschrift über ihr Foto, Text über seinen Wortlaut in
  einem Fluss-Text). Auf der Seite gehen alle Blöcke mit Rang ≥ dem gewählten
  weg (samt Goldstrich über einem Textfeld); fest sind frühere Seiten, das
  Bleibende hier, spätere `vonHand`-Seiten und alles mit kleinerem Rang. Der
  Rest wird mit `restseiten(…, ersteFlaeche:)` gesetzt: zuerst in den freien
  Streifen UNTER dem untersten bleibenden Block (volle Breite, ab 70 pt Höhe;
  `flussseiten` gibt eine leere erste Seite zurück, wenn dort nichts ohne
  starken Beschnitt passt), dann Seite für Seite. Knopf unten „Ab hier neu
  aufbauen" bei gewähltem Foto/Text (Lebensbuch, nicht Vorwort) und im
  Kapitel-Menü. **Nicht gemessen:** auf einem Gerät; der freie Rest ist nur
  der Streifen unten — Lücken neben bleibenden Blöcken werden nicht gefüllt.
- **Text auf der Seite ändern wird gespeichert** (ab 1.0.24, gemeldet
  11/2026: „Ich suche nach wie vor nach der Bearbeitungsfunktion für einen
  Text. Vor allem möchte ich, dass diese Bearbeitung auch intern gespeichert
  wird. Nicht, dass beim Neuaufbau einer Seite plötzlich wieder der alte Text
  dort steht."). In einem Kapitel mit Einträgen setzt `wortlautSichern` den
  Text beim Neusetzen aus den EINTRÄGEN — eine Änderung nur im Kasten ging
  verloren. Jetzt `textSchreiben` → `textInEintrag` (Kapitelwerk): Das
  Kastenstück wird im Eintragstext ersetzt; ist der Kasten die Kopfzeile,
  wird der Titel gesetzt (ohne „ – Datum"). Findet sich kein Eintrag, sagt
  eine Meldung, dass die Änderung nur auf der Seite steht. Dazu unten
  „Text bearbeiten" bei gewähltem Textkasten (`eintrag(zuText:)` →
  `Blatt.eintrag`).
- **Wozu gehört eine Erinnerung?** (ab 1.0.24, Frage des Nutzers: „kann er …
  auch neben einem Bild stehen? Wenn ja … sicherstellen …, zu welchem Bild
  der Text gehört."). Ja: darunter ODER daneben (zur Außenkante). Jetzt ein
  Strich in der Akzentfarbe in der Fuge zwischen Text und Bild (daneben
  senkrecht über die Texthöhe, darunter kurz waagerecht über dem
  Textanfang), `.linie` mit `zuFoto` — wandert mit. Das Foto mit Erinnerung
  greift nicht mehr über (Zugabe 0), und der weiße Fotorand zählt zur Fuge
  (`notizluft`), sonst läge er auf dem Text.
- **Eingabefeld lesbar, Textliste vollständig** (ab 1.0.25, gemeldet
  11/2026 mit Bildschirmfoto: „Der Text ist leider nicht lesbar. Und in der
  Gesamtübersicht aller Texte werden immer nur 2 Reihen angezeigt."). Das
  `Formatfeld` (1.0.20) zeigte die Buchschrift in Druckfarbe und -größe —
  Nachtblau 11 pt auf dunklem Grund. Jetzt `Formatwerkzeug.lesbar` (nur in
  Formularen, nicht auf der Seite): Farbe `UIColor.label`, mindestens 16 pt;
  `massstab` vergrößert Größenmarken beim Zeigen und rechnet sie beim
  Zurückschreiben zurück (`Auszeichnung.gesetzt/auszeichnen(massstab:)`) —
  gespeichert wird unverändert. Die Textliste („Alle Texte") zeigt den ganzen
  Text statt zwei Zeilen.
- **Fett bleibt fett** (ab 1.0.26, gemeldet 11/2026: „Das wird dann aber
  automatisch wieder zurückgeändert."). Die Leiste setzte Fett über
  `fontDescriptor.withSymbolicTraits` und las es beim Zurückschreiben aus
  der Schrift. Eine auf einen Schnitt festgelegte Buchschrift (Lebensbuch:
  Iowan kursiv) bekam von iOS stillschweigend DIESELBE Schrift zurück — das
  Fett war nach dem Zurückschreiben weg. Jetzt eigene Merkmale am Text
  (`NSAttributedString.Key.kwFett/kwKursiv/kwSchrift`, `Auszeichnung`):
  `gesetzt` setzt sie aus den Marken, `auszeichnen` liest zuerst sie, dann
  die Schrift; die Leiste schaltet sie um. Hat eine Familie keinen fetten
  Schnitt, wird die Kontur verstärkt (`strokeWidth` −3, Seite und PDF).
  Das „Format" von iOS (`allowsEditingTextAttributes`) ist AUS — es kennt
  die Merkmale nicht, ein Wort ließe sich damit nicht wieder entfetten.
- **Vorwort: weniger Abstand um Fotos, einstellbar** (ab 1.0.26, gemeldet
  11/2026: „Gerade im Vorwort wird bei einem Foto ringsum zu viel Abstand zum
  Text gelassen."). Bis 1.0.25 rund um den Umriss 1,5 Fugen + 2 pt (gut
  6 mm, plus weißer Rand), dazu Fotos MITTIG in der Spalte (zwei schmale
  Streifen daneben, beide leer) und Text neben Fotos erst ab 38 % der
  Spaltenbreite. Jetzt: `Reisetag.vorwortabstand` (pt, Vorgabe 6, Regler
  0–24 im Vorwort-Blatt unter „Absätze", `Layoutautomat.vorwortabstand`),
  neue Fotos an der AUSSENKANTE ihrer Spalte (`vorwortseiten`,
  `vorwortFoto`), Text daneben ab 28 % / 50 pt. Stehende Fotos bleiben, wo
  sie sind; enger wird es beim nächsten Umfließen (Sichern im Blatt oder
  „Text neu umfließen lassen").
- **Zeilenabstand bis 0,5** (ab 1.0.27, gemeldet 11/2026: „einen exotischen
  Zeichensatz, bei dem selbst bei geringstmöglichem Zeilenabstand die Reihen
  noch zu weit auseinander sind"). Alle drei Regler (Typografie, Inspektor
  „Schrift an dieser Stelle", Vorwort) jetzt 0,5–2,6 in Schritten von 0,01
  (vorher 0,9 bzw. 1,0 als Untergrenze). Der Wert ist ein Faktor auf die
  Schriftgröße und wird als feste Zeilenhöhe gesetzt (`Schriftbild.attribute`,
  min = max) — darunter überlappen sich die Zeilen, das ist dann gewollt.
- **Bedienung nach dem Gegenstand, Funktionssuche** (ab 1.0.28, Ansage des
  Nutzers 11/2026: „die Bedienung der App [wird] immer unübersichtlicher …
  Funktionen, von denen ich weiß, dass sie vorhanden sind, [springen] mir
  nicht auf den ersten Blick entgegen … Dann frage ich dich und bin
  überrascht, in welchem Menü sie gelandet sind."). **Die Regel für jede neue
  Funktion:**
  - Plus (`hinzufuegenMenue`) = HINZUFÜGEN: Abschnitte „Texte" (Neuer Text,
    Text vor dem gewählten Foto, Alle Texte, Texte aus Datei), „Fotos"
    (Mediathek, Dateien, Fotoablage), „Auf die gewählte Seite"; Reisebuch-
    Erbe (Buch aufbauen, Reisespur, Fernweh) unter „Weitere Quellen".
  - „Ganzes Buch" (`gestaltenMenue`) = gilt für das ganze Buch: „Aufbau"
    (Vorwort, Kapitel und Zeitraster, Titel/Umschlag), „Aussehen" (Karten,
    Wetter, Vorlagen unter „Weitere"), „Neu verteilen" (Alles neu verteilen —
    bis 1.0.27 unter „Mehr"!), „Druck".
  - Kapitel-Menü unten rechts (`tagMenue`) = dieses Kapitel: „Inhalt",
    „Neu verteilen" (gesperrt → ausgegraut), „Kapitel" (Sperre, Seiten
    setzen, Seiten, Seite anfügen, Reisepunkte). Zeitung/Vorwort nicht mehr
    im Plusmenü.
  - „Mehr" = Prüfen, Ausgeben, Sichern, Hilfe.
  - **Funktionssuche** (`Views/BefehleView.swift`, Lupe oben, `Blatt.befehle`):
    Suchfeld über ~45 Funktionen in Alltagswörtern („fett", „aufrücken",
    „sperren", „zurückholen"); jede Zeile nennt, wo die Funktion sonst steht,
    und führt sie aus, wo es geht (sonst Weg als Hinweis, etwa bei Gesten).
    **Neue Funktionen dort eintragen.** Umschalten auf ein anderes Blatt: erst
    schließen, nach 0,45 s öffnen.
  - Unten bei gewähltem Foto zusätzlich „Text davor" (`Blatt.textVor`,
    `EintragView.textVor`: freier Eintrag 60 s vor der Aufnahme, kein
    `foto` — steht als eigenes Feld VOR der Bildgruppe; Antwort auf „Texte …
    auf einen ganzen Abschnitt von Bildern").
- **Kapitel sperren** (ab 1.0.28, Ansage des Nutzers 11/2026: „ein Kapitel,
  nachdem ich es fertig bearbeitet habe, so sperren können, dass es nicht
  versehentlich noch einmal zurückgesetzt [wird]"). `Reisetag.gesperrt`,
  Kapitel-Menü „Kapitel sperren (fertig)" / „Sperre aufheben"
  (`sperreUmschalten`), Schloss im Kapitel-Knopf und in der Kapitelliste.
  Geprüft in `seitenNeuSetzen` — JEDER Weg zum Neusetzen läuft dort durch
  (Neuanordnen, Alles neu verteilen, Stil, Muster, Wetter, Doppelte …) —,
  dazu Meldung in `neuAnordnen(erzwingen:)`, `abHierNeuVerteilen`,
  `abHierNeuAufbauen`; `kapitelNeuEinteilen` verweigert ganz, solange ein
  Kapitel gesperrt ist; `kapitelAuffrischen` setzt nicht neu (Meldung),
  Erinnerungen kommen trotzdem lokal ans Foto. Handarbeit bleibt möglich.
- **Kein Strich mehr zwischen Erinnerung und Foto** (ab 1.0.29, Ansage des
  Nutzers 11/2026: Beim Verschieben oder Vergrößern blieb der Strich aus
  1.0.24 stehen — „dass ich dann stattdessen auf diesen Strich verzichten
  kann"). `notizbloecke` setzt keinen mehr; vorhandene nimmt
  `erinnerungsstricheEntfernen` beim Öffnen des Buches einmal von allen
  Seiten (`.linie` mit `zuFoto`).
- **Schrift der vorhandenen Texte global ändern** (ab 1.0.29, gemeldet
  11/2026: „die Schriftgröße der bestehenden Texte zu den Fotos nachträglich
  global zu ändern … nur für jeden Text einzeln"). Ursache:
  `Layoutautomat.abweichung` schrieb ALLE Schriftwerte in jeden gesetzten
  Textkasten — „Schrift und Ausrichtung → Fließtext" erreichte keinen
  vorhandenen. Jetzt steht im Kasten nur, was vom Fließtext ABWEICHT. Für
  ältere Kästen: Typografie, Rolle Fließtext → „Auf alle vorhandenen Texte
  übertragen" (`textschriftAngleichen`: entfernt Familie, Größe,
  Zeilen-/Absatzabstand, Farbe, Kursiv, Versalien, Sperrung, Trennung aus
  allen `.text`-Kästen außer Vorwort und fetten Überschriften; Ausrichtung
  bleibt; Kästen wachsen bei Bedarf, `hoeheAnTextAnpassen`).
- **Alle Texte zum Kopieren** (ab 1.0.29, Ansage des Nutzers 11/2026: „alle
  Texte … an einer Stelle so anzeigen …, dass ich sie komplett markieren
  kann und kopieren"). `Views/TexteExportView.swift`, Text aus
  `alleTexteAlsText(mitUnterschriften:)` (Buchfolge: Vorwort; je Kapitel
  Zeitung, Meldungen, Einträge mit Kopfzeile — Erinnerungen benannt —,
  wahlweise Bildunterschriften; ohne Formatmarken). „Alles kopieren",
  Teilen. Erreichbar: Plusmenü → Texte, „Alle Texte" (Knopf oben),
  Funktionssuche.
- **Keine Zeitraum-Zeile unter dem Kapitel** (ab 1.0.29, Ansage des Nutzers
  11/2026 zu „1. Januar – 31. Dezember 2009" unter „2009": „komplett
  sinnfrei … ein Überbleibsel aus der Reisebuch-App … Die Möglichkeit einer
  zweiten Überschrift würde ich als Option aber gerne noch beibehalten.").
  `neuesKapitel` setzt `datumstext` nicht mehr; `lebenskopf` zeigt die
  Datumszeile nur, wenn eine eingetragen ist (sonst fiele sie auf den
  Datumsstil des Buches zurück). Vorhandene: `zeitraumzeilenEntfernen` beim
  Öffnen (nur Lebensbuch, nicht im Raster Lebensjahr — dort ist sie der
  Geburtstag) nimmt `datumstext == Zeitraum` und die `.datum`-Blöcke weg.
  Die zweite Überschrift (`unterueberschrift`) bleibt wie sie war.
- **Geburtstagsseiten im Kalenderjahr** (ab 1.0.29, Ansage des Nutzers
  11/2026: „Nachdem ich den Geburtstag eingegeben habe, soll jährlich an
  diesem Tag in den bereits vorhandenen Jahren automatisch eine Seite
  angelegt werden für die Zeitungsseite und eine zweite Seite mit Meldungen
  aus aller Welt.").
  - `Reise.geburtsdatum` (unabhängig vom Raster), `Reise.geburtstag`
    (Lebensjahr: Rasterbeginn), `geburtstagIm(tag)` → Datum und Alter, wenn
    ein Geburtstag ins Kapitel fällt (29.2. → 28.2.). Eingabe: Ganzes Buch →
    Kapitel und Zeitraster → Abschnitt „Geburtstag" (Name, Datum, Knopf
    „Geburtstagsseiten in allen Jahren anlegen").
  - `Layoutautomat.geburtstage` (gesetzt in `Reise.automat`); `lebensseiten`
    teilt den Fluss AM Geburtstag (Fotos nach `aufnahme`, Einträge nach
    `zeit`) und stellt `geburtstagsseiten` dazwischen; fällt er auf den
    Kapitelbeginn (Lebensjahr), stehen sie vorn mit dem Kapitelkopf.
    Mitten im Jahr bekommt die Zeitungsseite eine Seitenüberschrift
    („Dein 10. Geburtstag") statt der großen Jahreszahl, die Spalte links
    „Der Tag deines 10. Geburtstags".
  - Fehlt Zeitung oder Meldungen: PLATZHALTERSEITE mit grauem Hinweis, wie
    man einsetzt. **Steht im PDF, solange nichts eingesetzt ist** (sagt der
    Hinweis selbst).
  - `Seite.geburtstag` markiert sie. `geburtstagsseitenAnlegen` fügt sie in
    bestehende Kapitel ohne Neusetzen ein (gesperrte nicht);
    `geburtstagsseitenEinordnen` stellt sie vor die erste Seite mit einem
    Foto vom Geburtstag oder später (nie vor den Kapitelkopf) — benutzt
    auch von „Ab hier neu aufbauen" und „Ab der gewählten Seite neu
    verteilen", die Geburtstagsseiten wie Handarbeit stehen lassen.
    `geburtstagsseitenErneuern` nach „Fertig" in Zeitung und Meldungen,
    wenn das Kapitel sonst nicht neu gesetzt wird.
- **Das Datum der Mediathek geht vor** (ab 1.0.30, gemeldet 11/2026:
  Bildschirmfotos aus alten Videos, Zeitstempel danach mit Insta360Datum in
  der Mediathek geändert — Fotos von Apple sortiert sie richtig ein, die
  Chronik nach dem Erstellungstag). Ursache: `fotosAufnehmen` nahm das Datum
  zuerst aus der DATEI (EXIF); die Mediathek fragte es nur, wenn dort nichts
  stand. Geändert wird aber nur der Eintrag in der Mediathek. Jetzt: Hat das
  Foto einen Mediathekseintrag (`bild.kennung`) und die App Zugriff, gilt
  dessen `creationDate`, sobald es um mehr als 36 h vom EXIF-Datum abweicht
  (darunter ist es die Zeitzone — EXIF ist Ortszeit ohne Zone). Für schon
  eingelesene Fotos: Plusmenü → Fotos → „Datum aus der Mediathek abgleichen"
  (`aufnahmedatenAbgleichen`, Kapitelwerk): gleiche Schwelle, Foto samt
  Unterschrift/Erinnerung von den Seiten des alten Kapitels, ins neue
  (`tagIndex(fuer:)`, legt es bei Bedarf an), Fotos nach Zeit sortiert,
  Kapitel ohne Handarbeit neu gesetzt, die übrigen in der Meldung genannt;
  gesperrte Kapitel unberührt. Fotos aus Dateien (ohne Mediathekseintrag)
  erreicht das nicht.
- **Freie Texte erscheinen auch bei Handarbeit** (ab 1.0.31, gemeldet
  11/2026 mit Bildschirmfoto: „Was soll der Text am oberen Rand bedeuten?
  Das Kapitel trägt Handarbeit. Ich habe jetzt zweimal versucht, einen Text
  erstellen zu lassen, der vom Datum her vor ein angetipptes Foto sortiert
  werden sollte. Er erscheint aber leider nicht … Ich möchte … nicht die
  bereits arrangierten ersten Fotos wieder neu verschieben lassen."). Dieselbe
  Lücke wie bei Erinnerungen vor 1.0.21, nur für freie Texte:
  `kapitelAuffrischen` setzt ein Kapitel mit Handarbeit nicht neu.
  - `freienTextEinhaengen` (Kapitelwerk, aus `eintragSichern` bei Handarbeit
    oder Sperre): Ziel = erstes Foto des Kapitels auf einer Seite mit
    Aufnahme ≥ Zeitpunkt des Textes; der Text (`Layoutautomat.textfeld`:
    Goldstrich, Kopfzeile, Text wie im Fluss) steht ÜBER ihm, das Foto gibt
    oben einen Streifen ab (≤ 55 % seiner Höhe, Unterkante bleibt — so
    bleiben Unterschrift und Erinnerung, wo sie sind). Ohne späteres Foto:
    UNTER dem letzten. Nichts sonst auf der Seite bewegt sich.
  - Für ältere Texte, die nirgends stehen: Kapitel-Menü → „Fehlende Texte
    einsetzen (n)" (`fehlendeTexte`, `stehtAufSeite`), auch in der
    Funktionssuche. Nicht automatisch beim Öffnen — ein auf der Seite
    abweichender Wortlaut ergäbe sonst ein Doppel.
  - Nach der automatischen Textpflege wird ein Kasten mit genau dem alten
    Wortlaut mitgeändert (`textAufSeitenErsetzen`).
  - Die Meldung bei Handarbeit sagt jetzt, was gemeint ist („Im Kapitel …
    hast du Seiten von Hand gestaltet — deshalb setzt die App es nicht von
    selbst neu. Neue Texte und Erinnerungen kommen trotzdem gleich an ihre
    Stelle.").
- **Ein neues Foto in ein gestaltetes Kapitel** (ab 1.0.32, gemeldet
  11/2026: ein einzelnes Foto aus der Mediathek gewählt — Absturz; dazu die
  Sorge, ein erneutes Einlesen verschiebe alles). **Absturzursache NICHT
  gefunden** (kein Befund; aus dem Quelltext nicht abzulesen). Jetzt
  `Absturzspur`-Marken in `fotosAufnehmen` (je Foto, Neusetzen,
  Einschieben) — beim nächsten Absturz den Befund beim Start erfragen.
  Eigentliche Lücke: `fotosAufnehmen` setzt nur unberührte Kapitel neu; in
  einem Kapitel mit Handarbeit stand ein neues Foto auf KEINER Seite. Jetzt
  `fotoEinzelnEinsetzen` (Kapitelwerk) für bis zu 6 neue Fotos je Kapitel:
  Der Rahmen des zeitlichen Nachbarn (erstes späteres Foto auf einer Seite,
  sonst das letzte) wird geteilt — breit: nebeneinander, hoch: übereinander;
  das neue Foto vor einem späteren Nachbarn links/oben, hinter dem letzten
  rechts/unten; Wirkung des Nachbarn übernommen, Ausschnitt frisch. Bei mehr
  als 6 nennt der Bericht die Zahl und „Ab hier neu aufbauen".
- **Geänderter Text erscheint auch auf gestalteten Seiten** (ab 1.0.33,
  gemeldet 11/2026 mit Bildschirmfoto: Text über das Bearbeiten-Symbol
  geändert — „Beim Abspeichern erscheint aber nicht der neue Text aus dem
  Speicher an der Stelle, sondern weiterhin der alte."). `freienTextEinhaengen`
  fand den Eintrag an seiner Kopfzeile und hielt ihn für „steht schon da".
  Jetzt ruft `eintragSichern` bei Handarbeit/Sperre zuerst
  `eintragAufSeitenErneuern(vorher:nachher:)`: Kasten mit genau dem alten
  Wortlaut → neuer Text (über mehrere Kästen geteilt → erster bekommt alles,
  übrige Stücke ab 20 Zeichen gehen weg), Kopfzeile mit, Kasten wächst
  (`hoeheAnTextAnpassen`). Für schon gespeicherte Abweichungen: Kapitel-Menü
  „Texte auf den Seiten auffrischen (n)" (`veralteteTexte` = Kopfzeile steht
  da, Text nicht; `texteAufSeitenAuffrischen` setzt den gespeicherten Text in
  den Kasten direkt unter der Kopfzeile mit gleicher linker Kante und fügt
  fehlende ein; ersetzt „Fehlende Texte einsetzen"), auch in der
  Funktionssuche.
- **Emojis erscheinen auf der Seite** (ab 1.0.34, gemeldet 11/2026:
  „Leider werden Emojis im Text nicht auf den Seiten dargestellt. Im Speicher
  sind sie zwar vorhanden, aber sie werden nicht übernommen."). Für ein Emoji
  setzt iOS im Eingabefeld von selbst die Schrift „Apple Color Emoji";
  `Auszeichnung.auszeichnen` sah darin eine abweichende Schrift und schrieb
  `[schrift=Apple+Color+Emoji]` in den Text. Auf der Seite bekam das Emoji
  diese Schrift mit den Merkmalen der Grundschrift (Lebensbuch: kursiv) —
  und CoreText zeichnete nichts. Jetzt: `auszeichnen` übergeht Läufe in einer
  Emoji-Schrift (nur Fett/Kursiv/Unterstrichen zählen), `zerlegen` setzt eine
  Emoji-Schriftmarke als Grundschrift (CoreText greift selbst auf die
  Emoji-Schrift zurück), und `emojiMarkenAufraeumen` (Kapitelwerk) nimmt die
  Marken beim Öffnen des Buches einmal aus Einträgen, Vorwort, Zeitung,
  Meldungen, Unterschriften und Textkästen (`emojiMarkenEntfernen`, unter
  Linux geprüft). **Ursache aus dem Quelltext geschlossen, nicht gemessen.**
- **Ein gelöschter Text ist weg** (ab 1.0.35, gemeldet 11/2026: „Wenn ich
  einen Text durch Antippen lösche … verbleibt er trotzdem noch im Speicher
  und wird beim nächsten Texte neu aufbauen Befehl wieder an die Stelle
  gesetzt"). Dieselbe Lücke wie bei Erinnerungen (1.0.21) und Fotos (1.0.22):
  `blockLoeschen` nahm bei einem freien Textkasten nur den Kasten. Jetzt
  findet es den Eintrag (`eintrag(zuText:)`, nicht im Vorwort, nicht bei
  `zuFoto`) und ruft `freienTextLoeschen` (Kapitelwerk): Eintrag weg, dazu
  auf allen Seiten des Kapitels seine Textstücke (gleicher Wortlaut oder
  Stück ab 12 Zeichen), die Kopfzeile (mit Titel überall, nur-Datum nur
  direkt über einem gelöschten Stück — die kann ein anderer Text desselben
  Tages tragen) und den Goldstrich darüber. „Zurück" holt alles. Umgekehrt
  nimmt `eintragLoeschen` (Textliste, Editor) den Text bei Handarbeit/Sperre
  jetzt auch von der Seite.
- **„Text davor" lässt das Foto in Ruhe** (ab 1.0.35, Ansage des Nutzers
  11/2026: „dann soll sich die Größe und die Position und das Format des
  Bildes nicht ändern … bin ich ja sowieso an der Stelle dabei, die Seite
  per Hand zu gestalten … dass der Text nicht einfach in einem für ihn
  passenden, möglichst quadratischen Textfeld erscheint"). `EintragView.textVor`
  merkt das Foto in `Reisewerk.textBeiFoto` (nicht gespeichert);
  `eintragSichern` setzt einen solchen NEUEN Text nie neu (auch ohne
  Handarbeit), sondern `freienTextEinhaengen(_:beiFoto:)` legt ihn auf die
  Seite DIESES Fotos. Für alle freien Texte, die eingehängt werden, gilt
  jetzt: Das Foto bleibt unverändert (bis 1.0.34 gab es oben einen
  Streifen ab); `textfeldAufSeite` nimmt die schmalste Breite ab 110 pt, bei
  der der Text nicht höher als breit wird, und sucht im Satzspiegel (Raster
  8 pt) den freien Platz, der der Stelle über (bzw. unter) dem Foto am
  nächsten ist; ist nichts frei, liegt das Feld in der oberen linken Ecke
  des Fotos (Meldung sagt es). **Nicht gemessen:** auf einem Gerät; Album-
  seiten sind meist voll, dann liegt der Text über dem Foto.
- **Datumszeile löschen löscht nicht den Text; Datum und Strich nur auf
  Wunsch** (ab 1.0.36, gemeldet 11/2026 zu 1.0.35: „wird ein hinzugefügter
  Text leider auch mitgelöscht, wenn ich den entsprechenden Datumseintrag
  lösche … die Option, das Datum anzuzeigen und diesen unsinnigen Strich …
  standardmäßig deaktiviert lassen. Erst auf Bedarf … bei der Bearbeitung
  des Textes … aktivieren").
  - `blockLoeschen`: Ist der gelöschte Kasten die KOPFZEILE eines freien
    Textes (`kopfzeile` oder die alte `kopfMitDatum`, nicht der Text), geht
    nur sie samt Strich weg; im Eintrag werden Titel, `datumZeigen` und
    `strichZeigen` gelöscht, damit sie beim Neuaufbau nicht wiederkommen.
  - `Texteintrag.datumZeigen`/`.strichZeigen` (Vorgabe AUS, auch für ältere
    Einträge). `kopfzeile` = Titel, mit Datum nur bei `datumZeigen` (leer →
    keine Kopfzeile); `kopfMitDatum` = die alte Form (Textausgabe „Alle Texte
    zum Kopieren", Wiederfinden alter Kästen). Goldstrich im Fluss nur über
    Texten in `Layoutautomat.mitStrich` (gesetzt in `Reise.automat`),
    `textfeld(strich:)`.
  - Editor (`EintragView`, nur freie Texte): Abschnitt „Darstellung im Buch"
    mit beiden Schaltern. Auf gestalteten Seiten zieht
    `kopfUndStrichNachfuehren` nach (Kopfzeile über dem Text einsetzen/
    ändern/weg, Strich darüber; ist oben kein Platz, rückt der Text nach
    unten).
  - Beim Öffnen räumt `kopfzeilenAufraeumen` die alten Kopfzeilen mit Datum
    und die Striche über Texten ab, die beides nicht zeigen sollen; ohne
    Kopfzeile rückt der Text an ihre Stelle (wiederholbar, was gewünscht
    ist, bleibt). **Nicht gemessen:** auf einem Gerät.
- **Verschieben und Kopieren über die Kapitelgrenze** (ab 1.0.37, Ansage
  des Nutzers 11/2026: „ein bisschen schummeln … ein Foto, das im Januar
  eines Jahres geschossen wurde, auf die Dezemberseite des vorangegangenen
  Jahres vorziehen … Verschieben oder Kopieren offenbar nur kapitelweise").
  `Reisewerk.blockInsNachbarkapitel(_:richtung:kopie:)`: zurück auf die
  LETZTE Seite des vorigen Kapitels, vor auf die ERSTE des nächsten (Vorwort
  ist kein Nachbar; `nachbarkapitel`). Beim Verschieben gehen Unterschrift
  und Erinnerung mit; ein Foto wechselt `tag.fotos` (`fotoDemTagZuordnen`),
  das Aufnahmedatum bleibt — beim Neuverteilen steht es im neuen Kapitel
  hinten (Zeitfolge). Damit die Erinnerung mitkommt, ordnet
  `Reise.eintragKapitel` einen Eintrag mit `foto` dem Kapitel zu, in dessen
  `tag.fotos` das Foto steht (`kapiteleintraege`, `Reise.automat`); sonst
  nach Zeitpunkt. Im Blockmenü (Abschnitte „Verschieben" und „Kopieren")
  und im Inspektor unter „Auf welcher Seite", dazu in der Funktionssuche.
  **Achtung:** „Kapitel und Zeitraster → neu einteilen" ordnet wieder nach
  Aufnahmedatum — das Foto käme zurück. **Nicht gemessen:** auf einem Gerät.
- **Geburtstagsseiten auch in gesperrten Kapiteln** (ab 1.0.38, Ansage des
  Nutzers 11/2026: Kapitel gesperrt, „Für meine Fotos und die Texte soll das
  auch weiterhin gelten. Allerdings muss ich ja noch die Geburtstagsseiten
  erstellen. Dies soll bitte trotzdem möglich sein"). `geburtstagsseitenAnlegen`
  überspringt gesperrte Kapitel nicht mehr (fügt nur Seiten ein, setzt nichts
  neu); `geburtstagsseitenErneuern` (nach „Fertig" in Zeitung und Meldungen)
  legt sie an, wenn es noch keine gibt. Die Sperre schützt weiter alles
  andere (`seitenNeuSetzen`).
- **Meldungen auf einmal einlesen, Satz als Fluss** (ab 1.0.38, Ansage des
  Nutzers 11/2026: „Meldungen des Tages mit oder ohne Foto in die App
  hineinladen …, sodass diese automatisch eine Anordnung auf der Seite trifft,
  sodass man die Texte gut lesen kann und auch erkennen kann, welches Bild zu
  welchem [Text] gehört").
  - `Meldung.ausText` (unter Linux an Beispielen geprüft): Absätze (Leerzeile)
    = je eine Meldung, erste Zeile ≤ 90 Zeichen = Überschrift; ohne
    Leerzeilen jede Zeile eine Meldung; „1964 – …"/„1964: …" → Jahreszahl als
    Überschrift; Aufzählungszeichen fallen weg.
  - `KapitelseitenView`, Abschnitt „Mehrere Meldungen auf einmal": aus der
    Zwischenablage, aus einer Textdatei (derselbe `fileImporter`, Typen nach
    `textdateiwahl`), „Bilder der Reihe nach zuordnen" (Mehrfachwahl, an
    Meldungen ohne Bild in Reihenfolge, übrige Bilder als neue Meldungen).
    Leere Meldungen fallen beim Einfügen weg.
  - `meldungsseiten`: statt 2×2-Raster zwei Spalten im Fluss; jede Meldung ist
    ein Stück (`meldungsstueck`: Bild ≤ 34 % der Satzhöhe, 6 pt darunter
    Goldbalken + Überschrift, Text) und kommt in die niedrigere Spalte;
    zwischen Meldungen 4 Fugen. Ohne Bild nur so hoch wie der Text; lange
    Texte werden nicht mehr auf eine Viertelseite gekürzt.
  - **Nicht gemessen:** auf einem Gerät; wie Texte aus Webseiten (Wikipedia
    „Was geschah am …") tatsächlich zerlegt werden.
- **Druckhaus Bochum und Formatwechsel ohne Verlust der Gestaltung** (ab
  1.0.39, Ansage des Nutzers 11/2026: Saal reicht in der Seitenzahl nicht,
  Druck als Katalog beim Druckhaus Bochum; „Ich möchte diesen Prozess
  allerdings möglichst beschwerdefrei überstehen … dass von mir geplante
  Anordnungen doch nicht übertragen werden").
  - **Die Druckerei war NICHT eingetragen** — Vorlagen, die der Nutzer im
    Reisebuch gesichert hat, liegen in dessen Speicher; die Apps teilen ihn
    nicht. Jetzt `Model/Druckhausprodukte.swift` (in `Druckprodukt.alle`):
    „Softcover · Broschüre A4 hoch, PUR-Klebebindung", 210 × 297, 3 mm
    Beschnitt an allen Kanten (Einzelseiten, Datenformat 216 × 303),
    Sicherheitsabstand 3 mm, am Bund 5 mm, Seite 1 rechts, 40–400 Seiten in
    Viererschritten, Umschlag als Bogen 426 + B × 303 (Hälfte 210 × 297,
    3 mm). Bundstärke nur für 300 Seiten genannt (15,2 mm); die übrigen
    Stufen hochgerechnet (0,1013 mm je Blatt) — **vor dem Bestellen in den
    Produktdetails nachsehen**. Der WhiteWall-Satz zur Transparenz gilt nur
    noch für WhiteWall (`anbieter == "WhiteWall"` statt `!istSaal`).
  - **„Gestaltung behalten, Höhe verteilen"** (`Reisewerk.formatVerteilen`,
    am Ende von Kapitelwerk): Saal 210 × 270 → A4 210 × 297 hat den Faktor 1,
    `umrechnen` ließ alles oben stehen, unten blieben 27 mm leer. Jetzt erst
    `umrechnen`, dann jede Gruppe (Block + `anhaengsel`) mit ihrem
    Mittelpunkt vom alten auf den neuen Satzspiegel verschoben; Größe,
    Ausschnitt, Drehung, Ebene bleiben; seitenfüllende Blöcke (≥ 95 %)
    werden auf die neue Seite gezogen; Schmutztitel/Schlussseite nach der
    Seitenfläche; Vorwort fließt neu. Kein Neusetzen — gilt auch für
    gesperrte Kapitel. Im `Wechselblatt` als erster Knopf (nur bei
    unähnlichen Formaten), in „Vorlage anwenden" als Weg `verteilen`
    (`vorlageAnwenden(formatVerteilen:)`). **Nicht gemessen:** auf einem
    Gerät; wie die verteilten Seiten aussehen.
- **Foto auf die gewählte Seite stürzte ab; zuletzt eingelesene Fotos
  finden** (ab 1.0.40, gemeldet 11/2026: „ein Foto auf eine bestimmte Seite
  zu importieren … jedes Mal … stürzt die App ab"; „mir gesagt wird, dass
  diese bereits im Projekt enthalten seien. Ich finde sie aber an keiner
  Stelle … zu den zuletzt hinzugefügten Fotos springen … und diese aktiviert
  sind"; neue Bilder „unter einem bestehenden Bild platziert").
  - **Absturz (aus dem Quelltext geschlossen):** `BildAusFotosView` (Plus →
    „Auf …" → „Bild aus der Mediathek") — `Fotowahl` schloss sich im
    Delegaten selbst (`picker.dismiss`), und nach dem Einsetzen schloss das
    Blatt noch einmal (`schliessen()`). Der zweite Befehl traf das Fenster
    darunter, während das Einsetzen noch lief — dieselbe Falle wie bei der
    Schriftwahl (1.0.19). Jetzt `Fotowahl(selbstSchliessen: false)`, das
    Blatt schließt EINMAL sofort nach der Auswahl, die Seite wird vorher
    gemerkt, das Einsetzen läuft statisch am Werk weiter. Ebenso
    `KapitelseitenView` (schloss über `mediathekFuer = nil` UND im
    Delegaten). `FotoeinfuhrView`/`GrafikEinfuehrView` schließen nicht selbst
    und behalten `selbstSchliessen = true`. **Nicht gemessen** auf einem Gerät.
  - `Reisewerk.zuletztEingelesen` (nicht gespeichert): `fotosAufnehmen` merkt
    neue UND übersprungene Fotos (Zuordnung über `idNachKennung` /
    `idNachAufnahme`). `Views/ZuletztView.swift` (Plus → Fotos → „Zuletzt
    eingelesene Fotos (n)…", Funktionssuche): je Foto Vorschau, Datum,
    Fundort (`fundort`/`fundortText`: Seite, „im Kapitel, aber auf keiner
    Seite", Fotoablage); antippen → `fotoZeigen` (Kapitel, Seite,
    `sprungZuSeite`, Foto gewählt); nicht auf einer Seite → „Auf eine Seite
    bringen" (`fotoAufSeiteBringen`: aus der Ablage ins Kapitel nach Datum,
    ohne Handarbeit Neusetzen, sonst `fotoEinzelnEinsetzen`). Nach jedem
    Einlesen wird das erste neue Foto gezeigt und gewählt; der Bericht nennt
    den Weg zur Liste.
  - `fotoEinzelnEinsetzen` legt das neue Foto OBENAUF (Ebene max + 1).
- **Weiße Bilder, träges Verschieben** (ab 1.0.41, gemeldet 11/2026 mit
  Bildschirmfoto: „Häufig werden die Bilder nur weiß angezeigt und erhalten
  erst wieder einen Inhalt, wenn ich die Zoom-Stufe der Seite verändert habe
  … dass die App recht träge reagiert, wenn ich ein Bild anfasse und es
  verschieben möchte").
  - `Ladebild`: Lag das Bild beim ersten Zeichnen im Vorrat, kehrte die
    Aufgabe zurück, ohne es festzuhalten; räumte der `NSCache` (120 Bilder,
    Speicherdruck) danach auf, blieb das Feld leer, bis sich der Schlüssel
    änderte — beim Zoomen (Kante hängt am Maßstab). Jetzt wird auch der
    Vorratstreffer in `geholt` gehalten, ein älteres Bild (andere Kante)
    bleibt bis zum neuen stehen, das Holen versucht es bis zu dreimal.
  - Verschieben (`SeitenflaecheView.verschieben`): Bis 1.0.40 schrieb jedes
    Bildpunkt-Ereignis ins Buch (`schiebeMitUnterschrift` → `reise`
    veröffentlicht, alle sichtbaren Seiten neu, Blocksuche über alle Kapitel,
    Sichern neu geplant). Jetzt läuft nur die Ansicht mit (`ziehVersatz` für
    `ziehGruppe` = Block + `anhaengsel`, auch die Griffe); geschrieben wird
    EINMAL beim Loslassen. Größe ändern und Drehen schreiben weiter je
    Ereignis. **Nicht gemessen:** auf einem Gerät; ob das reicht.
- **„Buchdatei wird geschrieben" bleibt stehen; Datei wird geprüft** (ab
  1.0.42, gemeldet 11/2026: „Allerdings weiß ich nicht, ob die Datei am Ende
  wirklich in Ordnung ist. Denn die Statusnachricht … geht leider nicht von
  alleine weg."). Ursache (`ReiseView.buchSichern`, ebenso
  `RegalView`-Einlesen): Die Anzeige-Aufgabe liest den Stand alle 200 ms;
  beim Abbruch am Ende wacht sie aus `Task.sleep` noch einmal auf — NACH
  `arbeit = nil` — und setzte den letzten Stand wieder. Jetzt nach dem
  Schlaf `guard !Task.isCancelled else { break }`. Dazu: Die fertige Datei
  wird mit `Buchdatei.pruefen` wieder geöffnet und gezählt; die Meldung nennt
  Name, Bilder, Größe und „vollständig" (oder was fehlt), danach öffnet das
  Teilen-Blatt. Im Regal („Alle Bücher sichern") gilt eine Datei erst nach
  bestandener Prüfung als gesichert. **Nicht gemessen:** auf einem Gerät.
- **Neue Fotos nach Datum einordnen, freie Seiten rücken nach** (ab 1.0.43,
  Ansage des Nutzers 11/2026 vor einem großen Nachimport: „Wäre es nicht
  möglich, die Fotos, die auf einer unbearbeiteten Seite eingefügt würden,
  so zu verwenden, dass sie die anderen Fotos weiter nach hinten schieben?
  Also, wenn auf einer Seite schon Text ist, habe ich sie bearbeitet. Wenn
  noch nicht, können die Fotos ab da doch auch neu angeordnet werden.").
  - `Reisewerk.neueFotosEinordnen(kapitel:neu:)` (Ende von Kapitelwerk):
    Seite FEST = `Seite.vonHand` ODER Text darauf (jeder `istText`-Block außer
    Bild-/Kartenunterschrift — also auch Kapitelkopf, Erinnerung) ODER
    Geburtstagsseite; sonst FREI. Lücke = Zahl der festen Seiten davor. Jedes
    neue Foto kommt in die Lücke hinter der letzten festen Seite, deren
    frühestes (altes) Foto nicht später ist (nie vor eine feste erste Seite).
    Die freien Seiten einer betroffenen Lücke werden mit ihren Fotos plus den
    neuen per `restseiten` (alle anderen Fotos und alle Texte ausgeschlossen)
    nach Datum neu gesetzt; ohne freie Seite entstehen neue Seiten genau
    dort. Feste Seiten bleiben Bit für Bit.
  - `fotosAufnehmen`: In Kapiteln mit Handarbeit ersetzt das das Einschieben
    neben den Nachbarn (`fotoEinzelnEinsetzen`, höchstens 6) für ALLE neuen
    Fotos. **Gesperrte Kapitel fasst das Einlesen nicht mehr an** (bis 1.0.42
    teilte es dort Nachbarfotos); ihre neuen Fotos stehen in „Zuletzt
    eingelesene Fotos" (`Einfuhrbericht.imGesperrten`). „Auf eine Seite
    bringen" nutzt zuerst `neueFotosEinordnen`, dann wie bisher
    `fotoEinzelnEinsetzen`.
  - **Nicht gemessen:** auf einem Gerät; die Einordnung nimmt an, dass die
    festen Seiten in sich zeitlich geordnet sind (frühestes Foto je Seite).
- **Platzhalter-Seiten am Kapitelende** (behoben 1.0.43, gemeldet 11/2026
  mit Bildschirmfoto: „Seit einigen Versionen werden am Ende eines
  Jahreskapitels mehrere dieser unsinnigen Seiten eingefügt … die zwei dafür
  vorgesehenen Seiten … sind auch bereits angelegt"). Ursache:
  `wortlautSichern` holte bei einem Kapitel OHNE Texteinträge ALLEN Text von
  den Seiten als Kapiteltext zurück (`Neuverteilung.fliesstexte`) — auch die
  grauen Hinweise der Geburtstags-Platzhalter und die Texte von Zeitung und
  Meldungen. Der Satz hängte den Kapiteltext ans Kapitelende; jedes weitere
  Neusetzen sammelte ihn erneut ein, er vermehrte sich. Jetzt: Geburtstags-
  seiten zählen nicht mit, und Stücke, die nur aus Platzhalter- oder
  Zeitungs-/Meldungstext bestehen, fallen heraus (`Model/Platzhalterreste.swift`,
  Muster unter Linux geprüft). Beim Öffnen räumt `platzhalterResteEntfernen`
  den Kapiteltext auf, entfernt außerhalb der Geburtstagsseiten Kästen mit
  Platzhalter-Hinweis (nur solche — Zeitungsseiten anderer Stile tragen
  echte Texte ohne Geburtstagsmarke), leere Seiten fallen weg, Kapitel ohne
  Handarbeit werden neu gesetzt. **Nicht gemessen:** auf einem Gerät.
- **Bundseite tauschen** (ab 1.0.44, Ansage des Nutzers 11/2026 nach dem
  Wechsel von Saal — Seite 1 LINKS, Innenseite des Umschlags — zum Druckhaus
  Bochum — Seite 1 RECHTS: „dass eine linke Seite rechts ist … Ich habe
  jetzt instinktiv an der Innenfalz mehr Abstand gelassen … dass der Inhalt
  einer Seite komplett nach rechts oder links wandert"). `bundseiteTauschen`
  (Kapitelwerk): je Seite dx = Seitenbreite − rechte Kante − linke Kante
  aller Blöcke, also tauschen linker und rechter freier Rand die Plätze;
  nichts wird gespiegelt, Anordnung und Größen bleiben; Blöcke ≥ 95 % der
  Seitenbreite (Hintergründe) bleiben und zählen nicht. Ganzes Buch → Druck →
  „Bundseite tauschen" (alle Seiten / gewählte Seite), Kapitel-Menü →
  „Bundseite tauschen (gewählte Seite)", Funktionssuche. „Zurück" nimmt es
  zurück. **Nicht automatisch** beim Produktwechsel — ob eine Seite von Hand
  einseitig gestaltet wurde, weiß die App nicht. **Nicht gemessen:** auf
  einem Gerät.
- **Schließen sichert den Text** (ab 1.0.45, gemeldet 11/2026: „Manchmal
  gehen Texte, die ich eingebe, einfach verloren, wenn ich nach dem Eingeben
  das Fenster schließe"). `EintragView` und `VorwortView` sicherten nur über
  „Sichern"; Wegwischen des Blatts und „Abbrechen" verwarfen ohne Rückfrage.
  Jetzt merken beide den Ausgangsstand (`ausgang`); schließt sich das Blatt
  mit Änderungen ohne Sichern (`onDisappear`, `erledigt == false`), wird
  gesichert — im Texteditor samt dem noch nicht übernommenen Diktat
  (`diktat.zwischentext`). „Abbrechen" fragt bei Änderungen: Sichern /
  Verwerfen / Weiter schreiben. Leere neue Texte werden nicht angelegt.
  **Nicht gemessen:** auf einem Gerät.
- **mybuchdruck als Druckprodukt** (ab 1.0.46, Ansage des Nutzers 11/2026:
  „Ich habe noch ein weiteres Druckhaus gefunden. Lege ein neues
  Verlagsformat an! Die Dicke des Buchrückens soll die App anhand der
  Beispielwerte selbst berechnen."). `Model/Mybuchdruckprodukte.swift`:
  „Hardcover · DIN A4 hoch, kaschiert (Premium Bilderdruck matt 150 g)",
  210 × 297, 3 mm Beschnitt ringsum, Einzelseiten, Seite 1 rechts, 4–848
  Seiten in Viererschritten. Sicherheitsabstand 6 mm vom Endformat (das
  Datenblatt nennt im Bild 9 mm, im Text „ca. 6 mm vom Druckdatenrand" —
  genommen das Vorsichtigere), am Bund ebenso. Umschlag kaschiert: Hälfte
  216 × 302 (206 Deckel + 10 Gelenk), 20 mm Einschlag ringsum (Druckdaten
  472 + R × 342). **Rücken = Seiten × 0,081 mm + 5 mm** — die 0,081 mm je
  Seite gehen aus allen fünf Konfigurator-Werten genau auf (300 S. 24,30 …
  500 S. 40,50 mm Buchblock, unter Linux nachgerechnet), die 5 mm sind zwei
  Pappen à 2,5 mm. Gilt nur für dieses Papier.
- **mybuchdruck nachrecherchiert (1.0.47).** Der Buchrückenrechner rechnet
  „Seiten ÷ 2 × Grammatur × Volumen ÷ 1000", bei Fadenheftung × 1,08 — genau
  die 0,081 mm je Seite aus den Beispielwerten; `buchblock` nutzt jetzt diese
  Formel (Grammatur/Volumen als Parameter). HF-01 ist Fadenheftung (im Namen).
  Einzelseiten und unbedruckter Vorsatz (Seite 1 rechts) bestätigt, 6 mm vom
  Endformat bestätigt. Pappe: Angaben 2 mm/2,5 mm widersprüchlich, Datenblatt
  2 × 2,5 = 5 mm bleibt. **Bund: keine Angabe der Druckerei** — 10 mm als
  Prüfwert eingetragen; wenn mybuchdruck einen Wert nennt, ihn hier ersetzen.
- **Hintergrund je Kapitel (1.0.48).** `Reisetag.hintergrund` (leer = Buch).
  Rangfolge Seite → Kapitel → Buch, entschieden NUR in `Buchseite.grund(_:)`;
  `kapitelgrund` wird in `seitenfolge` vergeben (`kapitelgruendeVergeben`).
  Wer einen Hintergrund auflöst, fragt `grund` — nie wieder
  `seite.hintergrund ?? gestaltung.hintergrund` nachbauen. Bogen am
  Kapitelwechsel mit verschiedenen Gründen: jede Seite füllt ihr Bild für
  sich (`ueberDoppelseite = false`), statt zwei halbe Bilder zu zeigen; von
  Hand gesetzte Seitengründe bleiben unberührt. Ein neu gewähltes Foto (oder
  Art → Foto) setzt `ueberDoppelseite = true` (Ansage: Bild soll sich über
  beide Seiten erstrecken); der Schalter bleibt für Ausnahmen. Beim
  Buchhintergrund: Liste „Je Kapitel" und „Überall denselben Hintergrund"
  (entfernt Kapitel- und Seitengründe). Inspektor: Zeile „Hintergrund des
  Kapitels".
- **Hintergrundbild aus Dateien (1.0.49,** Ansage des Nutzers 11/2026: „für
  die Hintergrundbilder auch Dateien einlesen können und nicht nur den
  Zugriff auf die Fotogalerie"). `HintergrundView`, Abschnitt „Bild": neben
  „Aus den Fotos des Buches" der Knopf „Bild aus Dateien…" (`fileImporter`,
  Bilder und PDF — erste Seite). Abgelegt über `grafikAblegen` als GRAFIK
  (kein Kapitel, nicht nach Datum verteilt), danach Art Foto, über die
  Doppelseite, Ausschnitt voll. Der Wähler hängt an `HintergrundView` selbst,
  nicht im Fotoraster-Blatt (kein doppeltes Schließen, Lehre 1.0.17/1.0.19).
  Die Doppelsuche zählt Hintergrundbilder als benutzt
  (`DuplikateView.benutzteFotos`); `bezuegeUmbiegen` biegt ohnehin jede
  Kennung im ganzen Buch um.
- **Bearbeitete Fotos ersetzen ihr Original (1.0.50,** Ansage des Nutzers
  11/2026: „Wenn ein Bild den gleichen Titel und Zeitstempel hat, dann soll
  geprüft werden, ob ein Neuimport anders ist und dann das Original ersetzen
  … in Größe und Position genau an derselben Stelle"). `Dienste/Fotoersatz.swift`,
  aufgerufen in `fotosAufnehmen` VOR den alten Doppel-Prüfungen.
  - Vorgänger (`vorgaenger`): gleicher Mediathekseintrag (eine Bearbeitung
    in „Fotos" behält ihn) ODER gleiche Aufnahmesekunde + gleicher
    Namenskern (`namenskern`: ohne Endung, klein, „IMG_E" → „IMG_"). Der
    Name ist Pflicht, sobald beide Seiten einen haben — sonst ersetzte ein
    Serienbild derselben Sekunde das Original. `Foto.name` gibt es erst ab
    1.0.50; für ältere Fotos wird der Name am Mediathekseintrag
    nachgeschlagen (`originalFilename`), sonst gilt „gleiche Sekunde und
    Maße". Grafiken (Vorwort, Zeitung, Hintergründe) nie.
  - Vergleich (`gleichesBild`, abseits des Hauptfadens): gleiche Bytes →
    gleich; sonst 64 × 64-Fassungen, gleich bei mittlerer Abweichung < 1,5
    und größter < 40 (je Kanal, 0–255) und gleichem Seitenverhältnis.
    Grund: Die Mediathek kann dasselbe Bild anders verpackt herausgeben.
    **Schwellen nicht gemessen** — ersetzt es Unverändertes oder übersieht
    eine kleine Retusche, hier nachjustieren.
  - Ersatz (`fotoErsetzen`): neue Datei unter DERSELBEN Foto-Kennung, Maße
    neu; Datum/Ort bleiben (nur Fehlendes ergänzt); Blöcke behalten Rahmen,
    Drehung, Ebene, nur der Ausschnitt wird begrenzt. Alte Datei erst beim
    Schließen weg (`spaeterLoeschen`), „Zurück" holt das Original. Der
    Bericht zählt `ersetzt`; die Fotos stehen in „Zuletzt eingelesene Fotos".
- **Größe, Drehung, Ausschnitt und Zoom nur in der Ansicht (1.0.51,**
  gemeldet 11/2026: „dass die App leider etwas träge reagiert, zum Beispiel
  wenn ich Fotos verschiebe oder die Größe von Textfeldern ändere"). Was
  1.0.41 fürs Verschieben tat, gilt jetzt für alle Gesten in
  `SeitenflaecheView`: Zwischenstand in `vorschauBlock`/`ziehRahmen`/
  `ziehAusschnitt`/`ziehDrehung`, gezeichnet über `vorschau(_:)` (Block und
  Griffe; beim Drehen drehen Unterschrift/Erinnerung um `drehMitte` mit —
  dieselbe Rechnung wie `Reisewerk.drehe`), geschrieben EINMAL beim
  Loslassen (`groesseAendern`/`drehen`/`ausschnittSchieben`/`bildZoomen` mit
  `endgueltig`), aufgeräumt in `gestenendeAufraeumen` → `vorschauBeenden`.
  Dazu `BlockInhaltView.kantenmass`: Während der Größenänderung bleibt die
  Bildauflösung die vom Aufsetzen — sonst sprang `Bildschaerfe.kante` alle
  paar Punkte auf die nächste 200er-Stufe und das Foto wurde jedes Mal neu
  geholt und entpackt. Der Inspektor zeigt die neuen Maße erst nach dem
  Loslassen. **Nicht gemessen:** auf einem Gerät; ob das Verschieben selbst
  noch durch etwas anderes bremst (der Körper der Seite läuft je Bildpunkt).
- **Seitenzoom über UIKit (1.0.52,** gemeldet 11/2026: „Auch das Zoomen der
  Seiten ist jedes Mal eine müßige Aufgabe, weil ich mehrfach anfassen muss,
  bevor etwas passiert."). Das SwiftUI-`MagnifyGesture` als
  `simultaneousGesture` am Bühneninhalt (Reisebuch 1.0.28) verlor den
  Wettstreit mit dem Schiebeerkenner des `ScrollView` immer wieder.
  `Views/Zweifingerlupe.swift`: unsichtbare Ansicht im Hintergrund des
  Bühneninhalts, sucht beim Einhängen die `UIScrollView` in ihren
  Oberansichten und hängt dort einen `UIPinchGestureRecognizer` an
  (gleichzeitig mit allen Erkennern erlaubt; `shouldBegin` = 
  `seitenzoomErlaubt`). Während des Zooms ist das Schieben der Rollfläche aus
  (`panGestureRecognizer.isEnabled`). Phase, Faktor und Aufsetzpunkt gehen in
  `ReiseView.lupenbewegung` — DIESELBE Rechnung wie für die SwiftUI-Geste
  (`lupe`/`lupenanker` während, `zoomAuf` am Ende). Die SwiftUI-Geste bleibt
  als Rückfall, nur wenn keine Rollfläche gefunden wurde
  (`lupeAngebracht == false`); nie beide zugleich. **Nicht gemessen:** auf
  einem Gerät; ob SwiftUI den `ScrollView` wirklich als `UIScrollView` in der
  Kette der Oberansichten baut (sonst greift der Rückfall, und es ist wie
  vorher).
- **Zoomen immer, ohne Springen (1.0.53,** Ansage des Nutzers 11/2026: „ein
  Zoom auf der Seite [geht] nur …, wenn kein Textfeld und kein Bild aktiviert
  ist. Das ändere bitte. Ein Zoomen soll jederzeit möglich sein, denn das
  Heranziehen eines Bildes mache ich sowieso gegebenenfalls mit dem
  Schieberegler. Auch ist es so, dass beim Zoomen die Seite verspringt und
  zunächst eine andere angezeigt wird.").
  - `ReiseView.seitenzoomErlaubt` ist immer `true`. Der Zweifinger-Zoom des
    Ausschnitts (`SeitenflaecheView.zoomgeste`) hängt nicht mehr an der
    Ziehfläche (Funktion bleibt ungenutzt stehen); der Ausschnitt geht über
    den Regler „Vergrößerung" im Inspektor. Texte in Inspektor, Handbuch und
    Bedienungskarte angepasst. **Nicht wieder an zwei Finger hängen.**
  - Liegt der erste Finger auf einem gewählten Block, wird seine
    Ziehbewegung verworfen, sobald ein Zoom beginnt
    (`Zweifingerlupe.zoomzaehler`/`zoomLaeuft`, verglichen mit
    `zoomstandBeimAufsetzen` in `ziehen`) — sonst wanderte der Block mit.
  - Springen: Bis 1.0.52 rollte die Bühne nach dem Zoom per `scrollTo` auf
    eine SEITE mit Anker; der `LazyVStack` kennt die Lage nicht gebauter
    Seiten nur geschätzt. Jetzt setzt `Lupengriff.rollen(soll:)` den
    `contentOffset` der `UIScrollView` direkt aus `Zoomanker.sollversatz`
    (Ursprung des Inhalts im Sichtfeld → Versatz = Lage des Trägers −
    Soll, geklemmt). Angewandt im `layoutSubviews` des Trägers (derselbe
    Durchgang, in dem der neue Maßstab gesetzt wird — kein Bild mit falscher
    Seite dazwischen) und nachgereicht nach 0/50/150/300 ms, solange niemand
    selbst schiebt. `scrollTo` nur noch als Rückfall ohne Rollfläche.
    **Nicht gemessen:** auf einem Gerät; ob `adjustedContentInset` und die
    Lage des Trägers so stimmen (Soll/Ist steht unter „Bedienung prüfen").
- **Sichern abseits der Bedienung (1.0.54,** gemeldet 11/2026: „Die App wird
  vom Gefühl her immer träger. Wäre es denn eine Option, die Speicherung der
  zugehörigen Dateien kapitelweise vorzunehmen? Ich bin schließlich erst im
  6. Jahr von insgesamt 18."). Bis 1.0.53 lief nach JEDER Änderung (900 ms
  später) `sofortSichern` auf dem Hauptfaden: das ganze Buch als JSON
  kodieren, eingerückt, und schreiben — die Arbeit wächst mit jedem Kapitel,
  und solange sie lief, stand die Bedienung. Jetzt:
  - `Ablage.schreibreihe` (seriell): `imHintergrundSichern` (selbsttätig,
    aus `Reisewerk.geplantSichern`) kodiert UND schreibt dort;
    `Ablage.sichern` (ausdrücklich: `sofortSichern`, Buchdatei, Start)
    wartet per `sync` auf dieselbe Reihe — so überschreibt nie ein älterer
    Stand einen jüngeren. Auf dem Hauptfaden bleibt nur die Kopie von
    `reise` (Werttyp, kostet nichts).
  - JSON ohne Einrückung (`kodierer`, nur noch `.sortedKeys`) — gut ein
    Drittel kleiner; ältere Dateien liest `leser()` unverändert.
  - **Kapitelweise Dateien NICHT gebaut:** Buchdatei, iCloud-Abgleich mit
    Konfliktlösung (`Wolke`, `geaendertAuf`), Regal und Vorlagen gehen von
    EINER Datei je Buch aus; das zu teilen wäre ein Umbau des Speicherformats
    mit Gefahr für die Daten, und das Schreiben bremst seit 1.0.54 die
    Bedienung ohnehin nicht mehr. Wie lange es dauert und wie groß die Datei
    ist, steht in Einstellungen → Tempo („Buch sichern"). Erst wenn dort
    Sekunden stehen oder die Bedienung trotzdem hängt, weitersuchen — dann
    zuerst bei dem, was jede Änderung im HAUPTFADEN über das ganze Buch tut
    (`reise` veröffentlicht sich, `seitenfolge` über alle Kapitel,
    `block(id)` sucht über alle Kapitel).
- **Kein Sprung ans Buchende nach dem Zoom (1.0.55,** gemeldet 11/2026: „Ich
  bearbeite hier gerade ein Kapitel 2016 und die App springt ständig ans Ende
  des Buches."). Ursache (aus dem Quelltext geschlossen): der direkte
  Versatz aus 1.0.53 (`Lupengriff.rollen`) rechnete die Lage ABSOLUT vom
  Buchanfang (`Zoomanker.sollversatz` = Rand + Reihe × Schritt). Jede
  Abweichung des Modells vom wirklich gebauten `LazyVStack` wächst mit der
  Reihennummer; tief im Buch lag das Ziel hinter dem Ende, die Klemme stellte
  die Rolle ans Ende. Jetzt rollt `zoomAuf` wieder per `scrollTo` auf die
  Reihe unter den Fingern (relativ, Fehler bleibt in dieser Seite), dazu ein
  zweites `scrollTo` nach 120 ms, wenn die Nachbarseiten gebaut sind (gegen
  „zunächst eine andere Seite"). `Lupengriff`/`rollen` bleiben im Quelltext,
  werden aber nicht mehr gerufen. **Lehre: Nie einen absoluten Versatz aus
  einem Modell der Reihenhöhen setzen — der Fehler multipliziert sich mit der
  Seitenzahl.** **Nicht gemessen:** auf einem Gerät; ob das kurze Bild einer
  anderen Seite beim Zoomen damit ganz weg ist.
- **Zwei Arbeiten, die mit dem Buch wuchsen (1.0.56,** gemeldet 11/2026: „Die
  App ist wieder sehr viel träger geworden … Ich habe jetzt 7 Jahre
  abgespeichert und habe quasi noch 10 vor mir. Die Dateigröße ist bereits
  bei 4,8 GB angelangt."). Aus dem Quelltext gefunden, nicht gemessen:
  - **Regal las nach jedem Sichern alle Bücher neu** (nur mit iCloud):
    `NSMetadataQuery` meldet die eigene Änderung, 2 s später lief
    `neuLesen` → `Ablage.alle()` → JEDES Buch-JSON entziffert, auf dem
    Hauptfaden. Jetzt überspringt `spaeterNachlesen` das, solange ein Buch
    offen ist (`offen != nil`); das Regal wird beim Schließen gelesen.
  - **`reise.foto(id)` suchte linear durch alle Fotos**, und die Seiten
    fragen das je Zeichnen und je Bild mehrfach. Jetzt `Reisewerk.foto(_:)`
    mit Stellenvorrat (`fotostellen`): Treffer werden an der Liste geprüft
    (gleiche Kennung an der Stelle), sonst einmal neu aufgebaut; eine
    unbekannte Kennung bei gleicher Länge sucht wie früher linear, ohne
    Neuaufbau. Alle `werk.reise.foto(` in `Views/` sind `werk.foto(`.
    Modellcode (`Reise.foto`, `fotoIndex`) unverändert.
  - Die 4,8 GB sind die Bilder (`Bildarchiv`, Originale), nicht das JSON;
    die Größe selbst bremst die Bedienung nicht. **Nicht gemessen:** auf
    einem Gerät; ob das die Trägheit war. Nächster Schritt, wenn nicht:
    Einstellungen → Tempo → „Befund kopieren" vom Nutzer holen.
- **Vorschaudateien — die gemessene Ursache der Trägheit (1.0.57).** Der
  Nutzer schickte 11/2026 Einstellungen (Regal, Zahnrad) → Tempo: „Bild von
  Platte: 112× · zusammen 11.5 s" (≈ 100 ms je Bild), „Buch sichern: 31 ms ·
  1742 KB JSON", „Buch öffnen: 141 ms · 19 Tage, 1272 Fotos", „Regal lesen:
  80 ms". Sichern/Öffnen/Regal sind es also NICHT; jedes Vorschaubild wurde
  aus dem Original (Ø ~4 MB, HEIC) entpackt, und der Vorrat (120 Bilder,
  räumt bei Speicherdruck) holte es beim Blättern/Zoomen immer wieder.
  `Dienste/Vorschaudateien.swift`: je Foto EINMAL eine Fassung mit 1600 px
  langer Kante (JPEG 0,85; PNG bei Transparenz) unter `Caches/Vorschauen/
  <Reise>/<datei>.vorschau.jpg|png` — nicht in iCloud, darf von iOS gelöscht
  werden (entsteht dann neu). `Bildarchiv.vorschau` liest für Kanten
  ≤ 1600 aus ihr (`Vorschaudateien.quelle`, legt sie bei Bedarf an), größer
  und PDF (`fuerAusgabe`) weiter aus dem Original. Beim Öffnen eines Buches
  legt `Vorschaudateien.vorbereiten` alle fehlenden im Hintergrund an (je
  Buch nur ein Lauf; Dauer steht unter Tempo „Vorschauen anlegen"). Der Name
  hängt am Dateinamen des Originals — ein ersetztes Foto (1.0.50) hat einen
  neuen und damit eine neue Vorschau. **Nicht gemessen:** auf einem Gerät;
  Erwartung: „Bild von Platte" je Bild im einstelligen ms-Bereich, sobald
  „Vorschauen anlegen" durchgelaufen ist. **Lehre: erst die Tempo-Zahlen
  holen, dann bauen** — vier Fassungen (1.0.51–1.0.56) suchten woanders.
- **Schmucktext (1.0.58,** Ansage des Nutzers 11/2026: „eine weitere Art von
  Textfeld … Zunächst … für die Titelseite … auch auf anderen Seiten … über
  den anderen Elementen der Seite …, also über Fotos, Hintergrund und
  eventuell anderen Texten … Schriftgröße …, Schriftart, Farbe und
  Schattierung … weitere visuelle Effekte … Glamour und Wow").
  - KEIN neuer `Blockinhalt`: ein `.text`-Block mit
    `abweichung.zier: Zierwerk?` (`Model/Zierwerk.swift`), erkannt an
    `Block.istSchmucktext`. Er erbt damit Anfassen, Drehen, Schrift,
    Umschlag und PDF. Effekte: Verlauf (Schriftfarbe oben → zweite Farbe
    unten), Kontur, Schlagschatten (Versatz/Weichheit), Leuchten, Deckkraft
    — alle Längen als ANTEIL der Schriftgröße. Fertige Stile
    (`Zierwerk.stile`: Gold, Silber, Neon, Kino, Feuer, Eis, Prägung,
    Schlicht mit Schatten) setzen Effekte UND Schriftfarbe.
  - Gezeichnet in `Seitensatz.zeichneText` → `zeichneZier` (Bildschirm UND
    PDF): Leuchten als Hof zweimal, dann Kontur + Füllung in EINER
    Transparenzebene mit dem Schlagschatten (wirft den Umriss des Ganzen);
    Umfärben über `sourceIn`. Schattenmaße × Gerätemaßstab wie beim
    einfachen Schatten. **Nicht gemessen:** Vorzeichen des Schattenversatzes
    (ob „nach unten" auf Gerät/PDF wirklich unten ist) — falls verkehrt,
    `height:` in `zeichneZier` umdrehen.
  - Obenauf über `Seite.sortiert` (Schmucktext immer zuletzt, unabhängig
    von `ebene`) — Bühne, Treffer beim Antippen und PDF folgen `sortiert`.
  - Ausgenommen: `Neuverteilung.fliesstexte` (sonst Kapiteltext-Doppel),
    `textschriftAngleichen`, Eintragsabgleich in `textSchreiben` (Text
    steht nur im Block). „Wieder wie global" behält die Effekte.
  - Anlegen: Plus → „Auf …" → „Schmucktext (über allem)" und im Inspektor
    ohne Auswahl (`schmucktextHinzufuegen(aufSeite:)`: „Dein Titel", Gold,
    54 pt fett, mittig, 86 % Satzbreite); auf Titel-/Rückseite als
    Umschlagblock (`eigenflaeche`). Inspektor: Abschnitte „Schmucktext:
    fertige Stile", Farbverlauf, Kontur, Schatten, Leuchten; Größe bis
    400 pt. Funktionssuche: „Schmucktext".
- **Hänger des Hauptfadens (1.0.59,** Befund des Nutzers 12/2026: Tempo
  „Bild von Platte: 8 ms", „Buch sichern: 31 ms", „Regal lesen: 78 ms",
  „Buch öffnen: 127 ms" — und trotzdem „sehr zeitaufwändig … weil so viele
  Verzögerungen stattfinden"). Die Einzelzeiten sind also gut; was bleibt,
  ist Arbeit auf dem Hauptfaden, die keine Tempo-Zeile misst.
  - `Dienste/Haengerwache.swift`: Hintergrundfaden schickt alle 100 ms einen
    leeren Auftrag an den Hauptfaden; > 0,2 s Verspätung = Hänger. Tempo
    zeigt „Hänger (längster)" mit Anzahl, Summe und `letzterGriff` beim
    längsten. Gestartet in `Regal.oeffnen`. **Erst diese Zeile holen, bevor
    weiter gesucht wird.**
  - `letzterGriff`/`letzteBuehne` NICHT mehr `@Published`: Sie werden bei
    jedem Tipp und jedem Gestenbeginn/-ende geschrieben und zeichneten damit
    jedes Mal alles neu, was am Werk hängt.
  - `textUeberlauf` nur bei echter Änderung schreiben (jede beim Blättern
    erscheinende Seite schrieb `nil` → Neuzeichnen der Bühne je Seite);
    ebenso `textBearbeitung`/`gewaehlteSeite` beim Tippen.
  - Kein `automat` mehr im Bühnenkörper: `seitenfolge` nahm für die
    Schlussseite `automat.schlussseite()` (= Verzeichnis aller Fotos + alle
    Einträge geordnet, je Aufruf, mehrmals je Zeichnen); jetzt direkt
    `Reise.leereSchlussseite`. `werk.automat.istLebensbuch` in Ansichten →
    `werk.istLebensbuch` (nur der Stil).
  - **Nicht gemessen:** auf einem Gerät.
- **Springen nach einem Handgriff (1.0.60,** gemeldet 12/2026: „Die App
  springt … grundsätzlich immer auf benachbarte Seiten, wenn ich eine Aktion
  auf einer Seite ausgeführt habe … Zumal es dann wieder einige Zeit dauert,
  bis ich die richtige Stelle herangezoomt habe.").
  - Rückkopplung geschlossen: `onChange(of: tagImBlick)` setzt
    `gewaehlterTag`, und `onChange(of: gewaehlterTag)` →
    `springeZuGewaehltem` rollte an den Kapitelanfang, sobald `tagImBlick`
    inzwischen anders stand (Kapitelgrenze in Bildmitte; `reiheInDerMitte`
    rechnet mit dem Reihenmodell, das tief im Buch abweicht, siehe 1.0.55).
    Jetzt merkt `tagVonDerBuehne`, welche Wahl die Bühne selbst getroffen
    hat — die rollt nie. Kapitelliste und Sprünge rollen weiter.
  - **Sprungwache** (`Zweifingerlupe.Lenker`, KVO auf `contentOffset`): jede
    Bewegung > ½ Bildschirmhöhe in einem Schritt ohne Finger, Schwung oder
    Zoom → Tempo „Sprung der Seite" mit Anzahl, Weg und `letzterGriff`.
    Programmatische Sprünge setzen vorher `letzterGriff` („Sprung an den
    Kapitelanfang", „Sprung zu einer Seite", „Zoom mit zwei Fingern").
    **Wenn es weiter springt: diese Zeile holen** — sie nennt den Handgriff.
  - **Nicht gemessen:** auf einem Gerät; ob das die einzige Ursache war.
- **Die gemessenen Hänger und Sprünge (1.0.61).** Tempo-Befund des Nutzers
  12/2026 mit 1.0.60: „Hänger (längster): 16.3 s · 779× über 0,2 s,
  zusammen 2280.2 s · beim längsten: Kante oben an Foto …", „Sprung der
  Seite: 6× · zuletzt 15913 pt nach: Sprung an den Kapitelanfang
  (Kapitelwahl)"; dazu „Die Momente des Stillstands … beruhen nicht darauf,
  dass ich nichts gemacht hätte, sondern dass die App nicht reagiert."
  - **Hänger:** `Reise.kapitelbeginn` rechnete mit dem Kalender (Monats-
    differenz + Prüfschleifen) und wird je TEXTEINTRAG gefragt
    (`eintragKapitel` → `kapiteleintraege`) — bei jedem Zeichnen 19× in
    der Kapitelliste (`TagZeile` zählt Texte), 2× im Kapitel-Menü
    (`fehlendeTexte`/`veralteteTexte`), im Automaten. Wächst mit jedem
    Text. Jetzt `Kapitelvorrat` (je Tag gemerkt, gesperrt, verworfen bei
    anderem `Zeitraster`; dafür `Zeitraster: Hashable`). **Nicht
    gemessen**, ob das alle Hänger erklärt — nächster Befund zeigt es.
  - **Sprünge:** Jede Änderung von `gewaehlterTag` rollte an den
    Kapitelanfang; gesetzt wird er aber auch beim Sichern eines Textes
    (`eintragSichern`), beim Verschieben ins Nachbarkapitel und von der
    Bühne. Jetzt rollt NUR `Reisewerk.kapitelsprung` (gesetzt von der
    Kapitelliste und `tagHinzufuegen`); `onChange(of: kapitelsprung)` in
    `ReiseView`. **Nie wieder an `gewaehlterTag` ein Rollen hängen.**
- **Nach dem Zoom anteilig nachstellen (1.0.62,** gemeldet 12/2026 mit
  Tempo: „Sprung der Seite … zuletzt 3369 pt nach: Zoom mit zwei Fingern" —
  „Schon wieder ein heftiger Sprung."; sonst seit 1.0.61 „wesentlich
  flüssiger", 10–12 Hänger, längster ~0,9 s). Das `scrollTo` auf die Reihe
  aus `Zoomanker` (1.0.55) trifft nur so gut wie das Reihenmodell. Jetzt
  merkt `Zweifingerlupe.Lenker` beim Aufsetzen den Punkt unter den Fingern
  als ANTEIL der Inhaltsgröße (`zoomAnteil`, aus dem Träger) und seine
  Bildschirmstelle (`zoomFinger`); nach dem Zoom (`ReiseView.zoomAuf(…,
  vonFingern: true)` → `Lupengriff.nachZoomRollen`) wird derselbe Anteil der
  NEUEN Trägergröße an dieselbe Stelle gestellt — im `layoutSubviews` des
  Trägers bei neuer Größe, Nachreichen bis 350 ms. Fehler bleibt unter der
  nicht mitwachsenden Fuge/Beschriftung einer Reihe, wächst nicht mit der
  Seitenzahl (anders als der absolute Versatz von 1.0.53). Die Sprungwache
  zählt dieses eigene Nachstellen nicht (`eigenesRollenBis`). Der
  Prozent-Knopf rollt weiter per `scrollTo`. **Nicht gemessen:** auf einem
  Gerät.
- **Sprungwache sieht auch nach dem Zoom hin (1.0.63,** gemeldet 12/2026 mit
  1.0.62: Nach dem Zoom keine Sprünge mehr gezählt, aber „danach habe ich
  einen Text unter ein Foto gesetzt und es größer gezoomt … Dabei ist die
  App zweimal um mehrere Seiten versprungen" — „Dann wundert mich, dass das
  nicht aufgezeichnet ist."). 1.0.62 nahm nach jedem Zoom 0,8 s lang ALLES
  von der Wache aus (`eigenesRollenBis`) und verschluckte so die Sprünge.
  Jetzt ist nur der eigene `setContentOffset` ausgenommen (`eigenerSchritt`,
  synchron um den Aufruf); was in der Nachstellzeit (1,2 s) sonst verschiebt
  (vermutlich SwiftUI, das seine Lage wiederherstellt), wird gezählt
  („… während des Nachstellens, zurückgestellt") UND sofort wieder an den
  gemerkten Punkt gestellt. Nachreichen jetzt bis 1,0 s. Eigene große
  Schritte stehen unter Tempo „Nachstellen nach Zoom". **Nicht gemessen:**
  auf einem Gerät; die Ursache der beiden Sprünge — der nächste Befund
  sagt, ob sie aus der Nachstellzeit stammen.
- **Zweite Vorschaustufe 2400 px (1.0.64,** auf Wunsch des Nutzers 12/2026
  nach „Bild von Platte: 171× · zusammen 12.6 s" ≈ 74 ms je Bild beim
  starken Hineinzoomen). `Vorschaudateien.grosseKante = 2400`: Kanten
  1601–2400 kommen aus `<datei>.gross.jpg|png`, angelegt erst beim ersten
  Bedarf (nicht in `vorbereiten`) — nur gezoomte Bilder kosten Platz
  (~1 MB). Über 2400 (Hintergrund über die Doppelseite bis 2800) und PDF
  weiter aus dem Original. **Nicht gemessen:** auf einem Gerät.
- **Nach dem Zoom nur SwiftUI rollen lassen, auf die GEMESSENE Reihe
  (1.0.65,** gemessen 12/2026 mit 1.0.64: „Sprung der Seite: 16× · zuletzt
  109567 pt nach: Zoom mit zwei Fingern (während des Nachstellens,
  zurückgestellt)", „Hänger (längster): 1.5 s … beim längsten: Tipp ins
  Leere" — „Die Sprünge nerven mich wirklich.").
  - **Lehre: Den `contentOffset` der UIKit-Rollfläche unter einem
    SwiftUI-`ScrollView` NIE von außen setzen.** SwiftUI stellt danach seine
    eigene gemerkte Lage wieder her (hier fast die ganze Buchlänge), und
    jedes Gegenstellen wird ein Ringen. 1.0.62–1.0.64 (`Lupengriff`,
    anteiliges Nachstellen) sind damit gescheitert; der Code steht noch,
    wird aber nicht mehr gerufen.
  - Jetzt: `Reihenlage` (Zoomanker.swift) — jede gebaute Reihe meldet ihren
    Rahmen im Raum `buehneninhalt` (`reihenmelder`, `GeometryReader` ins
    Merkfeld, kein Zustand). Beim Aufsetzen merkt `gesteBeginnen` die Reihe
    unter den Fingern (`zoomReihe`). Nach dem Zoom `scrollTo(diese Kennung,
    anchor:)` mit a = (y' − f)/(h' − V) je Achse (Blatt wächst mit,
    Beschriftung `Buehnenmasse.beiwerk` nicht), dazu das zweite `scrollTo`
    nach 120 ms. Damit ist die Reihe GEMESSEN statt aus dem Modell
    geschätzt (der Fehler von 1.0.55), und gerollt wird nur von SwiftUI.
    Nach dem Zoom `reihenlage.leeren()`.
  - Sprungwache: Rollen bis 0,8 s nach einem `scrollTo` der Bühne zählt als
    „Nachstellen nach Zoom" (`Zweifingerlupe.erwartetBis`), nicht als Sprung.
  - Hänger beim Tippen: Das Kapitel-Menü zählte bei JEDEM Zeichnen
    `fehlendeTexte` + `veralteteTexte` (alle Texte gegen alle Kästen,
    Textvergleich). Jetzt Knopf ohne Zahl; gezählt wird beim Antippen.
  - **Nicht gemessen:** auf einem Gerät.
- **Umschlag: Gelenk und eigene Schutzzone (1.0.67,** gemeldet 12/2026:
  „Ich habe das Gefühl, dass die Titelseite falsch dargestellt wird …
  Schnittmarkierungen … sehr weit innen"). Nachgemessen am Datenblatt
  mybuchdruck (hc_a4.pdf, Seite 2): Hälfte 216 × 302, 20 mm Einschlag
  ringsum, Bogen 472 + R × 342 — **stimmte**. Die Schnittlinie 20 mm innen
  ist bei kaschiertem Hardcover die Deckelkante, um die der Einschlag
  geschlagen wird. Was fehlte: Die Zeichnung bemaßt jede Hälfte als
  **206 mm Deckel + 10 mm Gelenk** am Rücken, und der Umschlag hat einen
  eigenen Sicherheitsabstand („mindestens 25 mm vom Rand des
  Druckdatenformats" = 5 mm vom Endformat).
  - `Umschlagvorgabe.gelenk`/`.sicherheit` (mybuchdruck 10/5), nachgeschlagen
    über `umschlag.tabellenvorlage` in `Umschlagmass.gelenk` — nicht
    gespeichert, gilt also auch für Bücher mit schon gewähltem Produkt.
  - `Umschlagmass.satzspiegel(…, ruecken:)` zieht das Gelenk an der
    Rückenkante ab (Titelseite `.links`, Rückseite `.rechts`,
    `Buchseite.rueckenlage`) — der Titel steht mittig auf der sichtbaren
    Deckelfläche statt 5 mm zum Rücken versetzt.
  - `Reise.schutzzone(_ buchseite)` ist die EINE Stelle für Linie, Marke
    und Druckprüfung. Bis 1.0.66 rechneten Schutzzone und
    `ueberDerSchnittkante` auf dem Umschlag mit dem Buchformat (210 × 297
    statt 216 × 302) und dem Innenseiten-Abstand.
  - Bühne: Gelenk als grau getönter Streifen; Zeile unter dem Umschlag nennt
    Hälfte, Rand ringsum und Gelenk. **Nicht gemessen:** auf einem Gerät.
- **Hintergrundbild über die Doppelseite zu weich (1.0.68,** gemeldet
  12/2026: „in der Vorlage gestochen scharf … eingebunden … wesentlich
  unschärfer … ob es tatsächlich reicht für den Ausdruck").
  - **Druck:** `Bildguete.druck.kante` war 3600 — eine Doppelseite mit
    Anschnitt misst 426 mm und braucht für 300 dpi 5031 Bildpunkte; es kamen
    215 dpi an. Jetzt `druck` 6400, `voll` 8400 (Umschlagbogen bis gut
    520 mm = 6100). Da jedes Bild seine Kante seit 1.0.70 aus dem Rahmen
    rechnet (`zieldpi`), trifft der Deckel nur große Flächen.
    `Auftrag.bildkante` folgt `Bildguete.vorgabe.kante` statt einer eigenen
    Zahl. PDF als Hintergrund: erste Seite mit 6000 statt 3000 gerastert.
  - **Bildschirm:** `HintergrundFlaeche.hintergrundkante` ohne das
    Pixelbudget von `Bildschaerfe` (das ist für viele Textkästen gedacht):
    Doppelseite bis 4400, Einzelseite bis 3000 Bildpunkte.
  - **Nicht gemessen:** auf einem Gerät; Speicher beim PDF-Schreiben mit
    6400er-Bildern (rund 115 MB je Bild, nacheinander).
- **Verschluckte letzte Zeile im Textkasten (1.0.69,** gemeldet 12/2026
  mit Bildschirmfoto aus dem Vorwort, Handschrift: „unten links wird text
  verschluckt, und ich weiß nicht, ob das woanders auch noch so ist" — linke
  Spalte endet „… ein bisschen", rechte beginnt „allem um …").
  - Ursache (aus dem Quelltext geschlossen, nicht gemessen): Geteilt wird
    mit `passtBis` (echter `CTFrame`), der Kasten aber mit `Textmass.hoehe`
    gebaut (`CTFramesetterSuggestFrameSizeWithConstraints` + 1 pt). Bei
    fester Zeilenhöhe und hohen Ober-/Unterlängen nennt die zweite Messung
    zu wenig; die letzte Zeile wird nicht gezeichnet.
  - `Textmass.hoehe` prüft jetzt mit einem `CTFrame` nach und wächst in
    Vierteln der Zeilenhöhe, bis alles gesetzt wird (höchstens 12 Schritte).
    Gilt für JEDEN Aufrufer (Fluss, Vorwort, Textfelder, Anpassen).
  - Beim Öffnen `vorwortUeberlaufBeheben`: fällt aus einem Fließtextkasten
    des Vorworts etwas heraus (`Textpassung.pruefe`), fließt das Vorwort
    einmal neu. Andere Kästen werden NICHT von selbst vergrößert (könnte
    Gestaltetes überdecken) — dafür Druckprüfung bzw. „Befunde der
    Druckprüfung rot umranden" mit „Rahmen anpassen (n)".
  - **Nicht gemessen:** auf einem Gerät; ob das die Ursache war.
- **Letzte Zeile über dem Foto fehlte weiter (1.0.70,** gemeldet 12/2026
  mit zwei Bildschirmfotos zu 1.0.69: „An dieser besagten Stelle hängt es
  immer und wenn ich das Foto verschiebe, dann fällt eine andere Zeile
  weg."). Es fehlte jedes Mal genau die letzte Zeile des Kastens, den das
  FELD begrenzt (über dem Foto, am Spaltenende). Ursache (aus dem
  Quelltext geschlossen): `vorwortUmflossen`/`vorwortseiten` teilten in der
  Feldgröße und kappten den Kasten auf die Feldhöhe; gezeichnet und geprüft
  wird aber abzüglich `Gestaltung.textinnenabstand` (je Seite 2 × Rand),
  und der Kopf allein wird neu getrennt. Jetzt `Layoutautomat.vorwortStueck`:
  teilen in der Textfläche, Kopf für sich messen (`Textmass.hoehe` + 2 ×
  Rand), passt er nicht ins Feld, mit einer halben Zeile weniger neu teilen
  (höchstens 8 Mal); der Rest geht ins nächste Feld. Beim Öffnen fließt das
  Vorwort je Buch EINMAL neu (`vorwortUeberlaufBeheben`, Merker in
  `UserDefaults` `vorwortfluss-1.0.70-<id>`). **Nicht gemessen:** auf einem
  Gerät; ob beim Nutzer ein Innenabstand gesetzt ist.
- **Statistik des Buches (1.0.71,** Ansage des Nutzers 12/2026: „Ich
  möchte für das Buch eine Statistik angezeigt bekommen. Wie viele Fotos
  enthalten sind, wie viele Wörter und wie viele Buchstaben.").
  `Dienste/Buchstatistik.swift` zählt über `werk.seitenfolge`, also was
  GEDRUCKT wird: Fotos je Kennung einmal (Kopien extra als „mit Kopien"),
  Grafiken getrennt, dazu alle Fotos des Buches (Unterschied = auf keiner
  Seite). Text je Block über `Seitensatz.inhaltstext` ohne Marken;
  Platzhalter-Hinweise (`Platzhalterreste.hatHinweis`) zählen nicht. Wort =
  Stück zwischen Leerraum mit mindestens einem Buchstaben oder einer
  Ziffer; Buchstabe = `Character.isLetter`. Dazu Zeichen mit/ohne
  Leerzeichen, Seiten, Textfelder und je Abschnitt (Umschlag, Vorwort,
  Kapitel). `Views/StatistikView.swift`, Mehr → „Vor dem Druck" →
  „Statistik des Buches…", Funktionssuche „Statistik". **Nicht gemessen:**
  auf einem Gerät; wie lange das Zählen bei 18 Kapiteln dauert (läuft auf
  dem Hauptfaden, beim Öffnen des Blatts).
- **Die verschluckte Zeile — Ursache Bildschirmrundung (1.0.72,** gemeldet
  12/2026 nach 1.0.69, 1.0.70 und 1.0.71 mit Bildschirmfoto: „sind wir
  jetzt an dieser Stelle wieder in einer Schleife gefangen? … es ist alles
  beim Alten geblieben."). 1.0.69 (Höhe nachmessen) und 1.0.70 (Innenabstand)
  haben NICHT geholfen. Was blieb: Messen, Teilen, Prüfung und PDF rechnen
  mit `block.rahmen.breite` (im Vorwort eine Spaltenbreite wie 237,64 pt);
  die Bühne legt die Seite in Seitenpunkten an und vergrößert sie danach
  (`scaleEffect`) — SwiftUI rundet den Rahmen des `Textkasten` vorher auf
  das Pixelraster (iPad: 0,5 pt), `bounds` ist z. B. 237,5 pt. Blocksatz mit
  eigener Silbentrennung packt jede Zeile auf Bruchteile eines Punktes
  voll; in der schmaleren Breite bricht eine Zeile anders, der Text braucht
  eine Zeile mehr, und die letzte fällt aus dem genau bemessenen Kasten.
  Nur auf dem Bildschirm, nur bei bis an die Kante gefüllten Kästen,
  wandernd mit dem Foto. Jetzt: `Textkasten.groesse` = Größe des Blocks,
  `TextkastenView.draw` zeichnet darin statt in `bounds` (Text- und
  Unterschriftkästen in `BlockInhaltView`). **Lehre: Nie mit der Größe
  einer SwiftUI-Ansicht setzen, wenn mit der Modellgröße gemessen wurde —
  die Rundung reicht für eine Zeile.** **Nicht gemessen:** auf einem Gerät;
  aus dem Quelltext geschlossen wie die beiden Versuche davor.
- **Durchsichtige PNG und PDF (1.0.73,** Frage des Nutzers 12/2026:
  „Kann die App PDF-Dateien mit transparentem Hintergrund bzw. PNG-Dateien
  mit transparentem Hintergrund eben auch transparent darstellen?" — dann
  „Bitte setze beides um."). PNG kamen schon mit Alphakanal durch (Ablage,
  Vorschau, `jpegEingebettet` lässt sie aus); zunichte machte es der weiße
  Fotorand des Lebensbuchs (weißes Rechteck unter dem ganzen Bild) und im
  PDF die weiße Fläche unter dem Schatten.
  - `pdfseiteAlsBild` rastert nicht mehr auf deckendes Weiß
    (`opaque = false`, keine Füllung) — gilt für PDF-Seiten als Buchseite
    und für Grafiken/Hintergründe aus PDF. **Schon eingelesene PDF bleiben
    weiß**; neu einlesen.
  - `Foto.durchsichtig: Bool?` (nil = nicht nachgesehen), gesetzt von
    `Dienste/Durchsicht.swift`: ohne `HasAlpha` → nein, sonst 160-px-Fassung
    und Alphawerte (< 240 irgendwo = ja; ein deckendes PNG mit Kanal
    behält seinen Rand). Im Hintergrund beim Öffnen und in
    `geplantSichern` (jede Änderung), solange ein Foto ohne Befund ist.
  - `Block.wirkung(_:durchsichtig:)`: Fotorand des BUCHES gilt nicht für
    durchsichtige Bilder; ein am Block gesetzter Rand gewinnt. Aufgelöst
    über `Reisewerk.wirkung(_:)` (Bildschirm, Inspektor, Unterschriftfuge)
    bzw. `Reise.wirkung(_:)` (PDF). **Wer die Wirkung eines Fotos braucht,
    fragt diese, nicht `block.wirkung(gestaltung)`.** `Block.umriss` rechnet
    weiter mit dem Buchrand (Prüfung etwas strenger als nötig).
  - PDF: Ein durchsichtiges Bild ohne Rand wirft den Schatten aus dem Bild
    (Transparenzebene mit Schatten), nicht aus einer weißen Fläche. Der
    Bildschirm tat das schon (`schattenwurf` folgt dem Alpha).
  - Inspektor: Hinweis unter „Weißer Rand", warum er 0 zeigt.
  **Nicht gemessen:** auf einem Gerät.
- **Nachwort (1.0.74,** Ansage des Nutzers 12/2026: „Nun brauche ich
  tatsächlich noch einen letzten Bereich des Buches, nämlich das Nachwort.
  Im Endeffekt sollen hierfür dieselben Regeln wie für das Vorwort
  gelten."). `Reisetag.nachwort` (Datum 31.12.2200 = letztes gültige
  `Tagesdatum`, steht in der sortierten Liste hinten; `Reise.nachwortIndex`,
  `nachwortdatum`). **Alle Fragen „ist das ein Kapitel?" fragen jetzt
  `Reisetag.sonderteil` (Vorwort ODER Nachwort)** — Satz
  (`vorwortseiten`/`vorwortUmflossen`), Umfließen nach jeder Änderung,
  `wortlautSichern`, Zeitraum, Geburtstage, Nachbarkapitel,
  `kapitelNeuEinteilen` (behält beide), Fotos-Kapitel-Zuordnung. Name über
  `sonderteilname`. Schrift/Abstand in denselben Feldern
  (`vorwortschrift`, `vorwortabstand`); ein NEUES Nachwort übernimmt die
  des Vorworts. Bearbeitet in `VorwortView(nachwort: true)` (`Blatt.nachwort`),
  erreichbar über Ganzes Buch → Aufbau → „Nachwort…", Kapitel-Menü
  („Nachwort bearbeiten…", „Text neu umfließen lassen") und Funktionssuche.
  `vorwortSichern(…, nachwort:)`, `vorwortEntfernen(nachwort:)`,
  `vorwortUeberlaufBeheben` läuft über beide. Kapitelliste und Fotoeinfuhr
  nehmen Vor-/Nachwort nicht mehr als Zeitraum. **Wer ein Neues
  „Sonderkapitel" anfasst: `sonderteil` fragen, nie `vorwort` allein.**
  **Nicht gemessen:** auf einem Gerät.
- **Leerzeilen in Vor- und Nachwort bleiben (1.0.75,** gemeldet 12/2026:
  „wenn ich per Hand Leerzeilen eingefügt habe, [verschwinden] diese sofort
  wieder … Hier kann ich aber eine solche Überprüfung offenbar nicht
  ausschalten"). Ursache: `VorwortView.sichern` entfernte bei JEDEM Sichern
  (auch beim Schließen) alle Leerzeilen, solange „Leerzeilen zwischen
  Absätzen behalten" aus war (Regel aus 1.0.17) — und der Schalter war
  `@State`, stand also bei jedem Öffnen wieder auf aus. Jetzt entfernt das
  Sichern NIE etwas. `ohneLeerzeilen` läuft nur noch beim Knopf „Aus der
  Zwischenablage anfügen" (Schalter „Leerzeilen beim Einfügen … entfernen",
  `@AppStorage`, Vorgabe an) und auf Knopfdruck „Alle Leerzeilen
  entfernen". **Keine stille Umformung des Textes beim Sichern wieder
  einbauen.** Schon entfernte Leerzeilen kommen nicht zurück.
  **Nicht gemessen:** auf einem Gerät; Leerzeilen an einer Spalten- oder
  Feldgrenze fallen beim Teilen weg (wie bisher).
- **Doppeltes Stück am Ende des Vorworts (1.0.76,** gemeldet 12/2026 mit
  Bildschirmfotos: „Irgendwie wird im Vorwort am Ende noch einmal ein Stück
  wiederholt."). Auf der Seite stand ein ALTER Fließtextkasten („noch lange
  begleiten darf … Dein Papa", `vonHand`), dessen Wortlaut nicht
  zeichengenau im Vorworttext stand — Leerzeilen unterschieden sich (Sichern
  entfernte sie bis 1.0.74, Änderungen auf der Seite trugen sie mit).
  `imVorwortfluss` hielt ihn für einen eigenen Kasten, ließ ihn stehen, und
  der Text floss darum herum. Jetzt: Wortlaut zählt auch, wenn er bis auf
  Leerraum und Formatmarken im Text steht (`fliesskern`), und
  `vorwortWortlaut` findet das Stück ebenso (`bereichOhneLeerraum`, Regex
  Wort `\s+` Wort). Beim Öffnen fließen Vor- und Nachwort einmal neu
  (Merker `vorwortfluss-1.0.76-<id>`). **Lehre: Fließtext nie nur
  zeichengenau wiedererkennen.** **Nicht gemessen:** auf einem Gerät; die
  Ursache des Unterschieds ist aus dem Bild geschlossen.
- **Absturz beim Druck-PDF (1.0.77,** gemeldet 12/2026 mit
  Bildschirmfoto: „Die Buchdatei ist jetzt über 7 GB groß und leider stürzt
  die App beim Erstellen des Druck-PDFs ab." — „Zwei Dateien", 394 Seiten,
  Balken bei etwa 50 %, also nach rund 35 Innenseiten). Ursache aus dem
  Quelltext geschlossen, nicht gemessen: Die Seitenschleifen in
  `Buchausgabe` (`pdf`, `broschuere`, `doppelseitenPdf`) laufen als EIN
  langer asynchroner Lauf ohne `autoreleasepool`; was UIKit/ImageIO beim
  Zeichnen eines Bildes zurücklegen (entpacktes Bild bis 6400 px ≈ 160 MB,
  JPEG-Daten aus `jpegEingebettet`), blieb liegen. Jetzt hat jede Seite und
  in `zeichneSeite` der Hintergrund und jeder Block einen eigenen Pool.
  Dazu `Absturzspur` je Seite („PDF schreiben (Innenteil): Seite n von N —
  k Foto(s)", mit freiem Speicher). **Stürzt es wieder ab: den Befund beim
  Start holen** — steigt der freie Speicher nicht mehr ab, liegt es an
  einer einzelnen Seite, sonst am PDF-Kontext selbst (dann Datei in Teilen
  schreiben). Die Größe der Buchdatei (Originale) spielt für das PDF keine
  Rolle. **Nicht gemessen:** auf einem Gerät.
- **Absturz beim Druck-PDF, Spur bis zum Bild (1.0.78,** Befund des
  Nutzers 12/2026 mit 1.0.77: „PDF schreiben (Innenteil): Seite 132 von
  392 — 7 Foto(s)" bei „noch 4489 MB frei"). 1.0.77 hat geholfen (vorher
  Abbruch nach rund 35 Seiten), aber zu Beginn der Seite war reichlich
  Speicher frei — die Ursache steckt also auf DIESER Seite, kein
  Speicherstau. Jetzt schreibt `Buchausgabe.spur` je Block einen Schritt
  (Art des Blocks; bei Fotos Datei, Pixelmaße, Ausgabekante, „laden" und
  „zeichnen" mit geladener Größe und Schattenart; ebenso das
  Hintergrundbild) samt tiefstem freiem Speicher des Laufs
  (`spurSeite` setzt die Seitenschleife; ohne sie schreibt `zeichneSeite`
  nichts). `ausgabekante` gibt bei nicht endlicher Rechnung die Höchstkante
  zurück statt in `Int(…)` zu laufen. Die Fassung in der Spur heißt
  „Kapitelweise" statt „Reisebuch". **Nächster Schritt: die neue Spur
  holen** — sie nennt Block und Datei.
  **Zweiter Befund gleich danach** (noch 1.0.77): „Seite 177 von 392 — 4
  Foto(s)" bei „noch 4491 MB frei" — „es hängt nicht an dieser einzelnen
  Seite, sondern offenbar an noch etwas anderem". Speicher gleich, Seite
  anders: Verdacht ist iOS selbst — fast 400 Seiten dauern Minuten, und
  sperrt sich der Bildschirm oder wechselt der Mensch kurz die App, hält
  iOS die App an und beendet sie später. Deshalb `Dienste/Ausgabewache.swift`
  (in `AusgabeView.ausgeben`): keine Bildschirmsperre während der Ausgabe,
  Hintergrundzeit erbeten (~30 s), Wechsel in den Hintergrund steht in der
  Spur („App im Hintergrund seit n s"); Hinweis unter dem Fortschritt.
  **Steht das im nächsten Befund NICHT, liegt es woanders** (dann die
  Block-Spur lesen). Nicht gebaut: `BGContinuedProcessingTask` (iOS 26,
  Ausgabe im Hintergrund weiterlaufen lassen) — erst, wenn sich der
  Verdacht bestätigt. **Nicht gemessen:** auf einem Gerät.
- **Platte voll? (1.0.79,** dritter Befund 12/2026, noch mit 1.0.77:
  „Seite 160 von 392" bei „noch 4430 MB frei" — „dass die App auch vor dem
  letzten Umbau nicht in den Hintergrund gegangen ist, weil ich sie wach
  gehalten hatte"). Der Verdacht aus 1.0.78 (Hintergrund) ist damit
  widerlegt. Drei Abbrüche zwischen Seite 132 und 177, Arbeitsspeicher
  unverändert: Was gleichmäßig wächst, ist die PDF-Datei im temporären
  Ordner — und dort lag vermutlich noch die geteilte Buchdatei
  (`.kapitelweise`, über 7 GB; `Buchdatei.schreiben` legt sie in
  `temporaryDirectory` und räumt sie nach dem Teilen nicht weg) samt
  früheren PDFs. **Aus den Befunden geschlossen, nicht gemessen.** Jetzt:
  - `AusgabeView.ausgeben` löscht vor jeder Ausgabe alle `.pdf` und
    `.kapitelweise` im temporären Ordner.
  - `Buchausgabe.plattenstand` je Seite/Bogen: bisherige Dateigröße und
    freier Platz (`volumeAvailableCapacityForImportantUsage`, dazu
    „sofort" frei) stehen in der Spur; unter 400 MB (`mindestplatz`)
    wird die Datei geschlossen, gelöscht und eine Meldung geworfen statt
    weiterzuschreiben.
  **Gleich danach widerlegt:** Bildschirmfoto iPad-Speicher — 783 GB von
  1 TB belegt, **217 GB frei**. Die Platte ist es also NICHT. Aufräumen und
  Prüfung bleiben (schaden nicht), aber die Spur ist jetzt das Werkzeug:
  Sie nennt je Seite die bisherige DATEIGRÖSSE. Offener Verdacht: Die
  Datei überschreitet um Seite 130–180 eine Grenze von CoreGraphics
  (etwa 4 GB) — dann stünde in jedem Befund eine Größe knapp darunter,
  und die Lösung wäre, den Innenteil in mehrere Dateien zu teilen oder
  die Güte zu senken. **Erst die Spur von 1.0.79 holen** (Block, Datei,
  Dateigröße, Speicher), nicht weiter raten. **Nicht gemessen:** auf
  einem Gerät.
- **Wettlauf im Textsatz? Seiten auf dem Hauptfaden (1.0.80,** Befund des
  Nutzers 12/2026 mit 1.0.79: „Seite 124 von 392 — 6 Foto(s) · Datei
  bisher 249 MB · Platte frei 201,85 GB · tiefster Stand 4444 MB / Block 8
  von 8: text(„Die Sache war trotzdem anstrengend …")"). Damit sind
  Arbeitsspeicher, Dateigröße (keine 4-GB-Grenze) und Platte
  ausgeschlossen; abgestürzt wird beim Zeichnen eines TEXTblocks, auf
  wechselnden Seiten (124, 132, 160, 177). Verdacht: Wettlauf — bis 1.0.79
  lief die Seitenschleife abseits des Hauptfadens, und derselbe Textsatz
  (`Seitensatz.zeichneText` → `Textmass.rahmensetzer` → Silbentrennung,
  `Auszeichnung.gesetzt`, Schriften, CoreText) lief zur gleichen Zeit für
  die Bildschirmseiten hinter dem Ausgabeblatt. Eine bestimmte Stelle war
  im Quelltext nicht zu finden (Silbentrennung und Tempomesser sind
  gesperrt). Jetzt zeichnet jede Seite bzw. jeder Bogen als EIN Auftrag
  auf dem Hauptfaden (`Buchausgabe.aufDemHauptfaden`, in `pdf`,
  `broschuere`, `doppelseitenPdf`; der kurze Umschlag nicht); dazwischen
  kommt der Hauptfaden frei. Dazu Spur IM Textsatz: `zeichneText(…,
  spur:)` (nur das PDF reicht sie herein) schreibt Zeichenzahl, Schrift,
  Größe, Breite, Trennung, Marken, dann „Rahmen bilden", „zeichnen",
  „unterstreichen", „Text fertig".
  **Fünfter Befund gleich danach** (noch 1.0.79): „Seite 209 von 392 …
  Datei bisher 310 MB … tiefster Stand 4446 MB / Block 4 von 4: Foto
  BA8D83F9….jpeg (3024 × 4032 px) auf Kante 1974 laden" — diesmal beim
  LADEN eines gewöhnlichen Fotos. Die Stelle im Ablauf ist also jedes Mal
  eine andere (Text, Bild; Seiten 124–209): Die Absturzspur sagt nur, wo
  die Seitenschleife GERADE stand, nicht, was die App beendet hat — das
  kann ein anderer Faden gewesen sein oder iOS. Deshalb
  `Dienste/Systembericht.swift`: meldet sich bei MetricKit an
  (`KapitelweiseApp`), legt den Absturzbericht von iOS beim nächsten
  Start nach `systembericht.txt` (abgestürzter Faden mit Bibliothek +
  Versatz, Hauptfaden dazu, Ausnahme, Signal, Grund, Objective-C-Ausnahme)
  und die tägliche Zählung der Beendigungen im Vordergrund (Speichergrenze,
  Wachhund, Speicherzugriff …). Steht im Regal unter „Bericht von iOS" und
  in den Einstellungen, kopierbar. Adressen der App sind nicht aufgelöst.
  Daneben gibt es den Bericht auf dem Gerät: Einstellungen → Datenschutz &
  Sicherheit → Analyse & Verbesserungen → Analysedaten, Einträge
  „Chronik-…" (Absturz) oder „JetsamEvent-…" (Speichertod). **Nächster
  Schritt: diesen Bericht holen, nicht weiter raten.** **Nicht gemessen:**
  auf einem Gerät; ob iOS den Bericht sofort beim nächsten Start liefert.
- **Der Bericht von iOS: Ausnahme in CoreGraphics (1.0.81,** Befund des
  Nutzers 12/2026 mit 1.0.80: Spur „Seite 147 von 392 … Datei bisher
  286 MB … tiefster Stand 4473 MB / Text fertig", dazu der erste „Bericht
  von iOS": EXC_CRASH · SIGABRT, abgestürzter Faden 3 von 11 (NICHT der
  Hauptfaden; der stand untätig in seiner Schleife), Kette App →
  CoreGraphics (9 Rahmen) → CoreFoundation (5) → libobjc → libc++abi →
  abort, unten `libswift_Concurrency`. Also eine **Objective-C-Ausnahme,
  die CoreFoundation im Auftrag von CoreGraphics wirft**, auf dem Faden
  der Seitenschleife — nach „Text fertig", d. h. nachdem die Seite auf dem
  Hauptfaden fertig gezeichnet war: beim Schließen der Seite
  (`endPDFPage`) oder Beginn der nächsten. Fünf CF-Rahmen vor
  `objc_exception_throw` sehen nach „unrecognized selector" aus (ein
  freigegebenes oder falsches Objekt in einer CF-Sammlung) — **nicht
  belegt**, die Adressen sind nicht aufgelöst. Das passt zu den wandernden
  Stellen der früheren Befunde (Text, Bild laden, Seitenende).
  - Jetzt berührt NUR der Hauptfaden den PDF-Kontext: Seite beginnen,
    zeichnen, schließen, Datei schließen (`pdf`, `broschuere`,
    `doppelseitenPdf`; Umschlag nicht). 1.0.80 hatte die Seite auf dem
    Hauptfaden gezeichnet, aber auf einem anderen Faden geschlossen. Das
    Seitenwörterbuch (Boxen) ist ein ausdrückliches `CFDictionary` und
    wird bis nach `endPDFPage` festgehalten (`withExtendedLifetime`).
    Spur „Seite schließen" / „Bogen schließen".
  - `Systembericht.ausnahmeSichern` (über `NSSetUncaughtExceptionHandler`):
    Name, Grund, userInfo, Faden und `callStackSymbols` (mit Namen der
    Systemfunktionen) sofort nach `ausnahme.txt`, beim nächsten Start zu
    den Berichten („Bericht von iOS").
  - Dem Nutzer gesagt: Die Datei „Chronik-2026-12-15-2020…" unter
    Analysedaten enthält Grund und Funktionsnamen schon jetzt.
  **Nicht gemessen:** auf einem Gerät; ob der Wechsel der Fäden die
  Ursache war.
- **DIE URSACHE GEMESSEN: Adressraum, nicht Arbeitsspeicher (1.0.82,**
  Befund des Nutzers 12/2026 mit 1.0.81 — wieder Seite 147, Spur „Seite
  schließen"; die Ausnahme aus `Systembericht.ausnahmeSichern` nannte zum
  ersten Mal den Grund: **`NSMallocException: Failed to grow buffer to
  262144`** in `CFDataReplaceBytes`, aufgerufen von CoreGraphics über
  `CFArrayApplyFunction` aus `endPDFPage` (Hauptfaden). Ein Wunsch nach
  256 KB scheitert bei 4,4 GB freiem Arbeitsspeicher — ausgegangen ist
  also der ADRESSRAUM der App, nicht der RAM. Zweimal hintereinander
  Seite 147 im selben Lauf: eine Grenze, die sich gleichmäßig füllt.
  **Lehre: Die Spur sagt WO, nur der Ausnahmegrund sagt WAS — die vier
  Fassungen 1.0.77–1.0.81 haben ohne ihn geraten** (Speicherstau,
  Hintergrund, Platte, Wettlauf). Ein `NSSetUncaughtExceptionHandler`
  gehört von Anfang an in jede App, die abstürzen kann.
  - `Config/Chronik.entitlements`: `com.apple.developer.kernel.extended-virtual-addressing`
    (Xcode „Extended Virtual Addressing", jedem Team ohne Antrag). **Nicht
    gemessen, dass die App-Id es trägt** — der Nutzer bestätigt es in
    Signing & Capabilities. Nur iOS (die Mac-Datei bleibt ohne).
  - Spur je Seite: `Buchausgabe.adressraum` (`task_info` TASK_VM_INFO:
    `virtual_size` und `phys_footprint`). Wächst der Adressraum Seite für
    Seite, liegt etwas fest, das nicht als Fußabdruck zählt (abgebildete
    Dateien, Bildpuffer) — dann DAS suchen, statt nur die Grenze zu heben.
  **Nicht gemessen:** auf einem Gerät; ob die größere Grenze reicht.
- **Fotoablage: alle auf einmal, nach Dateinamen (1.0.83,** Ansage des
  Nutzers 12/2026: Fotos aus einem Ordner ohne Zeitstempel lagen in der
  Ablage, ein Kapitel angelegt — „alle Fotos gleichzeitig ausgewählt …
  Die Dateinamen … enthalten zum Teil fortlaufende Nummern … in derselben
  Reihenfolge in das Buch einfügen"). `AblageView`: Liste nach `Foto.name`
  (`localizedStandardCompare`, „2" vor „10"; ohne Namen — vor 1.0.50
  eingelesen — dahinter in Einlesefolge), Knopf oben links „Alle auswählen" /
  „Auswahl aufheben", Zuordnen-Knopf ohne Auswahl = „Alle n Fotos
  zuordnen". `Reisewerk.fotosZuTag` hängt alle in dieser Folge an
  `tag.fotos` (EIN Rückgängig-Schritt); Fotos ohne Zeit stehen im Satz in
  der Folge von `tag.fotos` (`zeitfolge`), die Dateinamen-Folge bleibt also.
  Kapitel mit Handarbeit: `neueFotosEinordnen` statt Neusetzen. Die Auswahl
  nennt Kapitel jetzt beim Namen (vorher Datum), ohne Vor-/Nachwort.
  Funktionssuche: „Fotos ohne Kapitel alle auf einmal zuordnen".
  **Nicht gemessen:** auf einem Gerät; ob iOS beim Einlesen aus Dateien den
  Namen liefert (sonst greift die Einlesefolge).
- **Ein Wort in fremder Schrift (1.0.84,** gemeldet 12/2026 mit Foto:
  „16. Februar 2009" eingesprochen, auf der Seite stand „Februar" in einer
  anderen, größeren Schrift als die Zahlen). Im gespeicherten Text muss
  dort eine Marke `[schrift=…]`/`[gr=…]` stehen — `auszeichnen` schrieb
  JEDEN Lauf mit abweichender Familie als Marke. Woher der Lauf kam, ist
  **nicht gemessen** (Verdacht: Diktat der Tastatur oder Autokorrektur
  setzt ein Wort mit der Vorgabeschrift von UIKit ein; `feld.font` war
  nie gesetzt). Jetzt:
  - `auszeichnen`: abweichende Familie OHNE `kwSchrift` = von iOS
    eingesetzt → Familie, Größe und Schnitt zählen nicht (nur
    `kwFett`/`kwKursiv`/Unterstreichung). Verglichen auch mit der
    Grundschrift in der Größe des Laufs (Systemschriften).
  - Die Leiste merkt jede gewählte Familie in `kwSchrift`, auch
    Systemschnitte (`Formatwerkzeug.merkname`).
  - `Formatwerkzeug.zeigen` setzt `feld.font` = Buchschrift VOR
    `attributedText`.
  Schon gespeicherte Marken bleiben: Wort markieren → Leiste „Normal".
- **Buchdatei einlesen tat nichts (1.0.85,** gemeldet 12/2026: „Wenn ich
  im Finder auf die Datei doppeltippe, passiert nichts. Wenn ich in der App
  auf Datei einlesen gehe, kann ich sie auswählen und bestätigen, aber
  danach passiert auch nichts."). Ursachen **aus dem Quelltext geschlossen,
  nicht gemessen:** (1) Einstellungen setzten `angeboteneDatei` und
  schlossen sich im selben Augenblick — die Frage „Buch einlesen" im Regal
  kam während des Schließens, SwiftUI verwarf sie still. (2) Bei offenem
  Buch liegt das Regal unter dem Vollbild, seine Fragen erscheinen nicht.
  (3) Danach blieb `angeboteneDatei` stehen; dieselbe Datei noch einmal
  änderte den Wert nicht, `onChange` feuerte nicht. (4) Eine Datei nur in
  iCloud scheiterte am `FileHandle` ohne Dateikoordinator. Jetzt:
  `Regal.dateiAnbieten` (schließt ein offenes Buch, zählt `dateiangebot`
  hoch — darauf hört das Regal), 0,7 s Warten vor dem Lesen, Fehler und
  Frage erst nach der Fortschrittsanzeige; `Buchdatei.koordiniert` liest
  über `NSFileCoordinator` (lädt aus iCloud). Fehlermeldung nennt den
  Dateinamen.
- **Sprung zur Titelseite auf dem Mac (1.0.86,** gemeldet 12/2026 vom
  MacBook, ein einziges Kapitel: „springt ständig zurück zur Titelseite …
  Ich bin jetzt auf der 3., 4. oder 5. Seite und verändere etwas"; dazu
  „noch ruckeliger und träger als auf meinem iPad"). Ursache **aus dem
  Quelltext geschlossen, nicht gemessen:** Auf dem Mac steht die
  Kapitelliste (`List(selection:)`, mit eigener Zeile für die Titelseite)
  dauernd neben der Bühne. Die Bühne setzt `gewaehlterTag` beim Blättern
  selbst; meldet die Liste das zurück (gleich oder verspätet), lief es als
  Kapitelwahl → `kapitelsprung` → Rollen an den Anfang, bei der Titelseite
  an die Titelseite. Jetzt rollt die Liste nur bei einer ABWEICHENDEN Wahl
  und nicht innerhalb 1 s nach einer Wahl der Bühne
  (`Reisewerk.buehnenwahlZeit`). Dazu Tempo „Gewollter Sprung" mit Quelle
  (`sprungquelle`) — bis 1.0.85 zählte die Sprungwache jedes eigene Rollen
  als „Nachstellen nach Zoom", ein Kapitelsprung war in keinem Befund
  erkennbar. **Springt es weiter: Tempo-Zeilen „Gewollter Sprung" und
  „Sprung der Seite" holen.** Trägheit auf dem Mac: **nichts geändert** —
  erst den Tempo-Befund vom Mac holen (Lehre 1.0.57).
- **Seitenleiste mit kleinen Seitenbildern (1.0.87,** Ansage des Nutzers
  12/2026: „bei nur einem Kapitel natürlich keinerlei Sprungmarkierungen …
  Irgendeine Vorschau in klein, bei der die Seiten am linken Rand ohne zu
  ruckeln scrollbar sind … ohne dass man immer komplett alle Seiten
  verwischen muss."). `Views/SeitenleisteView.swift` steht links NEBEN der
  Bühne (`HStack` im `detail`, die Bühne misst ihr Sichtfeld weiter
  selbst), ein- und ausblendbar über den Knopf oben links
  (`@AppStorage("seitenleiste")`, Vorgabe an) und die Funktionssuche.
  - Gerollt werden nur fertige BILDER: `Dienste/Seitenminiaturen.swift`
    zeichnet jede Seite einmal mit `Buchausgabe.zeichneSeite` (derselbe
    Setzer wie das PDF) auf 116 pt Breite, Maßstab 2, auf EINER seriellen
    Reihe abseits des Hauptfadens; abgebrochene Wünsche (Zeile schon aus
    dem Bild) werden übersprungen. Vorrat `NSCache` (600) nach Schlüssel.
  - `Auftrag.vorschau`: Fotos über `Buchausgabe.ausgabebild` aus den
    Vorschaudateien statt dem Original, `jpegGuete = 0` (keine
    Einbettung). Karten fehlen (grauer Platzhalter wie im PDF ohne Netz).
  - Schlüssel je Seite (`auffrischen`): Seite (Blöcke), Nummer, Rang, Bogen,
    Kapitelüberschriften, Hintergrund, Gestaltung, Typografie, Umschlag,
    Format. Nur Seiten mit neuem Schlüssel werden neu gezeichnet; das alte
    Bild bleibt bis dahin stehen.
  - Die Leiste rechnet die Seitenliste 0,4 s nach der letzten Änderung
    (`Leistenwache`, entprellt über `werk.$reise`), nicht je Änderung.
    Rollen in der Leiste schreibt nichts ins Werk; ein Tipp setzt
    `gewaehlteSeite` und `sprungZuSeite` (Quelle „Seitenleiste" in Tempo
    „Gewollter Sprung") — die Bühne rollt per `scrollTo` (Lehre 1.0.65).
    Die Leiste folgt der Bühne über `gewaehlteSeite` mit `anchor: nil`.
  - Über der ersten Seite jedes Kapitels steht sein Name.
  - **Nicht gemessen:** auf einem Gerät; wie lange eine Miniatur braucht
    (Textsatz) und ob das Zeichnen abseits des Hauptfadens neben der Bühne
    stört — der Verdacht „Wettlauf im Textsatz" (1.0.80) war beim PDF
    widerlegt (1.0.82: Adressraum). Ruckelt es, Tempo holen.
- **Speicherort je Buch, geteilte Ordner (1.0.88,** Frage des Nutzers
  12/2026, ob die App Bücher mit einer zweiten Apple-ID über iCloud teilen
  kann — beide Geräte direkt aus Xcode, nicht TestFlight; dann: „Das mit
  dem geteilten Ordner finde ich gut, aber … dass man für jedes Buch den
  Speicherordner auswählen kann. Damit nicht jedes in der App angelegte Buch
  automatisch geteilt wird."). Der App-Behälter in iCloud gehört EINER
  Apple-ID; geteilt wird deshalb über einen in „Dateien" freigegebenen
  iCloud-Drive-Ordner. CloudKit-Freigabe (`CKShare`) bewusst NICHT gebaut
  (Umbau des Speicherformats, Bilder als Assets).
  - `Dienste/Buchorte.swift`: eingebundene Ordner als Lesezeichen
    (`buchordner-lesezeichen`, auf dem Mac mit Sicherheitsbereich, dafür
    `com.apple.security.files.bookmarks.app-scope` in der Mac-Datei — ein
    Sandkasten-Recht, keine Fähigkeit der App-Id). Welches Buch wo liegt,
    wird NICHT gespeichert, sondern beim Lesen des Regals gefunden
    (`durchsuchen`: `<UUID>.json` im Ordner, nicht geladene werden
    angestoßen und das Regal fragt alle 3 s nach, höchstens 20×) — so sieht
    die zweite Person die Bücher, sobald sie denselben Ordner einbindet. Im
    Ordner liegt dieselbe Anordnung wie in der eigenen Ablage
    (`<id>.json` + `<id>/` mit den Bildern).
  - **Jeder Pfad zu einem Buch geht über `Buchorte.wurzel(fuer:)`**
    (`Ablage.datei`, `Ablage.loeschen`, `Bildarchiv.ordner`), nie direkt
    über `Wolke.wurzel`. Buch in einem Ordner wird koordiniert gelesen
    (`Buchdatei.koordiniert`, lädt aus iCloud). Konfliktfassungen werden
    auch in den Ordnern gesucht.
  - Verschieben (`umziehen`): erst alles koordiniert kopieren (JSON
    zuletzt), Anzahl prüfen, zuordnen, dann die Quelle löschen. Bricht es
    ab, bleibt das Buch an der alten Stelle.
  - Oberfläche `Views/SpeicherortView.swift`: Regal → Buch gedrückt halten
    oder nach links wischen → „Speicherort…" (eigene Ablage / Ordner /
    „Anderen Ordner wählen…"), Regal oben links „Geteilte Ordner" (einbinden,
    „Nicht mehr einbinden" — Dateien bleiben), Anleitung zum Teilen. Beim
    Anlegen eines Buches Auswahl „Speicherort" (Vorgabe eigene Ablage). Im
    Regal steht bei Büchern im Ordner der Ordnername und wer zuletzt
    geändert hat; wurde es in den letzten 10 min auf einem ANDEREN Gerät
    gesichert, fragt das Öffnen nach. Löschen-Rückfrage sagt, dass es für
    alle weg ist. Funktionssuche: „Buch mit anderen teilen".
  - **Grenzen:** kein gleichzeitiges Bearbeiten (eine Fassung gewinnt, die
    andere wird Konfliktfassung); Duplizieren legt in die eigene Ablage;
    Vorschaudateien und Miniaturen bleiben je Gerät. **Nicht gemessen:**
    auf einem Gerät — weder Einbinden eines fremden geteilten Ordners noch
    Lesezeichen nach Neustart noch Umzug großer Bücher.
- **Handarbeit zurücksetzen, je Abschnitt** (ab 1.0.20 nur umbenannt;
  Frage des Nutzers 11/2026: „dass es tatsächlich eine Funktion gibt,
  manuelle Verschiebungen quasi wieder zurückzusetzen … nicht nur global …
  sondern abschnittsweise. Also für das Vorwort, für das Nachwort … und für
  alle einzelnen Jahre"). Es GAB sie: Kapitel-Menü → bis 1.0.19 „Seiten neu
  anordnen" (`neuAnordnen(erzwingen: true)`), sprach aber vom „Tag" und
  sagte nicht, was bleibt. Heißt jetzt „Automatisch neu verteilen"; die
  Rückfrage (nur bei Handarbeit) nennt, was wegfällt (Lage, Drehung, Größe,
  von Hand eingefügte Seiten samt PDF-Seiten) und was bleibt (Texte,
  Erinnerungen, Fotos, Unterschriften). Gilt für jedes Kapitel und das
  Vorwort; ein künftiges NACHWORT bekommt sie, wenn es wie das Vorwort ein
  `Reisetag` ist, von selbst. Für das ganze Buch: „Ganzes Buch → Alles neu
  verteilen…" (Vorschau, `NeuverteilenView`). Rückgängig: „Zurück".
- **Nicht gebaut:** die Titelseite der Vorlage (Filmstreifen, Collage) — sie
  ist ein gemaltes Plakat; die Titelseite bleibt die des Reisebuchs (Titelbild
  plus Schrift). Ebenso der QR-Code-Kasten und die Stadtsilhouette.

## Konfiguration

- **Bundle-Id `de.familie.kapitelweise`** (ab 1.0.3; gemeldet 11/2026: der
  Upload zu TestFlight scheiterte, weil `de.familie.chronik` bereits vergeben
  war). Homescreen „Kapitelweise", Store-Name „Kapitelweise – Das Buch"
  (getrennte Felder; den App-Eintrag von Hand in App Store Connect anlegen,
  nie über Xcodes „Create App Record"). Ordner `ChronikiOS/`, Ziel/Schema
  „Chronik" bleiben. Ist auch diese Id vergeben, eine andere wählen und an
  ALLEN Stellen mitziehen: pbxproj (2×), beide Entitlements, `Info.plist`
  (Behälter und Dateityp), `Wolke.behaelter`.
- **iCloud-Abgleich und selbst installierte Schriften** (ab 1.0.3, Ansage
  des Nutzers 11/2026). `Config/Chronik.entitlements`: Behälter
  `iCloud.de.familie.kapitelweise` (CloudDocuments, wie das Reisebuch) und
  `com.apple.developer.user-fonts` = `app-usage`. **Nicht gemessen, dass die
  App-Id beides trägt** — der Nutzer bestätigt es einmal in Xcode (Signing &
  Capabilities: „iCloud" mit dem Behälter angehakt, „Fonts" mit „Use
  Installed Fonts"). Was das Profil danach wirklich bewilligt, nennt die App
  unter „Schriften prüfen" (`Profilrechte`); steht dort etwas anderes als in
  der Datei, gilt die Anzeige, und die Datei wird angeglichen (Lehre Reisebuch
  1.0.44/1.0.45/1.0.66). Der iCloud-Ordner heißt im Laufwerk „Kapitelweise",
  darin `Buecher` (`Wolke.ordnername`).
- Mac (`Config/Chronik-Mac.entitlements`): Sandkasten-Rechte des Reisebuchs,
  dazu `device.audio-input` (Mikrofon fürs Diktat) und derselbe Behälter.
- **Diktieren** (`Dienste/Diktat.swift`, unverändert aus Fernweh 1.0.40 bis auf
  den Text der Fehlermeldung; Knopf im Texteditor `EintragView`). Ab iOS 26
  `SpeechAnalyzer`, davor `SFSpeechRecognizer`, beides auf dem Gerät; als
  Hinweise gehen Buchtitel, Kapitel- und Textüberschriften mit.
  Berechtigungstexte (Mikrofon, Spracherkennung) als Build-Einstellung.
  Verbesserungen dort in Fernweh gehören auch hierher.
- Eigenes Dateiformat `.kapitelweise` (`de.familie.kapitelweise.buch`) — nicht
  das des Reisebuchs, zwei Apps dürfen keinen Typ gemeinsam exportieren.
- Versionierung: `MARKETING_VERSION`/`CURRENT_PROJECT_VERSION` je zweimal im
  pbxproj, je Arbeitseinheit Patch UND Build +1. Verlauf: 1.0.0 (1), 1.0.1 (2),
  1.0.2 (3), 1.0.3 (4), 1.0.4 (5), 1.0.5 (6), 1.0.6 (7), 1.0.7 (8), 1.0.8 (9), 1.0.9 (10), 1.0.10 (11), 1.0.11 (12), 1.0.12 (13), 1.0.13 (14), 1.0.14 (15), 1.0.15 (16), 1.0.16 (17), 1.0.17 (18), 1.0.18 (19), 1.0.19 (20), 1.0.20 (21), 1.0.21 (22), 1.0.22 (23), 1.0.23 (24), 1.0.24 (25), 1.0.25 (26), 1.0.26 (27), 1.0.27 (28), 1.0.28 (29), 1.0.29 (30), 1.0.30 (31), 1.0.31 (32), 1.0.32 (33), 1.0.33 (34), 1.0.34 (35), 1.0.35 (36), 1.0.36 (37), 1.0.37 (38), 1.0.38 (39), 1.0.39 (40), 1.0.40 (41), 1.0.41 (42), 1.0.42 (43), 1.0.43 (44), 1.0.44 (45), 1.0.45 (46), 1.0.46 (47), 1.0.47 (48), 1.0.48 (49), 1.0.49 (50), 1.0.50 (51), 1.0.51 (52), 1.0.52 (53), 1.0.53 (54), 1.0.54 (55), 1.0.55 (56), 1.0.56 (57), 1.0.57 (58), 1.0.58 (59), 1.0.59 (60), 1.0.60 (61), 1.0.61 (62), 1.0.62 (63), 1.0.63 (64), 1.0.64 (65), 1.0.65 (66), 1.0.66 (67), 1.0.67 (68), 1.0.68 (69), 1.0.69 (70), 1.0.70 (71), 1.0.71 (72), 1.0.72 (73), 1.0.73 (74), 1.0.74 (75), 1.0.75 (76), 1.0.76 (77), 1.0.77 (78), 1.0.78 (79), 1.0.79 (80), 1.0.80 (81), 1.0.81 (82), 1.0.82 (83), 1.0.83 (84), 1.0.84 (85), 1.0.85 (86), 1.0.86 (87), 1.0.87 (88), 1.0.88 (89). `DEVELOPMENT_TEAM = F4989GSTWS`,
  `ITSAppUsesNonExemptEncryption = NO` (Info.plist UND Build-Einstellung).
  Mac Catalyst wie im Reisebuch.

## Stand

- **1.0.2 (Build 3)**, 11/2026: Neuaufbau als Abwandlung des Reisebuchs.
  Bücher aus 1.0.0/1.0.1 (eigene Datei `Buecher.json`) werden NICHT übernommen
  — es waren Probebücher; Fotos neu einlesen. **Nicht gemessen:** auf keinem
  Gerät gesehen; ob die Kapitel-Einteilung bei tausenden Fotos je Jahr flüssig
  bleibt (das Reisebuch ist für Dutzende Fotos je Tag gebaut).
- **1.0.3 (Build 4)**, 11/2026: Bundle-Id `de.familie.kapitelweise`,
  iCloud-Abgleich und Schriftenrecht eingetragen, Diktieren aus Fernweh.
  **Nicht gemessen:** Signieren mit den neuen Rechten, Abgleich, Diktat.
- **1.0.4 (Build 5)**, 11/2026: Lebensbuch (Stil, Lebensjahr-Raster, Zeitung,
  Meldungen, überlappende Fotoseiten). **Nicht gemessen:** wie die Seiten auf
  dem Gerät aussehen; die Felder der Fotoseiten sind gerechnet, nicht
  angesehen.
- **1.0.5 (Build 6)**, 11/2026: Fotos aus einem Album der Galerie einlesen.
  **Nicht gemessen:** auf einem Gerät.
- **1.0.6 (Build 7)**, 11/2026: große Jahreszahl nur auf der Geburtstagsseite,
  Doppelseitenansicht nach Produkt. **Nicht gemessen:** auf einem Gerät.
- **1.0.7 (Build 8)**, 11/2026: Zeitung und Meldungen im Kapitel- und
  Plusmenü, Kapitel-Knopf mit Kapitelname. **Nicht gemessen:** auf einem Gerät.
- **1.0.8 (Build 9)**, 11/2026: Texte nach Datum zwischen den Fotos.
  **Nicht gemessen:** auf einem Gerät.
- **1.0.9 (Build 10)**, 11/2026: Fotos und Texte in einem Fluss, Texte als
  Felder nach Inhalt, Spalten unten gefüllt. **Nicht gemessen:** auf einem
  Gerät; wie oft die letzte Seite eines Kapitels halb leer bleibt.
- **1.0.10 (Build 11)**, 11/2026: freie Aufteilung statt Spalten, Texte als
  Felder darin. **Nicht gemessen:** auf einem Gerät; wie lange das
  Durchprobieren bei einem Kapitel mit Hunderten Fotos dauert.
- **1.0.11 (Build 12)**, 11/2026: Nachladen ohne Doppel, Erinnerung zum Foto
  einsprechen. **Nicht gemessen:** auf einem Gerät.
- **1.0.12 (Build 13)**, 11/2026: automatische Textpflege, Texte als fertig
  markieren. **Nicht gemessen:** auf einem Gerät; wie zuverlässig das
  Sprachmodell nur Tippfehler korrigiert.
- **1.0.13 (Build 14)**, 11/2026: Sicherung eines oder aller Bücher aus dem
  Regal, Häkchen für geprüfte Texte. **Nicht gemessen:** auf einem Gerät;
  wie lange die Sicherung aller Bücher mit Hunderten Fotos dauert.
- **1.0.14 (Build 15)**, 11/2026: ab der gewählten Seite neu verteilen,
  Bildunterschrift wandert beim Verschieben mit. **Nicht gemessen:** auf
  einem Gerät; ob die Schwellen (50 % verdeckt, 25 % außerhalb) treffen,
  was der Nutzer als „passt nicht mehr" empfindet.
- **1.0.15 (Build 16)**, 11/2026: Vorwort, zweispaltig, Text fließt um die
  Fotos. **Nicht gemessen:** auf einem Gerät; ob die Seitenschätzung bei sehr
  langen Texten die Fotos gut verteilt.
- **1.0.16 (Build 17)**, 11/2026: Vorwort fließt wie in einer
  Textverarbeitung um geschobene und eingefügte Fotos. **Nicht gemessen:**
  auf einem Gerät; wie lange das Umfließen bei zehn und mehr Seiten nach dem
  Loslassen dauert.
- **1.0.17 (Build 18)**, 11/2026: Schrift und Absätze fürs Vorwort,
  Leerzeilen weg, Textänderung im Vorwort-Blatt kommt an, Fotos über den
  SwiftUI-Fotowähler.
  **Nicht gemessen:** auf einem Gerät.
- **1.0.18 (Build 19)**, 11/2026: Schriftwahl des Vorworts als eigenes Blatt
  (Absturz beim Wählen gemeldet). **Nicht gemessen:** ob der Absturz damit
  weg ist.
- **1.0.19 (Build 20)**, 11/2026: Wähler von iOS schließt nicht mehr doppelt
  (selbst installierte Schriften gingen verloren), Vorwortfotos der Zeit
  nach. **Nicht gemessen:** auf
  einem Gerät.
- **1.0.20 (Build 21)**, 11/2026: Erinnerung im Feld ihres Fotos (daneben
  oder darunter, haftet beim Verschieben), einzelne Wörter formatieren.
  **Nicht gemessen:** auf einem Gerät.
- **1.0.21 (Build 22)**, 11/2026: Erinnerung erscheint auch bei Handarbeit
  sofort am Foto, direkt bearbeiten, Löschen löscht den Eintrag.
  **Nicht gemessen:** auf einem Gerät.
- **1.0.22 (Build 23)**, 11/2026: gelöschtes Foto geht aus dem Kapitel in die
  Fotoablage und kommt beim Neuverteilen nicht zurück; kein aufgeblasenes
  Kapitelende. **Nicht gemessen:**
  auf einem Gerät.
- **1.0.23 (Build 24)**, 11/2026: „Ab hier neu aufbauen" ab gewähltem Foto
  oder Text, frei gewordener Platz wird gefüllt. **Nicht gemessen:** auf
  einem Gerät.
- **1.0.24 (Build 25)**, 11/2026: Textänderung auf der Seite geht in den
  Eintrag, „Text bearbeiten", Strich zwischen Erinnerung und Foto.
  **Nicht gemessen:** auf einem Gerät.
- **1.0.25 (Build 26)**, 11/2026: Eingabefeld lesbar (Bildschirmfarbe, ≥ 16 pt),
  Textliste mit vollem Text. **Nicht gemessen:** auf einem Gerät.
- **1.0.26 (Build 27)**, 11/2026: Fett/kursiv als eigenes Merkmal, bleibt
  erhalten; Vorwort mit engerem, einstellbarem Abstand um Fotos. **Nicht gemessen:** auf einem Gerät.
- **1.0.27 (Build 28)**, 11/2026: Zeilenabstand-Regler bis 0,5.
  **Nicht gemessen:** auf einem Gerät.
- **1.0.28 (Build 29)**, 11/2026: Menüs nach dem Gegenstand, Funktionssuche,
  „Text davor", Kapitel sperren. **Nicht gemessen:** auf einem Gerät.
- **1.0.29 (Build 30)**, 11/2026: Strich an Erinnerungen weg, Textschrift
  global änderbar (auch für vorhandene Kästen), alle Texte zum Kopieren,
  keine Zeitraum-Zeile, Geburtstagsseiten im Kalenderjahr.
  **Nicht gemessen:** auf einem Gerät.
- **1.0.30 (Build 31)**, 11/2026: Datum aus der Mediathek geht vor,
  Abgleich für eingelesene Fotos. **Nicht gemessen:** auf einem Gerät; ob
  Insta360Datum wirklich nur `creationDate` ändert (aus dem Befund
  geschlossen: Fotos von Apple zeigt das neue Datum, die Chronik das alte).
- **1.0.31 (Build 32)**, 11/2026: freie Texte kommen auch bei Handarbeit
  sofort an ihre Stelle (über ihr Foto), „Fehlende Texte einsetzen".
  **Nicht gemessen:** auf einem Gerät.
- **1.0.32 (Build 33)**, 11/2026: neue Fotos in gestalteten Kapiteln neben
  ihren Nachbarn, Absturzspur beim Einlesen. **Nicht gemessen:** auf einem
  Gerät; die Absturzursache.
- **1.0.33 (Build 34)**, 11/2026: geänderter Text ersetzt den alten auch auf
  gestalteten Seiten, „Texte auf den Seiten auffrischen". **Nicht gemessen:**
  auf einem Gerät.
- **1.0.34 (Build 35)**, 11/2026: Emojis erscheinen auf den Seiten
  (Emoji-Schrift nicht mehr als Marke gespeichert, alte Marken entfernt).
  **Nicht gemessen:** auf einem Gerät.
- **1.0.35 (Build 36)**, 11/2026: gelöschter Text geht aus Seite, Textliste
  und Speicher; „Text davor" ändert das Foto nicht und setzt ein
  quadratisches Textfeld. **Nicht gemessen:** auf einem Gerät.
- **1.0.36 (Build 37)**, 11/2026: Datumszeile löschen lässt den Text stehen;
  Datum und Goldstrich über Texten zunächst aus, im Editor einschaltbar.
  **Nicht gemessen:** auf einem Gerät.
- **1.0.37 (Build 38)**, 11/2026: Fotos und andere Blöcke ins vorige/nächste
  Kapitel verschieben oder kopieren, Erinnerung zieht mit.
  **Nicht gemessen:** auf einem Gerät.
- **1.0.38 (Build 39)**, 11/2026: Geburtstagsseiten auch in gesperrten
  Kapiteln, Meldungen aus Zwischenablage/Textdatei, Bilder der Reihe nach,
  Meldungen als zweispaltiger Fluss. **Nicht gemessen:** auf einem Gerät.
- **1.0.39 (Build 40)**, 11/2026: Druckhaus Bochum (A4, PUR-Klebebindung)
  als Druckprodukt, Formatwechsel „Gestaltung behalten, Höhe verteilen".
  **Nicht gemessen:** auf einem Gerät.
- **1.0.40 (Build 41)**, 11/2026: Absturz beim Bild aus der Mediathek auf
  die gewählte Seite (doppeltes Schließen), „Zuletzt eingelesene Fotos" mit
  Fundort und Sprung, neue Fotos obenauf. **Nicht gemessen:** auf einem Gerät.
- **1.0.41 (Build 42)**, 11/2026: Bilder bleiben nicht mehr weiß, Verschieben
  ohne Schreiben ins Buch bei jedem Bildpunkt. **Nicht gemessen:** auf einem
  Gerät.
- **1.0.42 (Build 43)**, 11/2026: Statusanzeige beim Sichern als Datei
  verschwindet, fertige Buchdatei wird nachgeprüft. **Nicht gemessen:** auf
  einem Gerät.
- **1.0.43 (Build 44)**, 11/2026: neue Fotos in gestalteten Kapiteln nach
  Datum, freie Seiten rücken nach, feste (Text/Handarbeit) bleiben;
  gesperrte Kapitel beim Einlesen unberührt; keine Platzhalter-Seiten mehr
  am Kapitelende. **Nicht gemessen:** auf einem
  Gerät.
- **1.0.44 (Build 45)**, 11/2026: Bundseite tauschen (Inhalt rückt zur
  anderen Seite, für alle Seiten oder die gewählte). **Nicht gemessen:** auf
  einem Gerät.
- **1.0.45 (Build 46)**, 11/2026: Texteditor und Vorwort sichern beim
  Schließen, „Abbrechen" fragt bei Änderungen. **Nicht gemessen:** auf einem
  Gerät.
- **1.0.46 (Build 47)**, 11/2026: mybuchdruck (Hardcover A4) als
  Druckprodukt, Rücken aus den Beispielwerten berechnet. **Nicht gemessen:**
  auf einem Gerät.
- **1.0.47 (Build 48)**, 11/2026: mybuchdruck nachrecherchiert — Rücken nach
  der Formel des Buchrückenrechners, Fadenheftung im Namen, 10 mm Abstand am
  Bund. **Nicht gemessen:** auf einem Gerät.
- **1.0.48 (Build 49)**, 11/2026: Hintergrund je Kapitel oder einheitlich,
  Hintergrundfoto von sich aus über die Doppelseite. **Nicht gemessen:** auf
  einem Gerät.
- **1.0.49 (Build 50)**, 11/2026: Hintergrundbild aus Dateien (Bild oder
  PDF). **Nicht gemessen:** auf einem Gerät.
- **1.0.50 (Build 51)**, 11/2026: bearbeitete Fotos ersetzen beim Einlesen
  ihr Original an derselben Stelle. **Nicht gemessen:** auf einem Gerät; die
  Vergleichsschwellen.
- **1.0.51 (Build 52)**, 11/2026: Größe ändern, Drehen, Ausschnitt schieben
  und Zoomen schreiben erst beim Loslassen ins Buch; Bildauflösung bleibt
  während der Größenänderung fest. **Nicht gemessen:** auf einem Gerät.
- **1.0.52 (Build 53)**, 11/2026: Seitenzoom mit zwei Fingern über den
  Zweifinger-Erkenner von UIKit an der Rollfläche. **Nicht gemessen:** auf
  einem Gerät.
- **1.0.53 (Build 54)**, 11/2026: Zoomen mit zwei Fingern jederzeit (auch
  mit gewähltem Foto oder Textfeld), nach dem Zoom kein Springen auf eine
  andere Seite. **Nicht gemessen:** auf einem Gerät.
- **1.0.54 (Build 55)**, 11/2026: selbsttätiges Sichern abseits des
  Hauptfadens, JSON ohne Einrückung. **Nicht gemessen:** auf einem Gerät.
- **1.0.55 (Build 56)**, 11/2026: nach dem Zoom kein Sprung ans Buchende
  mehr (Rollen wieder relativ zur Seite unter den Fingern). **Nicht
  gemessen:** auf einem Gerät.
- **1.0.56 (Build 57)**, 11/2026: Regal wird bei offenem Buch nicht mehr nach
  jedem Sichern neu gelesen; Fotos werden über einen Stellenvorrat gefunden
  statt durch alle Fotos zu suchen. **Nicht gemessen:** auf einem Gerät.
- **1.0.57 (Build 58)**, 11/2026: Vorschaudateien (1600 px) statt
  Entpacken des Originals für jede Anzeige. **Nicht gemessen:** auf einem
  Gerät.
- **1.0.58 (Build 59)**, 11/2026: Schmucktext — Textfeld über allem mit
  Verlauf, Kontur, Schatten, Leuchten und fertigen Stilen. **Nicht
  gemessen:** auf einem Gerät; wie die Stile im Druck wirken.
- **1.0.59 (Build 60)**, 12/2026: weniger Neuzeichnen bei Tipp, Geste und
  Blättern; Hängerwache unter Tempo. **Nicht gemessen:** auf einem Gerät.
- **1.0.60 (Build 61)**, 12/2026: Bühne rollt nicht mehr von selbst an einen
  Kapitelanfang; Sprungwache unter Tempo. **Nicht gemessen:** auf einem
  Gerät.
- **1.0.61 (Build 62)**, 12/2026: Kapitelzuordnung gemerkt statt je Text
  und Zeichnen neu gerechnet; gerollt wird nur noch auf ausdrückliche
  Kapitelwahl. **Nicht gemessen:** auf einem Gerät.
- **1.0.62 (Build 63)**, 12/2026: nach dem Zweifinger-Zoom bleibt die Stelle
  unter den Fingern stehen (anteilig statt über das Reihenmodell). **Nicht
  gemessen:** auf einem Gerät.
- **1.0.63 (Build 64)**, 12/2026: Sprungwache auch direkt nach dem Zoom,
  fremdes Verschieben in der Nachstellzeit wird zurückgestellt. **Nicht
  gemessen:** auf einem Gerät.
- **1.0.64 (Build 65)**, 12/2026: zweite Vorschaustufe (2400 px) für stark
  gezoomte Bilder. **Nicht gemessen:** auf einem Gerät.
- **1.0.65 (Build 66)**, 12/2026: nach dem Zoom rollt nur noch SwiftUI, auf
  die gemessene Reihe unter den Fingern; Kapitel-Menü ohne Textzählung je
  Zeichnen. **Nicht gemessen:** auf einem Gerät.
- **1.0.66 (Build 67)**, 12/2026: Buchdatei ohne das ganze Buch im
  Arbeitsspeicher (Absturz bei 6 GB). **Nicht gemessen:** auf einem Gerät.
- **1.0.67 (Build 68)**, 12/2026: Umschlag mit Gelenk (mybuchdruck 10 mm)
  und eigener Schutzzone (5 mm); Satzspiegel auf der sichtbaren
  Deckelfläche. **Nicht gemessen:** auf einem Gerät.
- **1.0.68 (Build 69)**, 12/2026: Hintergrund über die Doppelseite mit
  300 dpi im PDF (Deckel 3600 → 6400), schärfer auf dem Bildschirm.
  **Nicht gemessen:** auf einem Gerät.
- **1.0.69 (Build 70)**, 12/2026: Textkästen nicht mehr um die letzte Zeile
  zu niedrig; Vorwort repariert sich beim Öffnen. **Nicht gemessen:** auf
  einem Gerät.
- **1.0.70 (Build 71)**, 12/2026: Vorwort teilt in der Textfläche
  (Innenabstand abgezogen) und prüft jeden Kasten; keine verschluckte
  letzte Zeile über Fotos mehr. **Nicht gemessen:** auf einem Gerät.
- **1.0.71 (Build 72)**, 12/2026: Statistik des Buches (Fotos, Wörter,
  Buchstaben, Seiten, je Abschnitt). **Nicht gemessen:** auf einem Gerät.
- **1.0.72 (Build 73)**, 12/2026: Textkästen zeichnen in der Größe des
  Blocks statt der gerundeten Ansicht (verschluckte Zeile im Vorwort).
  **Nicht gemessen:** auf einem Gerät.
- **1.0.73 (Build 74)**, 12/2026: PDF-Seiten mit durchsichtigem Grund,
  durchsichtige Bilder ohne weißen Rand und mit Schatten am Umriss.
  **Nicht gemessen:** auf einem Gerät.
- **1.0.74 (Build 75)**, 12/2026: Nachwort mit denselben Regeln wie das
  Vorwort (zweispaltig, umflossene Fotos, eigene Schrift, am Buchende).
  **Nicht gemessen:** auf einem Gerät.
- **1.0.75 (Build 76)**, 12/2026: Leerzeilen in Vor- und Nachwort bleiben
  beim Sichern stehen; entfernt nur beim Einfügen aus der Zwischenablage
  oder auf Knopfdruck. **Nicht gemessen:** auf einem Gerät.
- **1.0.76 (Build 77)**, 12/2026: alte Fließtextkästen im Vor-/Nachwort
  werden auch bei abweichenden Leerzeilen erkannt (kein doppeltes Stück
  mehr). **Nicht gemessen:** auf einem Gerät.
- **1.0.77 (Build 78)**, 12/2026: Druck-PDF gibt den Speicher je Seite und
  je Bild frei (Absturz bei 7 GB), Absturzspur je Seite. **Nicht gemessen:**
  auf einem Gerät.
- **1.0.78 (Build 79)**, 12/2026: Absturzspur beim Druck-PDF je Block und
  Bild (Datei, Maße, Kante, tiefster Speicher); keine Bildschirmsperre
  während der Ausgabe, Hintergrundwechsel in der Spur. **Nicht gemessen:** auf
  einem Gerät.
- **1.0.79 (Build 80)**, 12/2026: alte PDFs und Buchdateien vor der Ausgabe
  weg, freier Plattenplatz und Dateigröße in der Spur, Abbruch mit Meldung
  bei weniger als 400 MB. **Nicht gemessen:** auf einem Gerät.
- **1.0.80 (Build 81)**, 12/2026: Druck-PDF zeichnet seine Seiten auf dem
  Hauptfaden (Verdacht Wettlauf im Textsatz), Spur innerhalb des
  Textsatzes, Absturzbericht von iOS (MetricKit) im Regal und in den
  Einstellungen. **Nicht gemessen:** auf einem Gerät.
- **1.0.81 (Build 82)**, 12/2026: PDF-Kontext nur noch auf dem Hauptfaden
  (auch Seite beginnen/schließen), Grund und Aufrufstapel einer Ausnahme im
  Bericht. **Nicht gemessen:** auf einem Gerät.
- **1.0.82 (Build 83)**, 12/2026: größerer Adressraum (Extended Virtual
  Addressing) gegen „Failed to grow buffer" beim Druck-PDF, Adressraum und
  Fußabdruck je Seite in der Spur. **Nicht gemessen:** auf einem Gerät.
- **1.0.83 (Build 84)**, 12/2026: Fotoablage — alle Fotos auf einmal
  auswählen bzw. zuordnen, Reihenfolge nach Dateinamen (Zahlen der Größe
  nach). **Nicht gemessen:** auf einem Gerät.
- **1.0.84 (Build 85)**, 12/2026: Wörter, die iOS beim Diktieren oder
  Korrigieren in einer fremden Schrift einsetzt, werden nicht mehr als
  Schriftwechsel gespeichert. **Nicht gemessen:** auf einem Gerät; woher
  die fremde Schrift kam.
- **1.0.85 (Build 86)**, 12/2026: Buchdatei von außen (Doppeltippen in
  Dateien, „Datei einlesen") löst jedes Mal die Rückfrage aus; offenes Buch
  wird dafür geschlossen, Dateien aus iCloud werden zuerst geladen.
  **Nicht gemessen:** auf einem Gerät; welche der vier Ursachen es war.
- **1.0.86 (Build 87)**, 12/2026: Kapitelliste löst keinen Sprung mehr aus,
  wenn sie nur die Wahl der Bühne zurückmeldet (Sprung zur Titelseite auf
  dem Mac); eigene Sprünge stehen in Tempo mit Quelle. **Nicht gemessen:**
  auf einem Gerät.
- **1.0.87 (Build 88)**, 12/2026: Seitenleiste mit kleinen Seitenbildern
  links neben den Seiten, Tipp springt zur Seite, Kapitelnamen als
  Zwischenüberschrift. **Nicht gemessen:** auf einem Gerät.
- **1.0.88 (Build 89)**, 12/2026: Speicherort je Buch — eigene Ablage oder
  ein eingebundener (in „Dateien" geteilter) iCloud-Drive-Ordner; Bücher
  verschieben, beim Anlegen wählen, Ordner einbinden. **Nicht gemessen:**
  auf einem Gerät.
