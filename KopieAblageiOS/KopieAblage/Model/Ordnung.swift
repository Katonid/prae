import Foundation

/// Ordner der Ablage als Pfad relativ zur Wurzel: "" ist die Ablage
/// selbst, "Steuer/2026" ein Unterordner. Echte Ordner in iCloud Drive —
/// dieselbe Ordnung in der App, in der Dateien-App und im Finder.
/// Reine Foundation, mit Tests.
enum Ordnerpfad {
    static let wurzel = ""

    /// Geteilte Ordner (seit 1.0.10) liegen nicht in der Ablage, sondern
    /// irgendwo in iCloud Drive und sind nur VERBUNDEN. Ihr Pfad beginnt mit
    /// einem Doppelpunkt (":Familie/Arzt") — den lässt `bereinigt` in einem
    /// echten Ordnernamen nie stehen, Verwechslung ausgeschlossen.
    static let geteiltZeichen: Character = ":"

    /// Liegt der Pfad in einem geteilten Ordner (oder ist er einer)?
    static func istGeteilt(_ p: String) -> Bool { p.first == geteiltZeichen }

    /// Ist der Pfad selbst ein verbundener geteilter Ordner?
    static func istGeteilteWurzel(_ p: String) -> Bool { istGeteilt(p) && !p.contains("/") }

    /// ":Familie/Arzt" → ":Familie"; "Steuer/2026" → "".
    static func geteilteWurzel(_ p: String) -> String {
        guard istGeteilt(p) else { return wurzel }
        return String(p.split(separator: "/").first ?? "")
    }

    /// Ein Teil zur Anzeige, ohne Doppelpunkt.
    private static func ohneZeichen<S: StringProtocol>(_ teil: S) -> String {
        teil.first == geteiltZeichen ? String(teil.dropFirst()) : String(teil)
    }

    /// Letzter Teil: "Steuer/2026" → "2026"; die Wurzel heißt „Ablage".
    static func name(_ p: String) -> String {
        p.isEmpty ? "Ablage" : ohneZeichen(p.split(separator: "/").last ?? "")
    }

    /// "Steuer/2026" → "Steuer"; "Steuer" → "".
    static func eltern(_ p: String) -> String {
        guard let i = p.lastIndex(of: "/") else { return "" }
        return String(p[..<i])
    }

    static func verbinden(_ eltern: String, _ name: String) -> String {
        eltern.isEmpty ? name : eltern + "/" + name
    }

    /// Zur Anzeige: "Steuer › 2026".
    static func anzeige(_ p: String) -> String {
        p.isEmpty ? "Ablage" : p.split(separator: "/").map { ohneZeichen($0) }.joined(separator: " › ")
    }

    /// Liegt `p` in `ordner` (oder ist es)?
    static func liegt(_ p: String, in ordner: String) -> Bool {
        ordner.isEmpty || p == ordner || p.hasPrefix(ordner + "/")
    }

    /// Die direkten Unterordner von `p`, alphabetisch (deutsch, ohne
    /// Rücksicht auf Groß/klein).
    static func kinder(von p: String, in alle: [String]) -> [String] {
        alle.filter { !$0.isEmpty && eltern($0) == p }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    /// Ein brauchbarer Ordnername: ohne Schrägstriche und Zeichen, die
    /// Dateisysteme nicht mögen, ohne Punkt am Anfang (sonst unsichtbar),
    /// höchstens 60 Zeichen.
    static func bereinigt(_ name: String) -> String {
        var t = name.replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .replacingOccurrences(of: "\u{5C}", with: "-") // umgekehrter Schrägstrich
            .components(separatedBy: .newlines).joined(separator: " ")
            .trimmingCharacters(in: .whitespaces)
        while t.hasPrefix(".") { t.removeFirst() }
        return String(t.prefix(60)).trimmingCharacters(in: .whitespaces)
    }

    /// Alle Ordner, in die `p` verschoben werden darf: nicht in sich selbst
    /// und nicht in einen eigenen Unterordner.
    /// Ein verbundener geteilter Ordner selbst wird nicht verschoben (er
    /// liegt gar nicht in der Ablage).
    static func moeglicheZiele(fuer p: String, in alle: [String]) -> [String] {
        guard !istGeteilteWurzel(p) else { return [] }
        return ([wurzel] + alle).filter { !(liegt($0, in: p) && !p.isEmpty) && $0 != eltern(p) }
    }
}

/// Der Ordnervorschlag beim Ablegen: Die Ablage LERNT aus dem, was schon
/// einsortiert ist. Ein neuer Beleg, der seltene Wörter mit Dokumenten
/// eines Ordners teilt (Absender, Kundennummer, Versicherung …), wird
/// dorthin vorgeschlagen. Häufige Wörter („Rechnung", „Datum", „Summe")
/// zählen nicht — und ein Wort, das in vielen Dokumenten steht, zählt
/// wenig. Lieber kein Vorschlag als ein falscher.
enum Ordnervorschlag {
    struct Bekannt {
        var ordner: String
        var text: String
    }

    struct Vorschlag: Equatable {
        var ordner: String
        /// Die Wörter, die den Ausschlag gaben (für „wie bei …").
        var woerter: [String]
    }

    /// Mindestpunktzahl (Summe aus 1 ÷ Zahl der Ordner je geteiltem Wort).
    static let mindestens = 2.0
    /// So weit muss der beste Ordner vor dem zweiten liegen.
    static let vorsprung = 1.4

    static func vorschlagen(text: String, bekannte: [Bekannt]) -> Vorschlag? {
        let einsortiert = bekannte.filter { !$0.ordner.isEmpty }
        guard !einsortiert.isEmpty else { return nil }
        let neu = woerter(text)
        guard !neu.isEmpty else { return nil }

        // In wie vielen verschiedenen ORDNERN (die Wurzel zählt mit) steht
        // ein Wort? Ein Absender, der in vielen Belegen desselben Ordners
        // steht, ist das beste Zeichen — ein Wort, das überall steht, keins.
        let mengen = bekannte.map { woerter($0.text) }
        var orte: [String: Set<String>] = [:]
        for (b, m) in zip(bekannte, mengen) {
            for w in m { orte[w, default: []].insert(b.ordner) }
        }
        let ordnerzahl = Set(bekannte.map(\.ordner)).count
        // Steht ein Wort in mehr als einem Drittel der Ordner (mind. 2), ist
        // es ein Allerweltswort.
        func gewicht(_ w: String) -> Double {
            let o = orte[w]?.count ?? 1
            return o > max(2, ordnerzahl / 3) ? 0 : 1.0 / Double(o)
        }

        var punkte: [String: (wert: Double, woerter: [String])] = [:]
        for (b, m) in zip(bekannte, mengen) where !b.ordner.isEmpty {
            let geteilt = neu.intersection(m).filter { gewicht($0) > 0 }
            let wert = geteilt.reduce(0.0) { $0 + gewicht($1) }
            // Je Ordner zählt das ähnlichste Dokument.
            if wert > (punkte[b.ordner]?.wert ?? 0) {
                punkte[b.ordner] = (wert, geteilt.sorted())
            }
        }
        let rang = punkte.sorted { $0.value.wert > $1.value.wert }
        guard let bester = rang.first, bester.value.wert >= mindestens else { return nil }
        if rang.count > 1, bester.value.wert < rang[1].value.wert * vorsprung { return nil }
        return Vorschlag(ordner: bester.key, woerter: Array(bester.value.woerter.prefix(3)))
    }

    /// Wörter, die etwas aussagen: ab 4 Buchstaben, kleingeschrieben, ohne
    /// Ziffernfolgen und ohne die Allerweltswörter auf Belegen.
    static func woerter(_ text: String) -> Set<String> {
        var menge = Set<String>()
        for teil in text.lowercased().components(separatedBy: CharacterSet.letters.inverted) {
            guard teil.count >= 4, !stopp.contains(teil) else { continue }
            menge.insert(teil)
        }
        return menge
    }

    static let stopp: Set<String> = [
        "rechnung", "rechnungsnummer", "rechnungsdatum", "datum", "summe", "gesamt", "gesamtbetrag",
        "betrag", "euro", "netto", "brutto", "mwst", "steuer", "zahlbar", "bitte", "vielen", "dank",
        "danke", "ihre", "ihren", "ihrem", "ihrer", "unser", "unsere", "unseren", "sehr", "geehrte",
        "geehrter", "damen", "herren", "freundlichen", "grüßen", "gruß", "mit", "und", "oder", "für",
        "nicht", "eine", "einen", "einer", "dies", "diese", "dieser", "dieses", "werden", "wird",
        "wurde", "sind", "haben", "hat", "auch", "bei", "nach", "über", "unter", "sowie", "kunde",
        "kunden", "kundennr", "seite", "telefon", "telefax", "email", "mail", "internet", "www",
        "straße", "strasse", "postfach", "bank", "iban", "konto", "bitte", "zahlung", "überweisung",
        "fällig", "posten", "menge", "preis", "anzahl", "beleg", "quittung", "januar", "februar",
        "märz", "april", "juni", "juli", "august", "september", "oktober", "november", "dezember",
        "deutschland", "gmbh", "können", "kann", "sich", "zwar", "the", "and", "from", "with",
    ]
}
