import SwiftUI

/// Die Ecken einer Seite nachträglich setzen und das Blatt gerade ziehen
/// (1.0.20, Ansage des Nutzers: „nachträglich die Ecken eines Dokumentes
/// noch einmal gerade ziehen lassen — einen Scan im Nachhinein bearbeiten").
///
/// Beim Öffnen sucht Vision den Blattrand; findet es keinen, liegen die
/// Ecken auf den Ecken des Bildes. Jede Ecke lässt sich ziehen, beim Ziehen
/// zeigt eine Lupe die Stelle unter dem Finger.
struct EckenView: View {
    let bild: UIImage
    let fertig: (UIImage) -> Void
    let abbruch: () -> Void

    @State private var viereck = Viereck.voll
    @State private var erkannt: Bool?
    @State private var aktiv: Viereck.Ecke?
    @State private var startpunkt: CGPoint?
    @State private var rechnet = false

    private let griff: CGFloat = 44

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                GeometryReader { geo in
                    let rahmen = bildrahmen(in: geo.size)
                    ZStack(alignment: .topLeading) {
                        Image(uiImage: bild)
                            .resizable()
                            .frame(width: rahmen.width, height: rahmen.height)
                            .offset(x: rahmen.minX, y: rahmen.minY)
                        abdeckung(rahmen)
                        ForEach(Viereck.Ecke.allCases) { e in
                            eckgriff(e, rahmen: rahmen)
                        }
                        if let aktiv {
                            lupe(aktiv, rahmen: rahmen, flaeche: geo.size)
                        }
                    }
                }
                .padding(24)
                .background(Color.black)

                hinweis
                    .padding(.horizontal)
                    .padding(.vertical, 10)

                HStack(spacing: 12) {
                    Button {
                        Task { await erkennen() }
                    } label: {
                        Label("Automatisch", systemImage: "viewfinder")
                            .frame(maxWidth: .infinity)
                    }
                    Button {
                        withAnimation(.spring) { viereck = .voll }
                    } label: {
                        Label("Ganzes Bild", systemImage: "arrow.up.left.and.arrow.down.right")
                            .frame(maxWidth: .infinity)
                    }
                }
                .buttonStyle(.bordered)
                .padding(.horizontal)
                .padding(.bottom, 12)
            }
            .navigationTitle("Ecken setzen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { abbruch() } }
                ToolbarItem(placement: .confirmationAction) {
                    if rechnet {
                        ProgressView()
                    } else {
                        Button("Übernehmen") { uebernehmen() }
                            .fontWeight(.bold)
                            .disabled(!viereck.brauchbar)
                    }
                }
            }
        }
        .task { await erkennen() }
    }

    // MARK: Teile

    @ViewBuilder private var hinweis: some View {
        if !viereck.brauchbar {
            Label("Die Ecken überkreuzen sich — bitte eine Ecke zurückziehen.", systemImage: "exclamationmark.triangle.fill")
                .font(.footnote)
                .foregroundStyle(.orange)
        } else if erkannt == false {
            Text("Kein Blattrand gefunden. Ziehen Sie die vier Ecken an die Ecken des Blattes.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        } else if viereck.istVoll {
            Text("Die Ecken liegen auf dem Bildrand — die Seite bleibt, wie sie ist.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        } else {
            Text("Ziehen Sie die Ecken an die Ecken des Blattes. Alles außerhalb fällt weg, das Blatt wird gerade gezogen.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    /// Wo das Bild in der Fläche liegt (eingepasst, mittig).
    private func bildrahmen(in flaeche: CGSize) -> CGRect {
        let b = max(bild.size.width, 1), h = max(bild.size.height, 1)
        let faktor = min(flaeche.width / b, flaeche.height / h)
        let groesse = CGSize(width: b * faktor, height: h * faktor)
        return CGRect(x: (flaeche.width - groesse.width) / 2, y: (flaeche.height - groesse.height) / 2,
                      width: groesse.width, height: groesse.height)
    }

    private func ort(_ p: CGPoint, in r: CGRect) -> CGPoint {
        CGPoint(x: r.minX + p.x * r.width, y: r.minY + p.y * r.height)
    }

    private func abdeckung(_ r: CGRect) -> some View {
        let ecken = viereck.punkte.map { ort($0, in: r) }
        return ZStack {
            Path { p in
                p.addRect(r)
                p.addLines(ecken)
                p.closeSubpath()
            }
            .fill(Color.black.opacity(0.5), style: FillStyle(eoFill: true))
            Path { p in
                p.addLines(ecken)
                p.closeSubpath()
            }
            .stroke(viereck.brauchbar ? Stil.petrol : Color.orange, lineWidth: 2.5)
        }
        .allowsHitTesting(false)
    }

    private func eckgriff(_ e: Viereck.Ecke, rahmen r: CGRect) -> some View {
        let p = ort(viereck[e], in: r)
        return Circle()
            .fill(Color.white.opacity(aktiv == e ? 0.35 : 0.15))
            .overlay(Circle().stroke(viereck.brauchbar ? Stil.petrol : Color.orange, lineWidth: 3))
            .overlay(Circle().fill(Color.white).frame(width: 8, height: 8))
            .frame(width: griff, height: griff)
            .contentShape(Circle())
            .position(p)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { g in
                        if startpunkt == nil {
                            startpunkt = viereck[e]
                            aktiv = e
                        }
                        guard let s = startpunkt else { return }
                        viereck[e] = CGPoint(x: s.x + g.translation.width / r.width,
                                             y: s.y + g.translation.height / r.height)
                    }
                    .onEnded { _ in
                        startpunkt = nil
                        aktiv = nil
                    }
            )
            .accessibilityElement()
            .accessibilityLabel(e.name)
            .accessibilityAdjustableAction { richtung in
                let schritt: CGFloat = richtung == .increment ? 0.01 : -0.01
                viereck[e] = CGPoint(x: viereck[e].x + schritt, y: viereck[e].y + schritt)
            }
    }

    /// Vergrößert die Stelle unter dem Finger; steht in der Ecke gegenüber,
    /// damit der Finger sie nicht verdeckt.
    private func lupe(_ e: Viereck.Ecke, rahmen r: CGRect, flaeche: CGSize) -> some View {
        let groesse: CGFloat = 120
        let zoom: CGFloat = 2.5
        let p = viereck[e]
        let links = p.x > 0.5
        let mitte = CGPoint(x: links ? groesse / 2 + 4 : flaeche.width - groesse / 2 - 4,
                            y: groesse / 2 + 4)
        let breit = r.width * zoom, hoch = r.height * zoom
        return ZStack {
            Color.black
            Image(uiImage: bild)
                .resizable()
                .frame(width: breit, height: hoch)
                .offset(x: breit / 2 - p.x * breit, y: hoch / 2 - p.y * hoch)
            Image(systemName: "plus")
                .font(.title3.weight(.bold))
                .foregroundStyle(Stil.petrol)
        }
        .frame(width: groesse, height: groesse)
        .clipShape(Circle())
        .overlay(Circle().stroke(Color.white, lineWidth: 3))
        .shadow(radius: 6)
        .position(mitte)
        .allowsHitTesting(false)
    }

    // MARK: Abläufe

    private func erkennen() async {
        let gefunden = await Bildwerk.ecken(bild)
        withAnimation(.spring) {
            erkannt = gefunden != nil
            if let gefunden { viereck = gefunden }
        }
    }

    private func uebernehmen() {
        guard viereck.brauchbar else { return }
        if viereck.istVoll {
            abbruch()
            return
        }
        rechnet = true
        let quelle = bild
        let v = viereck
        Task {
            let ergebnis = await Task.detached(priority: .userInitiated) { () -> UIImage in Bildwerk.gerade(quelle, v) }.value
            rechnet = false
            fertig(ergebnis)
        }
    }
}
