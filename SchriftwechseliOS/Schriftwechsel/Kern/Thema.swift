import Foundation

/// Ein von Hand zusammengestellter Thread. Hält die Mails über ihre Kennung
/// fest: Die bleibt gleich, auch wenn eine Mail den Ordner wechselt oder neu
/// vom Server kommt, und gilt auf jedem Gerät.
struct Thema: Codable, Identifiable, Hashable, Sendable {
    var id = UUID().uuidString
    var name: String
    var kennungen: Set<String>
    var geaendert = Date()
    /// Gelöschte bleiben als Vermerk, sonst brächte sie ein anderes Gerät zurück.
    var geloescht = false

    /// Je Thread gilt die jüngste Änderung, gleich von welchem Gerät.
    static func abgleich(hier: [Thema], dort: [Thema]) -> (uebernehmen: [Thema], hochladen: [Thema]) {
        let h = Dictionary(hier.map { ($0.id, $0) }) { $1 }, d = Dictionary(dort.map { ($0.id, $0) }) { $0.geaendert > $1.geaendert ? $0 : $1 }
        return (d.values.filter { $0.geaendert > h[$0.id]?.geaendert ?? .distantPast }, h.values.filter { $0.geaendert > d[$0.id]?.geaendert ?? .distantPast })
    }
}

extension Postspeicher {
    /// Auch die gelöschten (als Vermerk).
    func themen() throws -> [Thema] {
        var aus: [Thema] = []
        try leser.jede("SELECT daten FROM thema") { z in if let t = try? JSONDecoder().decode(Thema.self, from: Data(z.text(0).utf8)) { aus.append(t) } }
        return aus
    }
}
