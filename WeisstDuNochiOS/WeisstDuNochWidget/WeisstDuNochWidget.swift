import AppIntents
import ImageIO
import SwiftUI
import WidgetKit

struct Eintrag: TimelineEntry {
    var date: Date
    var titel: String
    var zeile: String
    var bild: UIImage?
    /// Beim Verteiler: öffnet genau dieses Foto, dort steht auch, welches es ist.
    var ziel: URL?
}

/// Der eigene Rückblick des Verteilers; dieselbe Kennung wie `Eigen.id` in der App.
enum Eigenwidget { static let id = "eigen" }

/// Zur Auswahl beim Verteiler. Bei den Empfängern bleibt die Liste leer, dort gibt es nur die eigenen Fotos.
struct Empfaengerwahl: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Person"
    static let defaultQuery = Empfaengersuche()
    let id: String
    let name: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }

    static var alle: [Empfaengerwahl] {
        guard Einstellungen.rolle == .verteilen else { return [] }
        return Einstellungen.personen.map { Empfaengerwahl(id: $0.key, name: $0.value) }
            // Der eigene Rückblick zuletzt: Ein Widget ohne Wahl zeigt den ersten Eintrag und soll nicht umspringen.
            .sorted { ($0.id == Eigenwidget.id ? 1 : 0, $0.name, $0.id) < ($1.id == Eigenwidget.id ? 1 : 0, $1.name, $1.id) }
    }
}

struct Empfaengersuche: EntityQuery {
    func entities(for ids: [String]) async throws -> [Empfaengerwahl] { Empfaengerwahl.alle.filter { ids.contains($0.id) } }
    func suggestedEntities() async throws -> [Empfaengerwahl] { Empfaengerwahl.alle }
    func defaultResult() async -> Empfaengerwahl? { Empfaengerwahl.alle.first }
}

struct Widgetwahl: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Foto des Tages"
    static let description = IntentDescription("Wer Fotos verteilt, wählt hier, wessen Foto zu sehen ist.")
    @Parameter(title: "Person") var person: Empfaengerwahl?
}

struct Anbieter: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> Eintrag {
        Eintrag(date: .now, titel: "Weißt du noch?", zeile: "Dein Foto des Tages")
    }

    func snapshot(for wahl: Widgetwahl, in context: Context) async -> Eintrag { await lade(wahl, context) }

    func timeline(for wahl: Widgetwahl, in context: Context) async -> Timeline<Eintrag> {
        let eintrag = await lade(wahl, context)
        // Zur nächsten vollen Stunde: nächstes Bild, und nach Mitternacht der neue Tag.
        let naechste = Calendar.current.nextDate(after: .now, matching: DateComponents(minute: 0, second: 5),
                                                 matchingPolicy: .nextTime) ?? .now.addingTimeInterval(3600)
        return Timeline(entries: [eintrag], policy: .after(naechste))
    }

    private func lade(_ wahl: Widgetwahl, _ context: Context) async -> Eintrag {
        let kante = min(1000, max(context.displaySize.width, context.displaySize.height) * 2.5)
        let jetzt = Date.now
        let person: Empfaengerwahl?, ablage: Ablage
        switch Einstellungen.rolle {
        case nil: return Eintrag(date: jetzt, titel: "Weißt du noch?", zeile: "Tippe zuerst auf deine Einladung")
        case .empfangen: (person, ablage) = (nil, Ablage("Empfang"))
        case .verteilen:
            // Eine inzwischen entfernte Person zählt nicht mehr.
            let alle = Empfaengerwahl.alle
            guard let p = alle.first(where: { $0.id == wahl.person?.id }) ?? alle.first else {
                return Eintrag(date: jetzt, titel: "Weißt du noch?", zeile: "Lege in der App zuerst eine Person an")
            }
            (person, ablage) = (p, Ablage(Abholer.widgetOrdner + p.id))
        }
        // Bei zähem Netz lieber zeigen, was schon da ist, als gar nichts.
        await withTaskGroup(of: Void.self) { gruppe in
            gruppe.addTask {
                if person?.id == Eigenwidget.id { return }     // die App hat vorgesorgt
                if let person { try? await Abholer.widget(person.id).hole(nurHeute: true) }
                else { try? await Abholer.empfang()?.hole(nurHeute: true) }
            }
            gruppe.addTask { try? await Task.sleep(for: .seconds(15)) }
            await gruppe.next()
            gruppe.cancelAll()
        }
        let alle = (ablage.blatt(Kalendertag(jetzt))?.gruppen ?? [])
            .flatMap { g in g.aufnahmen.map { (g.ueberschrift, $0) } }
            .filter { FileManager.default.fileExists(atPath: ablage.bild($0.1.id).path) }
        guard !alle.isEmpty else {
            return Eintrag(date: jetzt, titel: person?.name ?? "Weißt du noch?",
                           zeile: person == nil ? "Antippen für die Erinnerung von heute" : person?.id == Eigenwidget.id
                               ? "Öffne die App einmal, dann kommen neue Fotos" : "Für heute ist noch nichts in der iCloud")
        }
        let (titel, a) = alle[Calendar.current.component(.hour, from: jetzt) % alle.count]
        let datum = a.tag.text("d. MMMM yyyy")
        return Eintrag(date: jetzt, titel: titel, zeile: person.map { "\($0.name) · \(datum)" } ?? datum,
                       bild: Self.verkleinert(ablage.bild(a.id), kante: kante),
                       ziel: person.flatMap { URL(string: "weisstdunoch://person/\($0.id)/\(a.id)") })
    }

    /// Klein gelesen: iOS bricht Widgets ab rund 30 MB Arbeitsspeicher ab.
    private static func verkleinert(_ datei: URL, kante: CGFloat) -> UIImage? {
        guard let q = CGImageSourceCreateWithURL(datei as CFURL, nil),
              let b = CGImageSourceCreateThumbnailAtIndex(q, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceCreateThumbnailWithTransform: true,
                  kCGImageSourceThumbnailMaxPixelSize: kante,
              ] as CFDictionary) else { return nil }
        return UIImage(cgImage: b)
    }
}

struct WidgetAnsicht: View {
    @Environment(\.widgetFamily) private var groesse
    let eintrag: Eintrag

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Spacer(minLength: 0)
            Text(eintrag.titel)
                .font(.system(size: groesse == .systemSmall ? 15 : 20, weight: .bold, design: .rounded))
                .lineLimit(2).minimumScaleFactor(0.7)
            Text(eintrag.zeile)
                .font(.system(size: groesse == .systemSmall ? 11 : 13, design: .rounded))
                .opacity(0.9)
        }
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(0.5), radius: 3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .widgetURL(eintrag.ziel)
        .containerBackground(for: .widget) {
            ZStack {
                LinearGradient(colors: [Color(red: 0.48, green: 0.36, blue: 0.88), Color(red: 0.11, green: 0.08, blue: 0.31)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                if let bild = eintrag.bild {
                    Color.clear.overlay {
                        Image(uiImage: bild).resizable().widgetAccentedRenderingMode(.fullColor).scaledToFill()
                    }
                    .clipped()
                    LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .center, endPoint: .bottom)
                }
            }
        }
    }
}

@main
struct WeisstDuNochWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "FotoDesTages", intent: Widgetwahl.self, provider: Anbieter()) { WidgetAnsicht(eintrag: $0) }
            .configurationDisplayName("Foto des Tages")
            .description("Eine Erinnerung vom selben Tag früherer Jahre, jede Stunde eine andere.")
            .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}
