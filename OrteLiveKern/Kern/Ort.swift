import Observation
import SwiftUI

/// Alles, worin sich die Orte unterscheiden. Die Orte stehen in `Orte/`; jede App
/// nennt in `extension Ort { static let alle = […] }`, welche sie zeigt.
struct Ort: Identifiable {
    /// Auch der Name der beigelegten Liste: `<id>.js.txt`.
    let id: String
    /// Erscheint als „<name> live“, über 18 Zeichen auf dem iPhone ohne „live“.
    let name: String
    /// Kameraliste auf GitHub Pages.
    let liste: URL
    let akzent: Color
    /// Schrift auf der Akzentfarbe.
    let aufAkzent: Color
    /// Dunkelster Ton, auch Grund der Kacheln.
    let grund: Color
    /// Verlauf des Himmels von oben, endet auf `grund`.
    let himmel: [Color]
    /// Malt die Silhouette in die untere Hälfte des Fensters.
    let silhouette: (inout GraphicsContext, CGSize) -> Void
    /// Bewegter Vordergrund darüber, mit der Zeit in Sekunden; etwa Wellen.
    var bewegt: ((inout GraphicsContext, CGSize, TimeInterval) -> Void)?
    /// Nur bei Orten mit anderer Uhrzeit; dann steht die Ortszeit im Kopf.
    var zeitzone: TimeZone?
    /// Auch „Städte“ ist so eine Gruppe. Orte mit gleichem `land` teilen sich einen Knopf und haben darunter eine eigene Reihe.
    var land: String?

    static let kennung = Bundle.main.bundleIdentifier ?? "ortelive"
    static let appName = Bundle.main.infoDictionary?["CFBundleDisplayName"] as? String ?? "Webcams"
    /// Ein Eintrag der oberen Reihe: ein einzelner Ort oder ein Land mit mehreren.
    struct Gruppe: Identifiable {
        let name: String
        var orte: [Ort]
        var id: String { orte.count > 1 ? name : orte[0].id }
    }
    static let gruppen: [Gruppe] = alle.reduce(into: []) { g, ort in
        if let land = ort.land, let i = g.firstIndex(where: { $0.name == land }) { g[i].orte.append(ort) } else {
            g.append(Gruppe(name: ort.land ?? ort.name, orte: [ort]))
        }
    }
    /// Der gerade gewählte Ort. Ansichten, die ihn lesen, zeichnen sich beim Wechsel neu.
    static var hier: Ort { Ortswahl.gemeinsam.ort }
}

/// Merkt sich den gewählten Ort über das Ende der App hinaus.
@Observable
final class Ortswahl {
    static let gemeinsam = Ortswahl()
    private static let schluessel = "ort"
    private(set) var ort: Ort

    private init() {
        let zuletzt = UserDefaults.standard.string(forKey: Self.schluessel)
        ort = Ort.alle.first { $0.id == zuletzt } ?? Ort.alle[0]
    }

    func waehle(_ neu: Ort) {
        UserDefaults.standard.set(neu.id, forKey: Self.schluessel)
        if let land = neu.land { UserDefaults.standard.set(neu.id, forKey: "ort.\(land)") }
        if neu.id != ort.id { ort = neu }
    }

    /// Ein Land öffnet den dort zuletzt gewählten Ort.
    func waehle(_ gruppe: Ort.Gruppe) {
        guard !gruppe.orte.contains(where: { $0.id == ort.id }) else { return }
        let zuletzt = UserDefaults.standard.string(forKey: "ort.\(gruppe.name)")
        waehle(gruppe.orte.first { $0.id == zuletzt } ?? gruppe.orte[0])
    }
}

extension Color {
    static var nacht: Color { Ort.hier.grund }
    static var akzent: Color { Ort.hier.akzent }
}
