import SwiftUI

/// Bildschirmfüllend: eine Kamera von Hand oder die Fotoshow.
struct BuehneView: View {
    let buehne: Buehne
    let kameras: [Kamera]
    @AppStorage(Vorgabe.dauer) private var dauer = 20
    @AppStorage(Vorgabe.uhr) private var uhr = false
    @Environment(\.accessibilityVoiceOverEnabled) private var vorlesen
    @State private var bedienung = true
    @State private var regungen = 0
    @State private var zeiger = CGPoint.zero

    private var knoepfeDa: Bool { bedienung || vorlesen || buehne.vorn?.web != nil }

    var body: some View {
        ZStack {
            Color.black
            ForEach(buehne.ebenen) { q in
                QuelleView(quelle: q, annaehern: buehne.show ? Double(dauer) : nil)
                    .opacity(q.sichtbar ? 1 : 0)
                    .allowsHitTesting(q.web != nil && q.sichtbar)
            }
        }
        .ignoresSafeArea()
        .contentShape(Rectangle())
        .onTapGesture { if bedienung { bedienung = false } else { rege() } }
        .simultaneousGesture(DragGesture(minimumDistance: 40).onEnded { w in
            let x = w.translation.width, y = w.translation.height
            if abs(x) > 60, abs(x) > 2 * abs(y) { buehne.schritt(x < 0 ? 1 : -1) }
            else if y > 120, y > 2 * abs(x) { buehne.beende() }
        })
        .onContinuousHover(coordinateSpace: .global) { lage in
            // Ohne echte Bewegung meldet auch ein Bildwechsel den Zeiger.
            if case .active(let p) = lage, p != zeiger { zeiger = p; rege() }
        }
        .overlay { if buehne.wartet, buehne.meldung.isEmpty { ProgressView().controlSize(.large).tint(.white) } }
        .overlay { hinweis }
        .overlay(alignment: .bottom) { fuss }
        .overlay(alignment: .top) { knoepfe }
        .background { tasten }
        .task(id: regungen) {
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            bedienung = false
            #if os(macOS)
            NSCursor.setHiddenUntilMouseMoves(true)
            #endif
        }
        .animation(.easeInOut(duration: 0.35), value: knoepfeDa)
        .environment(\.colorScheme, .dark)
        .foregroundStyle(.white)
        #if os(iOS)
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        #endif
    }

    private func rege() {
        bedienung = true
        regungen += 1
    }

    @ViewBuilder private var hinweis: some View {
        if !buehne.meldung.isEmpty {
            VStack(spacing: 14) {
                Text(buehne.meldung).multilineTextAlignment(.center)
                if !buehne.show, let k = buehne.vorn?.kamera { Link("Seite des Betreibers", destination: k.seite) }
            }
            .padding(24)
            .shadow(radius: 8)
        }
    }

    @ViewBuilder private var fuss: some View {
        // In der Show bleibt die Beschriftung stehen, sonst geht sie mit den Knöpfen.
        // Über dem fremden Player läge sie auf dessen Bedienung.
        if let q = buehne.vorn, buehne.show || knoepfeDa, q.web == nil {
            HStack(alignment: .bottom, spacing: 20) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(q.kamera.ort).font(.title.weight(.semibold))
                    Text(q.kamera.blick).font(.title3)
                    Stand(quelle: q).font(.callout).opacity(0.85).padding(.top, 2)
                }
                .id(q.id)
                .transition(.opacity)
                Spacer(minLength: 0)
                if buehne.show, uhr {
                    TimelineView(.everyMinute) { t in
                        Text(t.date, format: .dateTime.hour().minute())
                            .font(.system(size: 44, weight: .medium)).monospacedDigit()
                    }
                }
            }
            .animation(.easeInOut(duration: 0.8), value: q.id)
            .shadow(color: .black.opacity(0.7), radius: 6)
            .padding(.horizontal, 28)
            .padding(.top, 80)
            .padding(.bottom, 24)
            .background {
                LinearGradient(colors: [.clear, .black.opacity(0.65)], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            }
            .allowsHitTesting(false)
            .accessibilityElement(children: .combine)
        }
    }

    @ViewBuilder private var knoepfe: some View {
        if knoepfeDa {
            HStack(spacing: 12) {
                knopf("xmark", buehne.show ? "Fotoshow beenden" : "Zurück zur Übersicht") { buehne.beende() }
                Spacer()
                knopf("chevron.left", "Vorherige Kamera") { buehne.schritt(-1) }
                if buehne.show {
                    knopf(buehne.pause ? "play.fill" : "pause.fill", buehne.pause ? "Weiterlaufen lassen" : "Anhalten") {
                        buehne.pausiere(!buehne.pause)
                    }
                } else {
                    knopf("play.rectangle.on.rectangle", "Fotoshow ab hier") {
                        buehne.starteShow(aus: kameras, beginn: buehne.vorn?.kamera)
                    }
                }
                knopf("chevron.right", "Nächste Kamera") { buehne.schritt(1) }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
            #if os(macOS)
            // Platz für die drei Fensterknöpfe.
            .padding(.top, 22)
            #endif
            .transition(.opacity)
        }
    }

    private func knopf(_ bild: String, _ name: String, _ tun: @escaping () -> Void) -> some View {
        Button { tun(); rege() } label: {
            Image(systemName: bild).font(.system(size: 18, weight: .semibold))
                .frame(width: 48, height: 48)
                .background(.ultraThinMaterial, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
        .help(name)
    }

    /// Unsichtbar, damit die Tasten auch bei ausgeblendeten Knöpfen gehen.
    private var tasten: some View {
        Group {
            Button("Beenden") { buehne.beende() }.keyboardShortcut(.escape, modifiers: [])
            Button("Zurück") { buehne.schritt(-1) }.keyboardShortcut(.leftArrow, modifiers: [])
            Button("Weiter") { buehne.schritt(1) }.keyboardShortcut(.rightArrow, modifiers: [])
            Button("Anhalten") { buehne.pausiere(!buehne.pause); rege() }.keyboardShortcut(.space, modifiers: [])
        }
        .opacity(0)
        .accessibilityHidden(true)
    }
}

/// „Live“ nur, wenn wirklich ein Video läuft; Fotos nennen ihre Aufnahmezeit.
struct Stand: View {
    let quelle: Quelle

    var body: some View {
        HStack(spacing: 6) {
            if quelle.live, quelle.zustand == .da {
                Circle().fill(Color(hex: "#ff5a4f")).frame(width: 8, height: 8)
                Text("Live")
            } else if let t = quelle.bild?.aufnahme {
                Text(Calendar.current.isDateInToday(t)
                     ? "Foto von \(t.formatted(date: .omitted, time: .shortened)) Uhr"
                     : "Foto vom \(t.formatted(date: .numeric, time: .shortened)) Uhr")
            } else if quelle.bild != nil, let neu = quelle.kamera.neu {
                Text(quelle.klein ? "Foto" : "Foto, \(neu)")
            }
        }
    }
}
