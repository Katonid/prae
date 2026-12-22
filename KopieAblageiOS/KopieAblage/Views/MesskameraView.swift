import SwiftUI

#if !targetEnvironment(macCatalyst)
import RealityKit

/// Scannen mit der eigenen Kamera: Blatt hinlegen, iPhone darüber halten —
/// die App findet die Ecken, misst die Größe und löst von selbst aus.
/// Mehrere Blätter nacheinander; „Fertig" bringt alle in die Vorschau.
struct MesskameraView: View {
    var fertig: ([Eingangsbild]) -> Void
    var abbruch: () -> Void

    @State private var kamera = Messkamera()
    @State private var schliesst = false

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Kamerabild(ansicht: kamera.ansicht)
                    .ignoresSafeArea()

                umriss
                    .ignoresSafeArea()
                    .allowsHitTesting(false)

                Color.white
                    .opacity(kamera.blitz ? 0.85 : 0)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                    .animation(.easeOut(duration: 0.25), value: kamera.blitz)

                VStack {
                    kopf
                    Spacer()
                    fuss
                }
                .padding(.horizontal, 16)
            }
            .onAppear { kamera.ansichtsgroesse = vollGroesse(geo) }
            .onChange(of: geo.size) { _, _ in kamera.ansichtsgroesse = vollGroesse(geo) }
        }
        .background(.black)
        .preferredColorScheme(.dark)
        .statusBarHidden()
        .onAppear { kamera.starten() }
        .onDisappear { kamera.anhalten() }
        .sensoryFeedback(.impact(weight: .medium), trigger: kamera.seiten.count)
        .sensoryFeedback(.selection, trigger: kamera.zustand == .bereit)
    }

    /// Die Kamera füllt auch die sicheren Ränder — der Umriss muss in
    /// denselben Koordinaten liegen.
    private func vollGroesse(_ geo: GeometryProxy) -> CGSize {
        CGSize(width: geo.size.width + geo.safeAreaInsets.leading + geo.safeAreaInsets.trailing,
               height: geo.size.height + geo.safeAreaInsets.top + geo.safeAreaInsets.bottom)
    }

    // MARK: Umriss

    private var umriss: some View {
        let punkte = kamera.umriss
        let farbe: Color = kamera.zustand == .bereit ? Farbe.minze
            : kamera.zustand == .dieselbeSeite ? .white.opacity(0.6) : Farbe.himmel
        return ZStack {
            if punkte.count == 4 {
                Path { p in
                    p.move(to: punkte[0])
                    for q in punkte.dropFirst() { p.addLine(to: q) }
                    p.closeSubpath()
                }
                .fill(farbe.opacity(0.18))
                Path { p in
                    p.move(to: punkte[0])
                    for q in punkte.dropFirst() { p.addLine(to: q) }
                    p.closeSubpath()
                }
                .stroke(farbe, style: StrokeStyle(lineWidth: 3, lineJoin: .round))
                .shadow(color: farbe.opacity(0.8), radius: 8)
                if let m = kamera.anzeigeMass {
                    Text("\(Int(m.kurz.rounded())) × \(Int(m.lang.rounded())) mm")
                        .font(.system(.headline, design: .rounded).monospacedDigit())
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .glassEffect(.regular.tint(farbe.opacity(0.35)), in: Capsule())
                        .position(mitte(punkte))
                }
            }
        }
        .animation(.easeOut(duration: 0.12), value: punkte)
    }

    private func mitte(_ p: [CGPoint]) -> CGPoint {
        CGPoint(x: p.map(\.x).reduce(0, +) / CGFloat(p.count), y: p.map(\.y).reduce(0, +) / CGFloat(p.count))
    }

    // MARK: Kopf und Fuß

    private var kopf: some View {
        VStack(spacing: 10) {
            HStack {
                Button("Abbrechen") { kamera.anhalten(); abbruch() }
                    .buttonStyle(.glass)
                Spacer()
                Toggle(isOn: $kamera.automatisch) {
                    Label("Auto", systemImage: "camera.metering.center.weighted")
                }
                .toggleStyle(.button)
                .buttonStyle(.glass)
            }
            Label(statustext, systemImage: statussymbol)
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .glassEffect(.regular, in: Capsule())
                .contentTransition(.opacity)
                .animation(.default, value: kamera.zustand)
        }
        .padding(.top, 8)
    }

    private var statustext: String {
        switch kamera.zustand {
        case .einrichten: return "Kamera richtet sich ein …"
        case .suchen: return "Blatt flach hinlegen, iPhone darüber halten"
        case .tischSuchen:
            return Messkamera.mitLidar ? "Messe …" : "iPhone etwas bewegen – der Tisch wird gesucht"
        case .messen: return "Messe – bitte ruhig halten"
        case .bereit: return kamera.automatisch ? "Gemessen – Aufnahme …" : "Gemessen – jetzt auslösen"
        case .dieselbeSeite: return "Im Kasten. Nächstes Blatt hinlegen oder „Fertig“"
        }
    }

    private var statussymbol: String {
        switch kamera.zustand {
        case .einrichten: return "camera"
        case .suchen: return "doc.viewfinder"
        case .tischSuchen: return "move.3d"
        case .messen: return "ruler"
        case .bereit: return "checkmark.circle"
        case .dieselbeSeite: return "checkmark.circle.fill"
        }
    }

    private var fuss: some View {
        HStack(alignment: .center) {
            // Letzte Aufnahme mit Zähler
            ZStack(alignment: .topTrailing) {
                if let bild = kamera.letzteVorschau {
                    Image(uiImage: bild)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 54, height: 70)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(.white, lineWidth: 2))
                        .transition(.scale.combined(with: .opacity))
                    Text("\(kamera.seiten.count)")
                        .font(.caption.bold())
                        .foregroundStyle(Farbe.tinte)
                        .frame(minWidth: 22, minHeight: 22)
                        .background(Farbe.bernstein, in: Circle())
                        .offset(x: 8, y: -8)
                } else if kamera.inArbeit > 0 {
                    ProgressView().frame(width: 54, height: 70)
                }
            }
            .frame(width: 70, alignment: .leading)
            .animation(.spring(response: 0.4, dampingFraction: 0.7), value: kamera.seiten.count)

            Spacer()

            Button {
                Task { await kamera.ausloesen(manuell: true) }
            } label: {
                ZStack {
                    Circle().stroke(.white, lineWidth: 4).frame(width: 76, height: 76)
                    Circle().fill(kamera.zustand == .bereit ? Farbe.minze : .white).frame(width: 62, height: 62)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Auslösen")

            Spacer()

            Button {
                schliesst = true
                Task {
                    let seiten = await kamera.fertigstellen()
                    kamera.anhalten()
                    if seiten.isEmpty { abbruch() } else { fertig(seiten) }
                }
            } label: {
                if schliesst || kamera.inArbeit > 0 && schliesst {
                    ProgressView()
                } else {
                    Text("Fertig").fontWeight(.semibold)
                }
            }
            .buttonStyle(.glassProminent)
            .disabled(kamera.seiten.isEmpty && kamera.inArbeit == 0)
            .frame(width: 90, alignment: .trailing)
        }
        .padding(.bottom, 12)
    }
}

/// Das Kamerabild von ARKit.
private struct Kamerabild: UIViewRepresentable {
    let ansicht: ARView
    func makeUIView(context: Context) -> ARView { ansicht }
    func updateUIView(_ v: ARView, context: Context) {}
}

#endif

/// „Scannen": die eigene Messkamera — oder Apples Scanner, wenn so
/// eingestellt oder ARKit fehlt. Beide liefern `Eingangsbild`er.
struct ScanAnsicht: View {
    var fertig: ([Eingangsbild]) -> Void
    var abbruch: () -> Void
    @AppStorage("scanner") private var scanner: Scannerwahl = .messkamera

    static var verfuegbar: Bool { Messkamera.verfuegbar || Dokumentscanner.verfuegbar }

    var body: some View {
        // Wunsch des Nutzers (1.0.8): Beim Scannen soll der Bildschirm nicht
        // dunkel werden — solange die Scanansicht offen ist, ist der
        // Ruhezustand aus.
        auswahl
            .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
            .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    @ViewBuilder
    private var auswahl: some View {
        #if targetEnvironment(macCatalyst)
        dokumentscanner
        #else
        if scanner == .messkamera && Messkamera.verfuegbar || !Dokumentscanner.verfuegbar {
            MesskameraView(fertig: fertig, abbruch: abbruch)
        } else {
            dokumentscanner
        }
        #endif
    }

    private var dokumentscanner: some View {
        Dokumentscanner { bilder in
            fertig(bilder.map { Eingangsbild(bild: $0) })
        } abbruch: {
            abbruch()
        }
        .ignoresSafeArea()
    }
}

/// Welcher Scanner hinter „Scannen" steckt (je Gerät, nicht abgeglichen —
/// iPad und iPhone können verschieden gut messen).
enum Scannerwahl: String, CaseIterable, Identifiable {
    case messkamera, apple
    var id: String { rawValue }
    var titel: String { self == .messkamera ? "Eigene Kamera mit Messung" : "Apples Dokumentscanner" }
}
