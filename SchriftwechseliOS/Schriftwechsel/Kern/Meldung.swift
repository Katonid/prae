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

    static func liste(_ s: String) -> [String] {
        s.components(separatedBy: CharacterSet(charactersIn: ",;\n")).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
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
