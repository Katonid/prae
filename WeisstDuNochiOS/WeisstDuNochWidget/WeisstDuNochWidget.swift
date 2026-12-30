import ImageIO
import SwiftUI
import WidgetKit

struct Eintrag: TimelineEntry {
    var date: Date
    var titel: String
    var zeile: String
    var bild: UIImage?
}

struct Anbieter: TimelineProvider {
    static let platzhalter = Eintrag(date: .now, titel: "Weißt du noch?", zeile: "Dein Foto des Tages")

    func placeholder(in context: Context) -> Eintrag { Self.platzhalter }

    func getSnapshot(in context: Context, completion: @escaping (Eintrag) -> Void) {
        lade(context, fertig: completion)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<Eintrag>) -> Void) {
        lade(context) { eintrag in
            // Zur nächsten vollen Stunde: nächstes Bild, und nach Mitternacht der neue Tag.
            let naechste = Calendar.current.nextDate(after: .now, matching: DateComponents(minute: 0, second: 5),
                                                     matchingPolicy: .nextTime) ?? .now.addingTimeInterval(3600)
            completion(Timeline(entries: [eintrag], policy: .after(naechste)))
        }
    }

    private func lade(_ context: Context, fertig: @escaping (Eintrag) -> Void) {
        let kante = min(1000, max(context.displaySize.width, context.displaySize.height) * 2.5)
        Task {
            guard Einstellungen.rolle == .empfangen else {
                return fertig(Eintrag(date: .now, titel: "Weißt du noch?", zeile: Einstellungen.rolle == nil
                    ? "Tippe zuerst auf deine Einladung" : "Dieses Widget ist für die Empfänger"))
            }
            // Bei zähem Netz lieber zeigen, was schon da ist, als gar nichts.
            await withTaskGroup(of: Void.self) { gruppe in
                gruppe.addTask { try? await Abholer.empfang()?.hole(nurHeute: true) }
                gruppe.addTask { try? await Task.sleep(for: .seconds(15)) }
                await gruppe.next()
                gruppe.cancelAll()
            }
            let ablage = Ablage("Empfang"), jetzt = Date.now
            let alle = (ablage.blatt(Kalendertag(jetzt))?.gruppen ?? [])
                .flatMap { g in g.aufnahmen.map { (g.ueberschrift, $0) } }
                .filter { FileManager.default.fileExists(atPath: ablage.bild($0.1.id).path) }
            guard !alle.isEmpty else {
                return fertig(Eintrag(date: jetzt, titel: "Weißt du noch?", zeile: "Antippen für die Erinnerung von heute"))
            }
            let (titel, a) = alle[Calendar.current.component(.hour, from: jetzt) % alle.count]
            fertig(Eintrag(date: jetzt, titel: titel, zeile: a.tag.text("d. MMMM yyyy"),
                           bild: Self.verkleinert(ablage.bild(a.id), kante: kante)))
        }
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
        StaticConfiguration(kind: "FotoDesTages", provider: Anbieter()) { WidgetAnsicht(eintrag: $0) }
            .configurationDisplayName("Foto des Tages")
            .description("Eine Erinnerung vom selben Tag früherer Jahre, jede Stunde eine andere.")
            .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}
