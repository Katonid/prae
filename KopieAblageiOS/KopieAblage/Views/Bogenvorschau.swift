import SwiftUI

/// Das Druckblatt in der Vorschau, maßstabsgetreu. Die gescannte Seite
/// liegt darauf, wie sie gedruckt wird:
/// - Ziehen verschiebt sie (Mitte, Kanten und Druckrand rasten ein),
/// - zwei Finger ändern die Größe,
/// - Doppeltipp setzt sie mittig.
/// Was über das Blatt hinausragt, ist abgeschnitten — wie im Ausdruck.
struct Bogenvorschau: View {
    @Bindable var seite: Scanseite
    let bogen: Bogen

    @GestureState private var ziehen: CGSize = .zero
    @GestureState private var zoom: CGFloat = 1

    var body: some View {
        GeometryReader { geo in
            let k = massstab(in: geo.size)
            let blatt = CGSize(width: CGFloat(bogen.breite * k), height: CGFloat(bogen.hoehe * k))
            let live = liveLage(k)

            ZStack(alignment: .topLeading) {
                Rectangle().fill(.white)

                // Druckrand: Dort kommen die meisten Drucker nicht hin.
                Rectangle()
                    .strokeBorder(style: StrokeStyle(lineWidth: 0.7, dash: [4, 3]))
                    .foregroundStyle(Color.gray.opacity(0.45))
                    .frame(width: blatt.width - CGFloat(2 * Seitenlage.druckrand * k),
                           height: blatt.height - CGFloat(2 * Seitenlage.druckrand * k))
                    .offset(x: CGFloat(Seitenlage.druckrand * k), y: CGFloat(Seitenlage.druckrand * k))

                Image(uiImage: seite.anzeige)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: CGFloat(live.breite * k), height: CGFloat(live.hoehe * k))
                    .overlay(Rectangle().stroke(Color.accentColor.opacity(ziehen != .zero || zoom != 1 ? 0.8 : 0), lineWidth: 1.5))
                    .offset(x: CGFloat(live.x * k), y: CGFloat(live.y * k))

                if !seite.bereit {
                    Scanstrahl()
                        .frame(width: CGFloat(live.breite * k), height: CGFloat(live.hoehe * k))
                        .offset(x: CGFloat(live.x * k), y: CGFloat(live.y * k))
                        .transition(.opacity)
                    Label("Text wird gelesen, Größe geschätzt …", systemImage: "text.viewfinder")
                        .font(.caption.weight(.medium))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .glassEffect(.regular, in: Capsule())
                        .frame(width: blatt.width, height: blatt.height)
                        .transition(.opacity)
                }
            }
            .frame(width: blatt.width, height: blatt.height)
            .clipped()
            .contentShape(Rectangle())
            .shadow(color: .black.opacity(0.18), radius: 8, y: 3)
            .gesture(gesten(k).simultaneously(with: zoomGeste()))
            .onTapGesture(count: 2) {
                withAnimation(.snappy) {
                    seite.lage = Seitenlage.zentriert(breite: seite.lage.breite, hoehe: seite.lage.hoehe, auf: bogen)
                }
            }
            .position(x: geo.size.width / 2, y: geo.size.height / 2)
            .animation(.snappy, value: seite.lage)
            .animation(.easeInOut(duration: 0.4), value: seite.bereit)
        }
        .overlay(alignment: .bottom) { Masszeile(seite: seite, bogen: bogen, live: liveLage(nil)) }
        .background(Color(.systemGroupedBackground))
    }

    /// Bildschirmpunkte je Millimeter.
    private func massstab(in groesse: CGSize) -> Double {
        let platzB = Double(groesse.width) - 32
        let platzH = Double(groesse.height) - 70
        return max(0.1, min(platzB / bogen.breite, platzH / bogen.hoehe))
    }

    /// Lage während einer Geste. Ohne `k` nur der Zoom (für die Maßzeile).
    private func liveLage(_ k: Double?) -> Lage {
        var l = seite.lage
        if zoom != 1 { l = Seitenlage.skaliert(l, faktor: Double(zoom), auf: bogen) }
        if let k, ziehen != .zero {
            l = Seitenlage.verschoben(l, dx: Double(ziehen.width) / k, dy: Double(ziehen.height) / k, auf: bogen)
        }
        return l
    }

    private func gesten(_ k: Double) -> some Gesture {
        DragGesture(minimumDistance: 2)
            .updating($ziehen) { wert, zustand, _ in zustand = wert.translation }
            .onEnded { wert in
                let neu = Seitenlage.verschoben(seite.lage, dx: Double(wert.translation.width) / k,
                                                dy: Double(wert.translation.height) / k, auf: bogen)
                seite.lage = Seitenlage.eingerastet(neu, auf: bogen)
            }
    }

    private func zoomGeste() -> some Gesture {
        MagnifyGesture()
            .updating($zoom) { wert, zustand, _ in zustand = wert.magnification }
            .onEnded { wert in
                var neu = Seitenlage.skaliert(seite.lage, faktor: Double(wert.magnification), auf: bogen)
                // Nahe 100 % rastet die Originalgröße ein.
                if abs(neu.breite / seite.originalBreite - 1) < 0.03 {
                    neu = Seitenlage.mitBreite(neu, breite: seite.originalBreite, auf: bogen)
                }
                seite.lage = neu
            }
    }
}

/// Unter dem Blatt: Format, Größe, Maßstab — und eine Warnung, wenn der
/// Druckrand angeschnitten wird.
private struct Masszeile: View {
    let seite: Scanseite
    let bogen: Bogen
    let live: Lage

    var body: some View {
        let prozent = Seitenlage.prozent(live, originalBreite: seite.originalBreite)
        HStack(spacing: 10) {
            Text("\(Int(live.breite.rounded())) × \(Int(live.hoehe.rounded())) mm")
                .monospacedDigit()
            Text("\(prozent) %")
                .monospacedDigit()
                .fontWeight(.semibold)
                .foregroundStyle(prozent == 100 ? Color.green : Color.orange)
            if Seitenlage.angeschnitten(live, auf: bogen) {
                Label("Rand", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .help("Ein Teil liegt im Druckrand oder neben dem Blatt und wird nicht gedruckt.")
            }
        }
        .font(.caption)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(.regularMaterial, in: Capsule())
        .padding(.bottom, 8)
    }
}
