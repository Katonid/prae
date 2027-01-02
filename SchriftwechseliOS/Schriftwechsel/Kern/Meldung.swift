import Foundation

/// Regel, wann eine neue Mail eines Verlaufs gemeldet wird.
struct Meldung: Codable, Identifiable, Hashable, Sendable {
    var id = UUID().uuidString
    var adressen: Set<String>
    /// Ältere Mails (neu eingerichtetes Konto) werden nicht gemeldet.
    var seit = Date()
    /// Nur, was zu `threads` oder `worte` passt; sonst alles.
    var nurThemen = false
    var threads: Set<String> = []
    /// Durch Kommas getrennt.
    var worte = ""
    var ohne = ""
    var geaendert = Date()
    /// Abgeschaltet bleibt als Vermerk, sonst brächte es ein anderes Gerät zurück.
    var geloescht = false

    /// Ältere Mails meldet niemand mehr, auch nicht ein Gerät, das lange aus war.
    static let hoechstalter: TimeInterval = 10 * 86_400

    static func liste(_ s: String) -> [String] {
        s.components(separatedBy: CharacterSet(charactersIn: ",;\n")).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }
}

extension Meldung {
    /// Fassung 1.0.7 kannte `geaendert` und `geloescht` noch nicht.
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        self.init(adressen: try c.decode(Set<String>.self, forKey: .adressen))
        id = try c.decode(String.self, forKey: .id)
        seit = try c.decode(Date.self, forKey: .seit)
        nurThemen = try c.decode(Bool.self, forKey: .nurThemen)
        threads = try c.decode(Set<String>.self, forKey: .threads)
        worte = try c.decode(String.self, forKey: .worte)
        ohne = try c.decode(String.self, forKey: .ohne)
        geaendert = try c.decodeIfPresent(Date.self, forKey: .geaendert) ?? seit
        geloescht = try c.decodeIfPresent(Bool.self, forKey: .geloescht) ?? false
    }

    /// Je Regel gilt die jüngste Änderung, je Person die jüngste Regel: Zwei
    /// Geräte können dieselbe Person unabhängig voneinander eingestellt haben.
    static func vereint(_ hier: [Meldung], _ dort: [Meldung]) -> [Meldung] {
        var je: [String: Meldung] = [:]
        for m in hier + dort where je[m.id].map({ $0.geaendert < m.geaendert }) ?? true { je[m.id] = m }
        var belegt = Set<String>()
        return je.values.sorted { $0.geaendert == $1.geaendert ? $0.id < $1.id : $0.geaendert > $1.geaendert }.map { m in
            var m = m
            if m.geloescht { return m }
            if !belegt.isDisjoint(with: m.adressen) { m.geloescht = true; m.geaendert += 0.001 } else { belegt.formUnion(m.adressen) }
            return m
        }
    }
}

/// Entscheidet für eine Mail. Zu einem Thread gehört sie, wenn sie auf eine
/// seiner Mails antwortet oder denselben Betreff hat.
struct Meldefilter: Sendable {
    private let alles: Bool
    private let kennungen: Set<String>, gespraeche: Set<String>
    private let worte: [String], ohne: [String]

    init(_ m: Meldung, themen: [Thema], speicher: Postspeicher) throws {
        let gewaehlt = themen.filter { !$0.geloescht && m.threads.contains($0.id) }
        kennungen = gewaehlt.reduce(into: []) { $0.formUnion($1.kennungen) }
        gespraeche = try speicher.gespraeche(kennungen)
        worte = Meldung.liste(m.worte); ohne = Meldung.liste(m.ohne)
        // Sind alle Threads inzwischen aufgelöst, lieber alles melden als
        // stillschweigend nie mehr etwas.
        alles = !m.nurThemen || (gewaehlt.isEmpty && worte.isEmpty)
    }

    func passt(_ m: Mailzeile) -> Bool {
        // Ohne Zitat: Darin stünden die Stichwörter der vorigen Mails.
        let text = m.betreff + "\n" + Zitat.trennen(m.text ?? "", betreff: m.betreff).neu
        func enthaelt(_ l: [String]) -> Bool { l.contains { text.localizedStandardContains($0) } }
        if enthaelt(ohne) { return false }
        return alles || kennungen.contains(m.kennung) || gespraeche.contains(m.gespraech) || enthaelt(worte)
            || m.bezuege.matches(of: #/<[^<>\s]+>/#).contains { kennungen.contains(String($0.output)) }
    }
}

extension Postspeicher {
    func mail(kennung: String) throws -> Mailzeile? {
        var m: Mailzeile?
        try leser.jede("SELECT \(Self.spalten) FROM mail m JOIN ordner o ON o.id=m.ordner WHERE m.kennung=? AND o.art<>'papierkorb' LIMIT 1", [kennung]) { m = Self.mailzeile($0) }
        return m
    }

    /// Betreffe dieser Mails ohne Re:/AW:. Ein leerer verbindet nichts.
    func gespraeche(_ kennungen: Set<String>) throws -> Set<String> {
        var aus = Set<String>()
        for k in kennungen { if let b = try leser.text("SELECT betreff FROM mail WHERE kennung=? LIMIT 1", k) { aus.insert(Mailzeile.kern(b).lowercased()) } }
        aus.remove("")
        return aus
    }

    /// Erhaltene Mails, über die noch nicht entschieden ist, älteste zuerst.
    func ungemeldete(_ adressen: [String], seit: Date) throws -> [Mailzeile] {
        guard !adressen.isEmpty else { return [] }
        var aus: [Mailzeile] = []
        try leser.jede("""
        SELECT \(Self.spalten) FROM mail m JOIN ordner o ON o.id=m.ordner
        WHERE m.von IN (\(Array(repeating: "?", count: adressen.count).joined(separator: ","))) AND m.von_mir=0 AND m.datum>=? AND o.art<>'papierkorb'
          AND m.kennung NOT IN (SELECT kennung FROM gemeldet) GROUP BY m.kennung ORDER BY m.datum
        """, adressen + [seit.timeIntervalSince1970]) { aus.append(Self.mailzeile($0)) }
        return aus
    }
}
