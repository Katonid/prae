import Foundation

/// Ein Konto, wie es im iCloud-Schlüsselbund liegt. Gelöschte bleiben als
/// Vermerk stehen: Fehlt ein Eintrag nur (Schlüsselbund abgeschaltet, noch
/// nicht übertragen), darf das auf keinem Gerät ein Konto löschen.
struct GeteiltesKonto: Codable, Equatable, Sendable {
    var konto: Konto
    var passwort: String
    var geaendert: Date
    var geloescht = false
}

/// Was nach einem Blick in den iCloud-Schlüsselbund zu tun ist.
struct Kontenabgleich: Equatable {
    var uebernehmen: [GeteiltesKonto] = []
    var entfernen: [String] = []
    var hochladen: [String] = []
    /// Dasselbe Postfach, auf zwei Geräten getrennt angelegt: dieses weicht.
    var ersetzt: [String] = []

    init(hier: [Konto], zeiten: [String: Date], dort: [GeteiltesKonto]) {
        func adresse(_ k: Konto) -> String { k.adresse.lowercased() }
        let bekannt = Dictionary(dort.map { ($0.konto.id, $0) }) { $0.geaendert > $1.geaendert ? $0 : $1 }
        // Je Adresse gewinnt überall dieselbe, nämlich die kleinste Kennung.
        var sieger: [String: String] = [:]
        for g in bekannt.values where !g.geloescht { sieger[adresse(g.konto)] = min(sieger[adresse(g.konto)] ?? g.konto.id, g.konto.id) }
        for k in hier where bekannt[k.id]?.geloescht != true { sieger[adresse(k)] = min(sieger[adresse(k)] ?? k.id, k.id) }

        for k in hier {
            let zeit = zeiten[k.id] ?? .distantPast
            if let g = bekannt[k.id] {
                if g.geloescht, g.geaendert >= zeit { entfernen.append(k.id); continue }
                if !g.geloescht, sieger[adresse(k)] != k.id { ersetzt.append(k.id); continue }
                if g.geaendert > zeit { uebernehmen.append(g) } else if g.geaendert < zeit { hochladen.append(k.id) }
            } else if sieger[adresse(k)] != k.id { ersetzt.append(k.id) } else { hochladen.append(k.id) }
        }
        let vorhanden = Set(hier.map(\.id))
        for g in bekannt.values.sorted(by: { $0.konto.id < $1.konto.id }) where !g.geloescht && !vorhanden.contains(g.konto.id) && sieger[adresse(g.konto)] == g.konto.id {
            uebernehmen.append(g)
        }
    }
}
