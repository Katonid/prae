import Foundation
import Photos
import WidgetKit

/// Der eigene Rückblick des Verteilers. Er kommt geradewegs aus der Mediathek:
/// Nichts wird hochgeladen, und er belegt keinen iCloud-Speicher.
enum Eigen {
    static let id = "eigen"
    static let name = "Mein Rückblick"
    /// So viele Tage im Voraus liegen Bilder für das Widget bereit; es kommt selbst nicht an die Mediathek.
    static let vorrat = 14

    static var person: Person? {
        get { Einstellungen.ablage.data(forKey: "eigen").flatMap { try? JSONDecoder().decode(Person.self, from: $0) } }
        set { Einstellungen.ablage.set(newValue.flatMap { try? JSONEncoder().encode($0) }, forKey: "eigen") }
    }

    // Örtliche Kennungen enthalten Schrägstriche und taugen so nicht als Dateiname.
    static func kurz(_ ortlich: String) -> String { ortlich.replacingOccurrences(of: "/", with: "_") }
    static func ortlich(_ kurz: String) -> String { kurz.replacingOccurrences(of: "_", with: "/") }

    static func fuelleWidget(album: String) async {
        let ablage = Ablage(Abholer.widgetOrdner + id), heute = Kalendertag(.now)
        let quelle = Mediathekquelle(album: album, kante: 1000)
        let tage = (0..<vorrat).map { heute.verschoben(um: $0) }
        guard let blaetter = try? await quelle.hole(tage.map(Namen.tag)) else { return }
        var bleibt = Set(tage.map(Namen.tag))
        for t in tage {
            ablage.schreibe(blaetter[Namen.tag(t)]?.daten, Namen.tag(t))
            // Je Stunde ein Bild: Mehr als 24 am Tag bekommt niemand zu sehen.
            for a in (ablage.blatt(t)?.gruppen ?? []).flatMap(\.aufnahmen).prefix(24) {
                guard bleibt.insert(Namen.foto(a.id)).inserted, !FileManager.default.fileExists(atPath: ablage.bild(a.id).path) else { continue }
                if let f = try? await quelle.hole([Namen.foto(a.id)], ohneFilm: true)[Namen.foto(a.id)] { ablage.uebernimm(a.id, f) }
            }
        }
        for u in (try? FileManager.default.contentsOfDirectory(at: ablage.ordner, includingPropertiesForKeys: nil)) ?? []
        where !bleibt.contains(u.deletingPathExtension().lastPathComponent) { try? FileManager.default.removeItem(at: u) }
        WidgetCenter.shared.reloadAllTimelines()
    }
}

/// Liefert dieselben Tagesblätter und Fotos wie die iCloud, nur aus dem Album auf diesem Gerät.
final class Mediathekquelle: Quelle {
    let album: String
    let kante: CGFloat
    private let ordner = URL.temporaryDirectory.appending(path: "eigen-" + UUID().uuidString)

    init(album: String, kante: CGFloat = 2600) {
        self.album = album
        self.kante = kante
    }
    deinit { try? FileManager.default.removeItem(at: ordner) }

    func uhr() async throws -> Date { .now }

    func hole(_ namen: [String], ohneFilm: Bool) async throws -> [String: Fund] {
        var aus: [String: Fund] = [:]
        let tage = namen.compactMap(Namen.tag(aus:))
        if !tage.isEmpty {
            guard let a = Mediathek.album(album) else { throw Mediathek.Packfehler.nichtLadbar }
            let alle = Mediathek.aufnahmen(in: a)
            for t in tage {
                var b = Plan.blatt(fuer: t, aus: alle)
                for i in b.aufnahmen.indices { b.aufnahmen[i].id = Eigen.kurz(b.aufnahmen[i].id) }
                aus[Namen.tag(t)] = Fund(daten: try JSONEncoder().encode(b))
            }
        }
        for name in namen where name.hasPrefix("foto-") {
            let ziel = ordner.appending(path: name)
            try? FileManager.default.removeItem(at: ordner)      // das vorige ist schon übernommen
            try FileManager.default.createDirectory(at: ziel, withIntermediateDirectories: true)
            if let p = try? await Mediathek.packe(Eigen.ortlich(String(name.dropFirst(5))), film: !ohneFilm, kante: kante, in: ziel) {
                aus[name] = Fund(daten: Data(), bild: p.bild, film: p.film)
            }
        }
        return aus
    }
}
