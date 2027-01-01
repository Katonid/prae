import Foundation

/// Macht aus einer HTML-Mail lesbaren Text. Zitate (`blockquote`) bekommen
/// „> “ vorangestellt, damit `Zitat` sie erkennt.
enum HTMLText {
    private static let umbruch: Set<String> = ["br", "div", "li", "tr", "h1", "h2", "h3", "h4", "h5", "h6", "table", "ul", "ol", "section", "article", "hr", "pre", "dt", "dd"]
    private static let stumm: Set<String> = ["script", "style", "head", "title"]

    static func text(_ quelle: String) -> String {
        let u = Array(quelle.utf8)
        var aus = "", zeile = "", tiefe = 0, i = 0, leerzeilen = 0
        func zeileFertig(absatz: Bool = false) {
            let z = zeile.trimmingCharacters(in: .whitespaces)
            zeile = ""
            if z.isEmpty {
                if absatz, leerzeilen == 0, !aus.isEmpty { aus += String(repeating: "> ", count: tiefe).trimmingCharacters(in: .whitespaces) + "\n"; leerzeilen = 1 }
                return
            }
            aus += String(repeating: "> ", count: tiefe) + z + "\n"
            leerzeilen = 0
            if absatz { aus += String(repeating: "> ", count: tiefe).trimmingCharacters(in: .whitespaces) + "\n"; leerzeilen = 1 }
        }
        func suche(_ was: String, ab: Int) -> Int? {
            let m = Array(was.utf8); guard ab + m.count <= u.count else { return nil }
            var p = ab
            while p + m.count <= u.count {
                var q = 0
                while q < m.count, (u[p + q] | (u[p + q] >= 65 && u[p + q] <= 90 ? 32 : 0)) == m[q] { q += 1 }
                if q == m.count { return p }
                p += 1
            }
            return nil
        }
        while i < u.count {
            if u[i] == 60 { // <
                if u[i...].starts(with: Array("<!--".utf8)) { i = suche("-->", ab: i).map { $0 + 3 } ?? u.count; continue }
                guard i + 1 < u.count, u[i + 1] == 47 || u[i + 1] == 33 || u[i + 1] == 63 || (u[i + 1] | 32 >= 97 && u[i + 1] | 32 <= 122) else { zeile += "<"; i += 1; continue }
                guard let ende = u[i...].firstIndex(of: 62) else { break }
                let innen = String(decoding: u[(i + 1)..<ende], as: UTF8.self)
                let zu = innen.hasPrefix("/")
                let name = innen.drop { $0 == "/" }.prefix { $0.isLetter || $0.isNumber }.lowercased()
                i = ende + 1
                if stumm.contains(name), !zu { i = suche("</\(name)", ab: i) ?? u.count; continue }
                switch name {
                case "blockquote":
                    zeileFertig(); tiefe = max(0, tiefe + (zu ? -1 : 1))
                case "p": zeileFertig(absatz: zu)
                case "br":
                    if zeile.allSatisfy(\.isWhitespace) { zeileFertig(absatz: true) } else { zeileFertig() }
                case "td", "th": if !zeile.isEmpty, zeile.last != " " { zeile += " " }
                case "li": zeileFertig(); if !zu { zeile = "• " }
                default: if umbruch.contains(name) { zeileFertig() }
                }
            } else {
                let ende = u[i...].firstIndex(of: 60) ?? u.count
                for c in zeichen(String(decoding: u[i..<ende], as: UTF8.self)) {
                    if c == " " || c == "\n" || c == "\r\n" || c == "\t" || c == "\r" {
                        if let l = zeile.last, l != " " { zeile += " " }
                    } else if c == "\u{200C}" || c == "\u{200B}" || c == "\u{AD}" || c == "\u{FEFF}" || c == "\u{34F}" {
                        continue // Füllzeichen der Vorschauzeile in Werbemails
                    } else { zeile.append(c == "\u{A0}" ? " " : c) }
                }
                i = ende
            }
        }
        zeileFertig()
        return aus.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static let namen: [String: String] = [
        "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": "\u{A0}", "auml": "ä", "ouml": "ö", "uuml": "ü",
        "Auml": "Ä", "Ouml": "Ö", "Uuml": "Ü", "szlig": "ß", "euro": "€", "eacute": "é", "egrave": "è", "agrave": "à", "ecirc": "ê",
        "aacute": "á", "iacute": "í", "oacute": "ó", "uacute": "ú", "ntilde": "ñ", "aring": "å", "oslash": "ø", "aelig": "æ",
        "ccedil": "ç", "ndash": "–", "mdash": "—", "hellip": "…", "bdquo": "\u{201E}", "ldquo": "\u{201C}", "rdquo": "\u{201D}", "lsquo": "‘",
        "rsquo": "’", "sbquo": "‚", "laquo": "«", "raquo": "»", "sect": "§", "copy": "©", "reg": "®", "trade": "™", "shy": "\u{AD}", "middot": "·", "bull": "•", "deg": "°",
        "times": "×", "frac12": "½", "zwnj": "\u{200C}", "zwj": "\u{200D}", "ensp": " ", "emsp": " ", "thinsp": " ", "rarr": "→", "larr": "←",
    ]

    static func zeichen(_ s: String) -> String {
        guard s.contains("&") else { return s }
        var aus = "", rest = Substring(s)
        while let und = rest.firstIndex(of: "&") {
            aus += rest[..<und]
            let danach = rest.index(after: und)
            guard let ende = rest[danach...].prefix(12).firstIndex(of: ";") else { aus += "&"; rest = rest[danach...]; continue }
            let name = rest[danach..<ende]
            var z: String?
            if name.lowercased().hasPrefix("#x") { z = UInt32(name.dropFirst(2), radix: 16).flatMap(Unicode.Scalar.init).map { String(Character($0)) } }
            else if name.hasPrefix("#") { z = UInt32(name.dropFirst()).flatMap(Unicode.Scalar.init).map { String(Character($0)) } }
            else { z = namen[String(name)] }
            aus += z ?? "&\(name);"
            rest = rest[rest.index(after: ende)...]
        }
        return aus + rest
    }
}
