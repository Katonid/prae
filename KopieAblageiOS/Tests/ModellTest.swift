import Foundation

// Prüfungen ohne iPhone: `sh KopieAblageiOS/Tests/pruefen.sh`

var geprueft = 0
var fehler = 0

func pruefe(_ bedingung: Bool, _ was: String, zeile: Int = #line) {
    geprueft += 1
    if !bedingung {
        fehler += 1
        print("FEHLER (Zeile \(zeile)): \(was)")
    }
}

func nahe(_ a: Double, _ b: Double, _ t: Double = 0.6) -> Bool { abs(a - b) <= t }

/// Zeilenhöhen für ein Blatt mit `hoeheMM`, Schrift `mm` hoch, etwas gestreut.
func zeilen(blattHoeheMM: Double, schriftMM: Double = 4.0, anzahl: Int = 12) -> [Double] {
    (0..<anzahl).map { i in schriftMM * (0.9 + 0.2 * Double(i % 5) / 4) / blattHoeheMM }
}

// MARK: Formatschätzung

do {
    let a4 = Formatschaetzung.schaetzen(breite: 2480, hoehe: 3508, zeilenhoehen: zeilen(blattHoeheMM: 297))
    pruefe(a4.format == .a4, "A4 mit Fließtext → A4 (ist \(a4.format))")
    pruefe(a4.sicher, "A4 mit Fließtext ist sicher")
    pruefe(nahe(a4.breite, 210) && nahe(a4.hoehe, 297, 1), "A4 bekommt 210 × 297 mm (ist \(a4.breite) × \(a4.hoehe))")

    let a5 = Formatschaetzung.schaetzen(breite: 1748, hoehe: 2480, zeilenhoehen: zeilen(blattHoeheMM: 210))
    pruefe(a5.format == .a5, "Halbe Seite mit normaler Schrift → A5 (ist \(a5.format))")
    pruefe(nahe(a5.breite, 148), "A5 ist 148 mm breit (ist \(a5.breite))")

    let a6 = Formatschaetzung.schaetzen(breite: 1240, hoehe: 1748, zeilenhoehen: zeilen(blattHoeheMM: 148))
    pruefe(a6.format == .a6, "Postkarte hochkant → A6 (ist \(a6.format))")

    // Dasselbe Seitenverhältnis wie A4, aber die Schrift ist A5-groß:
    // die Schrift entscheidet.
    let a5klein = Formatschaetzung.schaetzen(breite: 2480, hoehe: 3508, zeilenhoehen: zeilen(blattHoeheMM: 210))
    pruefe(a5klein.format == .a5, "Auflösung ist egal, die Schrift zählt (ist \(a5klein.format))")

    let rezept = Formatschaetzung.schaetzen(breite: 1748, hoehe: 1240, zeilenhoehen: zeilen(blattHoeheMM: 105))
    pruefe(rezept.format == .a6, "Rezept quer → A6 (ist \(rezept.format))")
    pruefe(nahe(rezept.breite, 148) && nahe(rezept.hoehe, 105), "Rezept quer: 148 × 105 mm (ist \(rezept.breite) × \(rezept.hoehe))")

    let a4quer = Formatschaetzung.schaetzen(breite: 3508, hoehe: 2480, zeilenhoehen: zeilen(blattHoeheMM: 210))
    pruefe(a4quer.format == .a4, "A4 quer mit normaler Schrift → A4 (ist \(a4quer.format))")
    pruefe(nahe(a4quer.breite, 297, 1), "A4 quer ist 297 mm breit (ist \(a4quer.breite))")

    let ohneText = Formatschaetzung.schaetzen(breite: 2480, hoehe: 3508, zeilenhoehen: [0.01, 0.012])
    pruefe(ohneText.format == .a4 && !ohneText.sicher, "Zu wenig Text, hochkant → A4, unsicher")

    let ohneTextQuer = Formatschaetzung.schaetzen(breite: 1748, hoehe: 1240, zeilenhoehen: [])
    pruefe(ohneTextQuer.format == .a6, "Ohne Text, quer → A6 (ist \(ohneTextQuer.format))")

    let letter = Formatschaetzung.schaetzen(breite: 2550, hoehe: 3300, zeilenhoehen: [])
    pruefe(letter.format == .letter, "Seitenverhältnis 1,29 → Letter (ist \(letter.format))")

    let bon = Formatschaetzung.schaetzen(breite: 600, hoehe: 2400, zeilenhoehen: zeilen(blattHoeheMM: 320, schriftMM: 3))
    pruefe(bon.format == .bon80, "Langer Bon → 80 mm (ist \(bon.format))")
    pruefe(nahe(bon.breite, 80) && nahe(bon.hoehe, 320), "Bon: 80 × 320 mm (ist \(bon.breite) × \(bon.hoehe))")

    let schmal = Formatschaetzung.schaetzen(breite: 600, hoehe: 2400, zeilenhoehen: zeilen(blattHoeheMM: 232, schriftMM: 3))
    pruefe(schmal.format == .bon58, "Schmaler Bon → 58 mm (ist \(schmal.format))")

    let bonOhne = Formatschaetzung.schaetzen(breite: 500, hoehe: 1500, zeilenhoehen: [])
    pruefe(bonOhne.format == .bon80, "Bon ohne Text → 80 mm")

    let quadrat = Formatschaetzung.schaetzen(breite: 1000, hoehe: 1000, zeilenhoehen: zeilen(blattHoeheMM: 100))
    pruefe(quadrat.format == .eigen && nahe(quadrat.breite, 100, 3), "Quadrat mit Text → eigene Größe aus der Schrift (ist \(quadrat.format), \(quadrat.breite))")

    let riesig = Formatschaetzung.schaetzen(breite: 1000, hoehe: 1000, zeilenhoehen: zeilen(blattHoeheMM: 600))
    pruefe(riesig.breite <= 210.01, "Eigene Größe nie breiter als A4 (ist \(riesig.breite))")

    let quadratOhne = Formatschaetzung.schaetzen(breite: 1000, hoehe: 1000, zeilenhoehen: [])
    pruefe(quadratOhne.format == .eigen && nahe(quadratOhne.breite, 210), "Quadrat ohne Text → A4-breit")

    let zwischen = Formatschaetzung.schaetzen(breite: 2480, hoehe: 3508, zeilenhoehen: zeilen(blattHoeheMM: 297 * 0.84))
    pruefe(!zwischen.sicher, "Genau zwischen A4 und A5: als unsicher markiert")
    let knapp = Formatschaetzung.schaetzen(breite: 2480, hoehe: 3508, zeilenhoehen: zeilen(blattHoeheMM: 297 * 0.92))
    pruefe(knapp.format == .a4 && knapp.sicher, "Schrift 8 % größer als üblich: noch sicher A4")

    // Scan leicht schief entzerrt (3 % zu lang) — passt noch zu A4
    let schief = Formatschaetzung.schaetzen(breite: 2480, hoehe: 3508 * 1.03, zeilenhoehen: zeilen(blattHoeheMM: 297))
    pruefe(schief.format == .a4, "3 % Abweichung im Seitenverhältnis bleibt A4 (ist \(schief.format))")

    pruefe(Formatschaetzung.median([3, 1, 2]) == 2 && Formatschaetzung.median([4, 1, 3, 2]) == 2.5, "Median")

    let g = Papierformat.a5.groesse(seitenverhaeltnis: 210.0 / 148.0)!
    pruefe(nahe(g.breite, 148) && nahe(g.hoehe, 210), "A5 hochkant 148 × 210")
    let gq = Papierformat.a4.groesse(seitenverhaeltnis: 0.5)!
    pruefe(nahe(gq.breite, 297) && nahe(gq.hoehe, 148.5), "Breiter Streifen in A4 quer: volle Länge (ist \(gq))")
    pruefe(Papierformat.eigen.groesse(seitenverhaeltnis: 1) == nil, "Eigene Größe setzt nichts")
}

// MARK: Seitenlage

do {
    let (l, klein) = Seitenlage.anfang(breite: 148, hoehe: 210, auf: .a4)
    pruefe(!klein && nahe(l.x, 31) && nahe(l.y, 43.5), "A5 mittig auf A4 (ist \(l))")

    let (a4, a4klein) = Seitenlage.anfang(breite: 210, hoehe: 297, auf: .a4)
    pruefe(!a4klein && nahe(a4.x, 0) && nahe(a4.y, 0), "A4 auf A4 deckt das Blatt (ist \(a4))")
    pruefe(Seitenlage.angeschnitten(a4, auf: .a4), "A4 voll: Druckrand wird angeschnitten")
    pruefe(!Seitenlage.angeschnitten(l, auf: .a4), "A5 auf A4: nichts angeschnitten")

    let (auf5, verkleinert) = Seitenlage.anfang(breite: 210, hoehe: 297, auf: .a5)
    pruefe(verkleinert && auf5.breite <= 148.01 && auf5.hoehe <= 210.01, "A4 auf A5 wird verkleinert (ist \(auf5))")

    let rand = Seitenlage.eingepasst(breite: 210, hoehe: 297, auf: .a4, rand: Seitenlage.druckrand)
    pruefe(!Seitenlage.angeschnitten(rand, auf: .a4), "Eingepasst in den Druckbereich ist nichts angeschnitten")
    pruefe(Seitenlage.prozent(rand, originalBreite: 210) == 96, "Eingepasst ≈ 96 % (die Breite begrenzt) (ist \(Seitenlage.prozent(rand, originalBreite: 210)))")

    let groesser = Seitenlage.skaliert(l, faktor: 1.2, auf: .a4)
    pruefe(nahe(groesser.mitteX, l.mitteX) && nahe(groesser.mitteY, l.mitteY), "Skalieren hält die Mitte")
    pruefe(nahe(groesser.breite, 177.6) && nahe(groesser.hoehe / groesser.breite, 210.0 / 148), "Skalieren hält das Seitenverhältnis")

    let winzig = Seitenlage.skaliert(l, faktor: 0.01, auf: .a4)
    pruefe(nahe(winzig.breite, Seitenlage.mindestbreite), "Nie kleiner als die Mindestbreite")

    let b = Seitenlage.mitBreite(l, breite: 100, auf: .a4)
    pruefe(nahe(b.breite, 100), "Breite direkt setzen")

    let weg = Seitenlage.verschoben(l, dx: 1000, dy: -1000, auf: .a4)
    pruefe(weg.x <= 210 - Seitenlage.haltebereich + 0.01 && weg.y + weg.hoehe >= Seitenlage.haltebereich - 0.01,
           "Beim Verschieben bleibt ein Stück auf dem Papier (ist \(weg))")

    var fast = l
    fast.x += 1.5
    fast.y = 2.8
    let gerastet = Seitenlage.eingerastet(fast, auf: .a4)
    pruefe(nahe(gerastet.x, 31, 0.01), "Mitte rastet ein (ist \(gerastet.x))")
    pruefe(nahe(gerastet.y, Seitenlage.druckrand, 0.01), "Druckrand rastet ein (ist \(gerastet.y))")
    var frei = l
    frei.x = 50
    pruefe(Seitenlage.eingerastet(frei, auf: .a4).x == 50, "Weit weg rastet nichts ein")
}

// MARK: Bildeinstellung

do {
    pruefe(!Bildeinstellung.standard.feinVerstellt, "Standard ist nicht verstellt")
    var e = Bildeinstellung.standard
    e.kontrast = 1.3
    pruefe(e.feinVerstellt, "Kontrast verstellt")
    pruefe(Bildeinstellung(stil: .original, schaerfe: 0).unveraendert, "Original ohne Schärfe bleibt unverändert")
    let alt = #"{"stil":"grau"}"#.data(using: .utf8)!
    let gelesen = try? JSONDecoder().decode(Bildeinstellung.self, from: alt)
    pruefe(gelesen?.stil == .grau && gelesen?.kontrast == 1, "Unvollständig gemerkter Standard bleibt lesbar")
    let kaputt = #"{"stil":"neon","kontrast":1.5}"#.data(using: .utf8)!
    let k = try? JSONDecoder().decode(Bildeinstellung.self, from: kaputt)
    pruefe(k?.stil == .automatisch && k?.kontrast == 1.5, "Unbekannter Stil → Automatisch")
    let rund = try? JSONDecoder().decode(Bildeinstellung.self, from: JSONEncoder().encode(e))
    pruefe(rund == e, "Hin und zurück")
}

// MARK: Textwerkzeuge

do {
    let t = "Summe  12,50 €\tbar"
    let w = Textwerkzeuge.woerter(in: t).map { String(t[$0]) }
    pruefe(w == ["Summe", "12,50", "€", "bar"], "Wörter trennen (ist \(w))")
    pruefe(Textwerkzeuge.woerter(in: "   ").isEmpty, "Nur Leerraum: keine Wörter")

    func z(_ text: String, oben: Double, hoehe: Double = 0.015) -> Textzeile {
        Textzeile(text: text, x: 0.1, y: 1 - oben - hoehe, breite: 0.5, hoehe: hoehe, woerter: [])
    }
    let seite = [
        z("Musterstraße 4, 12345 Beispielstadt", oben: 0.05),
        z("STADTWERKE MUSTERSTADT", oben: 0.08, hoehe: 0.03),
        z("Tel. 0123 456789", oben: 0.11),
        z("Rechnung", oben: 0.2, hoehe: 0.02),
        z("18.12.2026", oben: 0.22),
        z("Gesamtbetrag Großes Wort unten", oben: 0.8, hoehe: 0.05),
    ]
    pruefe(Textwerkzeuge.namensvorschlag(seite) == "Stadtwerke Musterstadt",
           "Name aus der größten Zeile oben (ist \(Textwerkzeuge.namensvorschlag(seite) ?? "nil"))")
    pruefe(Textwerkzeuge.namensvorschlag([z("18.12.2026 12:30", oben: 0.1)]) == nil, "Nur Ziffern → kein Name")
    pruefe(Textwerkzeuge.namensvorschlag([z("USt-IdNr. DE123456789 Firma", oben: 0.1), z("Quittung", oben: 0.2)]) == "Quittung",
           "USt-Zeile wird übergangen")
    pruefe(Textwerkzeuge.namensvorschlag([]) == nil, "Ohne Text kein Name")

    pruefe(Textwerkzeuge.bereinigt("a/b:c  d") == "a b c d", "Verbotene Zeichen raus (ist \(Textwerkzeuge.bereinigt("a/b:c  d")))")
    pruefe(Textwerkzeuge.bereinigt("..versteckt") == "versteckt", "Kein Punkt am Anfang")
    var kal = Calendar(identifier: .gregorian)
    kal.timeZone = TimeZone(identifier: "Europe/Berlin")!
    let datum = kal.date(from: DateComponents(year: 2026, month: 12, day: 3, hour: 0, minute: 30))!
    pruefe(Textwerkzeuge.dateiname(name: "Quittung", datum: datum, kalender: kal) == "2026-12-03 Quittung", "Dateiname mit Datum")
    pruefe(Textwerkzeuge.dateiname(name: "  ", datum: datum, kalender: kal) == "2026-12-03 Scan", "Leerer Name → Scan")
    pruefe(Textwerkzeuge.dateiname(name: "Quittung", datum: nil) == "Quittung", "Ohne Datum")
    pruefe(Textwerkzeuge.frei("Beleg", vorhanden: ["beleg", "beleg (2)"]) == "Beleg (3)", "Freier Name")
    pruefe(Textwerkzeuge.frei("Neu", vorhanden: ["beleg"]) == "Neu", "Name ist frei")
    pruefe(Textwerkzeuge.gekuerzt("eins zwei drei vier", auf: 12) == "eins zwei", "Kürzen am Wortende")
}

// MARK: Fotoformate und bekannte Größen

do {
    pruefe(Papierformat.passend(breite: 148, hoehe: 210) == .a5, "148 × 210 mm ist A5")
    pruefe(Papierformat.passend(breite: 297.6, hoehe: 210.2) == .a4, "A4 quer, auf 2 mm genau")
    pruefe(Papierformat.passend(breite: 102, hoehe: 152) == .foto10x15, "10 × 15 erkannt")
    pruefe(Papierformat.passend(breite: 80, hoehe: 300) == .bon80, "Bon aus PDF")
    pruefe(Papierformat.passend(breite: 190, hoehe: 260) == nil, "Unbekannte Größe → nil")
    pruefe(Papierformat.foto13x18.istFoto && !Papierformat.a4.istFoto, "Fotoformate gekennzeichnet")
    // 13 × 18 hat fast das Seitenverhältnis von A4 — die Schätzung bleibt bei A4.
    let fast = Formatschaetzung.schaetzen(breite: 1270, hoehe: 1780, zeilenhoehen: [])
    pruefe(!fast.format.istFoto, "Schätzung schlägt nie ein Fotoformat vor (ist \(fast.format))")
    let f = Papierformat.foto10x15.groesse(seitenverhaeltnis: 2.0 / 3.0)!
    pruefe(nahe(f.breite, 152) && nahe(f.hoehe, 101.3), "Querfoto in 10 × 15 (ist \(f))")
}

// MARK: Textsatz (eingefügter KI-Text)

do {
    let text = """
    # Einkaufsliste für das Wochenende

    Hier ist **deine Liste** mit *allem* Wichtigen:

    - Brot
    - Milch
      - fettarm
    1. Erst zum Bäcker
    2) Dann zum Markt
    - [ ] Eier
    - [x] Butter

    ---
    > Ein Zitat
    ```
    let x = 5 * 3
    ```
    Fertig.
    """
    let b = Textsatz.bloecke(text)
    pruefe(b.first == .ueberschrift(stufe: 1, text: "Einkaufsliste für das Wochenende"), "Überschrift (ist \(String(describing: b.first)))")
    pruefe(b.contains(.absatz("Hier ist **deine Liste** mit *allem* Wichtigen:")), "Absatz bleibt roh, Auszeichnung erst in stuecke")
    pruefe(b.contains(.punkt(marke: "•", ebene: 0, text: "Brot")), "Aufzählung")
    pruefe(b.contains(.punkt(marke: "•", ebene: 1, text: "fettarm")), "Eingerückte Aufzählung → Ebene 1")
    pruefe(b.contains(.punkt(marke: "1.", ebene: 0, text: "Erst zum Bäcker")), "Nummeriert mit Punkt")
    pruefe(b.contains(.punkt(marke: "2.", ebene: 0, text: "Dann zum Markt")), "Nummeriert mit Klammer")
    pruefe(b.contains(.punkt(marke: "•", ebene: 0, text: "☐ Eier")) && b.contains(.punkt(marke: "•", ebene: 0, text: "☑ Butter")), "Aufgabenliste")
    pruefe(b.contains(.trennlinie), "Trennlinie")
    pruefe(b.contains(.zitat("Ein Zitat")), "Zitat")
    pruefe(b.contains(.code("let x = 5 * 3")), "Codeblock bleibt wörtlich")
    pruefe(b.last == .absatz("Fertig."), "Letzter Absatz")
    pruefe(b.filter { $0 == .leer }.count == 3, "Leerzeilen werden zusammengefasst (ist \(b.filter { $0 == .leer }.count))")

    let st = Textsatz.stuecke("Hier ist **deine Liste** mit *allem* Wichtigen")
    pruefe(st == [Textstueck(text: "Hier ist "), Textstueck(text: "deine Liste", fett: true),
                  Textstueck(text: " mit "), Textstueck(text: "allem", kursiv: true), Textstueck(text: " Wichtigen")],
           "Fett und kursiv (ist \(st))")
    pruefe(Textsatz.schlicht("5 * 3 = 15") == "5 * 3 = 15", "Einzelnes Sternchen bleibt stehen")
    pruefe(Textsatz.schlicht("Fußnote*") == "Fußnote*", "Sternchen ohne Gegenstück bleibt")
    pruefe(Textsatz.schlicht("**unvollständig") == "**unvollständig", "Fett ohne Ende bleibt wörtlich")
    pruefe(Textsatz.stuecke("Nutze `print()` hier").contains(Textstueck(text: "print()", code: true)), "Code in der Zeile")
    pruefe(Textsatz.schlicht("Siehe [Anleitung](https://beispiel.de/a) unten") == "Siehe Anleitung unten", "Link → Text")
    pruefe(Textsatz.schlicht(#"Preis \*nicht\* kursiv"#) == "Preis *nicht* kursiv", "Maskiertes Sternchen")
    pruefe(Textsatz.stuecke("***beides***").contains { $0.fett && $0.kursiv && $0.text == "beides" }, "Fett und kursiv zugleich")
    pruefe(Textsatz.ueberschrift("#hashtag") == nil, "Hashtag ist keine Überschrift")
    pruefe(Textsatz.nummeriert("2026 war ein Jahr") == nil, "Jahreszahl ist keine Nummerierung")
    pruefe(Textsatz.titelvorschlag(text) == "Einkaufsliste für das Wochenende", "Titel aus der Überschrift")
    pruefe(Textsatz.titelvorschlag("**Liebe Oma,**\nwie geht es dir?") == "Liebe Oma,", "Titel aus der ersten Zeile, ohne Sternchen")
    pruefe(Textsatz.bloecke("\n\n  \n").isEmpty, "Nur Leerzeilen → nichts")
    pruefe(Textsatz.bloecke("Zeile eins\r\nZeile zwei") == [.absatz("Zeile eins"), .absatz("Zeile zwei")], "Windows-Zeilenenden")

    let alt = #"{"schrift":"georgia","groesse":14}"#.data(using: .utf8)!
    let g = try? JSONDecoder().decode(Textgestaltung.self, from: alt)
    pruefe(g?.schrift == .georgia && g?.groesse == 14 && g?.seitenzahlen == true, "Gemerkte Gestaltung bleibt lesbar")
}

// MARK: Ecken (nachträglich gerade ziehen)

do {
    let g = Viereck.ganz
    pruefe(g.istGanz && g.istKonvex, "Ganzes Bild ist ganz und konvex")
    pruefe(nahe(g.flaeche, 1, 0.0001), "Fläche des ganzen Bildes = 1")
    let z = g.zielgroesse(breite: 3000, hoehe: 2000)
    pruefe(nahe(z.breite, 3000) && nahe(z.hoehe, 2000), "Ganzes Bild behält seine Größe")

    let schief = Viereck(obenLinks: .init(x: 0.1, y: 0.1), obenRechts: .init(x: 0.9, y: 0.15),
                         untenRechts: .init(x: 0.85, y: 0.9), untenLinks: .init(x: 0.12, y: 0.95))
    pruefe(schief.istKonvex && !schief.istGanz, "Schiefes Blatt ist konvex, nicht ganz")

    // Über Kreuz gezogen: oben links nach rechts unten → bleibt, wo es war.
    let kreuz = schief.mitEcke(0, auf: .init(x: 0.95, y: 0.95))
    pruefe(kreuz == schief, "Verdrehtes Viereck wird abgelehnt")
    let raus = schief.mitEcke(1, auf: .init(x: 1.4, y: -0.3))
    pruefe(raus.obenRechts == Eckpunkt(x: 1, y: 0), "Ecke bleibt im Bild")
    let klein = Viereck(obenLinks: .init(x: 0.5, y: 0.5), obenRechts: .init(x: 0.52, y: 0.5),
                        untenRechts: .init(x: 0.52, y: 0.52), untenLinks: .init(x: 0.5, y: 0.52))
    pruefe(klein.mitEcke(2, auf: .init(x: 0.51, y: 0.51)) == klein, "Winziges Viereck wird abgelehnt")

    let v = Viereck(visionObenLinks: (0.1, 0.9), obenRechts: (0.9, 0.9), untenRechts: (0.9, 0.1), untenLinks: (0.1, 0.1))
    pruefe(nahe(v.obenLinks.y, 0.1, 0.0001) && nahe(v.untenLinks.y, 0.9, 0.0001), "Vision zählt von unten")

    // Hälfte eines 2000 × 3000-Bildes, gerade: 1000 × 3000.
    let haelfte = Viereck(obenLinks: .init(x: 0, y: 0), obenRechts: .init(x: 0.5, y: 0),
                          untenRechts: .init(x: 0.5, y: 1), untenLinks: .init(x: 0, y: 1))
    let zh = haelfte.zielgroesse(breite: 2000, hoehe: 3000)
    pruefe(nahe(zh.breite, 1000) && nahe(zh.hoehe, 3000), "Zielgröße einer Hälfte")

    // Viermal gedreht = wie vorher; einmal gedreht bleibt konvex.
    let d1 = schief.gedreht
    pruefe(d1.istKonvex, "Gedrehtes Viereck bleibt konvex")
    pruefe(nahe(d1.obenRechts.x, 1 - schief.obenLinks.y, 0.0001) && nahe(d1.obenRechts.y, schief.obenLinks.x, 0.0001),
           "Oben links wandert nach oben rechts")
    let d4 = schief.gedreht.gedreht.gedreht.gedreht
    pruefe(zip(d4.punkte, schief.punkte).allSatisfy { nahe($0.x, $1.x, 1e-9) && nahe($0.y, $1.y, 1e-9) }, "Viermal gedreht = unverändert")
    pruefe(haelfte.gedreht.zielgroesse(breite: 3000, hoehe: 2000).breite.rounded() == 3000, "Gedreht: Breite und Höhe tauschen")
    pruefe(Viereck.eingerueckt(0.08).istKonvex, "Eingerückt ist konvex")

    let daten = try? JSONEncoder().encode(schief)
    pruefe(daten.flatMap { try? JSONDecoder().decode(Viereck.self, from: $0) } == schief, "Ecken lassen sich speichern")
}

// MARK: Vermessung (Größe mit der Kamera)

do {
    // A5 hochkant auf dem Tisch (y = Höhe des Tisches), Ecken im Umlauf.
    func blatt(_ b: Double, _ h: Double, kipp: Double = 0) -> [Raumpunkt] {
        let bm = b / 1000, hm = h / 1000
        return [Raumpunkt(x: 0, y: 0.7, z: 0), Raumpunkt(x: bm, y: 0.7, z: kipp),
                Raumpunkt(x: bm, y: 0.7, z: hm + kipp), Raumpunkt(x: 0, y: 0.7, z: hm)]
    }
    let k = Vermessung.kanten(blatt(148, 210))
    pruefe(k.map { nahe($0.a, 148, 0.01) && nahe($0.b, 210, 0.01) } == true, "Kanten eines A5-Blattes")
    pruefe(Vermessung.kanten(blatt(148, 210, kipp: 0.004)) != nil, "Leicht schräg gelegt ist noch ein Rechteck")

    var schief = blatt(148, 210)
    schief[2] = Raumpunkt(x: 0.2, y: 0.7, z: 0.26)   // eine Ecke auf der Hand
    pruefe(Vermessung.kanten(schief) == nil, "Verzogenes Viereck zählt nicht")
    var raute = blatt(148, 210)
    raute[1].z += 0.08; raute[2].z += 0.08           // Parallelogramm: Kanten gleich, Winkel schief
    pruefe(Vermessung.kanten(raute) == nil, "Parallelogramm zählt nicht")
    pruefe(Vermessung.kanten(blatt(10, 15)) == nil, "Winzig zählt nicht")
    pruefe(Vermessung.kanten(blatt(800, 900)) == nil, "Riesig zählt nicht")
    pruefe(Vermessung.kanten(Array(blatt(148, 210).prefix(3))) == nil, "Drei Ecken zählen nicht")

    let hoch = Vermessung.ausgerichtet(lang: 210, kurz: 148, bildHochkant: true)
    pruefe(hoch.breite == 148 && hoch.hoehe == 210, "Hochkantes Bild: kurze Kante ist die Breite")
    let quer = Vermessung.ausgerichtet(lang: 210, kurz: 148, bildHochkant: false)
    pruefe(quer.breite == 210 && quer.hoehe == 148, "Queres Bild: lange Kante ist die Breite")

    var r = Messreihe()
    for w in [149.0, 147, 148] { r.hinzufuegen(a: w, b: 211) }
    pruefe(r.ergebnis == nil && r.vorlaeufig != nil, "Zu wenige Messungen: noch kein Ergebnis")
    for w in [148.5, 147.5] { r.hinzufuegen(a: 210, b: w) }
    pruefe(r.ergebnis.map { nahe($0.lang, 210.5, 0.6) && nahe($0.kurz, 148, 0.6) } == true, "Fünf ruhige Messungen → Median, Seiten egal")
    var unruhig = Messreihe()
    for w in [140.0, 160, 148, 150, 135] { unruhig.hinzufuegen(a: w, b: 210) }
    pruefe(unruhig.ergebnis == nil, "Unruhige Messung → kein Ergebnis")
    for _ in 0..<5 { unruhig.hinzufuegen(a: 149, b: 210) }
    pruefe(unruhig.ergebnis != nil, "Danach ruhig → Ergebnis")
    for _ in 0..<30 { unruhig.hinzufuegen(a: 149, b: 210) }
    pruefe(unruhig.anzahl == Messreihe.hoechstens, "Reihe bleibt begrenzt")
    unruhig.leeren()
    pruefe(unruhig.anzahl == 0 && unruhig.ergebnis == nil, "Leeren")

    let a5 = Formatschaetzung.gemessen(breite: 151, hoehe: 206)
    pruefe(a5.format == .a5 && a5.breite == 148 && a5.hoehe == 210, "Gemessen 151 × 206 → genau A5")
    let a4quer = Formatschaetzung.gemessen(breite: 293, hoehe: 213)
    pruefe(a4quer.format == .a4 && a4quer.breite == 297 && a4quer.hoehe == 210, "Quer gemessen → A4 quer")
    let bon = Formatschaetzung.gemessen(breite: 78, hoehe: 243)
    pruefe(bon.format == .bon80 && bon.breite == 80 && bon.hoehe == 243, "Bon: Breite rastet, Länge bleibt")
    let frei = Formatschaetzung.gemessen(breite: 175, hoehe: 250)
    pruefe(frei.format == .eigen && frei.breite == 175, "Kein Format → gemessene eigene Größe")
    pruefe(Formatschaetzung.gemessen(breite: 125, hoehe: 180).format == .foto13x18, "Gemessen darf auch ein Fotoformat sein")
}

// MARK: Ordner und Ordnervorschlag

do {
    pruefe(Ordnerpfad.name("") == "Ablage" && Ordnerpfad.name("Steuer/2026") == "2026", "Ordnername")
    pruefe(Ordnerpfad.eltern("Steuer/2026") == "Steuer" && Ordnerpfad.eltern("Steuer") == "", "Elternordner")
    pruefe(Ordnerpfad.verbinden("", "Steuer") == "Steuer" && Ordnerpfad.verbinden("Steuer", "2026") == "Steuer/2026", "Pfade verbinden")
    pruefe(Ordnerpfad.anzeige("Steuer/2026") == "Steuer › 2026" && Ordnerpfad.anzeige("") == "Ablage", "Anzeige")
    pruefe(Ordnerpfad.liegt("Steuer/2026", in: "Steuer") && !Ordnerpfad.liegt("Steuerberater", in: "Steuer"), "Liegt in – kein Namensanfang")
    let alle = ["Steuer", "Steuer/2026", "Steuer/2025", "auto", "Versicherung"]
    pruefe(Ordnerpfad.kinder(von: "", in: alle) == ["auto", "Steuer", "Versicherung"], "Kinder der Wurzel, alphabetisch")
    pruefe(Ordnerpfad.kinder(von: "Steuer", in: alle) == ["Steuer/2025", "Steuer/2026"], "Kinder eines Ordners")
    pruefe(Ordnerpfad.bereinigt(" ..Arzt/Zahnarzt: 2026 ") == "Arzt-Zahnarzt- 2026", "Ordnername bereinigt")
    let ziele = Ordnerpfad.moeglicheZiele(fuer: "Steuer", in: alle)
    pruefe(!ziele.contains("Steuer") && !ziele.contains("Steuer/2026") && !ziele.contains("") && ziele.contains("auto"),
           "Ordner nicht in sich selbst verschieben")

    let bekannte = [
        Ordnervorschlag.Bekannt(ordner: "Steuer", text: "Finanzamt Musterstadt Steuernummer 123/456 Einkommensteuerbescheid 2025"),
        Ordnervorschlag.Bekannt(ordner: "Steuer", text: "Finanzamt Musterstadt Vorauszahlung Einkommensteuer"),
        Ordnervorschlag.Bekannt(ordner: "Versicherung", text: "Allianz Versicherungs-AG Kraftfahrtversicherung Beitragsrechnung Rechnung"),
        Ordnervorschlag.Bekannt(ordner: "Arzt", text: "Praxis Dr. Sommer Zahnarzt Rechnung Behandlung"),
        Ordnervorschlag.Bekannt(ordner: "", text: "Baumarkt Quittung Schrauben Rechnung"),
    ]
    let v = Ordnervorschlag.vorschlagen(text: "Finanzamt Musterstadt – Bescheid über Einkommensteuer und Solidaritätszuschlag Rechnung", bekannte: bekannte)
    pruefe(v?.ordner == "Steuer", "Finanzamt → Steuer")
    pruefe(v?.woerter.contains("finanzamt") == true, "Begründung nennt das Wort")
    pruefe(Ordnervorschlag.vorschlagen(text: "Allianz Kraftfahrtversicherung Nachtrag", bekannte: bekannte)?.ordner == "Versicherung", "Allianz → Versicherung")
    pruefe(Ordnervorschlag.vorschlagen(text: "Rechnung Datum Summe Betrag Euro", bekannte: bekannte) == nil, "Nur Allerweltswörter → kein Vorschlag")
    pruefe(Ordnervorschlag.vorschlagen(text: "Bäckerei Schmidt Brötchen", bekannte: bekannte) == nil, "Unbekannt → kein Vorschlag")
    pruefe(Ordnervorschlag.vorschlagen(text: "Baumarkt Schrauben Dübel", bekannte: bekannte) == nil, "Wurzel wird nicht vorgeschlagen")
    pruefe(Ordnervorschlag.vorschlagen(text: "Finanzamt Musterstadt Allianz Kraftfahrtversicherung", bekannte: bekannte) == nil,
           "Zwei Ordner gleich nah → kein Vorschlag")
    pruefe(Ordnervorschlag.vorschlagen(text: "Finanzamt", bekannte: []) == nil, "Leere Ablage → kein Vorschlag")
    // Viele Belege desselben Absenders im selben Ordner schwächen ihn nicht.
    let viele = (1...8).map { _ in Ordnervorschlag.Bekannt(ordner: "Strom", text: "Stadtwerke Musterstadt Abschlag Stromlieferung") }
        + [Ordnervorschlag.Bekannt(ordner: "Auto", text: "Autohaus Werkstatt Inspektion")]
    pruefe(Ordnervorschlag.vorschlagen(text: "Stadtwerke Jahresabrechnung Stromlieferung", bekannte: viele)?.ordner == "Strom",
           "Häufiger Absender im selben Ordner zählt voll")
}

// MARK: Kantenschliff

do {
    let wahr: [(Double, Double)] = [(100, 80), (500, 90), (495, 630), (95, 620)]
    func innerhalb(_ x: Double, _ y: Double) -> Bool {
        var vz = 0.0
        for i in 0..<4 {
            let a = wahr[i], b = wahr[(i + 1) % 4]
            let k = (b.0 - a.0) * (y - a.1) - (b.1 - a.1) * (x - a.0)
            if vz == 0 { vz = k } else if k * vz < 0 { return false }
        }
        return true
    }
    func bild(papier: UInt8, grund: UInt8) -> Graubild {
        let w = 600, h = 700
        var px = [UInt8](repeating: 0, count: w * h)
        var zufall: UInt32 = 12345
        for y in 0..<h {
            for x in 0..<w {
                zufall = zufall &* 1103515245 &+ 12345
                let rauschen = Int((zufall >> 16) % 13) - 6
                var wert = Int(innerhalb(Double(x), Double(y)) ? papier : grund) + rauschen
                // „Text": kurze dunkle Striche nahe am oberen und linken Rand.
                if innerhalb(Double(x), Double(y)) {
                    if (100...112).contains(y), x % 14 < 8, x > 130, x < 460 { wert = 40 }
                    if (120...128).contains(x), y % 16 < 9, y > 130, y < 580 { wert = 40 }
                }
                px[y * w + x] = UInt8(max(0, min(255, wert)))
            }
        }
        return Graubild(breite: w, hoehe: h, pixel: px)
    }
    func viereck(_ p: [(Double, Double)]) -> Viereck {
        Viereck(obenLinks: .init(x: p[0].0 / 600, y: p[0].1 / 700), obenRechts: .init(x: p[1].0 / 600, y: p[1].1 / 700),
                untenRechts: .init(x: p[2].0 / 600, y: p[2].1 / 700), untenLinks: .init(x: p[3].0 / 600, y: p[3].1 / 700))
    }
    func abstand(_ v: Viereck) -> Double {
        zip(v.punkte, wahr).map { hypot($0.x * 600 - $1.0, $0.y * 700 - $1.1) }.max() ?? 99
    }
    let tisch = bild(papier: 225, grund: 70)
    let zuGross = viereck([(86, 64), (516, 76), (510, 646), (80, 636)])
    let a = Kantenschliff.verfeinert(zuGross, in: tisch)
    pruefe(abstand(a) <= 3, "Zu großer Rahmen wird an den Blattrand gezogen (\(abstand(a)) px)")
    let zuKlein = viereck([(106, 87), (493, 97), (489, 623), (102, 613)])
    let b = Kantenschliff.verfeinert(zuKlein, in: tisch)
    pruefe(abstand(b) <= 3, "Zu kleiner Rahmen geht hinaus bis zum Rand (\(abstand(b)) px)")
    let genau = Kantenschliff.verfeinert(viereck(wahr), in: tisch)
    pruefe(abstand(genau) <= 2, "Richtiger Rahmen bleibt (\(abstand(genau)) px)")
    // Heller Tisch: kein Sprung von hell nach dunkel — nichts ändern
    // (die Textstriche dürfen nicht als Rand gelten).
    let hell = bild(papier: 225, grund: 238)
    pruefe(Kantenschliff.verfeinert(zuGross, in: hell) == zuGross, "Heller Tisch: Ecken bleiben")
    let leer = Graubild(breite: 600, hoehe: 700, pixel: [UInt8](repeating: 128, count: 600 * 700))
    pruefe(Kantenschliff.verfeinert(zuGross, in: leer) == zuGross, "Ohne Kontrast: Ecken bleiben")
    pruefe(Kantenschliff.verfeinert(.ganz, in: tisch).flaeche > 0.5, "Ganzes Bild bleibt brauchbar")
}

// MARK: Belegdatum

do {
    var kal = Calendar(identifier: .gregorian)
    kal.timeZone = TimeZone(identifier: "Europe/Berlin")!
    let heute = kal.date(from: DateComponents(year: 2026, month: 12, day: 22, hour: 10))!
    func tag(_ d: Date?) -> String {
        guard let d else { return "–" }
        let c = kal.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }
    func z(_ t: String, _ oben: Double, _ seite: Int = 0) -> Belegdatum.Zeile { .init(text: t, oben: oben, seite: seite) }

    // Bescheid wie auf dem Bildschirmfoto: „ab 28.10.2026" ist NICHT das Datum.
    let bescheid = [z("Stadt Dortmund", 0.05), z("Datum: 26.11.2026", 0.18),
                    z("Geschäftszeichen 51S074", 0.3), z("geboren 03.04.1961", 0.35), z("ab 28.10.2026  030", 0.6, 1)]
    pruefe(tag(Belegdatum.finden(bescheid, heute: heute, kalender: kal)) == "2026-11-26", "Bescheid: Datum-Zeile gewinnt")
    let brief = [z("Musterfirma GmbH · Hauptstraße 1", 0.04), z("Leistungszeitraum 01.10.2026 bis 31.10.2026", 0.4),
                 z("Dortmund, den 3. November 2026", 0.2), z("Zahlbar bis 17.11.2026", 0.8)]
    pruefe(tag(Belegdatum.finden(brief, heute: heute, kalender: kal)) == "2026-11-03", "Ort, den … mit Monatsnamen")
    let bon = [z("REWE Markt", 0.05), z("Summe EUR 12,40", 0.6), z("19.12.26 14:32", 0.9)]
    pruefe(tag(Belegdatum.finden(bon, heute: heute, kalender: kal)) == "2026-12-19", "Kassenbon mit zweistelligem Jahr")
    let rechnung = [z("Rechnungsdatum 2026-12-01", 0.2), z("Lieferdatum 28.11.2026", 0.22)]
    pruefe(tag(Belegdatum.finden(rechnung, heute: heute, kalender: kal)) == "2026-12-01", "Rechnungsdatum vor Lieferdatum")
    pruefe(Belegdatum.finden([z("fällig am 15.01.2027", 0.2)], heute: heute, kalender: kal) == nil, "Nur Fälligkeit → kein Datum")
    pruefe(Belegdatum.finden([z("Vertrag 31.02.2026", 0.2)], heute: heute, kalender: kal) == nil, "Unmögliches Datum zählt nicht")
    pruefe(Belegdatum.finden([z("Termin 03.03.2027", 0.2)], heute: heute, kalender: kal) == nil, "Zukunft zählt nicht")
    pruefe(Belegdatum.finden([z("Version 1.2.3", 0.2), z("Tel. 0231 12345", 0.3)], heute: heute, kalender: kal) == nil,
           "Keine Daten → nichts")
    pruefe(tag(Textwerkzeuge.datumImNamen("2026-11-26 Bescheid GdB", kalender: kal)) == "2026-11-26", "Datum im Dateinamen")
    pruefe(Textwerkzeuge.datumImNamen("Bescheid 2026-11-26", kalender: kal) == nil
           && Textwerkzeuge.datumImNamen("2026-13-01 x", kalender: kal) == nil, "Kein Datum vorn im Namen")
}

// MARK: Fragesuche

do {
    let p1 = Fragesuche.planOhneKI("Finde alle Dokumente, in denen es um Simons Krankenversicherung geht.")
    pruefe(p1.gruppen.count == 2, "Ohne KI: zwei Merkmale (\(p1.gruppen))")
    pruefe(p1.gruppen.first?.contains("simon") == true, "Genitiv-s: Simons → simon")
    let p2 = Fragesuche.planOhneKI("Finde alle Nachrichten vom Naturfreundeverein Witten")
    pruefe(p2.gruppen.count == 2 && p2.gruppen[0].contains(where: { "naturfreunde".hasPrefix($0) }),
           "Langes Wort auch als Wortanfang (\(p2.gruppen))")
    let doks: [(name: String, text: String)] = [
        ("2026-03-01 Beitrag", "Techniker Krankenkasse Versicherter Simon Muster Beitragsbescheid"),
        ("2026-04-02 Arzt", "Praxis Dr. Sommer Rechnung für Anna Muster"),
        ("2026-05-03 Einladung", "NaturFreunde Witten e.V. Einladung zur Jahreshauptversammlung"),
        ("2026-06-04 Kasse Anna", "Techniker Krankenkasse Versicherte Anna Muster"),
    ]
    let ki = Fragesuche.Plan(gruppen: [["Simon"], ["Krankenversicherung", "Krankenkasse", "TK"]])
    let t = Fragesuche.bewerten(ki, dokumente: doks)
    pruefe(t.first?.index == 0 && t.first?.gruppen == 2, "Simon + Krankenkasse oben")
    pruefe(t.contains { $0.index == 3 && $0.gruppen == 1 } && !t.contains { $0.index == 1 }, "Annas Kasse nur teilweise, Arzt gar nicht")
    let t2 = Fragesuche.bewerten(p2, dokumente: doks)
    pruefe(t2.first?.index == 2 && t2.first?.gruppen == 2, "Naturfreunde Witten ohne KI gefunden")
    pruefe(Fragesuche.normiert("Gebühr STRASSE Straße") == "gebuhr strasse strasse", "Normieren: Akzente, ß")
    pruefe(Fragesuche.bewerten(Fragesuche.Plan(gruppen: []), dokumente: doks).isEmpty, "Leerer Plan → nichts")
}

// MARK: Geteilte Ordner

do {
    let g = ":Familie/Arzt"
    pruefe(Ordnerpfad.istGeteilt(g) && !Ordnerpfad.istGeteilteWurzel(g) && Ordnerpfad.istGeteilteWurzel(":Familie"),
           "Geteilt erkannt")
    pruefe(!Ordnerpfad.istGeteilt("Steuer/2026") && !Ordnerpfad.istGeteilt(""), "Eigene Ordner sind nicht geteilt")
    pruefe(Ordnerpfad.name(":Familie") == "Familie" && Ordnerpfad.name(g) == "Arzt", "Name ohne Doppelpunkt")
    pruefe(Ordnerpfad.anzeige(g) == "Familie › Arzt", "Anzeige ohne Doppelpunkt")
    pruefe(Ordnerpfad.geteilteWurzel(g) == ":Familie" && Ordnerpfad.geteilteWurzel("Steuer") == "", "Wurzel des geteilten Ordners")
    pruefe(Ordnerpfad.eltern(g) == ":Familie" && Ordnerpfad.eltern(":Familie") == "", "Eltern im geteilten Ordner")
    pruefe(Ordnerpfad.moeglicheZiele(fuer: ":Familie", in: ["Steuer", ":Familie"]).isEmpty, "Geteilter Ordner wird nicht verschoben")
    pruefe(Ordnerpfad.moeglicheZiele(fuer: "Steuer", in: ["Steuer", ":Familie"]).contains(":Familie"),
           "Eigener Ordner darf in den geteilten")
    pruefe(!Ordnerpfad.bereinigt(":Familie").hasPrefix(":"), "Echter Name beginnt nie mit Doppelpunkt")
    pruefe(Ordnerpfad.kinder(von: "", in: ["Steuer", ":Familie", ":Familie/Arzt"]) == [":Familie", "Steuer"],
           "Geteilte Ordner zuerst")
}

print("\(geprueft) Prüfungen, \(fehler) Fehler")
exit(fehler == 0 ? 0 : 1)
