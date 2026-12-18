import Foundation

// MARK: - Einstellungen für den Textdruck

/// Schriften, die auf jedem iPhone und iPad vorhanden sind.
enum Schriftwahl: String, CaseIterable, Identifiable, Codable, Sendable {
    case system, newYork, georgia, times, helvetica, avenir, palatino, rund, schreibmaschine

    var id: String { rawValue }

    var titel: String {
        switch self {
        case .system: return "San Francisco"
        case .newYork: return "New York"
        case .georgia: return "Georgia"
        case .times: return "Times"
        case .helvetica: return "Helvetica"
        case .avenir: return "Avenir"
        case .palatino: return "Palatino"
        case .rund: return "Gerundet"
        case .schreibmaschine: return "Schreibmaschine"
        }
    }

    var art: String {
        switch self {
        case .system, .helvetica, .avenir, .rund: return "ohne Serifen"
        case .newYork, .georgia, .times, .palatino: return "mit Serifen"
        case .schreibmaschine: return "gleich breit"
        }
    }
}

/// Wie ein Text aufs Papier kommt. Je Gerät gemerkt.
struct Textgestaltung: Equatable, Codable, Sendable {
    var schrift: Schriftwahl = .newYork
    /// Schriftgröße in Punkt.
    var groesse: Double = 12
    /// 1,0 … 2,0
    var zeilenabstand: Double = 1.2
    /// Seitenrand in mm.
    var rand: Double = 20
    var ueberschrift: String = ""
    var datum: Bool = false
    var seitenzahlen: Bool = true
    /// Markdown-Zeichen (`**fett**`, `# Titel`, `- Punkt`) umsetzen statt
    /// sie mitzudrucken.
    var markdown: Bool = true
    var blocksatz: Bool = false

    static let groesseBereich: ClosedRange<Double> = 8...24
    static let randStufen: [Double] = [12, 20, 25, 30]

    init() {}

    /// Nachsichtig lesen — ein neues Feld darf Gemerktes nicht verwerfen.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let v = Textgestaltung()
        schrift = (try? c.decode(Schriftwahl.self, forKey: .schrift)) ?? v.schrift
        groesse = (try? c.decode(Double.self, forKey: .groesse)) ?? v.groesse
        zeilenabstand = (try? c.decode(Double.self, forKey: .zeilenabstand)) ?? v.zeilenabstand
        rand = (try? c.decode(Double.self, forKey: .rand)) ?? v.rand
        ueberschrift = (try? c.decode(String.self, forKey: .ueberschrift)) ?? v.ueberschrift
        datum = (try? c.decode(Bool.self, forKey: .datum)) ?? v.datum
        seitenzahlen = (try? c.decode(Bool.self, forKey: .seitenzahlen)) ?? v.seitenzahlen
        markdown = (try? c.decode(Bool.self, forKey: .markdown)) ?? v.markdown
        blocksatz = (try? c.decode(Bool.self, forKey: .blocksatz)) ?? v.blocksatz
    }
}

// MARK: - Zerlegen

/// Ein Absatz des Textes.
enum Textblock: Equatable, Sendable {
    case ueberschrift(stufe: Int, text: String)
    case absatz(String)
    /// Aufzählung: `marke` ist „•" oder „3.", `ebene` 0, 1, 2 …
    case punkt(marke: String, ebene: Int, text: String)
    case zitat(String)
    case code(String)
    case trennlinie
    /// Leerzeile — wird zu Abstand.
    case leer
}

/// Ein Stück Text innerhalb einer Zeile mit seiner Auszeichnung.
struct Textstueck: Equatable, Sendable {
    var text: String
    var fett = false
    var kursiv = false
    var code = false
}

/// Zerlegt eingefügten Text, wie ihn KI-Chats liefern (Markdown), in
/// Absätze und Auszeichnungen. Reine Foundation, mit Tests.
///
/// Absichtlich nachsichtig: Was nicht eindeutig Markdown ist, bleibt Text.
/// Ein einzelnes „*" (Fußnote, „5 * 3") wird nur dann kursiv, wenn es ein
/// schließendes Gegenstück in derselben Zeile hat und nicht an Leerraum
/// grenzt.
enum Textsatz {

    static func bloecke(_ eingabe: String) -> [Textblock] {
        let zeilen = eingabe.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: "\n")
        var ergebnis: [Textblock] = []
        var imCode = false
        var code: [String] = []

        for roh in zeilen {
            let zeile = roh.replacingOccurrences(of: "\t", with: "    ")
            let getrimmt = zeile.trimmingCharacters(in: .whitespaces)

            if getrimmt.hasPrefix("```") {
                if imCode {
                    ergebnis.append(.code(code.joined(separator: "\n")))
                    code = []
                }
                imCode.toggle()
                continue
            }
            if imCode { code.append(zeile); continue }

            if getrimmt.isEmpty {
                if let letzter = ergebnis.last, letzter != .leer { ergebnis.append(.leer) }
                continue
            }
            if istTrennlinie(getrimmt) { ergebnis.append(.trennlinie); continue }

            if let (stufe, text) = ueberschrift(getrimmt) {
                ergebnis.append(.ueberschrift(stufe: stufe, text: text))
                continue
            }
            if getrimmt.hasPrefix(">") {
                ergebnis.append(.zitat(String(getrimmt.dropFirst()).trimmingCharacters(in: .whitespaces)))
                continue
            }
            let einzug = zeile.prefix { $0 == " " }.count
            let ebene = min(einzug / 2, 4)
            if let text = aufzaehlung(getrimmt) {
                ergebnis.append(.punkt(marke: "•", ebene: ebene, text: text))
                continue
            }
            if let (nummer, text) = nummeriert(getrimmt) {
                ergebnis.append(.punkt(marke: "\(nummer).", ebene: ebene, text: text))
                continue
            }
            ergebnis.append(.absatz(getrimmt))
        }
        if imCode, !code.isEmpty { ergebnis.append(.code(code.joined(separator: "\n"))) }
        while ergebnis.last == .leer { ergebnis.removeLast() }
        while ergebnis.first == .leer { ergebnis.removeFirst() }
        return ergebnis
    }

    static func istTrennlinie(_ s: String) -> Bool {
        let ohne = s.replacingOccurrences(of: " ", with: "")
        guard ohne.count >= 3, let z = ohne.first, "-*_".contains(z) else { return false }
        return ohne.allSatisfy { $0 == z }
    }

    static func ueberschrift(_ s: String) -> (Int, String)? {
        let rauten = s.prefix { $0 == "#" }.count
        guard (1...6).contains(rauten) else { return nil }
        let rest = s.dropFirst(rauten)
        guard rest.first == " " else { return nil }
        var text = rest.trimmingCharacters(in: .whitespaces)
        // „## Titel ##" — schließende Rauten weg.
        while text.hasSuffix("#") { text.removeLast() }
        return (rauten, text.trimmingCharacters(in: .whitespaces))
    }

    static func aufzaehlung(_ s: String) -> String? {
        for marke in ["- ", "* ", "+ ", "• ", "– "] where s.hasPrefix(marke) {
            var text = String(s.dropFirst(marke.count)).trimmingCharacters(in: .whitespaces)
            // Aufgabenlisten: „- [ ] Brot", „- [x] Milch"
            if text.hasPrefix("[ ] ") { text = "☐ " + text.dropFirst(4) }
            if text.hasPrefix("[x] ") || text.hasPrefix("[X] ") { text = "☑ " + text.dropFirst(4) }
            return text
        }
        return nil
    }

    static func nummeriert(_ s: String) -> (Int, String)? {
        let ziffern = s.prefix { $0.isNumber }
        guard !ziffern.isEmpty, ziffern.count <= 3, let n = Int(ziffern) else { return nil }
        let rest = s.dropFirst(ziffern.count)
        guard let z = rest.first, z == "." || z == ")", rest.dropFirst().first == " " else { return nil }
        return (n, rest.dropFirst(2).trimmingCharacters(in: .whitespaces))
    }

    /// Auszeichnungen innerhalb einer Zeile: `**fett**`, `__fett__`,
    /// `*kursiv*`, `` `Code` ``, Links `[Text](Adresse)` → Text.
    static func stuecke(_ zeile: String) -> [Textstueck] {
        let s = Array(links(zeile))
        var ergebnis: [Textstueck] = []
        var puffer = ""
        var fett = false, kursiv = false
        var i = 0

        func abgeben() {
            guard !puffer.isEmpty else { return }
            ergebnis.append(Textstueck(text: puffer, fett: fett, kursiv: kursiv))
            puffer = ""
        }
        func folgt(_ muster: String, ab stelle: Int) -> Bool {
            let m = Array(muster)
            guard stelle + m.count <= s.count else { return false }
            return Array(s[stelle..<stelle + m.count]) == m
        }
        func spaeter(_ muster: String, ab stelle: Int) -> Int? {
            let m = Array(muster)
            var j = stelle
            while j + m.count <= s.count {
                if Array(s[j..<j + m.count]) == m { return j }
                j += 1
            }
            return nil
        }

        while i < s.count {
            let c = s[i]
            if c == "\\", i + 1 < s.count, "*_`#[]\\".contains(s[i + 1]) {
                puffer.append(s[i + 1]); i += 2; continue
            }
            if c == "`", let ende = spaeter("`", ab: i + 1), ende > i + 1 {
                abgeben()
                ergebnis.append(Textstueck(text: String(s[(i + 1)..<ende]), fett: fett, kursiv: kursiv, code: true))
                i = ende + 1
                continue
            }
            if folgt("**", ab: i) || folgt("__", ab: i) {
                let marke = String(s[i...i + 1])
                if fett {
                    abgeben(); fett = false; i += 2; continue
                }
                if i + 2 < s.count, !s[i + 2].isWhitespace, spaeter(marke, ab: i + 2) != nil {
                    abgeben(); fett = true; i += 2; continue
                }
            } else if c == "*" {
                if kursiv, i > 0, !s[i - 1].isWhitespace {
                    abgeben(); kursiv = false; i += 1; continue
                }
                if !kursiv, i + 1 < s.count, !s[i + 1].isWhitespace, let ende = spaeter("*", ab: i + 1),
                   !s[ende - 1].isWhitespace {
                    abgeben(); kursiv = true; i += 1; continue
                }
            }
            puffer.append(c)
            i += 1
        }
        abgeben()
        return ergebnis
    }

    /// `[Text](https://…)` → „Text"
    static func links(_ zeile: String) -> String {
        zeile.replacingOccurrences(of: #"\[([^\]]+)\]\(([^)\s]+)\)"#, with: "$1", options: .regularExpression)
    }

    /// Der Text ohne jede Markdown-Auszeichnung — für Dateinamen und die
    /// erste Zeile als Titelvorschlag.
    static func schlicht(_ zeile: String) -> String {
        stuecke(zeile).map(\.text).joined()
    }

    /// Titelvorschlag: die erste Überschrift, sonst die erste Zeile.
    static func titelvorschlag(_ text: String) -> String {
        let b = bloecke(text)
        for block in b {
            if case let .ueberschrift(_, t) = block { return Textwerkzeuge.gekuerzt(schlicht(t), auf: 60) }
        }
        for block in b {
            switch block {
            case let .absatz(t), let .zitat(t), let .punkt(_, _, t):
                return Textwerkzeuge.gekuerzt(schlicht(t), auf: 60)
            default: continue
            }
        }
        return "Text"
    }
}
