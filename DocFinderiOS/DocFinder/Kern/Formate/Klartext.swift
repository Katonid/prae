import Foundation

enum Klartext {
    static func daten(_ url: URL) throws -> Data {
        do { return try Data(contentsOf: url, options: .mappedIfSafe) }
        catch { throw Auszugsfehler.beschaedigt("Datei lässt sich nicht lesen") }
    }

    static func lesen(_ url: URL) throws -> Auszug { abschnitte(dekodieren(try daten(url))) }

    /// Zeichensatz erraten: BOM, sonst UTF-8, sonst Windows-1252.
    static func dekodieren(_ daten: Data, html: Bool = false) -> String {
        let kopf = Array(daten.prefix(4))
        if kopf.starts(with: [0xEF, 0xBB, 0xBF]) { return String(decoding: daten.dropFirst(3), as: UTF8.self) }
        if kopf.starts(with: [0xFF, 0xFE]) || kopf.starts(with: [0xFE, 0xFF]) {
            return String(data: daten, encoding: .utf16) ?? ""
        }
        if html {
            let anfang = String(decoding: daten.prefix(1024), as: UTF8.self).lowercased()
            if let s = anfang.range(of: "(charset|encoding)\\s*=\\s*[\\x22']?[a-z0-9_-]+", options: .regularExpression) {
                let name = anfang[s].split(whereSeparator: { "=\"' ".contains($0) }).last.map(String.init) ?? ""
                if let e = kodierung(name), let t = String(data: daten, encoding: e) { return t }
            }
        }
        if let t = String(data: daten, encoding: .utf8) { return t }
        // UTF-16 ohne BOM: jedes zweite Byte ist (fast) immer null.
        let probe = daten.prefix(400)
        let nullen = probe.enumerated().filter { $0.offset % 2 == 1 && $0.element == 0 }.count
        if nullen > probe.count / 3 { return String(data: daten, encoding: .utf16LittleEndian) ?? "" }
        return windows1252(daten)
    }

    static func windows1252(_ daten: Data) -> String {
        // Unbelegte Stellen ließen `String(data:encoding:)` ganz scheitern.
        if let t = String(data: daten, encoding: .windowsCP1252) { return t }
        return String(data: daten, encoding: .isoLatin1) ?? ""
    }

    static func kodierung(_ name: String) -> String.Encoding? {
        switch name.lowercased() {
        case "utf-8", "utf8", "us-ascii", "ascii": return .utf8
        case "iso-8859-1", "latin1", "windows-1252", "cp1252": return .windowsCP1252
        case "iso-8859-15": return .isoLatin1
        case "iso-8859-2": return .isoLatin2
        case "windows-1250": return .windowsCP1250
        case "windows-1251": return .windowsCP1251
        case "utf-16", "utf-16le", "utf-16be": return .utf16
        case "macintosh": return .macOSRoman
        default: return nil
        }
    }

    /// Lange Texte in handliche Stücke, getrennt an Zeilenenden.
    static func abschnitte(_ text: String, laenge: Int = 30_000, titel: String = "", ocr: Bool = false) -> Auszug {
        var stellen: [Textstelle] = []
        var rest = Substring(text)
        var nummer = 1
        while !rest.isEmpty {
            var ende = rest.index(rest.startIndex, offsetBy: laenge, limitedBy: rest.endIndex) ?? rest.endIndex
            if ende < rest.endIndex, let umbruch = rest[..<ende].lastIndex(where: \.isNewline), umbruch > rest.startIndex {
                ende = rest.index(after: umbruch)
            }
            stellen.append(Textstelle(art: .abschnitt, nummer: nummer, titel: titel, text: String(rest[..<ende]), ocr: ocr))
            rest = rest[ende...]
            nummer += 1
        }
        return Auszug(stellen: stellen)
    }
}

/// HTML/XML → Text.
enum Auszeichnung {
    private static let umbruch: Set<String> = [
        "p", "br", "div", "li", "tr", "h1", "h2", "h3", "h4", "h5", "h6", "table", "ul", "ol", "section", "article", "title", "hr", "blockquote",
    ]
    private static let inline: Set<String> = ["b", "i", "u", "em", "strong", "span", "a", "font", "sub", "sup", "small", "mark", "code", "wbr"]

    static func text(_ quelle: String) -> String {
        var ergebnis = ""
        let u = quelle.utf8
        var i = u.startIndex
        func suche(_ was: String, ab: String.Index) -> Range<String.Index>? {
            quelle.range(of: was, options: .caseInsensitive, range: ab..<quelle.endIndex)
        }
        while i < u.endIndex {
            if u[i] == UInt8(ascii: "<") {
                let rest = quelle[i...]
                if rest.hasPrefix("<!--") { i = suche("-->", ab: i)?.upperBound ?? u.endIndex; continue }
                if rest.hasPrefix("<![CDATA[") {
                    let von = quelle.index(i, offsetBy: 9)
                    let ende = suche("]]>", ab: von)
                    ergebnis += quelle[von..<(ende?.lowerBound ?? quelle.endIndex)]
                    i = ende?.upperBound ?? u.endIndex
                    continue
                }
                guard let ende = u[i...].firstIndex(of: UInt8(ascii: ">")) else { break }
                let innen = quelle[u.index(after: i)..<ende]
                let name = innen.drop { $0 == "/" }.prefix { $0.isLetter || $0.isNumber || $0 == ":" }.lowercased()
                i = u.index(after: ende)
                if (name == "script" || name == "style"), !innen.hasPrefix("/"), !innen.hasSuffix("/") {
                    i = suche("</\(name)", ab: i)?.lowerBound ?? u.endIndex
                } else if umbruch.contains(name) { ergebnis += "\n" }
                else if !inline.contains(name), ergebnis.last?.isWhitespace == false { ergebnis += " " }
            } else {
                let ende = u[i...].firstIndex(of: UInt8(ascii: "<")) ?? u.endIndex
                ergebnis += entschluesselt(quelle[i..<ende])
                i = ende
            }
        }
        return ergebnis
    }

    private static let namen: [String: String] = [
        "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": " ", "auml": "ä", "ouml": "ö", "uuml": "ü",
        "Auml": "Ä", "Ouml": "Ö", "Uuml": "Ü", "szlig": "ß", "euro": "€", "eacute": "é", "egrave": "è", "agrave": "à",
        "ccedil": "ç", "ndash": "–", "mdash": "—", "hellip": "…", "bdquo": "\u{201E}", "ldquo": "\u{201C}", "rdquo": "\u{201D}", "lsquo": "‘",
        "rsquo": "’", "sect": "§", "copy": "©", "reg": "®", "shy": "\u{AD}", "middot": "·", "bull": "•", "deg": "°",
    ]

    static func entschluesselt(_ s: Substring) -> String {
        guard s.contains("&") else { return String(s) }
        var ergebnis = ""
        var rest = s
        while let und = rest.firstIndex(of: "&") {
            ergebnis += rest[..<und]
            let danach = rest.index(after: und)
            guard let ende = rest[danach...].prefix(12).firstIndex(of: ";") else { ergebnis += "&"; rest = rest[danach...]; continue }
            let name = rest[danach..<ende]
            var zeichen: String?
            if name.hasPrefix("#x") || name.hasPrefix("#X") {
                zeichen = UInt32(name.dropFirst(2), radix: 16).flatMap(Unicode.Scalar.init).map { String(Character($0)) }
            } else if name.hasPrefix("#") {
                zeichen = UInt32(name.dropFirst()).flatMap(Unicode.Scalar.init).map { String(Character($0)) }
            } else { zeichen = namen[String(name)] }
            ergebnis += zeichen ?? "&\(name);"
            rest = rest[rest.index(after: ende)...]
        }
        return ergebnis + rest
    }
}

/// RTF: ein kleiner eigener Leser — läuft überall gleich und braucht kein
/// UIKit/AppKit (das für RTF den Hauptfaden will).
enum RTF {
    /// Ziele, deren Inhalt kein Dokumenttext ist.
    private static let stumm: Set<String> = [
        "fonttbl", "colortbl", "stylesheet", "info", "pict", "object", "themedata", "colorschememapping", "datastore",
        "latentstyles", "listtable", "listoverridetable", "rsidtbl", "generator", "xmlnstbl", "fldinst", "filetbl", "expandedcolortbl",
    ]

    static func lesen(_ url: URL) throws -> Auszug {
        let d = try Klartext.daten(url)
        guard d.starts(with: Array("{\\rtf".utf8)) else { throw Auszugsfehler.beschaedigt("Keine RTF-Datei") }
        return Klartext.abschnitte(text([UInt8](d)))
    }

    static func text(_ b: [UInt8]) -> String {
        var ergebnis = ""
        var roh: [UInt8] = []
        var stapel: [(stumm: Bool, ersatz: Int)] = []
        var still = false
        var ersatz = 1        // \ucN: so viele Ersatzzeichen folgen auf \uN
        var ueberspringen = 0
        var hoch: UInt16?
        var i = 0
        func leeren() {
            if !roh.isEmpty { ergebnis += Klartext.windows1252(Data(roh)); roh = [] }
        }
        func byte(_ x: UInt8) {
            if ueberspringen > 0 { ueberspringen -= 1; return }
            if !still { roh.append(x) }
        }
        while i < b.count {
            let c = b[i]
            i += 1
            switch c {
            case UInt8(ascii: "{"): stapel.append((still, ersatz)); ueberspringen = 0
            case UInt8(ascii: "}"):
                if let s = stapel.popLast() { still = s.stumm; ersatz = s.ersatz }
                ueberspringen = 0
            case 0x5C:      // Rückstrich
                guard i < b.count else { break }
                let n = b[i]
                if n == UInt8(ascii: "'") {
                    if i + 2 < b.count, let w = UInt8(String(decoding: b[(i + 1)...(i + 2)], as: UTF8.self), radix: 16) { byte(w) }
                    i += 3
                } else if (n | 32) >= 97 && (n | 32) <= 122 {
                    var wort = ""
                    while i < b.count, (b[i] | 32) >= 97, (b[i] | 32) <= 122 { wort.append(Character(Unicode.Scalar(b[i]))); i += 1 }
                    var zahl = ""
                    if i < b.count, b[i] == UInt8(ascii: "-") { zahl = "-"; i += 1 }
                    while i < b.count, b[i] >= 48, b[i] <= 57 { zahl.append(Character(Unicode.Scalar(b[i]))); i += 1 }
                    if i < b.count, b[i] == 32 { i += 1 }
                    let wert = Int(zahl)
                    if stumm.contains(wort) { still = true; continue }
                    switch wort {
                    case "par", "line", "row", "page", "sect": if !still { leeren(); ergebnis += "\n" }
                    case "tab", "cell": if !still { leeren(); ergebnis += "\t" }
                    case "uc": ersatz = wert ?? 1
                    case "u":
                        guard let wert, !still else { ueberspringen = ersatz; continue }
                        leeren()
                        let einheit = UInt16(truncatingIfNeeded: wert)
                        if UTF16.isLeadSurrogate(einheit) { hoch = einheit }
                        else if UTF16.isTrailSurrogate(einheit), let h = hoch {
                            ergebnis += String(decoding: [h, einheit], as: UTF16.self); hoch = nil
                        } else { ergebnis += String(decoding: [einheit], as: UTF16.self) }
                        ueberspringen = ersatz
                    case "bin": i += max(0, wert ?? 0)
                    case "emdash", "endash": if !still { leeren(); ergebnis += "–" }
                    case "lquote", "rquote": if !still { leeren(); ergebnis += "’" }
                    case "ldblquote", "rdblquote": if !still { leeren(); ergebnis += "\u{201C}" }
                    default: break
                    }
                } else {
                    i += 1
                    switch n {
                    case UInt8(ascii: "*"): still = true
                    case UInt8(ascii: "~"): byte(32)
                    case UInt8(ascii: "-"): if !still { leeren(); ergebnis += "\u{AD}" }
                    case UInt8(ascii: "_"): byte(UInt8(ascii: "-"))
                    case 0x5C, 0x7B, 0x7D: byte(n)     // Rückstrich und Klammern
                    case 10, 13: if !still { leeren(); ergebnis += "\n" }
                    default: break
                    }
                }
            case 10, 13: break
            default: byte(c)
            }
        }
        leeren()
        return ergebnis
    }
}
