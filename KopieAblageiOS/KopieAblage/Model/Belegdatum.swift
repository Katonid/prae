import Foundation

/// Das Datum eines Briefes oder Belegs — aus dem erkannten Text.
///
/// Wunsch des Nutzers (12/2026): „automatisch das Absendedatum eines
/// Dokumentes als Datum der Speicherung übernehmen." Ein Bescheid trägt
/// viele Daten („ab 28.10.2026", Geburtsdatum, Frist) — gesucht ist das
/// Datum des Schreibens. Jedes gefundene Datum bekommt Punkte:
/// - „Datum", „Rechnungsdatum", „Belegdatum" … in der Zeile: +4
/// - „Ort, den 26.11.2026" (Ort mit Komma davor): +3; „den"/„vom" davor: +1
/// - weit oben auf der ersten Seite: bis +2; spätere Seiten: −1
/// - „ab", „bis", „seit", „fällig", „zahlbar", „gültig", „geboren",
///   Zeitraum, Frist, Termin, Lieferung, Leistung in der Zeile: −5
/// - mehr als eine Woche in der Zukunft oder vor 1990: zählt nicht
/// Gewinner ist der mit den meisten Punkten (bei Gleichstand das spätere
/// Datum); unter null Punkten gibt es kein Ergebnis. Reine Foundation,
/// mit Tests.
enum Belegdatum {
    struct Zeile {
        var text: String
        /// 0 = Oberkante der Seite, 1 = Unterkante.
        var oben: Double
        var seite: Int
    }

    struct Tag: Equatable, Comparable {
        var jahr: Int, monat: Int, tag: Int
        static func < (a: Tag, b: Tag) -> Bool {
            (a.jahr, a.monat, a.tag) < (b.jahr, b.monat, b.tag)
        }
    }

    static func finden(_ zeilen: [Zeile], heute: Date, kalender: Calendar = .current) -> Date? {
        let h = kalender.dateComponents([.year, .month, .day], from: heute.addingTimeInterval(7 * 86_400))
        let spaetestens = Tag(jahr: h.year ?? 9999, monat: h.month ?? 12, tag: h.day ?? 31)
        var bester: (tag: Tag, punkte: Double)?
        for z in zeilen {
            for (t, vorn) in daten(in: z.text) {
                guard t.jahr >= 1990, t <= spaetestens else { continue }
                let p = punkte(zeile: z, davor: vorn)
                if let b = bester, b.punkte > p || (b.punkte == p && b.tag >= t) { continue }
                bester = (t, p)
            }
        }
        guard let b = bester, b.punkte >= 0 else { return nil }
        return kalender.date(from: DateComponents(year: b.tag.jahr, month: b.tag.monat, day: b.tag.tag, hour: 12))
    }

    static func punkte(zeile z: Zeile, davor: String) -> Double {
        let klein = z.text.lowercased()
        let woerter = Set(klein.components(separatedBy: CharacterSet.letters.inverted).filter { !$0.isEmpty })
        var p = 1.0
        if !woerter.isDisjoint(with: positiv) || woerter.contains(where: { $0.hasSuffix("datum") && !negativ.contains($0) }) {
            p += 4
        }
        if !woerter.isDisjoint(with: negativ) || woerter.contains(where: { $0.hasSuffix("zeitraum") }) {
            p -= 5
        }
        let vorn = davor.trimmingCharacters(in: .whitespaces)
        if vorn.range(of: #"[A-ZÄÖÜ][\p{L}\-]+(\s(a\.\s?d\.\s?)?[\p{L}\.\-]+)?,(\s*den)?$"#, options: .regularExpression) != nil {
            p += 3
        } else if vorn.lowercased().hasSuffix("den") || vorn.lowercased().hasSuffix("vom") {
            p += 1
        }
        if z.seite == 0 {
            p += 2 * max(0, 1 - z.oben)
        } else {
            p -= 1
        }
        return p
    }

    static let positiv: Set<String> = ["datum", "date", "rechnungsdatum", "belegdatum", "ausstellungsdatum",
                                       "bescheiddatum", "ausgestellt", "druckdatum", "erstellt"]
    static let negativ: Set<String> = ["ab", "bis", "seit", "fällig", "faellig", "fälligkeit", "zahlbar", "gültig",
                                       "gueltig", "geboren", "geb", "geburtsdatum", "frist", "termin", "lieferdatum",
                                       "leistungsdatum", "lieferung", "leistung", "ablauf", "beginn", "ende",
                                       "eintritt", "versicherungsbeginn", "fälligkeitsdatum", "zahlungsziel"]

    static let monate: [String: Int] = [
        "januar": 1, "jan": 1, "jänner": 1, "februar": 2, "feb": 2, "märz": 3, "maerz": 3, "mär": 3, "mrz": 3,
        "april": 4, "apr": 4, "mai": 5, "juni": 6, "jun": 6, "juli": 7, "jul": 7, "august": 8, "aug": 8,
        "september": 9, "sept": 9, "sep": 9, "oktober": 10, "okt": 10, "november": 11, "nov": 11,
        "dezember": 12, "dez": 12,
    ]

    /// Alle Daten in einem Text, mit dem Text davor (für „Ort, den").
    static func daten(in text: String) -> [(Tag, String)] {
        var funde: [(Tag, String)] = []
        let ns = text as NSString
        func gruppe(_ m: NSTextCheckingResult, _ i: Int) -> String {
            let r = m.range(at: i)
            return r.location == NSNotFound ? "" : ns.substring(with: r)
        }
        func hinzu(_ j: Int, _ mo: Int, _ t: Int, _ m: NSTextCheckingResult) {
            let jahr = j < 100 ? 2000 + j : j
            guard (1...12).contains(mo), (1...tageImMonat(mo, jahr)).contains(t) else { return }
            funde.append((Tag(jahr: jahr, monat: mo, tag: t), ns.substring(to: m.range.location)))
        }
        let ganz = NSRange(location: 0, length: ns.length)
        // 26.11.2026 · 6.1.26 · 26. 11. 2026
        for m in zahlen.matches(in: text, range: ganz) {
            hinzu(Int(gruppe(m, 3)) ?? 0, Int(gruppe(m, 2)) ?? 0, Int(gruppe(m, 1)) ?? 0, m)
        }
        // 26. November 2026 · 26 Nov. 2026
        for m in worte.matches(in: text, range: ganz) {
            guard let mo = monate[gruppe(m, 2).lowercased()] else { continue }
            hinzu(Int(gruppe(m, 3)) ?? 0, mo, Int(gruppe(m, 1)) ?? 0, m)
        }
        // 2026-11-26
        for m in iso.matches(in: text, range: ganz) {
            hinzu(Int(gruppe(m, 1)) ?? 0, Int(gruppe(m, 2)) ?? 0, Int(gruppe(m, 3)) ?? 0, m)
        }
        return funde
    }

    static func tageImMonat(_ m: Int, _ j: Int) -> Int {
        switch m {
        case 2: return (j % 4 == 0 && j % 100 != 0) || j % 400 == 0 ? 29 : 28
        case 4, 6, 9, 11: return 30
        default: return 31
        }
    }

    // Zahlen-Datum: Jahr vierstellig oder zweistellig (dann ohne weitere Ziffer).
    private static let zahlen = try! NSRegularExpression(
        pattern: #"(?<![\d.])(\d{1,2})\.\s?(\d{1,2})\.\s?(\d{4}|\d{2})(?![\d])"#)
    private static let worte = try! NSRegularExpression(
        pattern: #"(?<!\d)(\d{1,2})\.?\s*([A-Za-zÄÖÜäöü]{3,9})\.?\s+(\d{4})(?!\d)"#)
    private static let iso = try! NSRegularExpression(
        pattern: #"(?<!\d)(\d{4})-(\d{2})-(\d{2})(?!\d)"#)
}
