import AVKit
import SwiftUI

/// Bildschirmfüllend blättern. Als Rückblick läuft sie von selbst: Fotos fünf Sekunden,
/// Videos bis zum Ende; jede Berührung hält sie an.
struct GrosseAnsicht: View {
    let schau: Schau
    let zu: () -> Void
    @State private var stelle: Int?
    @State private var laeuft: Bool
    @State private var licht: UIImage?
    @Environment(\.fotosuche) private var fotosuche
    @State private var info: Fotokennung?
    @State private var sucht = false
    @State private var nichtGefunden = false

    init(schau: Schau, zu: @escaping () -> Void) {
        self.schau = schau
        self.zu = zu
        _stelle = State(initialValue: schau.start)
        _laeuft = State(initialValue: schau.laeuft)
    }

    private var jetzt: Int { stelle ?? schau.start }

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(schau.aufnahmen.indices, id: \.self) { i in
                    Blatt(aufnahme: schau.aufnahmen[i], aktiv: i == jetzt, imLauf: laeuft,
                          beiBild: { licht = $0 }, fertig: { if laeuft, i == jetzt { weiter() } })
                        .containerRelativeFrame([.horizontal, .vertical])
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $stelle)
        .scrollIndicators(.hidden)
        .onScrollPhaseChange { _, neu in if neu == .interacting { laeuft = false } }
        .simultaneousGesture(TapGesture().onEnded { laeuft = false })
        .background(Licht(bild: licht))
        .overlay(alignment: .top) { oben }
        .background { tasten }
        .task(id: laeuft ? jetzt : -1) {
            guard laeuft, !schau.aufnahmen[jetzt].istVideo else { return }
            try? await Task.sleep(for: .seconds(5))
            if !Task.isCancelled { weiter() }
        }
        // Während des Rückblicks soll der Bildschirm nicht ausgehen.
        .onChange(of: laeuft, initial: true) { UIApplication.shared.isIdleTimerDisabled = laeuft }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        .preferredColorScheme(.dark)
        .sheet(item: $info) { FotoinfoView(id: $0.id) }
        .alert("Nicht gefunden", isPresented: $nichtGefunden) { Button("OK") {} } message: {
            Text("Dieses Foto ist nicht im Album auf diesem Gerät.")
        }
    }

    private func weiter() {
        if jetzt + 1 < schau.aufnahmen.count { gehe(1) } else { zu() }
    }

    private func gehe(_ um: Int) {
        let neu = jetzt + um
        guard schau.aufnahmen.indices.contains(neu) else { return }
        withAnimation { stelle = neu }
    }

    private var oben: some View {
        HStack(spacing: 12) {
            if schau.aufnahmen.count > 1 {
                Text("\(jetzt + 1) von \(schau.aufnahmen.count)")
                    .font(.system(.subheadline, design: .rounded, weight: .semibold)).monospacedDigit()
                    .padding(.horizontal, 14).frame(height: 44).background(.black.opacity(0.35), in: Capsule())
            }
            Spacer()
            if let fotosuche {
                rund("info", "Welches Foto ist das?") {
                    laeuft = false
                    sucht = true
                    let id = schau.aufnahmen[jetzt].id
                    Task {
                        if let ortlich = await fotosuche.finde(id) { info = Fotokennung(id: ortlich) } else { nichtGefunden = true }
                        sucht = false
                    }
                }
                .disabled(sucht)
                .opacity(sucht ? 0.5 : 1)
            }
            if schau.aufnahmen.count > 1 {
                rund(laeuft ? "pause.fill" : "play.fill", laeuft ? "Rückblick anhalten" : "Rückblick abspielen") { laeuft.toggle() }
            }
            rund("xmark", "Schließen") { zu() }.keyboardShortcut(.cancelAction)
        }
        .padding(.horizontal, 16).padding(.top, 8)
    }

    private func rund(_ symbol: String, _ name: String, tun: @escaping () -> Void) -> some View {
        Button(action: tun) {
            Image(systemName: symbol).font(.headline).foregroundStyle(.white)
                .frame(width: 44, height: 44).background(.black.opacity(0.35), in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
    }

    /// Pfeiltasten am Mac und mit iPad-Tastatur.
    private var tasten: some View {
        Group {
            Button("Zurück") { laeuft = false; gehe(-1) }.keyboardShortcut(.leftArrow, modifiers: [])
            Button("Weiter") { laeuft = false; gehe(1) }.keyboardShortcut(.rightArrow, modifiers: [])
        }
        .opacity(0)
        .accessibilityHidden(true)
    }
}

private struct Blatt: View {
    let aufnahme: Aufnahme
    let aktiv: Bool
    let imLauf: Bool
    let beiBild: (UIImage) -> Void
    let fertig: () -> Void

    @Environment(Empfang.self) private var empfang
    @Environment(\.accessibilityReduceMotion) private var ruhig
    @State private var bild: UIImage?
    /// Nur einmal je Foto berechnet: Jedes neue Bild ließe den Hintergrund neu überblenden, er flackerte.
    @State private var winzig: UIImage?
    @State private var spieler: AVPlayer?
    /// Der kurze Film eines Live-Fotos liegt über dem Bild und blendet sich danach wieder aus.
    @State private var liveLaeuft = false

    private var filmDa: Bool { FileManager.default.fileExists(atPath: empfang.ablage.film(aufnahme.id).path) }

    var body: some View {
        VStack(spacing: 12) {
            ZStack {
                if aufnahme.istVideo, let spieler {
                    VideoPlayer(player: spieler).aspectRatio(aufnahme.form, contentMode: .fit)
                } else if let bild {
                    Zoombild(bild: bild)
                        .accessibilityElement().accessibilityAddTraits(.isImage)
                        .accessibilityLabel(aufnahme.text ?? (aufnahme.istVideo ? "Video" : "Foto"))
                    if aufnahme.istLive, let spieler {
                        Filmflaeche(spieler: spieler).opacity(liveLaeuft ? 1 : 0).allowsHitTesting(false)
                            .animation(.easeInOut(duration: 0.3), value: liveLaeuft)
                    }
                } else {
                    ProgressView("Wird noch geladen …").controlSize(.large)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            VStack(spacing: 6) {
                if let text = aufnahme.text { Notiz(text: text, mittig: true) }
                HStack(spacing: 12) {
                    Text("\(aufnahme.tag.text("d. MMMM yyyy")), \(aufnahme.uhrzeit) Uhr")
                        .font(.system(.subheadline, design: .rounded)).foregroundStyle(Color.leise)
                    if aufnahme.istLive, spieler != nil {
                        Button { spieleLive(stumm: false) } label: { Label("Live", systemImage: "livephoto") }
                            .buttonStyle(.bordered).buttonBorderShape(.capsule).tint(.glasblau)
                            .accessibilityLabel("Live-Foto mit Ton abspielen")
                    }
                }
            }
            .padding(.horizontal, 20)
        }
        .padding(.top, 64).padding(.bottom, 14)
        .task(id: bild == nil ? empfang.stand : -1) {
            guard bild == nil, let b = await Bildquelle.lies(empfang.ablage.bild(aufnahme.id), kante: 2600) else { return }
            bild = b
            let w = Licht.winzig(b)
            winzig = w
            if aktiv { beiBild(w) }
        }
        .onChange(of: aktiv, initial: true) { _, an in an ? starte() : halte() }
        .onChange(of: empfang.stand) { if aktiv, spieler == nil { starte() } }
        .onChange(of: imLauf) { _, an in
            // Rückblick nach dem Ende eines Videos gestartet: noch einmal von vorn, sonst hinge er.
            if an, aktiv, aufnahme.istVideo, let spieler, spieler.timeControlStatus == .paused {
                spieler.seek(to: .zero)
                spieler.play()
            }
        }
        .onDisappear(perform: halte)
        .task(id: aktiv && imLauf && aufnahme.istVideo) {
            // Der Rückblick bleibt an einem fehlenden Video nicht hängen.
            guard aktiv, imLauf, aufnahme.istVideo, !filmDa else { return }
            try? await Task.sleep(for: .seconds(4))
            if !Task.isCancelled { fertig() }
        }
        .onReceive(NotificationCenter.default.publisher(for: AVPlayerItem.didPlayToEndTimeNotification).receive(on: RunLoop.main)) { m in
            guard let film = spieler?.currentItem, m.object as? AVPlayerItem === film else { return }
            if aufnahme.istVideo { fertig() } else { liveLaeuft = false }
        }
    }

    private func starte() {
        if let winzig { beiBild(winzig) }
        guard aufnahme.istVideo || aufnahme.istLive, filmDa else { return }
        // Ton auch bei stumm geschaltetem iPhone, wie in der Fotos-App.
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        spieler = AVPlayer(url: empfang.ablage.film(aufnahme.id))
        if aufnahme.istVideo { spieler?.play() } else if !ruhig { spieleLive(stumm: true) }
    }

    private func spieleLive(stumm: Bool) {
        spieler?.isMuted = stumm
        spieler?.seek(to: .zero)
        spieler?.play()
        liveLaeuft = true
    }

    private func halte() {
        spieler?.pause()
        spieler = nil
        liveLaeuft = false
    }
}
