import AppIntents

/// Was sich im Widget einstellen lässt. Livevideos gibt es in Widgets nicht, zur Wahl
/// stehen nur Fotokameras.
struct WebcamWahl: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Webcam"
    static let description = IntentDescription("Zeigt ein aktuelles Webcam-Foto.")

    @Parameter(title: "Ort") var ort: OrtWahl?
    @Parameter(title: "Kamera") var kamera: KameraWahl?
}

struct OrtWahl: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Ort"
    static let defaultQuery = Ortssuche()
    static let alle = OrtWahl(id: "alle", name: "Alle Orte")

    let id: String
    let name: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }

    struct Ortssuche: EntityQuery {
        /// Orte ohne ein einziges Foto (New York) fehlen.
        private var wahl: [OrtWahl] {
            [.alle] + Ort.alle.filter { !Vorrat.fotos($0).isEmpty }.map { OrtWahl(id: $0.id, name: $0.name) }
        }
        func entities(for ids: [String]) async throws -> [OrtWahl] {
            ids.compactMap { id in id == OrtWahl.alle.id ? .alle : Ort.alle.first { $0.id == id }.map { OrtWahl(id: $0.id, name: $0.name) } }
        }
        func suggestedEntities() async throws -> [OrtWahl] { wahl }
        func defaultResult() async -> OrtWahl? { .alle }
    }
}

struct KameraWahl: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Kamera"
    static let defaultQuery = Kamerasuche()
    static let wechselnd = KameraWahl(id: "wechselnd", name: "Abwechselnd", blick: "Immer wieder eine andere")

    /// `<Ort>/<Kamera>`, damit die Kamera ohne Durchsuchen aller Listen zu finden ist.
    let id: String
    let name: String
    let blick: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)", subtitle: "\(blick)") }

    init(id: String, name: String, blick: String) { (self.id, self.name, self.blick) = (id, name, blick) }
    init(_ k: Kamera, in ort: Ort) { self.init(id: "\(ort.id)/\(k.id)", name: k.ort, blick: k.blick) }

    struct Kamerasuche: EntityQuery {
        @IntentParameterDependency<WebcamWahl>(\.$ort) var wahl

        func entities(for ids: [String]) async throws -> [KameraWahl] {
            ids.compactMap { id in
                if id == KameraWahl.wechselnd.id { return .wechselnd }
                return Vorrat.suche(id).map { KameraWahl($0.kamera, in: $0.ort) }
            }
        }
        func suggestedEntities() async throws -> [KameraWahl] {
            guard let ort = Ort.alle.first(where: { $0.id == wahl?.ort.id }) else { return [.wechselnd] }
            return [.wechselnd] + Vorrat.fotos(ort).map { KameraWahl($0, in: ort) }
        }
        func defaultResult() async -> KameraWahl? { .wechselnd }
    }
}

/// Der Knopf im Widget. Nach jedem Druck holt das System von selbst ein neues Bild.
struct NaechstesBild: AppIntent {
    static let title: LocalizedStringResource = "Nächstes Bild"
    static let isDiscoverable = false
    func perform() async throws -> some IntentResult { .result() }
}

/// Fotokameras aus den Listen, die der App beiliegen.
enum Vorrat {
    static func fotos(_ ort: Ort) -> [Kamera] { fotos(Kameraliste.beigelegt(ort)) }
    static func fotos(_ liste: Kameraliste) -> [Kamera] { liste.kameras.filter { $0.istFoto && $0.stoerung == nil } }

    static func suche(_ id: String) -> (ort: Ort, kamera: Kamera)? {
        let teile = id.split(separator: "/").map(String.init)
        guard teile.count == 2, let ort = Ort.alle.first(where: { $0.id == teile[0] }),
              let k = fotos(ort).first(where: { $0.id == teile[1] }) else { return nil }
        return (ort, k)
    }
}
