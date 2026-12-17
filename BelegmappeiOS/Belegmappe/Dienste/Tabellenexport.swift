import Foundation

/// Schreibt Rechnungen als Excel-Arbeitsmappe (.xlsx).
///
/// Warum .xlsx und nicht Numbers oder CSV: Das Numbers-Format ist nicht
/// offengelegt und lässt sich nicht schreiben. CSV kennt keine Farben, keine
/// Spaltenbreiten, keine Datums- und Eurozellen. .xlsx öffnen Excel,
/// Numbers, Google Tabellen und die Dateivorschau von iOS gleichermaßen —
/// mit Formatierung, echten Datumswerten (sortier- und filterbar) und
/// Summenformeln.
///
/// Reine Foundation, keine Fremdbibliothek: Das Zip wird „gespeichert"
/// (ohne Kompression) geschrieben — das dürfen Zip-Archive, Excel und
/// Numbers lesen es. Damit lässt sich die Datei auch unter Linux erzeugen
/// und prüfen (`Tests/tabelle-pruefen.sh`).
enum Tabellenexport {

    struct Ergebnis {
        var daten: Data
        var anzahl: Int
        var summeCent: Int
    }

    /// - Parameters:
    ///   - rechnungen: schon gefiltert; sortiert wird hier (Rechnungsdatum).
    ///   - personen: um Satz und Namen nachzuschlagen.
    ///   - auswahl: Klartext der Auswahl für die Kopfzeile, z. B.
    ///     „Offene Rechnungen · Anna · 2026".
    static func arbeitsmappe(rechnungen: [Rechnung], personen: [Person], auswahl: String,
                             vorlauf: Int = 7, heute: Kalendertag = .heute,
                             erstellt: Date = Date()) -> Ergebnis {
        let person: (UUID?) -> Person? = { id in personen.first { $0.id == id } }
        let liste = rechnungen.sorted { a, b in
            let x = a.rechnungsdatum ?? Kalendertag(a.erfasstAm)
            let y = b.rechnungsdatum ?? Kalendertag(b.erfasstAm)
            return x == y ? a.titel.localizedStandardCompare(b.titel) == .orderedAscending : x < y
        }
        var mappe = Mappe()
        let blatt1 = rechnungsblatt(liste, person: person, auswahl: auswahl, vorlauf: vorlauf,
                                    heute: heute, erstellt: erstellt, mappe: &mappe)
        let blatt2 = uebersichtsblatt(liste, person: person, personen: personen, auswahl: auswahl,
                                      heute: heute, mappe: &mappe)
        let daten = mappe.paket(blaetter: [("Rechnungen", blatt1), ("Übersicht", blatt2)],
                                druckTitel: "'Rechnungen'!$4:$4",
                                filter: liste.isEmpty ? nil : "'Rechnungen'!$A$4:$\(spalte(rechnungsspalten.count - 1))$\(4 + liste.count)",
                                titel: "Arztrechnungen – \(auswahl)", erstellt: erstellt)
        return Ergebnis(daten: daten, anzahl: liste.count, summeCent: liste.reduce(0) { $0 + ($1.betragCent ?? 0) })
    }

    /// „Arztrechnungen – Offen – Anna – 2026-12-17.xlsx"
    static func dateiname(teile: [String], heute: Kalendertag = .heute) -> String {
        let erlaubt = teile
            .map { $0.components(separatedBy: CharacterSet(charactersIn: "/\\:?*\"<>|")).joined(separator: "-") }
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        return (["Arztrechnungen"] + erlaubt + [heute.iso]).joined(separator: " – ") + ".xlsx"
    }

    // MARK: - Blatt „Rechnungen"

    /// Spalten des Rechnungsblatts. `gruppe`: 1 = Krankenkasse, 2 = Beihilfe
    /// (eigene Kopffarbe und Band darüber).
    private static let rechnungsspalten: [(titel: String, breite: Double, lage: Lage, gruppe: Int)] = [
        ("Person", 15, .links, 0), ("Rechnungsdatum", 15, .mitte, 0), ("Arzt / Aussteller", 32, .links, 0),
        ("Abrechnungsstelle", 24, .links, 0), ("Leistung", 38, .links, 0), ("Rechnungs-Nr.", 14, .links, 0),
        ("Betrag", 13, .rechts, 0), ("Zahlungsziel", 13, .mitte, 0), ("Bezahlt am", 13, .mitte, 0),
        ("Stand", 19, .mitte, 0),
        ("Eingereicht", 13, .mitte, 1), ("Erstattet am", 13, .mitte, 1), ("Erstattet", 13, .rechts, 1),
        ("Eingereicht", 13, .mitte, 2), ("Erstattet am", 13, .mitte, 2), ("Erstattet", 13, .rechts, 2),
        ("Erstattung ausstehend", 14, .rechts, 0), ("Eigenanteil", 13, .rechts, 0),
        ("Behandlung", 22, .links, 0), ("Notiz", 40, .links, 0),
        // 1.0.10: Kranken- oder Pflegeversicherung — als Filter nutzbar.
        ("Versicherung", 14, .mitte, 0),
    ]

    enum Lage { case links, mitte, rechts }

    static func kopfstil(_ lage: Lage, gruppe: Int = 0) -> Zellstil {
        switch (gruppe, lage) {
        case (1, .rechts): return .kopfKasseRechts
        case (1, _): return .kopfKasse
        case (2, .rechts): return .kopfBeihilfeRechts
        case (2, _): return .kopfBeihilfe
        case (_, .mitte): return .kopfMitte
        case (_, .rechts): return .kopfRechts
        default: return .kopf
        }
    }

    private static func rechnungsblatt(_ liste: [Rechnung], person: (UUID?) -> Person?, auswahl: String,
                                       vorlauf: Int, heute: Kalendertag, erstellt: Date,
                                       mappe: inout Mappe) -> String {
        var b = Blattschreiber(mappe: mappe)
        let letzte = rechnungsspalten.count - 1
        b.zeile(1, hoehe: 30) { z in z.text(0, "Arztrechnungen", .titel) }
        let kopfzeile = "\(auswahl)  ·  \(liste.count == 1 ? "1 Rechnung" : "\(liste.count) Rechnungen")  ·  erstellt am \(Kalendertag(erstellt).text)"
        b.zeile(2, hoehe: 18) { z in z.text(0, kopfzeile, .unterzeile) }
        b.zeile(3, hoehe: 20) { z in
            z.text(10, "Krankenkasse", .gruppeKasse); z.text(11, "", .gruppeKasse); z.text(12, "", .gruppeKasse)
            z.text(13, "Beihilfe", .gruppeBeihilfe); z.text(14, "", .gruppeBeihilfe); z.text(15, "", .gruppeBeihilfe)
        }
        b.verbinden("K3:M3")
        b.verbinden("N3:P3")
        b.zeile(4, hoehe: 34) { z in
            for (i, s) in rechnungsspalten.enumerated() {
                z.text(i, s.titel, kopfstil(s.lage, gruppe: s.gruppe))
            }
        }

        var r = 5
        for rechnung in liste {
            let p = person(rechnung.personID)
            let streifen = (r - 5) % 2 == 1
            b.zeile(r, hoehe: 20) { z in
                z.text(0, p?.name ?? "–", .text(streifen))
                z.datum(1, rechnung.rechnungsdatum, streifen)
                z.text(2, rechnung.aussteller, .text(streifen))
                z.text(3, rechnung.abrechnungsstelle, .text(streifen))
                z.text(4, rechnung.leistung, .text(streifen))
                z.text(5, rechnung.rechnungsnummer, .text(streifen))
                z.geld(6, rechnung.betragCent, streifen, fett: true)
                if let f = rechnung.faelligAm {
                    z.datum(7, f, streifen, angenommen: rechnung.faelligAngenommen)
                } else {
                    z.leer(7, streifen)
                }
                z.datum(8, rechnung.bezahltAm.map { Kalendertag($0) }, streifen)
                let (standText, standStil) = stand(rechnung, p, vorlauf: vorlauf, heute: heute)
                z.text(9, standText, standStil)

                if rechnung.hatKasse(p) {
                    z.datum(10, rechnung.kasseEingereichtAm.map { Kalendertag($0) }, streifen)
                    z.datum(11, rechnung.kasseErstattetAm.map { Kalendertag($0) }, streifen)
                    z.geld(12, rechnung.kasseErstattetCent, streifen)
                } else {
                    let grund = rechnung.kasseDirekt(p) ? "direkt" : "entfällt"
                    for s in 10...12 { z.text(s, grund, .leise(streifen)) }
                }
                if rechnung.hatBeihilfe(p) {
                    z.datum(13, rechnung.beihilfeEingereichtAm.map { Kalendertag($0) }, streifen)
                    z.datum(14, rechnung.beihilfeErstattetAm.map { Kalendertag($0) }, streifen)
                    z.geld(15, rechnung.beihilfeErstattetCent, streifen)
                } else {
                    for s in 13...15 { z.text(s, "entfällt", .leise(streifen)) }
                }
                let aus = rechnung.ausstehendeErstattung(p)
                z.geld(16, aus == 0 ? nil : aus, streifen)
                z.geld(17, rechnung.eigenanteil(p), streifen)
                z.text(18, rechnung.behandlung, .text(streifen))
                z.text(19, rechnung.notiz, .text(streifen))
                z.text(20, rechnung.versicherung.kurz, .text(streifen))
            }
            r += 1
        }

        // Summenzeile — als Formel, damit sie nach eigenen Änderungen stimmt.
        let ende = r - 1
        b.zeile(r, hoehe: 24) { z in
            z.text(0, "Summe", .summeText)
            for s in 1...letzte {
                switch s {
                case 6, 12, 15, 16, 17:
                    let wert = liste.reduce(0) { acc, x in
                        let p = person(x.personID)
                        switch s {
                        case 6: return acc + (x.betragCent ?? 0)
                        case 12: return acc + (x.kasseErstattetCent ?? 0)
                        case 15: return acc + (x.beihilfeErstattetCent ?? 0)
                        case 16: return acc + x.ausstehendeErstattung(p)
                        default: return acc + (x.eigenanteil(p) ?? 0)
                        }
                    }
                    let c = spalte(s)
                    z.formel(s, liste.isEmpty ? "0" : "SUM(\(c)5:\(c)\(ende))", cent: wert, .summeGeld)
                case 2:
                    z.text(s, liste.count == 1 ? "1 Rechnung" : "\(liste.count) Rechnungen", .summeText)
                default:
                    z.text(s, "", .summeText)
                }
            }
        }
        if liste.contains(where: \.faelligAngenommen) {
            b.zeile(r + 2, hoehe: 16) { z in
                z.text(0, "Kursiv gesetzte Zahlungsziele standen nicht auf der Rechnung, sondern sind angenommen (Rechnungsdatum + 30 Tage).", .unterzeile)
            }
        }
        mappe = b.mappe
        return b.xml(spalten: rechnungsspalten.map(\.breite), fixiertBis: 4, fixiertSpalten: 1,
                     filter: liste.isEmpty ? nil : "A4:\(spalte(letzte))\(ende)", quer: true)
    }

    /// Klartext und Farbe für die Spalte „Stand" (auch für die Vorschau im Export-Bildschirm).
    static func stand(_ r: Rechnung, _ p: Person?, vorlauf: Int, heute: Kalendertag) -> (String, Zellstil) {
        if !r.bezahlt {
            switch r.dringlichkeit(vorlauf: vorlauf, heute: heute) {
            case .ueberfaellig: return ("Überfällig", .standRot)
            case .heute: return ("Heute fällig", .standRot)
            case .bald: return ("Bald fällig", .standBernstein)
            default: return ("Zu bezahlen", .standBernstein)
            }
        }
        if r.vollstaendig(p) { return ("Erledigt", .standMinze) }
        let eingereicht = r.eingereicht(p)
        return (eingereicht ? "Erstattung offen" : "Noch einzureichen", .standViolett)
    }

    // MARK: - Blatt „Übersicht"

    private static func uebersichtsblatt(_ liste: [Rechnung], person: (UUID?) -> Person?, personen: [Person],
                                         auswahl: String, heute: Kalendertag, mappe: inout Mappe) -> String {
        var b = Blattschreiber(mappe: mappe)
        b.zeile(1, hoehe: 30) { z in z.text(0, "Übersicht", .titel) }
        b.zeile(2, hoehe: 18) { z in z.text(0, auswahl, .unterzeile) }

        struct Summe {
            var anzahl = 0, betrag = 0, kasse = 0, beihilfe = 0, ausstehend = 0, eigen = 0, zuZahlen = 0
            mutating func add(_ r: Rechnung, _ p: Person?) {
                anzahl += 1
                betrag += r.betragCent ?? 0
                kasse += r.kasseErstattetCent ?? 0
                beihilfe += r.beihilfeErstattetCent ?? 0
                ausstehend += r.ausstehendeErstattung(p)
                eigen += r.eigenanteil(p) ?? 0
                if !r.bezahlt { zuZahlen += r.betragCent ?? 0 }
            }
        }
        let kopf = ["", "Rechnungen", "Summe", "Kasse erstattet", "Beihilfe erstattet",
                    "Erstattung ausstehend", "Eigenanteil", "Noch zu bezahlen"]

        func tabelle(ab start: Int, titel: String, gruppen: [(String, Summe)]) -> Int {
            var z0 = start
            b.zeile(z0, hoehe: 22) { z in z.text(0, titel, .abschnitt) }
            z0 += 1
            b.zeile(z0, hoehe: 30) { z in
                for (i, k) in kopf.enumerated() {
                    z.text(i, i == 0 ? titel.components(separatedBy: " ").last ?? "" : k,
                           kopfstil(i == 0 ? .links : i == 1 ? .mitte : .rechts))
                }
            }
            z0 += 1
            var gesamt = Summe()
            for (i, (name, s)) in gruppen.enumerated() {
                let streifen = i % 2 == 1
                b.zeile(z0, hoehe: 20) { z in
                    z.text(0, name, .fett(streifen))
                    z.zahl(1, s.anzahl, streifen)
                    z.geld(2, s.betrag, streifen, fett: true)
                    z.geld(3, s.kasse, streifen)
                    z.geld(4, s.beihilfe, streifen)
                    z.geld(5, s.ausstehend, streifen)
                    z.geld(6, s.eigen, streifen)
                    z.geld(7, s.zuZahlen, streifen)
                }
                gesamt.anzahl += s.anzahl; gesamt.betrag += s.betrag; gesamt.kasse += s.kasse
                gesamt.beihilfe += s.beihilfe; gesamt.ausstehend += s.ausstehend
                gesamt.eigen += s.eigen; gesamt.zuZahlen += s.zuZahlen
                z0 += 1
            }
            if gruppen.count > 1 {
                let von = start + 2, bis = z0 - 1
                b.zeile(z0, hoehe: 24) { z in
                    z.text(0, "Gesamt", .summeText)
                    z.formelZahl(1, "SUM(B\(von):B\(bis))", wert: gesamt.anzahl)
                    let werte = [gesamt.betrag, gesamt.kasse, gesamt.beihilfe, gesamt.ausstehend, gesamt.eigen, gesamt.zuZahlen]
                    for (i, w) in werte.enumerated() {
                        let c = spalte(i + 2)
                        z.formel(i + 2, "SUM(\(c)\(von):\(c)\(bis))", cent: w, .summeGeld)
                    }
                }
                z0 += 1
            }
            return z0
        }

        // Kennzahlen oben: drei große Werte.
        var alles = Summe()
        for r in liste { alles.add(r, person(r.personID)) }
        b.zeile(4, hoehe: 18) { z in
            z.text(0, "Rechnungssumme", .kachelTitel)
            z.text(2, "Erstattet", .kachelTitel)
            z.text(4, "Erstattung ausstehend", .kachelTitel)
            z.text(6, "Noch zu bezahlen", .kachelTitel)
        }
        b.zeile(5, hoehe: 34) { z in
            z.geld(0, alles.betrag, .kachelWert)
            z.geld(2, alles.kasse + alles.beihilfe, .kachelWert)
            z.geld(4, alles.ausstehend, .kachelWert)
            z.geld(6, alles.zuZahlen, .kachelWert)
        }

        var jahre: [Int: Summe] = [:]
        for r in liste {
            let j = (r.rechnungsdatum ?? Kalendertag(r.erfasstAm)).jahr
            jahre[j, default: Summe()].add(r, person(r.personID))
        }
        var weiter = tabelle(ab: 7, titel: "Nach Jahr",
                             gruppen: jahre.keys.sorted(by: >).map { (String($0), jahre[$0]!) })

        let ids = Set(liste.map(\.personID))
        if ids.count > 1 {
            var jePerson: [String: Summe] = [:]
            for r in liste {
                jePerson[person(r.personID)?.name ?? "Ohne Person", default: Summe()].add(r, person(r.personID))
            }
            weiter = tabelle(ab: weiter + 1, titel: "Nach Person",
                             gruppen: jePerson.keys.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
                                .map { ($0, jePerson[$0]!) })
        }

        // Sätze der Personen — erklärt „ausstehend".
        let beteiligte = personen.filter { ids.contains($0.id) }
        if !beteiligte.isEmpty {
            weiter += 1
            b.zeile(weiter, hoehe: 22) { z in z.text(0, "Erstattungssätze", .abschnitt) }
            weiter += 1
            for p in beteiligte {
                b.zeile(weiter, hoehe: 18) { z in
                    z.text(0, p.name, .fett(false))
                    z.text(1, p.aufteilung + (p.kasse.isEmpty ? "" : " · \(p.kasse)")
                           + (p.beihilfestelle.isEmpty ? "" : " · \(p.beihilfestelle)"), .text(false))
                }
                weiter += 1
            }
        }
        mappe = b.mappe
        return b.xml(spalten: [18, 13, 16, 17, 17, 17, 15, 17], fixiertBis: 0, fixiertSpalten: 0,
                     filter: nil, quer: true)
    }

    // MARK: - Spaltenbuchstaben

    static func spalte(_ i: Int) -> String {
        var n = i + 1
        var s = ""
        while n > 0 {
            let r = (n - 1) % 26
            s = String(UnicodeScalar(UInt8(65 + r))) + s
            n = (n - 1) / 26
        }
        return s
    }

    /// Excel zählt Tage ab dem 30.12.1899.
    static func seriennummer(_ t: Kalendertag) -> Int {
        tageSeitNull(t.jahr, t.monat, t.tag) - tageSeitNull(1899, 12, 30)
    }

    private static func tageSeitNull(_ y0: Int, _ m: Int, _ d: Int) -> Int {
        // Howard Hinnant, days_from_civil
        let y = m <= 2 ? y0 - 1 : y0
        let era = (y >= 0 ? y : y - 399) / 400
        let yoe = y - era * 400
        let doy = (153 * (m + (m > 2 ? -3 : 9)) + 2) / 5 + d - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        return era * 146097 + doe
    }
}

// MARK: - Zellstile

extension Tabellenexport {
    /// Index in `cellXfs` von styles.xml — Reihenfolge MUSS zu `stilXML` passen.
    enum Zellstil: Int {
        case standard = 0, titel, unterzeile, kopf
        case textA, textB, datumA, datumB, geldA, geldB, geldFettA, geldFettB
        case leiseA, leiseB, standRot, standBernstein, standViolett, standMinze
        case summeText, summeGeld, abschnitt, kachelTitel, kachelWert
        case fettA, fettB, zahlA, zahlB, datumKursivA, datumKursivB
        case kopfMitte, kopfRechts, kopfKasse, kopfKasseRechts, kopfBeihilfe, kopfBeihilfeRechts
        case gruppeKasse, gruppeBeihilfe, summeZahl

        static func text(_ streifen: Bool) -> Zellstil { streifen ? .textB : .textA }
        static func leise(_ streifen: Bool) -> Zellstil { streifen ? .leiseB : .leiseA }
        static func fett(_ streifen: Bool) -> Zellstil { streifen ? .fettB : .fettA }
    }

    static let stilXML: String = {
        let petrol = "FF087F85", tinte = "FF14313A", grau = "FF6B7280"
        let fonts = [
            "<font><sz val=\"11\"/><color rgb=\"\(tinte)\"/><name val=\"Calibri\"/><family val=\"2\"/></font>",              // 0
            "<font><b/><sz val=\"20\"/><color rgb=\"\(petrol)\"/><name val=\"Calibri\"/><family val=\"2\"/></font>",         // 1 Titel
            "<font><sz val=\"10\"/><color rgb=\"\(grau)\"/><name val=\"Calibri\"/><family val=\"2\"/></font>",              // 2 leise
            "<font><b/><sz val=\"10\"/><color rgb=\"FFFFFFFF\"/><name val=\"Calibri\"/><family val=\"2\"/></font>",         // 3 Kopf
            "<font><b/><sz val=\"11\"/><color rgb=\"FFC0392B\"/><name val=\"Calibri\"/><family val=\"2\"/></font>",         // 4 rot
            "<font><b/><sz val=\"11\"/><color rgb=\"FFA8650A\"/><name val=\"Calibri\"/><family val=\"2\"/></font>",         // 5 bernstein
            "<font><b/><sz val=\"11\"/><color rgb=\"FF6D4BC2\"/><name val=\"Calibri\"/><family val=\"2\"/></font>",         // 6 violett
            "<font><b/><sz val=\"11\"/><color rgb=\"FF1E8E5A\"/><name val=\"Calibri\"/><family val=\"2\"/></font>",         // 7 minze
            "<font><b/><sz val=\"11\"/><color rgb=\"\(tinte)\"/><name val=\"Calibri\"/><family val=\"2\"/></font>",         // 8 fett
            "<font><b/><sz val=\"13\"/><color rgb=\"\(petrol)\"/><name val=\"Calibri\"/><family val=\"2\"/></font>",        // 9 Abschnitt
            "<font><b/><sz val=\"18\"/><color rgb=\"\(tinte)\"/><name val=\"Calibri\"/><family val=\"2\"/></font>",         // 10 Kachelwert
            "<font><i/><sz val=\"11\"/><color rgb=\"FFA8650A\"/><name val=\"Calibri\"/><family val=\"2\"/></font>",         // 11 kursiv angenommen
        ]
        func fill(_ rgb: String) -> String {
            "<fill><patternFill patternType=\"solid\"><fgColor rgb=\"\(rgb)\"/><bgColor indexed=\"64\"/></patternFill></fill>"
        }
        let fills = [
            "<fill><patternFill patternType=\"none\"/></fill>",
            "<fill><patternFill patternType=\"gray125\"/></fill>",
            fill(petrol),       // 2 Kopf
            fill("FFF1F7F7"),   // 3 Streifen
            fill("FFFDE8E6"),   // 4 rot
            fill("FFFFF3D6"),   // 5 bernstein
            fill("FFEEE8FB"),   // 6 violett
            fill("FFE3F6EE"),   // 7 minze
            fill("FFDCEDEE"),   // 8 Summe
            fill("FF0B5C63"),   // 9 Kasse
            fill("FF6D4BC2"),   // 10 Beihilfe
        ]
        let linie = "FFE3E8EA"
        let borders = [
            "<border><left/><right/><top/><bottom/><diagonal/></border>",
            "<border><left/><right/><top/><bottom style=\"thin\"><color rgb=\"\(linie)\"/></bottom><diagonal/></border>",
            "<border><left/><right/><top style=\"medium\"><color rgb=\"\(petrol)\"/></top><bottom style=\"medium\"><color rgb=\"\(petrol)\"/></bottom><diagonal/></border>",
            "<border><left/><right/><top/><bottom style=\"medium\"><color rgb=\"\(petrol)\"/></bottom><diagonal/></border>",
        ]
        // numFmt 164 Datum, 165 Euro
        func xf(_ num: Int, _ font: Int, _ fill: Int, _ border: Int,
                _ h: String? = nil, _ v: String = "center", wrap: Bool = false, einzug: Int = 0) -> String {
            var a = "<alignment vertical=\"\(v)\""
            if let h { a += " horizontal=\"\(h)\"" }
            if wrap { a += " wrapText=\"1\"" }
            if einzug > 0 { a += " indent=\"\(einzug)\"" }
            a += "/>"
            return "<xf numFmtId=\"\(num)\" fontId=\"\(font)\" fillId=\"\(fill)\" borderId=\"\(border)\" xfId=\"0\""
                + (num > 0 ? " applyNumberFormat=\"1\"" : "")
                + " applyFont=\"1\" applyFill=\"1\" applyBorder=\"1\" applyAlignment=\"1\">\(a)</xf>"
        }
        let xfs = [
            xf(0, 0, 0, 0),                              // standard
            xf(0, 1, 0, 0, nil, "bottom"),               // titel
            xf(0, 2, 0, 0),                              // unterzeile
            xf(0, 3, 2, 0, "left", "center", wrap: true, einzug: 0), // kopf
            xf(0, 0, 0, 1),                              // textA
            xf(0, 0, 3, 1),                              // textB
            xf(164, 0, 0, 1, "center"),                  // datumA
            xf(164, 0, 3, 1, "center"),                  // datumB
            xf(165, 0, 0, 1, "right", einzug: 1),                   // geldA
            xf(165, 0, 3, 1, "right", einzug: 1),                   // geldB
            xf(165, 8, 0, 1, "right", einzug: 1),                   // geldFettA
            xf(165, 8, 3, 1, "right", einzug: 1),                   // geldFettB
            xf(0, 2, 0, 1, "center"),                    // leiseA
            xf(0, 2, 3, 1, "center"),                    // leiseB
            xf(0, 4, 4, 1, "center"),                    // standRot
            xf(0, 5, 5, 1, "center"),                    // standBernstein
            xf(0, 6, 6, 1, "center"),                    // standViolett
            xf(0, 7, 7, 1, "center"),                    // standMinze
            xf(0, 8, 8, 2),                              // summeText
            xf(165, 8, 8, 2, "right", einzug: 1),                   // summeGeld
            xf(0, 9, 0, 0, nil, "bottom"),               // abschnitt
            xf(0, 2, 0, 0, nil, "bottom"),               // kachelTitel
            xf(165, 10, 0, 0, "left", "top"),            // kachelWert
            xf(0, 8, 0, 1),                              // fettA
            xf(0, 8, 3, 1),                              // fettB
            xf(1, 0, 0, 1, "center"),                    // zahlA
            xf(1, 0, 3, 1, "center"),                    // zahlB
            xf(164, 11, 0, 1, "center"),                 // datumKursivA
            xf(164, 11, 3, 1, "center"),                 // datumKursivB
            xf(0, 3, 2, 0, "center", "center", wrap: true), // kopfMitte
            xf(0, 3, 2, 0, "right", "center", wrap: true, einzug: 1),  // kopfRechts
            xf(0, 3, 9, 0, "center", "center", wrap: true), // kopfKasse
            xf(0, 3, 9, 0, "right", "center", wrap: true, einzug: 1),  // kopfKasseRechts
            xf(0, 3, 10, 0, "center", "center", wrap: true), // kopfBeihilfe
            xf(0, 3, 10, 0, "right", "center", wrap: true, einzug: 1),  // kopfBeihilfeRechts
            xf(0, 3, 9, 0, "center"),                    // gruppeKasse
            xf(0, 3, 10, 0, "center"),                   // gruppeBeihilfe
            xf(0, 8, 8, 2, "center"),                    // summeZahl
        ]
        return """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">\
        <numFmts count="2"><numFmt numFmtId="164" formatCode="dd.mm.yyyy"/>\
        <numFmt numFmtId="165" formatCode="#,##0.00\\ &quot;€&quot;;[Red]\\-#,##0.00\\ &quot;€&quot;"/></numFmts>\
        <fonts count="\(fonts.count)">\(fonts.joined())</fonts>\
        <fills count="\(fills.count)">\(fills.joined())</fills>\
        <borders count="\(borders.count)">\(borders.joined())</borders>\
        <cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>\
        <cellXfs count="\(xfs.count)">\(xfs.joined())</cellXfs>\
        <cellStyles count="1"><cellStyle name="Standard" xfId="0" builtinId="0"/></cellStyles>\
        </styleSheet>
        """
    }()
}

// MARK: - Blatt schreiben

extension Tabellenexport {

    /// Gemeinsame Zeichenketten der ganzen Mappe (sharedStrings.xml).
    struct Mappe {
        var texte: [String] = []
        var index: [String: Int] = [:]
        var verweise = 0

        mutating func text(_ s: String) -> Int {
            verweise += 1
            if let i = index[s] { return i }
            texte.append(s)
            index[s] = texte.count - 1
            return texte.count - 1
        }

        func paket(blaetter: [(String, String)], druckTitel: String, filter: String?,
                   titel: String, erstellt: Date) -> Data {
            var zip = Zipper(zeit: erstellt)
            let typen = """
            <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
            <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">\
            <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>\
            <Default Extension="xml" ContentType="application/xml"/>\
            <Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>\
            \(blaetter.indices.map { "<Override PartName=\"/xl/worksheets/sheet\($0 + 1).xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml\"/>" }.joined())\
            <Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>\
            <Override PartName="/xl/sharedStrings.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sharedStrings+xml"/>\
            <Override PartName="/docProps/core.xml" ContentType="application/vnd.openxmlformats-package.core-properties+xml"/>\
            <Override PartName="/docProps/app.xml" ContentType="application/vnd.openxmlformats-officedocument.extended-properties+xml"/>\
            </Types>
            """
            zip.datei("[Content_Types].xml", typen)
            zip.datei("_rels/.rels", """
            <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
            <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">\
            <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>\
            <Relationship Id="rId2" Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties" Target="docProps/core.xml"/>\
            <Relationship Id="rId3" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/extended-properties" Target="docProps/app.xml"/>\
            </Relationships>
            """)
            let iso = ISO8601DateFormatter().string(from: erstellt)
            zip.datei("docProps/core.xml", """
            <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
            <cp:coreProperties xmlns:cp="http://schemas.openxmlformats.org/package/2006/metadata/core-properties" \
            xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:dcterms="http://purl.org/dc/terms/" \
            xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">\
            <dc:title>\(xml(titel))</dc:title><dc:creator>Arztrechnungen</dc:creator>\
            <dcterms:created xsi:type="dcterms:W3CDTF">\(iso)</dcterms:created>\
            <dcterms:modified xsi:type="dcterms:W3CDTF">\(iso)</dcterms:modified>\
            </cp:coreProperties>
            """)
            zip.datei("docProps/app.xml", """
            <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
            <Properties xmlns="http://schemas.openxmlformats.org/officeDocument/2006/extended-properties">\
            <Application>Arztrechnungen</Application></Properties>
            """)
            var namen = "<definedName name=\"_xlnm.Print_Titles\" localSheetId=\"0\">\(xml(druckTitel))</definedName>"
            if let filter {
                namen = "<definedName name=\"_xlnm._FilterDatabase\" localSheetId=\"0\" hidden=\"1\">\(xml(filter))</definedName>" + namen
            }
            zip.datei("xl/workbook.xml", """
            <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
            <workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" \
            xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">\
            <bookViews><workbookView activeTab="0"/></bookViews><sheets>\
            \(blaetter.enumerated().map { "<sheet name=\"\(xml($0.element.0))\" sheetId=\"\($0.offset + 1)\" r:id=\"rId\($0.offset + 1)\"/>" }.joined())\
            </sheets><definedNames>\(namen)</definedNames><calcPr calcId="191029" fullCalcOnLoad="1"/></workbook>
            """)
            let n = blaetter.count
            zip.datei("xl/_rels/workbook.xml.rels", """
            <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
            <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">\
            \(blaetter.indices.map { "<Relationship Id=\"rId\($0 + 1)\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet\" Target=\"worksheets/sheet\($0 + 1).xml\"/>" }.joined())\
            <Relationship Id="rId\(n + 1)" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>\
            <Relationship Id="rId\(n + 2)" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/sharedStrings" Target="sharedStrings.xml"/>\
            </Relationships>
            """)
            zip.datei("xl/styles.xml", Tabellenexport.stilXML)
            var ss = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n"
            ss += "<sst xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\" count=\"\(verweise)\" uniqueCount=\"\(texte.count)\">"
            for t in texte { ss += "<si><t xml:space=\"preserve\">\(xml(t))</t></si>" }
            ss += "</sst>"
            zip.datei("xl/sharedStrings.xml", ss)
            for (i, b) in blaetter.enumerated() {
                var blatt = b.1
                if i == 0 { blatt = blatt.replacingOccurrences(of: "<sheetView ", with: "<sheetView tabSelected=\"1\" ") }
                zip.datei("xl/worksheets/sheet\(i + 1).xml", blatt)
            }
            return zip.fertig()
        }
    }

    struct Blattschreiber {
        var mappe: Mappe
        private var zeilen: [String] = []
        private var verbunden: [String] = []

        mutating func verbinden(_ bereich: String) { verbunden.append(bereich) }

        init(mappe: Mappe) { self.mappe = mappe }

        struct Zeile {
            let nummer: Int
            var mappe: Mappe
            var zellen: [String] = []

            private func ref(_ s: Int) -> String { Tabellenexport.spalte(s) + String(nummer) }

            mutating func text(_ s: Int, _ t: String, _ stil: Zellstil) {
                if t.isEmpty {
                    zellen.append("<c r=\"\(ref(s))\" s=\"\(stil.rawValue)\"/>")
                } else {
                    let i = mappe.text(t)
                    zellen.append("<c r=\"\(ref(s))\" s=\"\(stil.rawValue)\" t=\"s\"><v>\(i)</v></c>")
                }
            }

            mutating func leer(_ s: Int, _ streifen: Bool) { text(s, "", .text(streifen)) }

            mutating func datum(_ s: Int, _ t: Kalendertag?, _ streifen: Bool, angenommen: Bool = false) {
                let stil: Zellstil = angenommen ? (streifen ? .datumKursivB : .datumKursivA) : (streifen ? .datumB : .datumA)
                guard let t else { return zellen.append("<c r=\"\(ref(s))\" s=\"\(stil.rawValue)\"/>") }
                zellen.append("<c r=\"\(ref(s))\" s=\"\(stil.rawValue)\"><v>\(Tabellenexport.seriennummer(t))</v></c>")
            }

            mutating func geld(_ s: Int, _ cent: Int?, _ streifen: Bool, fett: Bool = false) {
                let stil: Zellstil = fett ? (streifen ? .geldFettB : .geldFettA) : (streifen ? .geldB : .geldA)
                geld(s, cent, stil)
            }

            mutating func geld(_ s: Int, _ cent: Int?, _ stil: Zellstil) {
                guard let cent else { return zellen.append("<c r=\"\(ref(s))\" s=\"\(stil.rawValue)\"/>") }
                zellen.append("<c r=\"\(ref(s))\" s=\"\(stil.rawValue)\"><v>\(Tabellenexport.euro(cent))</v></c>")
            }

            mutating func zahl(_ s: Int, _ n: Int, _ streifen: Bool) {
                zellen.append("<c r=\"\(ref(s))\" s=\"\((streifen ? Zellstil.zahlB : Zellstil.zahlA).rawValue)\"><v>\(n)</v></c>")
            }

            mutating func formel(_ s: Int, _ f: String, cent: Int, _ stil: Zellstil) {
                zellen.append("<c r=\"\(ref(s))\" s=\"\(stil.rawValue)\"><f>\(f)</f><v>\(Tabellenexport.euro(cent))</v></c>")
            }

            mutating func formelZahl(_ s: Int, _ f: String, wert: Int) {
                zellen.append("<c r=\"\(ref(s))\" s=\"\(Zellstil.summeZahl.rawValue)\"><f>\(f)</f><v>\(wert)</v></c>")
            }
        }

        mutating func zeile(_ n: Int, hoehe: Double, _ inhalt: (inout Zeile) -> Void) {
            var z = Zeile(nummer: n, mappe: mappe)
            inhalt(&z)
            mappe = z.mappe
            zeilen.append("<row r=\"\(n)\" ht=\"\(hoehe)\" customHeight=\"1\">\(z.zellen.joined())</row>")
        }

        func xml(spalten: [Double], fixiertBis: Int, fixiertSpalten: Int, filter: String?, quer: Bool) -> String {
            var s = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n"
            s += "<worksheet xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\" "
            s += "xmlns:r=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships\">"
            s += "<sheetPr><pageSetUpPr fitToPage=\"1\"/></sheetPr>"
            s += "<sheetViews><sheetView showGridLines=\"0\" zoomScale=\"110\" workbookViewId=\"0\">"
            if fixiertBis > 0 {
                let links = Tabellenexport.spalte(fixiertSpalten) + String(fixiertBis + 1)
                let xs = fixiertSpalten > 0 ? " xSplit=\"\(fixiertSpalten)\"" : ""
                let pane = fixiertSpalten > 0 ? "bottomRight" : "bottomLeft"
                s += "<pane\(xs) ySplit=\"\(fixiertBis)\" topLeftCell=\"\(links)\" activePane=\"\(pane)\" state=\"frozen\"/>"
                s += "<selection pane=\"\(pane)\" activeCell=\"\(links)\" sqref=\"\(links)\"/>"
            }
            s += "</sheetView></sheetViews>"
            s += "<sheetFormatPr defaultRowHeight=\"18\"/>"
            s += "<cols>"
            for (i, b) in spalten.enumerated() {
                s += "<col min=\"\(i + 1)\" max=\"\(i + 1)\" width=\"\(b)\" customWidth=\"1\"/>"
            }
            s += "</cols><sheetData>\(zeilen.joined())</sheetData>"
            if let filter { s += "<autoFilter ref=\"\(filter)\"/>" }
            if !verbunden.isEmpty {
                s += "<mergeCells count=\"\(verbunden.count)\">"
                for v in verbunden { s += "<mergeCell ref=\"\(v)\"/>" }
                s += "</mergeCells>"
            }
            s += "<pageMargins left=\"0.4\" right=\"0.4\" top=\"0.5\" bottom=\"0.5\" header=\"0.3\" footer=\"0.3\"/>"
            s += "<pageSetup paperSize=\"9\" orientation=\"\(quer ? "landscape" : "portrait")\" fitToWidth=\"1\" fitToHeight=\"0\"/>"
            s += "<headerFooter><oddFooter>&amp;L&amp;8Arztrechnungen&amp;R&amp;8Seite &amp;P von &amp;N</oddFooter></headerFooter>"
            s += "</worksheet>"
            return s
        }
    }

    /// 7793 → „77.93" (Punkt, wie XML es verlangt).
    static func euro(_ cent: Int) -> String {
        let vorzeichen = cent < 0 ? "-" : ""
        let a = abs(cent)
        return "\(vorzeichen)\(a / 100).\(String(format: "%02d", a % 100))"
    }

    /// Escapt für XML und wirft Steuerzeichen hinaus, die XML nicht erlaubt.
    static func xml(_ s: String) -> String {
        var r = ""
        r.reserveCapacity(s.count)
        for u in s.unicodeScalars {
            switch u {
            case "&": r += "&amp;"
            case "<": r += "&lt;"
            case ">": r += "&gt;"
            case "\"": r += "&quot;"
            case "\t", "\n": r.unicodeScalars.append(u)
            case "\r": continue
            default:
                if u.value < 0x20 || (0xFFFE...0xFFFF).contains(u.value) { continue }
                r.unicodeScalars.append(u)
            }
        }
        return r
    }
}

// MARK: - Zip (gespeichert, ohne Kompression)

struct Zipper {
    private var daten = Data()
    private var verzeichnis = Data()
    private var anzahl = 0
    private let zeit: UInt16
    private let datum: UInt16

    /// DOS-Zeitstempel (Ortszeit) — nur fürs Auge in Archivprogrammen.
    init(zeit stempel: Date = Date()) {
        let k = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: stempel)
        let stunde: Int = k.hour ?? 0, minute: Int = k.minute ?? 0, sekunde: Int = k.second ?? 0
        let jahr: Int = min(127, max(0, (k.year ?? 1980) - 1980)), monat: Int = k.month ?? 1, tag: Int = k.day ?? 1
        let z: Int = (stunde << 11) | (minute << 5) | (sekunde / 2)
        let d: Int = (jahr << 9) | (monat << 5) | tag
        zeit = UInt16(z)
        datum = UInt16(d)
    }

    mutating func datei(_ name: String, _ inhalt: String) {
        datei(name, Data(inhalt.utf8))
    }

    mutating func datei(_ name: String, _ inhalt: Data) {
        let n = Data(name.utf8)
        let crc = Zipper.crc32(inhalt)
        let versatz = UInt32(daten.count)
        var kopf = Data()
        kopf.le32(0x04034b50); kopf.le16(20); kopf.le16(0x0800); kopf.le16(0)
        kopf.le16(zeit); kopf.le16(datum)
        kopf.le32(crc); kopf.le32(UInt32(inhalt.count)); kopf.le32(UInt32(inhalt.count))
        kopf.le16(UInt16(n.count)); kopf.le16(0)
        daten.append(kopf); daten.append(n); daten.append(inhalt)

        var z = Data()
        z.le32(0x02014b50); z.le16(20); z.le16(20); z.le16(0x0800); z.le16(0)
        z.le16(zeit); z.le16(datum)
        z.le32(crc); z.le32(UInt32(inhalt.count)); z.le32(UInt32(inhalt.count))
        z.le16(UInt16(n.count)); z.le16(0); z.le16(0); z.le16(0); z.le16(0)
        z.le32(0); z.le32(versatz)
        verzeichnis.append(z); verzeichnis.append(n)
        anzahl += 1
    }

    func fertig() -> Data {
        var d = daten
        let start = UInt32(d.count)
        d.append(verzeichnis)
        var ende = Data()
        ende.le32(0x06054b50); ende.le16(0); ende.le16(0)
        ende.le16(UInt16(anzahl)); ende.le16(UInt16(anzahl))
        ende.le32(UInt32(verzeichnis.count)); ende.le32(start); ende.le16(0)
        d.append(ende)
        return d
    }

    private static let tabelle: [UInt32] = (0..<256).map { n -> UInt32 in
        var c = UInt32(n)
        for _ in 0..<8 { c = (c & 1) != 0 ? 0xEDB88320 ^ (c >> 1) : c >> 1 }
        return c
    }

    static func crc32(_ d: Data) -> UInt32 {
        var c: UInt32 = 0xFFFFFFFF
        for b in d { c = tabelle[Int((c ^ UInt32(b)) & 0xff)] ^ (c >> 8) }
        return c ^ 0xFFFFFFFF
    }
}

private extension Data {
    mutating func le16(_ v: UInt16) { append(UInt8(v & 0xff)); append(UInt8(v >> 8)) }
    mutating func le32(_ v: UInt32) { le16(UInt16(v & 0xffff)); le16(UInt16(v >> 16)) }
}
