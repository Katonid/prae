import Foundation

/// Liest einen Beihilfebescheid oder eine Leistungsabrechnung der
/// Versicherung und ordnet die Erstattungen den Rechnungen zu (Ansage des
/// Nutzers, 1.0.13: „Bescheid scannen"). Feste Regeln, reine Foundation,
/// ohne iPhone prüfbar.
///
/// Bescheide sehen je Stelle anders aus, haben aber fast immer je Beleg
/// EINE Zeile mit Rechnungsdatum, Rechnungsbetrag und — meist zuletzt — dem
/// erstatteten Betrag (Beihilfe bzw. Erstattung). Zugeordnet wird deshalb
/// über den Rechnungsbetrag in der Zeile PLUS Rechnungsdatum oder
/// Rechnungsnummer („sicher") oder einen Namen des Ausstellers („bitte
/// prüfen"). Der Betrag allein reicht nie. Was nicht passt, trägt man in der
/// Ansicht von Hand nach.
enum Bescheidleser {
    /// Eine Rechnung, die noch auf diese Erstattung wartet.
    struct Kandidat: Sendable {
        var id: UUID
        var datum: Kalendertag?
        var betragCent: Int?
        var nummer: String
        var aussteller: String

        init(id: UUID, datum: Kalendertag?, betragCent: Int?, nummer: String, aussteller: String) {
            self.id = id
            self.datum = datum
            self.betragCent = betragCent
            self.nummer = nummer
            self.aussteller = aussteller
        }

        init(_ r: Rechnung) {
            self.init(id: r.id, datum: r.rechnungsdatum, betragCent: r.betragCent,
                      nummer: r.rechnungsnummer, aussteller: r.titel)
        }
    }

    struct Treffer: Equatable, Sendable {
        var rechnungID: UUID
        /// Erstattet laut Bescheid; `nil`, wenn in der Zeile keiner stand.
        var erstattetCent: Int?
        /// Betrag + Datum oder Nummer — sonst nur Betrag + Name.
        var sicher: Bool
    }

    // MARK: Kopf des Bescheids

    /// Beihilfe oder Versicherung? `nil`, wenn nichts darauf hinweist.
    static func ziel(_ text: String) -> Einreichziel? {
        let t = text.lowercased()
        let beihilfe = zaehle(t, ["beihilfebescheid", "festsetzung der beihilfe", "beihilfefähig", "bemessungssatz",
                                  "beihilfestelle", "landesamt für besoldung", "bezügestelle", "bundesverwaltungsamt",
                                  "beihilfeberechtigt", "beihilfe in höhe", "beihilfeantrag"])
        let kasse = zaehle(t, ["leistungsabrechnung", "versicherungsnummer", "versicherte person", "versicherungsschein",
                               "tarif", "erstattungsfähig", "selbstbeteiligung", "selbstbehalt", "beitragsrückerstattung",
                               "krankenversicherung a", "versicherungsverein"])
        if beihilfe == 0 && kasse == 0 { return nil }
        return beihilfe >= kasse ? .beihilfe : .kasse
    }

    /// Ein Bescheid der Pflegeversicherung bzw. zu Pflegeaufwendungen?
    static func pflege(_ text: String) -> Bool {
        let t = text.lowercased()
        return zaehle(t, ["pflegepflichtversicherung", "pflegeversicherung", "pflegekasse", "pflegegrad",
                          "aufwendungen bei pflege", "sgb xi"]) > 0
    }

    /// Datum des Bescheids: hinter „Bescheid vom", „Datum", „, den" …;
    /// sonst das späteste Datum der ersten Zeilen.
    static func datum(_ zeilen: [String]) -> Kalendertag? {
        for z in zeilen {
            let l = z.lowercased()
            if l.range(of: #"(bescheid|abrechnung|schreiben)\s+vom|^\s*datum\b|datum:|,\s*den\s"#, options: .regularExpression) != nil,
               let d = Rechnungsleser.daten(in: z).first {
                return d
            }
        }
        return zeilen.prefix(15).flatMap { Rechnungsleser.daten(in: $0) }.max()
    }

    /// Gesamtbetrag der Erstattung laut Bescheid — zum Gegenprüfen.
    static func gesamt(_ zeilen: [String]) -> Int? {
        let muster = #"auszahlungsbetrag|auszahlung|überweisungsbetrag|zahlbetrag|gesamtbetrag der (beihilfe|erstattung)|beihilfe insgesamt|summe der beihilfe|erstattung insgesamt|gesamterstattung|erstattungsbetrag|wir erstatten|festgesetzte beihilfe|beihilfebetrag"#
        var ergebnis: Int?
        for (i, z) in zeilen.enumerated() where z.lowercased().range(of: muster, options: .regularExpression) != nil {
            var werte = betraege(z)
            if werte.isEmpty, i + 1 < zeilen.count { werte = betraege(zeilen[i + 1]) }
            if let w = werte.last, w > 0 { ergebnis = w }
        }
        return ergebnis
    }

    // MARK: Zuordnen

    /// Ordnet jeder Rechnung höchstens eine Zeile zu (die beste), jeder Zeile
    /// höchstens eine Rechnung.
    static func zuordnen(_ zeilen: [String], kandidaten: [Kandidat]) -> [Treffer] {
        struct Wertung { var kandidat: Int; var zeile: Int; var punkte: Int; var sicher: Bool }
        var wertungen: [Wertung] = []
        for (zi, zeile) in zeilen.enumerated() {
            let werte = betraege(zeile)
            guard !werte.isEmpty else { continue }
            let daten = Rechnungsleser.daten(in: zeile)
            let klein = zeile.lowercased()
            for (ki, k) in kandidaten.enumerated() {
                guard let b = k.betragCent, b > 0, werte.contains(b) else { continue }
                var punkte = 2
                var sicher = false
                if let d = k.datum, daten.contains(d) { punkte += 3; sicher = true }
                if nummerPasst(k.nummer, klein) { punkte += 3; sicher = true }
                if namePasst(k.aussteller, klein) { punkte += 1 }
                guard punkte >= 3 else { continue }
                wertungen.append(Wertung(kandidat: ki, zeile: zi, punkte: punkte, sicher: sicher))
            }
        }
        wertungen.sort { a, b in a.punkte != b.punkte ? a.punkte > b.punkte : a.zeile < b.zeile }
        var vergeben = Set<Int>()
        var benutzt = Set<Int>()
        var ergebnis: [Treffer] = []
        for w in wertungen where !vergeben.contains(w.kandidat) && !benutzt.contains(w.zeile) {
            vergeben.insert(w.kandidat)
            benutzt.insert(w.zeile)
            let k = kandidaten[w.kandidat]
            ergebnis.append(Treffer(rechnungID: k.id,
                                    erstattetCent: erstattung(in: zeilen[w.zeile], betrag: k.betragCent ?? 0),
                                    sicher: w.sicher))
        }
        // In der Reihenfolge der Kandidaten — so, wie die Ansicht sie zeigt.
        let rang = Dictionary(uniqueKeysWithValues: kandidaten.enumerated().map { ($0.element.id, $0.offset) })
        return ergebnis.sorted { (rang[$0.rechnungID] ?? 0) < (rang[$1.rechnungID] ?? 0) }
    }

    /// Der erstattete Betrag in einer Belegzeile: der LETZTE Betrag hinter
    /// dem Rechnungsbetrag, der nicht größer ist als dieser. Prozente
    /// („70 %", „70,00 %") zählen nicht.
    static func erstattung(in zeile: String, betrag: Int) -> Int? {
        var werte = betraege(zeile)
        guard let i = werte.firstIndex(of: betrag) else { return nil }
        werte.remove(at: i)
        let danach = werte.suffix(from: i)
        let kandidaten = (danach.isEmpty ? werte[...] : danach).filter { $0 > 0 && $0 <= betrag }
        return kandidaten.last
    }

    // MARK: Hilfen

    /// Beträge einer Zeile ohne Prozentangaben.
    static func betraege(_ zeile: String) -> [Int] {
        let ohneProzent = zeile.replacingOccurrences(of: #"\d+(,\d+)?\s?%"#, with: " ", options: .regularExpression)
        return Rechnungsleser.betraege(in: ohneProzent)
    }

    private static func zaehle(_ text: String, _ worte: [String]) -> Int {
        worte.reduce(0) { $0 + (text.contains($1) ? 1 : 0) }
    }

    private static func nummerPasst(_ nummer: String, _ zeile: String) -> Bool {
        let n = nummer.lowercased().filter { !$0.isWhitespace }
        guard n.count >= 4, n.contains(where: \.isNumber) else { return false }
        let z = zeile.filter { !$0.isWhitespace }
        return z.contains(n)
    }

    private static let fuellwoerter: Set<String> = [
        "praxis", "gemeinschaftspraxis", "facharzt", "fachärztin", "fachaerzt", "zahnarzt", "zahnärztin", "medizin",
        "allgemeinmedizin", "privatärztliche", "verrechnungsstelle", "abrechnungsstelle", "gmbh", "apotheke",
        "zentrum", "medizinisches", "versorgungszentrum", "klinikum", "rechnung", "krankenhaus",
    ]

    private static func namePasst(_ name: String, _ zeile: String) -> Bool {
        let worte = name.lowercased()
            .components(separatedBy: CharacterSet.letters.inverted)
            .filter { $0.count >= 5 && !fuellwoerter.contains($0) }
        return worte.contains { zeile.contains($0) }
    }
}
