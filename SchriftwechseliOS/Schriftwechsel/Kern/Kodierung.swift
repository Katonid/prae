import Foundation

/// Zeichensätze und die Transportkodierungen von E-Mails, in beide Richtungen.
enum Kodierung {
    // MARK: Lesen

    static func text(_ daten: [UInt8], zeichensatz: String?) -> String {
        if let z = zeichensatz, !z.isEmpty, let e = satz(z), let t = String(data: Data(daten), encoding: e) { return t }
        if let t = String(validating: daten, as: UTF8.self) { return t }
        return String(data: Data(daten), encoding: .windowsCP1252) ?? String(data: Data(daten), encoding: .isoLatin1) ?? ""
    }

    private static func satz(_ name: String) -> String.Encoding? {
        let n = name.trimmingCharacters(in: CharacterSet(charactersIn: " \"'")).lowercased()
        switch n {
        case "utf-8", "utf8", "us-ascii", "ascii": return .utf8
        // Viele Programme nennen Windows-1252 fälschlich „iso-8859-1“.
        case "iso-8859-1", "latin1", "windows-1252", "cp1252": return .windowsCP1252
        default:
            let cf = CFStringConvertIANACharSetNameToEncoding(n as CFString)
            guard cf != kCFStringEncodingInvalidId else { return nil }
            return String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(cf))
        }
    }

    static func auspacken(_ daten: [UInt8], _ art: String) -> [UInt8] {
        switch art.trimmingCharacters(in: .whitespaces).lowercased() {
        case "base64": return base64(daten)
        case "quoted-printable": return druckbar(daten)
        default: return daten
        }
    }

    /// Nachsichtig: Umbrüche, fehlendes „=“ und aneinandergehängte Blöcke
    /// kommen in echten Mails vor.
    static func base64(_ d: [UInt8]) -> [UInt8] {
        var aus: [UInt8] = []; aus.reserveCapacity(d.count * 3 / 4)
        var puffer: UInt32 = 0, bits = 0
        for b in d {
            let w: UInt32
            switch b {
            case 65...90: w = UInt32(b) - 65
            case 97...122: w = UInt32(b) - 71
            case 48...57: w = UInt32(b) + 4
            case 43: w = 62
            case 47: w = 63
            case 61: puffer = 0; bits = 0; continue
            default: continue
            }
            puffer = puffer << 6 | w; bits += 6
            if bits >= 8 { bits -= 8; aus.append(UInt8(puffer >> UInt32(bits) & 0xFF)); puffer &= (1 << UInt32(bits)) - 1 }
        }
        return aus
    }

    private static func hex(_ b: UInt8) -> UInt8? {
        switch b {
        case 48...57: return b - 48
        case 65...70: return b - 55
        case 97...102: return b - 87
        default: return nil
        }
    }

    static func druckbar(_ d: [UInt8], unterstrich: Bool = false) -> [UInt8] {
        var aus: [UInt8] = []; aus.reserveCapacity(d.count)
        var p = 0
        while p < d.count {
            if d[p] == 61 {
                if p + 2 < d.count, let a = hex(d[p + 1]), let b = hex(d[p + 2]) { aus.append(a << 4 | b); p += 3; continue }
                // Weicher Umbruch: „=“ am Zeilenende, evtl. mit Leerraum davor.
                var q = p + 1
                while q < d.count, d[q] == 32 || d[q] == 9 || d[q] == 13 { q += 1 }
                if q >= d.count { break }
                if d[q] == 10 { p = q + 1; continue }
            }
            aus.append(unterstrich && d[p] == 95 ? 32 : d[p])
            p += 1
        }
        return aus
    }

    /// =?utf-8?Q?M=C3=BCller?= → Müller
    static func kopfwort(_ s: String) -> String {
        guard s.contains("=?") else { return s }
        var aus = "", rest = Substring(s)
        // Benachbarte Wörter erst als BYTES zusammensetzen: Manche Programme
        // trennen mitten in einem Umlaut.
        var offen: [UInt8] = [], satz = ""
        func abschliessen() { if !offen.isEmpty { aus += text(offen, zeichensatz: satz); offen = [] } }
        while let a = rest.range(of: "=?") {
            let davor = rest[..<a.lowerBound]
            let stuecke = rest[a.upperBound...].split(separator: "?", maxSplits: 3, omittingEmptySubsequences: false)
            guard stuecke.count == 4, stuecke[3].first == "=", ["b", "q"].contains(stuecke[1].lowercased()) else {
                abschliessen(); aus += davor + "=?"; rest = rest[a.upperBound...]; continue
            }
            let neuerSatz = String(stuecke[0].prefix { $0 != "*" }).lowercased()
            if !davor.allSatisfy(\.isWhitespace) || offen.isEmpty { abschliessen(); aus += davor }
            else if neuerSatz != satz { abschliessen() }
            satz = neuerSatz
            let bytes = Array(stuecke[2].utf8)
            let neu = stuecke[1].lowercased() == "b" ? base64(bytes) : druckbar(bytes, unterstrich: true)
            offen += neu
            rest = stuecke[3].dropFirst()
        }
        abschliessen()
        return aus + rest
    }

    /// IMAP-Ordnernamen: „Entw&APw-rfe“ → „Entwürfe“ (RFC 3501, 5.1.3).
    static func ordnername(_ s: String) -> String {
        var aus = "", rest = Substring(s)
        while let und = rest.firstIndex(of: "&") {
            aus += rest[..<und]
            rest = rest[rest.index(after: und)...]
            guard let ende = rest.firstIndex(of: "-") else { return aus + "&" + rest }
            let innen = rest[..<ende]
            if innen.isEmpty { aus += "&" } else {
                let b = base64(Array(innen.replacingOccurrences(of: ",", with: "/").utf8))
                aus += String(data: Data(b), encoding: .utf16BigEndian) ?? ""
            }
            rest = rest[rest.index(after: ende)...]
        }
        return aus + rest
    }

    // MARK: Schreiben

    /// Umlaute in Betreff und Namen; Stücke bleiben unter 75 Zeichen und
    /// trennen nie mitten in einem Zeichen.
    static func alsKopfwort(_ s: String) -> String {
        let sauber = s.components(separatedBy: .newlines).joined(separator: " ")
        // Lange Zeilen ebenfalls kodieren — so lassen sie sich umbrechen.
        if sauber.utf8.allSatisfy({ $0 >= 32 && $0 < 127 }), !sauber.contains("=?"), sauber.count < 60 { return sauber }
        var stuecke: [String] = [], stueck = ""
        for z in sauber.unicodeScalars {
            if stueck.utf8.count + String(z).utf8.count > 42 { stuecke.append(stueck); stueck = "" }
            stueck.unicodeScalars.append(z)
        }
        stuecke.append(stueck)
        return stuecke.map { "=?utf-8?B?\(Data($0.utf8).base64EncodedString())?=" }.joined(separator: "\r\n ")
    }

    static func alsDruckbar(_ s: String) -> String {
        let zeichen = Array("0123456789ABCDEF")
        return s.components(separatedBy: "\n").map { zeile -> String in
            let b = Array(zeile.utf8)
            var aus = "", laenge = 0
            for (i, c) in b.enumerated() {
                let klar = (c >= 33 && c <= 126 && c != 61) || ((c == 32 || c == 9) && i < b.count - 1)
                let t = klar ? String(UnicodeScalar(c)) : "=\(zeichen[Int(c >> 4)])\(zeichen[Int(c & 15)])"
                if laenge + t.count > 75 { aus += "=\r\n"; laenge = 0 }
                aus += t; laenge += t.count
            }
            return aus
        }.joined(separator: "\r\n")
    }
}
