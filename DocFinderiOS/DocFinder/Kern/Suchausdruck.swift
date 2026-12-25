import Foundation

/// Wie ein einzelnes Suchwort verglichen wird.
enum Wortvergleich: String, Codable, CaseIterable, Sendable {
    case teilwort, wortanfang, ganzesWort
}

/// Ein einzelnes Muster: ein Wort oder eine Wortfolge.
struct Suchmuster: Hashable, Sendable {
    /// Gefaltete Wörter (siehe `Textfaltung`).
    var woerter: [String]
    /// In Anführungszeichen: genau diese Folge ganzer Wörter.
    var exakt: Bool
    /// So, wie es eingegeben wurde (für „Groß-/Kleinschreibung beachten“).
    var original: String
}

/// Die Suchanfrage als Baum. Nebeneinander = UND, `ODER`/`OR`/`|`,
/// `NICHT`/`NOT`/`-`/`!`, Klammern, „…“ oder "…" als Wortfolge.
indirect enum Suchausdruck: Hashable, Sendable {
    case muster(Suchmuster)
    case und([Suchausdruck])
    case oder([Suchausdruck])
    case nicht(Suchausdruck)

    /// Alle Muster, die ein Treffer enthalten soll (ohne ausgeschlossene).
    var gesucht: [Suchmuster] {
        switch self {
        case .muster(let m): return [m]
        case .und(let a), .oder(let a): return a.flatMap(\.gesucht)
        case .nicht: return []
        }
    }

    static func lesen(_ eingabe: String) -> Suchausdruck? {
        var leser = Leser(zeichen: zerlegen(eingabe))
        var teile: [Suchausdruck] = []
        // Eine Klammer zu viel beendet nur den Teilausdruck, nicht die Suche.
        while leser.i < leser.zeichen.count {
            if let a = leser.oder() { teile.append(a) }
            if leser.i < leser.zeichen.count, leser.zeichen[leser.i] == .zu { leser.i += 1 }
        }
        return zusammen(teile, .und)
    }

    // MARK: Zerlegen

    enum Zeichen: Equatable { case wort(String), folge(String), auf, zu, und, oder, nicht }

    static let anfuehrung: Set<Character> = ["\u{22}", "\u{201E}", "\u{201C}", "\u{201D}", "»", "«"]

    static func zerlegen(_ eingabe: String) -> [Zeichen] {
        var ergebnis: [Zeichen] = []
        let z = Array(eingabe)
        var i = 0
        while i < z.count {
            let c = z[i]
            if c.isWhitespace { i += 1; continue }
            if anfuehrung.contains(c) {
                var j = i + 1
                while j < z.count, !anfuehrung.contains(z[j]) { j += 1 }
                ergebnis.append(.folge(String(z[(i + 1)..<min(j, z.count)])))
                i = j + 1
                continue
            }
            if c == "(" { ergebnis.append(.auf); i += 1; continue }
            if c == ")" { ergebnis.append(.zu); i += 1; continue }
            if c == "|" { ergebnis.append(.oder); i += 1; continue }
            if c == "-" || c == "!" || c == "–", i + 1 < z.count, !z[i + 1].isWhitespace {
                ergebnis.append(.nicht); i += 1; continue
            }
            var j = i
            while j < z.count, !z[j].isWhitespace, z[j] != "(", z[j] != ")", z[j] != "|", !anfuehrung.contains(z[j]) { j += 1 }
            let wort = String(z[i..<j])
            switch wort {
            case "UND", "AND", "&", "&&": ergebnis.append(.und)
            case "ODER", "OR": ergebnis.append(.oder)
            case "NICHT", "NOT": ergebnis.append(.nicht)
            default: ergebnis.append(.wort(wort))
            }
            i = j
        }
        return ergebnis
    }

    private enum Art { case und, oder }

    private static func zusammen(_ teile: [Suchausdruck], _ art: Art) -> Suchausdruck? {
        if teile.count < 2 { return teile.first }
        return art == .und ? .und(teile) : .oder(teile)
    }

    private struct Leser {
        var zeichen: [Zeichen]
        var i = 0
        var jetzt: Zeichen? { i < zeichen.count ? zeichen[i] : nil }

        mutating func oder() -> Suchausdruck? {
            var teile: [Suchausdruck] = []
            if let a = und() { teile.append(a) }
            while jetzt == .oder {
                i += 1
                if let a = und() { teile.append(a) }
            }
            return zusammen(teile, .oder)
        }

        mutating func und() -> Suchausdruck? {
            var teile: [Suchausdruck] = []
            while let z = jetzt, z != .zu, z != .oder {
                if z == .und { i += 1; continue }
                if let a = einzeln() { teile.append(a) }
            }
            return zusammen(teile, .und)
        }

        mutating func einzeln() -> Suchausdruck? {
            guard let z = jetzt else { return nil }
            i += 1
            switch z {
            case .nicht:
                guard let naechstes = jetzt, naechstes != .zu, naechstes != .oder, let a = einzeln() else { return nil }
                if case .nicht(let innen) = a { return innen }
                return .nicht(a)
            case .auf:
                let a = oder()
                if jetzt == .zu { i += 1 }
                return a
            case .wort(let w), .folge(let w):
                let woerter = Textfaltung.woerter(w).map(\.text)
                guard !woerter.isEmpty else { return nil }
                var exakt = false
                if case .folge = z { exakt = true }
                return .muster(Suchmuster(woerter: woerter, exakt: exakt, original: w))
            default: return nil
            }
        }
    }
}

/// Höchstens `grenze` Tippfehler Abstand? (Einfügen, Weglassen, Ersetzen,
/// Nachbarn vertauschen — auf Bytes, die Faltung liefert fast nur ASCII.)
enum Aehnlichkeit {
    static func erlaubt(_ laenge: Int) -> Int { laenge < 4 ? 0 : laenge < 8 ? 1 : 2 }

    static func aehnlich(_ a: [UInt8], _ b: [UInt8], grenze: Int) -> Bool {
        if abs(a.count - b.count) > grenze { return false }
        if a.isEmpty || b.isEmpty { return true }
        var vorvor = [Int](repeating: 0, count: b.count + 1)
        var vor = Array(0...b.count)
        var jetzt = vor
        for i in 1...a.count {
            jetzt[0] = i
            var kleinstes = i
            for j in 1...b.count {
                var w = min(vor[j] + 1, jetzt[j - 1] + 1, vor[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1))
                if i > 1, j > 1, a[i - 1] == b[j - 2], a[i - 2] == b[j - 1] { w = min(w, vorvor[j - 2] + 1) }
                jetzt[j] = w
                kleinstes = min(kleinstes, w)
            }
            if kleinstes > grenze { return false }
            (vorvor, vor, jetzt) = (vor, jetzt, vorvor)
        }
        return vor[b.count] <= grenze
    }
}
