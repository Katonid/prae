import AppIntents
import ImageIO
import SwiftUI
import WidgetKit

@main
struct WebcamWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "webcam", intent: WebcamWahl.self, provider: Lieferant()) { Ansicht(stand: $0) }
            .configurationDisplayName("Webcam")
            .description("Ein aktuelles Foto aus deinen Orten. Antippen öffnet die Kamera.")
            .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .systemExtraLarge])
            .contentMarginsDisabled()
    }
}

struct Stand: TimelineEntry {
    let date: Date
    let ort: Ort
    var kamera: Kamera?
    var bild: CGImage?
    var aufnahme: Date?
}

struct Lieferant: AppIntentTimelineProvider {
    private static let zuletzt = "zuletzt"
    /// Ältere Fotos sind stehengeblieben; beim Abwechseln kommt dann eine andere Kamera dran.
    private static let hoechstalter: TimeInterval = 3 * 3600

    func placeholder(in context: Context) -> Stand { Stand(date: .now, ort: Ort.alle[0]) }

    func snapshot(for wahl: WebcamWahl, in context: Context) async -> Stand { await hole(wahl, context) }

    func timeline(for wahl: WebcamWahl, in context: Context) async -> Timeline<Stand> {
        let stand = await hole(wahl, context)
        // Öfter lässt das System kaum zu: Es teilt jedem Widget nur einige Dutzend Abrufe am Tag zu.
        return Timeline(entries: [stand], policy: .after(.now + (stand.bild == nil ? 10 : 25) * 60))
    }

    private func hole(_ wahl: WebcamWahl, _ context: Context) async -> Stand {
        let gewaehlt = Ort.alle.first { $0.id == wahl.ort?.id }
        // Eine Kamera von einem anderen Ort ist ein Rest der vorigen Einstellung.
        if let id = wahl.kamera?.id, let fest = Vorrat.suche(id), fest.ort.id == gewaehlt?.id {
            let liste = await liste(fest.ort)
            let kamera = liste.first { $0.id == fest.kamera.id } ?? fest.kamera
            let foto = await foto(kamera, context)
            return Stand(date: .now, ort: fest.ort, kamera: kamera, bild: foto?.bild, aufnahme: foto?.aufnahme)
        }
        let ort = gewaehlt ?? Ort.alle.filter { !Vorrat.fotos($0).isEmpty }.randomElement() ?? Ort.alle[0]
        let vorher = UserDefaults.standard.string(forKey: Self.zuletzt)
        let kameras = await liste(ort).filter { $0.id != vorher }.shuffled()
        // Das System gibt einem Widget nur wenig Zeit, deshalb höchstens drei Versuche.
        for k in kameras.prefix(3) {
            guard let foto = await foto(k, context) else { continue }
            if let t = foto.aufnahme, Date.now.timeIntervalSince(t) > Self.hoechstalter { continue }
            UserDefaults.standard.set(k.id, forKey: Self.zuletzt)
            return Stand(date: .now, ort: ort, kamera: k, bild: foto.bild, aufnahme: foto.aufnahme)
        }
        return Stand(date: .now, ort: ort)
    }

    /// Die frische Liste aus dem Netz, sonst die beigelegte.
    private func liste(_ ort: Ort) async -> [Kamera] {
        if let neu = await Kameraliste.ausDemNetz(ort) { return Vorrat.fotos(neu) }
        return Vorrat.fotos(ort)
    }

    private func foto(_ kamera: Kamera, _ context: Context) async -> (bild: CGImage, aufnahme: Date?)? {
        let g = context.displaySize, ziel = CGSize(width: g.width * 2, height: g.height * 2)
        guard let adresse = try? await Bildsuche.adresse(kamera, klein: max(g.width, g.height) < 250),
              let roh = try? await Bildholer.hole(adresse, breite: 48),
              let bild = Self.zugeschnitten(roh.daten, ziel) else { return nil }
        return (bild, roh.aufnahme)
    }

    /// Auf die Größe des Widgets gebracht: Ein Widget hat wenig Speicher, und zu große
    /// Bilder zeigt das System gar nicht an.
    static func zugeschnitten(_ daten: Data, _ ziel: CGSize) -> CGImage? {
        guard let quelle = CGImageSourceCreateWithData(daten as CFData, nil),
              let info = CGImageSourceCopyPropertiesAtIndex(quelle, 0, nil) as? [CFString: Any],
              let b = info[kCGImagePropertyPixelWidth] as? CGFloat, let h = info[kCGImagePropertyPixelHeight] as? CGFloat,
              b > 0, h > 0, ziel.width > 0, ziel.height > 0 else { return nil }
        let faktor = min(1, max(ziel.width / b, ziel.height / h))
        guard let klein = CGImageSourceCreateThumbnailAtIndex(quelle, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: (max(b, h) * faktor).rounded(.up),
        ] as CFDictionary) else { return nil }
        let w = CGFloat(klein.width), k = CGFloat(klein.height)
        let passt = min(w / ziel.width, k / ziel.height)
        let teil = CGSize(width: ziel.width * passt, height: ziel.height * passt)
        let ausschnitt = CGRect(x: (w - teil.width) / 2, y: (k - teil.height) / 2, width: teil.width, height: teil.height).integral
        guard let stueck = klein.cropping(to: ausschnitt),
              let flaeche = CGContext(data: nil, width: stueck.width, height: stueck.height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        // Neu gemalt, sonst hinge am Ausschnitt noch das ganze Bild.
        flaeche.draw(stueck, in: CGRect(x: 0, y: 0, width: stueck.width, height: stueck.height))
        return flaeche.makeImage()
    }
}

struct Ansicht: View {
    let stand: Stand
    @Environment(\.widgetFamily) private var groesse

    private var klein: Bool { groesse == .systemSmall }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !klein {
                Button(intent: NaechstesBild()) {
                    Image(systemName: "arrow.clockwise").font(.footnote.weight(.semibold))
                        .frame(width: 30, height: 30)
                        .background(.black.opacity(0.35), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Nächstes Bild")
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(10)
            }
            Spacer(minLength: 0)
            // Verblasst nach dem Knopfdruck, bis das neue Bild da ist.
            schild.invalidatableContent()
        }
        .foregroundStyle(.white)
        .containerBackground(for: .widget) { grund }
        .widgetURL(stand.kamera.map { Verweis.adresse(stand.ort, $0) })
    }

    private var schild: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(stand.kamera?.ort ?? stand.ort.name)
                .font(klein ? .subheadline.weight(.semibold) : .headline).lineLimit(klein ? 2 : 1)
            if stand.bild == nil {
                Text("Gerade kein Bild").font(.caption)
            } else {
                HStack(alignment: .firstTextBaseline) {
                    if !klein, let k = stand.kamera { Text(k.blick).lineLimit(1) }
                    if !klein { Spacer(minLength: 8) }
                    if let t = stand.aufnahme { Text("\(t.formatted(date: .omitted, time: .shortened)) Uhr").fixedSize() }
                }
                .font(.caption).opacity(0.9)
            }
        }
        .shadow(color: .black.opacity(0.7), radius: 3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.bottom, 12)
        .padding(.top, 30)
        .background(LinearGradient(colors: [.clear, .black.opacity(0.7)], startPoint: .top, endPoint: .bottom))
    }

    @ViewBuilder private var grund: some View {
        if let bild = stand.bild {
            Image(decorative: bild, scale: 2).resizable().widgetAccentedRenderingMode(.fullColor).scaledToFill()
        } else {
            LinearGradient(colors: stand.ort.himmel + [stand.ort.grund], startPoint: .top, endPoint: .bottom)
                .overlay { Canvas { c, g in stand.ort.silhouette(&c, g) } }
        }
    }
}
