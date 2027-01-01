import SwiftUI

/// Maße, die am Fernseher größer sind: Dort sitzt man drei Meter entfernt.
enum Mass {
    #if os(tvOS)
    static let faktor = 1.5, kachelAb = 480.0, kachelBis = 620.0, abstand = 44.0, knopfabstand = 24.0
    static let ortsname = Font.system(size: 52, weight: .bold)
    static let gruppe = Font.system(size: 38, weight: .semibold)
    static let kachelname = Font.system(size: 29, weight: .semibold), kachelblick = Font.system(size: 22)
    static let knopf = Font.system(size: 29, weight: .semibold), knopfUnten = Font.system(size: 25, weight: .semibold)
    #else
    static let faktor = 1.0, kachelAb = 300.0, kachelBis = 560.0, abstand = 18.0, knopfabstand = 11.0
    static let ortsname = Font.largeTitle
    static let gruppe = Font.title2.weight(.semibold)
    static let kachelname = Font.headline, kachelblick = Font.caption
    static let knopf = Font.headline, knopfUnten = Font.subheadline.weight(.semibold)
    #endif
}

extension View {
    /// Schlichter Knopf; am Apple TV hebt er sich heraus, solange er ausgewählt ist.
    @ViewBuilder func appKnopf(wuchs: CGFloat = 1.1, ecke: CGFloat = 100) -> some View {
        #if os(tvOS)
        buttonStyle(Auswahlstil(wuchs: wuchs, ecke: ecke))
        #else
        buttonStyle(.plain)
        #endif
    }
}

#if os(tvOS)
private struct Auswahlstil: ButtonStyle {
    let wuchs: CGFloat, ecke: CGFloat

    func makeBody(configuration: Configuration) -> some View { Flaeche(wuchs: wuchs, ecke: ecke, konfiguration: configuration) }

    private struct Flaeche: View {
        let wuchs: CGFloat, ecke: CGFloat
        let konfiguration: Configuration
        @Environment(\.isFocused) private var gewaehlt

        var body: some View {
            konfiguration.label
                .overlay { RoundedRectangle(cornerRadius: ecke).inset(by: -5).stroke(.white, lineWidth: 5).opacity(gewaehlt ? 1 : 0) }
                .scaleEffect(konfiguration.isPressed ? 1 : gewaehlt ? wuchs : 1)
                .shadow(color: .black.opacity(gewaehlt ? 0.5 : 0), radius: 22, y: 12)
                .zIndex(gewaehlt ? 1 : 0)
                .animation(.spring(duration: 0.3), value: gewaehlt)
        }
    }
}

/// Die große Ansicht für die Fernbedienung: links und rechts blättern, Klick
/// vergrößert, Wiedergabetaste für die Show, Zurück zur Übersicht.
struct BuehneTV: View {
    let buehne: Buehne
    let kameras: [Kamera]
    @AppStorage(Vorgabe.dauer) private var dauer = 20
    @FocusState private var bereit: Bool
    @State private var hilfe = true
    @State private var regungen = 0
    @State private var mass = 1.0
    @State private var flaeche = CGSize.zero
    /// Ausschnitt beim Vergrößern, je Richtung von -1 bis 1.
    @State private var mitte = CGPoint.zero
    /// Die Show wartet, solange vergrößert ist.
    @State private var hielt = false

    var body: some View {
        // Kein GeometryReader: Darin ging das Einblenden des ersten Bildes verloren.
        ZStack {
            Color.black
            ZStack {
                ForEach(buehne.ebenen) { q in
                    QuelleView(quelle: q, annaehern: buehne.show ? Double(dauer) : nil, angehalten: mass > 1)
                        .opacity(q.sichtbar ? 1 : 0)
                }
            }
            .scaleEffect(mass)
            .offset(x: -mitte.x * (mass - 1) * flaeche.width / 2, y: -mitte.y * (mass - 1) * flaeche.height / 2)
        }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { flaeche = $0 }
        .ignoresSafeArea()
        .overlay { if buehne.wartet, buehne.meldung.isEmpty { ProgressView().controlSize(.large).tint(.white) } }
        .overlay { Text(buehne.meldung).multilineTextAlignment(.center).padding(24).shadow(radius: 8) }
        .overlay(alignment: .bottom) {
            if let q = buehne.vorn, mass == 1, buehne.show || hilfe { Beschriftung(quelle: q, show: buehne.show) }
        }
        .overlay(alignment: .top) { if hilfe { tafel } }
        .animation(.easeInOut(duration: 0.35), value: hilfe)
        .foregroundStyle(.white)
        .focusable()
        .focused($bereit)
        .focusEffectDisabled()
        .onAppear { bereit = true }
        .onTapGesture { vergroessere() }
        .onMoveCommand(perform: bewege)
        .onPlayPauseCommand {
            hielt = false
            if buehne.show { buehne.pausiere(!buehne.pause) } else { buehne.starteShow(aus: kameras, beginn: buehne.vorn?.kamera) }
            zurueck()
            rege()
        }
        .onExitCommand { if mass > 1 { zurueck(); halte() } else { buehne.beende() } }
        .onChange(of: buehne.vorn?.id) { zurueck(); halte() }
        .task(id: regungen) {
            try? await Task.sleep(for: .seconds(4))
            if !Task.isCancelled { hilfe = false }
        }
        .accessibilityElement(children: .combine)
    }

    private var tafel: some View {
        HStack(spacing: 40) {
            if mass > 1 {
                Label("Ausschnitt verschieben", systemImage: "arrow.up.and.down.and.arrow.left.and.right")
                Label("Klick: \(mass < 4 ? "noch größer" : "ganzes Bild")", systemImage: "plus.magnifyingglass")
            } else {
                Label("Blättern", systemImage: "arrow.left.arrow.right")
                Label("Klick: vergrößern", systemImage: "plus.magnifyingglass")
                Label(!buehne.show ? "Fotoshow ab hier" : buehne.pause ? "Show läuft weiter" : "Show anhalten", systemImage: "playpause.fill")
            }
        }
        .font(.system(size: 26, weight: .medium))
        .padding(.horizontal, 36)
        .padding(.vertical, 18)
        .background(.ultraThinMaterial, in: Capsule())
        .transition(.opacity)
    }

    private func bewege(_ richtung: MoveCommandDirection) {
        rege()
        guard mass > 1 else {
            if richtung == .left { buehne.schritt(-1) } else if richtung == .right { buehne.schritt(1) }
            return
        }
        withAnimation(.easeOut(duration: 0.3)) {
            switch richtung {
            case .left: mitte.x = max(-1, mitte.x - 0.34)
            case .right: mitte.x = min(1, mitte.x + 0.34)
            case .up: mitte.y = max(-1, mitte.y - 0.34)
            case .down: mitte.y = min(1, mitte.y + 0.34)
            @unknown default: break
            }
        }
    }

    private func vergroessere() {
        withAnimation(.easeInOut(duration: 0.35)) {
            mass = mass == 1 ? 2 : mass == 2 ? 4 : 1
            if mass == 1 { mitte = .zero }
        }
        halte()
        rege()
    }

    private func zurueck() {
        withAnimation(.easeInOut(duration: 0.35)) { mass = 1; mitte = .zero }
    }

    private func halte() {
        if mass > 1 {
            if buehne.show, !buehne.pause { hielt = true; buehne.pausiere(true) }
        } else if hielt {
            hielt = false
            buehne.pausiere(false)
        }
    }

    private func rege() {
        hilfe = true
        regungen += 1
    }
}
#endif
