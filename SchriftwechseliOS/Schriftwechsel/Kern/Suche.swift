import Foundation

/// Eine Suche über alle Mails.
///
/// Im Suchtext: mehrere Wörter = alle müssen vorkommen, `"genau so"` =
/// Wortfolge, `-wort` = darf nicht vorkommen, `ODER` zwischen zwei Wörtern.
/// Wörter werden auch als Teil längerer Wörter gefunden.
struct Suchanfrage: Equatable, Sendable {
    enum Bereich: String, CaseIterable, Identifiable, Sendable { case ueberall, betreff, text, anhang; var id: String { rawValue } }

    var text = ""
    var bereich = Bereich.ueberall
    /// Name oder Adresse, als Absender oder Empfänger.
    var person = ""
    /// nil = beides, true = von mir, false = an mich.
    var vonMir: Bool?
    var konto: String?
    var ab: Date?
    /// Einschließlich dieses Tages.
    var bis: Date?
    var nurAnhang = false
    var nurPapierkorb = false
    var aeltesteZuerst = false

    var leer: Bool { self == Suchanfrage(bereich: bereich, aeltesteZuerst: aeltesteZuerst) }

    var filterzahl: Int { [!person.isEmpty, vonMir != nil, konto != nil, ab != nil, bis != nil, nurAnhang, nurPapierkorb].filter { $0 }.count }

    struct Wort: Equatable, Sendable { var text: String; var genau = false }
    struct Zerlegt: Equatable, Sendable {
        /// Jede Gruppe muss zutreffen; innerhalb genügt eines der Wörter.
        var gruppen: [[Wort]] = []
        var ohne: [Wort] = []
    }

    static func zerlegen(_ s: String) -> Zerlegt {
        var z = Zerlegt(), oder = false
        var rest = Substring(s.map { "„“”»«".contains($0) ? "\"" : $0 })
        while true {
            rest = rest.drop(while: \.isWhitespace)
            guard !rest.isEmpty else { return z }
            var nicht = false
            if rest.first == "-", let n = rest.dropFirst().first, !n.isWhitespace { nicht = true; rest = rest.dropFirst() }
            var w: Wort
            if rest.first == "\"" {
                rest = rest.dropFirst()
                let t = rest.prefix { $0 != "\"" }
                rest = rest[t.endIndex...].dropFirst()
                w = Wort(text: t.trimmingCharacters(in: .whitespaces), genau: true)
            } else {
                let t = rest.prefix { !$0.isWhitespace && $0 != "\"" }
                rest = rest[t.endIndex...]
                w = Wort(text: String(t))
                if w.text == "ODER" || w.text == "OR" { oder = !z.gruppen.isEmpty; continue }
            }
            guard w.text.contains(where: { $0.isLetter || $0.isNumber }) else { continue }
            if nicht { z.ohne.append(w) }
            else if oder { z.gruppen[z.gruppen.count - 1].append(w) }
            else { z.gruppen.append([w]) }
            oder = false
        }
    }

    /// Was in Treffern hervorzuheben ist.
    var marken: [String] { Self.zerlegen(text).gruppen.flatMap { $0 }.map(\.text) }
}

struct Suchergebnis: Sendable {
    var mails: [Mailzeile] = []
    var gesamt = 0
    /// Ein kurzes Wort steckt in zu vielen Wörtern; gefunden sind dann nur
    /// Mails, in denen ein Wort damit BEGINNT.
    var nurAnfang: [String] = []
}

extension Postspeicher {
    private static let wortgrenze = 2000

    /// Wie der Index faltet: klein, ohne Akzente und Umlautpunkte.
    private static func gefaltet(_ s: String) -> String { s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).lowercased() }

    private func ausdruck(_ w: Suchanfrage.Wort, spalten: String, _ knapp: inout [String]) throws -> String {
        func gefasst(_ s: String) -> String { "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }
        if w.genau { return "\(spalten) : \(gefasst(w.text))" }
        // Mit Satzzeichen (Aktenzeichen, Adressen): als Wortfolge.
        if !w.text.allSatisfy({ $0.isLetter || $0.isNumber }) { return "\(spalten) : \(gefasst(w.text)) *" }
        let g = Self.gefaltet(w.text)
        var formen: [String] = []
        if g.count >= 3 {
            try leser.jede("SELECT term FROM woerter WHERE instr(term, ?) LIMIT \(Self.wortgrenze + 1)", [g]) { formen.append($0.text(0)) }
            if formen.isEmpty { return "\(spalten) : \(gefasst(w.text))" }
        }
        if g.count < 3 || formen.count > Self.wortgrenze {
            knapp.append(w.text)
            return "\(spalten) : \(gefasst(w.text)) *"
        }
        return "\(spalten) : (\(formen.map(gefasst).joined(separator: " OR ")))"
    }

    func suchen(_ a: Suchanfrage, hoechstens: Int = 300) throws -> Suchergebnis {
        var e = Suchergebnis()
        let z = Suchanfrage.zerlegen(a.text)
        let spalten = switch a.bereich {
        case .ueberall: "{betreff text anhang leute}"
        case .betreff: "{betreff}"
        case .text: "{text}"
        case .anhang: "{anhang}"
        }
        var knapp: [String] = []
        var bedingungen: [String] = [], werte: [AlsWert] = []
        var muss = try z.gruppen.map { g in "(" + (try g.map { "(" + (try ausdruck($0, spalten: spalten, &knapp)) + ")" }).joined(separator: " OR ") + ")" }
        muss += try Suchanfrage.zerlegen(a.person).gruppen.map { g in "(" + (try g.map { "(" + (try ausdruck($0, spalten: "{leute}", &knapp)) + ")" }).joined(separator: " OR ") + ")" }
        if !muss.isEmpty { bedingungen.append("m.id IN (SELECT rowid FROM volltext WHERE volltext MATCH ?)"); werte.append(muss.joined(separator: " AND ")) }
        for w in z.ohne {
            bedingungen.append("m.id NOT IN (SELECT rowid FROM volltext WHERE volltext MATCH ?)")
            werte.append(try ausdruck(w, spalten: spalten, &knapp))
        }
        if let v = a.vonMir { bedingungen.append("m.von_mir=?"); werte.append(v) }
        if let k = a.konto { bedingungen.append("o.konto=?"); werte.append(k) }
        let kalender = Calendar.current
        if let d = a.ab { bedingungen.append("m.datum>=?"); werte.append(kalender.startOfDay(for: d).timeIntervalSince1970) }
        if let d = a.bis, let ende = kalender.date(byAdding: .day, value: 1, to: kalender.startOfDay(for: d)) { bedingungen.append("m.datum<?"); werte.append(ende.timeIntervalSince1970) }
        if a.nurAnhang { bedingungen.append("m.anhaenge>0") }
        if a.nurPapierkorb {
            bedingungen.append("o.art='papierkorb' AND NOT EXISTS(SELECT 1 FROM mail x JOIN ordner y ON y.id=x.ordner WHERE x.kennung=m.kennung AND y.art<>'papierkorb')")
        }
        let wo = bedingungen.isEmpty ? "1" : bedingungen.joined(separator: " AND ")
        try leser.jede("SELECT COUNT(DISTINCT m.kennung) FROM mail m JOIN ordner o ON o.id=m.ordner WHERE \(wo)", werte) { e.gesamt = $0.ganz(0) }
        let richtung = a.aeltesteZuerst ? "ASC" : "DESC"
        try leser.jede("SELECT \(Self.spalten) FROM mail m JOIN ordner o ON o.id=m.ordner WHERE \(wo) GROUP BY m.kennung ORDER BY m.datum \(richtung) LIMIT \(hoechstens)", werte) {
            e.mails.append(Self.mailzeile($0))
        }
        e.nurAnfang = knapp
        return e
    }

    /// Wie viele Mails schon im Volltext stehen.
    func textstand() throws -> (mit: Int, alle: Int) {
        var s = (0, 0)
        try leser.jede("SELECT COUNT(DISTINCT CASE WHEN text IS NOT NULL THEN kennung END), COUNT(DISTINCT kennung) FROM mail") { s = ($0.ganz(0), $0.ganz(1)) }
        return s
    }
}

enum Ausschnitt {
    /// Ein Stück Text rund um die erste Fundstelle.
    static func bilden(_ text: String, _ marken: [String], laenge: Int = 220) -> String {
        let glatt = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let stelle = marken.compactMap { glatt.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive])?.lowerBound }.min()
        guard let s = stelle, glatt.distance(from: glatt.startIndex, to: s) > 70 else { return String(glatt.prefix(laenge)) }
        let von = glatt.index(s, offsetBy: -60)
        return "… " + glatt[von...].drop { $0 != " " }.dropFirst().prefix(laenge)
    }
}
