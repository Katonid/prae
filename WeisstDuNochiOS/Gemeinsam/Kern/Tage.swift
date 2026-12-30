// Welche Aufnahmen gehören zu welchem Tag? Reine Rechnung, ohne Fotos und Oberfläche.
import Foundation

struct Kalendertag: Hashable, Sendable, Codable {
    var jahr: Int, monat: Int, tag: Int

    init(_ jahr: Int, _ monat: Int, _ tag: Int) {
        (self.jahr, self.monat, self.tag) = (jahr, monat, tag)
    }

    init(_ datum: Date, zone: TimeZone = .current) {
        var k = Calendar(identifier: .gregorian)
        k.timeZone = zone
        let t = k.dateComponents([.year, .month, .day], from: datum)
        self.init(t.year!, t.month!, t.day!)
    }

    /// Als „2026-12-30", so auch in den Datensatznamen.
    var kennung: String { String(format: "%04d-%02d-%02d", jahr, monat, tag) }

    init?(kennung: String) {
        let t = kennung.split(separator: "-").compactMap { Int($0) }
        guard t.count == 3 else { return nil }
        self.init(t[0], t[1], t[2])
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        guard let t = Kalendertag(kennung: try c.decode(String.self)) else {
            throw DecodingError.dataCorruptedError(in: c, debugDescription: "Kein Kalendertag")
        }
        self = t
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(kennung)
    }

    /// Fortlaufende Tagesnummer (0 = 1.1.1970). Reine Kalenderrechnung, damit keine
    /// Sommerzeit einen Tag verschiebt.
    var nr: Int {
        let j = monat <= 2 ? jahr - 1 : jahr
        let aera = (j >= 0 ? j : j - 399) / 400
        let jahrDerAera = j - aera * 400
        let tagDesJahres = (153 * (monat + (monat > 2 ? -3 : 9)) + 2) / 5 + tag - 1
        return aera * 146_097 + jahrDerAera * 365 + jahrDerAera / 4 - jahrDerAera / 100 + tagDesJahres - 719_468
    }

    static func istSchaltjahr(_ j: Int) -> Bool { (j % 4 == 0 && j % 100 != 0) || j % 400 == 0 }

    /// Derselbe Tag in einem anderen Jahr; der 29. Februar rückt sonst auf den 28.
    func jahrestag(in jahr: Int) -> Kalendertag {
        let schalttag = monat == 2 && tag == 29 && !Self.istSchaltjahr(jahr)
        return Kalendertag(jahr, monat, schalttag ? 28 : tag)
    }

    func verschoben(um tage: Int) -> Kalendertag {
        Kalendertag(Date(timeIntervalSince1970: Double(nr + tage) * 86_400), zone: .gmt)
    }

    func text(_ muster: String) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "de_DE")
        f.timeZone = .gmt
        f.dateFormat = muster
        return f.string(from: Date(timeIntervalSince1970: Double(nr) * 86_400))
    }
}

