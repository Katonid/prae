import SwiftUI

// Farbwelt der Objektivuhr (App-Symbol): Nachtviolett, Glasblau, Rosa. Kein Orange, kein Petrol.
extension Color {
    static let grund = Color(red: 0.047, green: 0.031, blue: 0.141)
    static let flaeche = Color(red: 0.129, green: 0.102, blue: 0.302)
    static let leise = Color(red: 0.812, green: 0.784, blue: 0.933)
    static let violett = Color(red: 0.482, green: 0.361, blue: 1)
    static let glasblau = Color(red: 0.435, green: 0.863, blue: 1)
    static let rosa = Color(red: 1, green: 0.541, blue: 0.847)
}

extension ShapeStyle where Self == LinearGradient {
    static var schimmer: LinearGradient {
        LinearGradient(colors: [.glasblau, .rosa], startPoint: .leading, endPoint: .trailing)
    }
}

struct Hauptknopf: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.headline, design: .rounded))
            .foregroundStyle(.white)
            .padding(.horizontal, 26).padding(.vertical, 14)
            .background(LinearGradient(colors: [.violett, Color(red: 0.75, green: 0.36, blue: 0.85)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing), in: Capsule())
            .shadow(color: .violett.opacity(0.5), radius: 14, y: 6)
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
    }
}

/// Der Hintergrund leuchtet in den Farben des Bildes. Gezeichnet wird eine winzige
/// Fassung, nie das große Bild selbst, sonst ruckeln ältere iPhones.
struct Licht: View {
    let bild: UIImage?
    /// Das neue Bild blendet sich ÜBER das alte. Blendete das alte zugleich aus, würde es dazwischen dunkel.
    @State private var schichten: [UIImage] = []

    private struct Schicht: View {
        let bild: UIImage
        @State private var da = false
        var body: some View {
            Color.clear
                .overlay { Image(uiImage: bild).resizable().scaledToFill() }
                .blur(radius: 60, opaque: true)
                .saturation(1.4)
                .opacity(da ? 1 : 0)
                .onAppear { withAnimation(.easeInOut(duration: 1.2)) { da = true } }
        }
    }

    var body: some View {
        ZStack {
            Color.grund
            ZStack { ForEach(schichten, id: \.self) { Schicht(bild: $0) } }
                .compositingGroup()
                .opacity(0.55)
            LinearGradient(colors: [.grund.opacity(0.35), .grund.opacity(0.75)], startPoint: .top, endPoint: .bottom)
        }
        .task(id: bild) {
            guard let bild else { schichten = []; return }
            // Zurückgeblättert, bevor aufgeräumt war: Das Bild kommt wieder nach oben.
            schichten = (schichten.filter { $0 !== bild } + [bild]).suffix(4)
            try? await Task.sleep(for: .seconds(1.4))
            if !Task.isCancelled { schichten = [bild] }     // Verdecktes weg
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    static func winzig(_ bild: UIImage) -> UIImage {
        let f = UIGraphicsImageRendererFormat()
        f.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: 32, height: 32), format: f).image { _ in
            bild.draw(in: CGRect(x: 0, y: 0, width: 32, height: 32))
        }
    }
}

/// Sechseckige Öffnung wie die Lamellen eines Objektivs; dreht sich beim Aufgehen.
struct Blende: Shape {
    var offen: Double
    var animatableData: Double { get { offen } set { offen = newValue } }

    func path(in r: CGRect) -> Path {
        // Erst wenn der Innenkreis des Sechsecks die Ecken erreicht, ist alles zu sehen.
        let radius = hypot(r.width, r.height) / 2 / cos(.pi / 6) * offen
        return Path { p in
            for i in 0..<6 {
                let w = Double(i) * .pi / 3 + (1 - offen) * 1.6
                let punkt = CGPoint(x: r.midX + radius * cos(w), y: r.midY + radius * sin(w))
                if i == 0 { p.move(to: punkt) } else { p.addLine(to: punkt) }
            }
            p.closeSubpath()
        }
    }
}

/// Zählt beim Animieren durch alle Jahre.
struct Jahreszahl: View, Animatable {
    var wert: Double
    var animatableData: Double { get { wert } set { wert = newValue } }
    var body: some View {
        Text(verbatim: String(Int(wert.rounded())))
            .font(.system(size: 92, weight: .heavy, design: .rounded))
            .monospacedDigit()
            .minimumScaleFactor(0.5).lineLimit(1)
    }
}

struct Notiz: View {
    let text: String
    var mittig = false
    var body: some View {
        Text(text)
            .font(.custom("BradleyHandITCTT-Bold", size: 23, relativeTo: .title3))
            .foregroundStyle(.white)
            .multilineTextAlignment(mittig ? .center : .leading)
            .frame(maxWidth: .infinity, alignment: mittig ? .center : .leading)
            .fixedSize(horizontal: false, vertical: true)
    }
}
