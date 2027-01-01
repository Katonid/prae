import Foundation

struct Adresse: Hashable, Codable, Sendable {
    var name: String
    /// Immer klein geschrieben.
    var adresse: String
    var anzeige: String { name.isEmpty ? adresse : name }
    var voll: String { name.isEmpty ? adresse : "\(name) <\(adresse)>" }
}

/// Die Kopfzeilen einer Mail.
struct Kopf: Sendable {
    private var felder: [String: String] = [:]

    init(_ d: [UInt8]) {
        var letztes = ""
        for zeile in d.split(separator: 10, omittingEmptySubsequences: false) {
            let roh = zeile.last == 13 ? zeile.dropLast() : zeile
            if roh.isEmpty { if felder.isEmpty { continue } else { break } }
            let s = Kodierung.text(Array(roh), zeichensatz: nil)
            if s.first == " " || s.first == "\t" {
                if !letztes.isEmpty { felder[letztes]? += " " + s.trimmingCharacters(in: .whitespaces) }
            } else if let doppel = s.firstIndex(of: ":") {
                let name = s[..<doppel].trimmingCharacters(in: .whitespaces).lowercased()
                let wert = s[s.index(after: doppel)...].trimmingCharacters(in: .whitespaces)
                if let da = felder[name] {
                    // Mehrere Empfängerzeilen gelten zusammen, sonst die erste.
                    if ["to", "cc", "bcc"].contains(name) { felder[name] = da + ", " + wert; letztes = name } else { letztes = "" }
                } else { felder[name] = wert; letztes = name }
            }
        }
    }

    func roh(_ feld: String) -> String { felder[feld] ?? "" }
    func text(_ feld: String) -> String { Kodierung.kopfwort(roh(feld)).trimmingCharacters(in: .whitespaces) }
    func adressen(_ feld: String) -> [Adresse] { Self.adressen(roh(feld)) }

    /// Zerlegt ein Adressfeld. Erst zerlegen, dann entschlüsseln: In einem
    /// kodierten Namen kann ein Komma stecken.
    static func adressen(_ feld: String) -> [Adresse] {
        var ergebnis: [Adresse] = []
        var name = "", spitz: String?, inText = false, inSpitz = false, tiefe = 0, maskiert = false
        func fertig() {
            defer { name = ""; spitz = nil }
            var n = name.trimmingCharacters(in: .whitespaces)
            let a: String
            if let s = spitz { a = s } else { a = n; n = "" }
            let adresse = a.trimmingCharacters(in: CharacterSet(charactersIn: " \t<>'\"")).lowercased()
            guard adresse.contains("@"), !adresse.contains(" ") else { return }
            n = Kodierung.kopfwort(n).trimmingCharacters(in: CharacterSet(charactersIn: " \t'\""))
            if n.lowercased() == adresse { n = "" }
            ergebnis.append(Adresse(name: n, adresse: adresse))
        }
        for c in feld {
            if maskiert { name.append(c); maskiert = false; continue }
            if inText {
                if c == "\u{5C}" { maskiert = true } else if c == "\"" { inText = false } else { name.append(c) }
                continue
            }
            if tiefe > 0 { if c == "(" { tiefe += 1 } else if c == ")" { tiefe -= 1 }; continue }
            if inSpitz { if c == ">" { inSpitz = false } else { spitz?.append(c) }; continue }
            switch c {
            case "\"": inText = true
            case "(": tiefe = 1
            case "<": inSpitz = true; spitz = ""
            case ",", ";": fertig()
            case ":": name = "" // Gruppenname („undisclosed-recipients:;“)
            default: name.append(c)
            }
        }
        fertig()
        return ergebnis
    }

    private static let monate = ["jan": 1, "feb": 2, "mar": 3, "apr": 4, "may": 5, "jun": 6, "jul": 7, "aug": 8, "sep": 9, "oct": 10, "nov": 11, "dec": 12,
                                 "mär": 3, "mai": 5, "okt": 10, "dez": 12]

    /// „Tue, 3 Mar 2026 10:12:00 +0100“ und das IMAP-Format „03-Mar-2026 …“.
    /// Eigener Leser, weil `DateFormatter` bei Zehntausenden Mails bremst.
    static func datum(_ s: String) -> Date? {
        let ohne = s.replacingOccurrences(of: "\\([^)]*\\)", with: " ", options: .regularExpression)
        var t = ohne.split(whereSeparator: { " ,-\t".contains($0) }).map(String.init)
        // Der Trenner „-“ hat auch das Vorzeichen der Zeitzone geschluckt.
        let negativ = ohne.range(of: "\\s-\\d{4}", options: .regularExpression) != nil
        if let f = t.first, Int(f) == nil { t.removeFirst() }
        guard t.count >= 4, let tag = Int(t[0]), let monat = monate[t[1].lowercased().prefix(3).description], var jahr = Int(t[2]) else { return nil }
        if jahr < 50 { jahr += 2000 } else if jahr < 1000 { jahr += 1900 }
        let uhr = t[3].split(separator: ":").map { Int($0) ?? 0 }
        guard uhr.count >= 2, (1...31).contains(tag), (1970...2200).contains(jahr) else { return nil }
        var versatz = 0
        if t.count > 4 {
            let z = t[4].replacingOccurrences(of: "+", with: "")
            if let n = Int(z), z.count == 4 { versatz = (n / 100 * 60 + n % 100) * 60 * (negativ ? -1 : 1) }
            else { versatz = ["EST": -5, "EDT": -4, "CST": -6, "CDT": -5, "MST": -7, "MDT": -6, "PST": -8, "PDT": -7, "CET": 1, "MEZ": 1, "CEST": 2, "MESZ": 2][t[4].uppercased(), default: 0] * 3600 }
        }
        // Tage seit 1970 (Verfahren von Howard Hinnant).
        let j = monat <= 2 ? jahr - 1 : jahr, aera = j / 400, jz = j - aera * 400
        let tj = (153 * (monat + (monat > 2 ? -3 : 9)) + 2) / 5 + tag - 1
        let tage = aera * 146097 + jz * 365 + jz / 4 - jz / 100 + tj - 719468
        return Date(timeIntervalSince1970: Double(tage * 86400 + uhr[0] * 3600 + uhr[1] * 60 + (uhr.count > 2 ? uhr[2] : 0) - versatz))
    }
}
