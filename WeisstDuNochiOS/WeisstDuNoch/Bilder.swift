import AVFoundation
import ImageIO
import SwiftUI

enum Bildquelle {
    /// Verkleinert schon beim Lesen, damit große Bilder den Speicher nicht füllen.
    static func lies(_ datei: URL, kante: CGFloat) async -> UIImage? {
        await Task.detached(priority: .userInitiated) {
            guard let q = CGImageSourceCreateWithURL(datei as CFURL, nil),
                  let b = CGImageSourceCreateThumbnailAtIndex(q, 0, [
                      kCGImageSourceCreateThumbnailFromImageAlways: true,
                      kCGImageSourceCreateThumbnailWithTransform: true,
                      kCGImageSourceShouldCacheImmediately: true,
                      kCGImageSourceThumbnailMaxPixelSize: kante,
                  ] as CFDictionary) else { return nil }
            return UIImage(cgImage: b)
        }.value
    }
}

/// Film ohne Bedienleiste. Durchsichtig, bis das erste Bild da ist.
struct Filmflaeche: UIViewRepresentable {
    let spieler: AVPlayer
    var fuellend = false
    final class Flaeche: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
    }
    func makeUIView(context: Context) -> Flaeche { Flaeche() }
    func updateUIView(_ v: Flaeche, context: Context) {
        guard let l = v.layer as? AVPlayerLayer else { return }
        l.videoGravity = fuellend ? .resizeAspectFill : .resizeAspect
        l.player = spieler
    }
}

/// Stumme Bewegung auf der Tagesseite, solange die Kachel zu sehen ist: Videos in
/// Schleife, Live-Fotos einmal. Danach liegt wieder das Standbild frei.
private struct Vorschaufilm: View {
    let datei: URL
    let schleife: Bool
    @Environment(\.scenePhase) private var phase
    @State private var spieler: AVPlayer?
    @State private var laeuft = false

    var body: some View {
        ZStack {
            if let spieler { Filmflaeche(spieler: spieler, fuellend: true).opacity(laeuft ? 1 : 0) }
        }
        .animation(.easeInOut(duration: 0.4), value: laeuft)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear {
            // Hält Musik aus anderen Apps nicht an; die große Ansicht stellt selbst auf Ton um.
            try? AVAudioSession.sharedInstance().setCategory(.ambient)
            let s = AVPlayer(url: datei)
            s.isMuted = true
            s.preventsDisplaySleepDuringVideoPlayback = false
            spieler = s
            s.play()
            laeuft = true
        }
        .onDisappear { spieler?.pause(); spieler = nil; laeuft = false }
        .onChange(of: phase) { _, neu in if neu == .active, laeuft { spieler?.play() } }
        .onReceive(NotificationCenter.default.publisher(for: AVPlayerItem.didPlayToEndTimeNotification).receive(on: RunLoop.main)) { m in
            guard let film = spieler?.currentItem, m.object as? AVPlayerItem === film else { return }
            if schleife { spieler?.seek(to: .zero); spieler?.play() } else { laeuft = false }
        }
    }
}

extension EnvironmentValues {
    /// Solange die große Ansicht offen ist, stehen die Filme der Tagesseite still.
    @Entry var filmeRuhen = false
}

/// Foto oder Standbild eines Videos, das seinen Rahmen füllt.
struct Foto: View {
    let aufnahme: Aufnahme
    let kante: CGFloat
    var beiBild: (UIImage) -> Void = { _ in }
    /// Das Auftaktbild bewegt sich erst, wenn die Blende offen ist.
    var bewegt = true
    @Environment(Empfang.self) private var empfang
    @Environment(\.accessibilityReduceMotion) private var ruhig
    @Environment(\.filmeRuhen) private var filmeRuhen
    @State private var bild: UIImage?
    @State private var zuSehen = false

    private var film: URL? {
        guard aufnahme.istVideo || aufnahme.istLive, bild != nil, zuSehen, bewegt, !filmeRuhen, !ruhig,
              !ProcessInfo.processInfo.isLowPowerModeEnabled else { return nil }
        _ = empfang.stand       // der Film kann nach dem Bild ankommen
        let datei = empfang.ablage.film(aufnahme.id)
        return FileManager.default.fileExists(atPath: datei.path) ? datei : nil
    }

    var body: some View {
        Color.flaeche
            .overlay {
                if let bild {
                    Image(uiImage: bild).resizable().scaledToFill()
                } else {
                    Image(systemName: "photo").font(.title2).foregroundStyle(Color.leise.opacity(0.6))
                }
            }
            .overlay { if let film { Vorschaufilm(datei: film, schleife: aufnahme.istVideo) } }
            .clipped()
            .contentShape(Rectangle())
            .onScrollVisibilityChange(threshold: 0.4) { zuSehen = $0 }
            .task(id: bild == nil ? empfang.stand : -1) {
                guard bild == nil, let b = await Bildquelle.lies(empfang.ablage.bild(aufnahme.id), kante: kante) else { return }
                bild = b
                beiBild(b)
            }
    }
}

/// Mit zwei Fingern oder Doppeltipp vergrößern.
struct Zoombild: UIViewRepresentable {
    let bild: UIImage

    func makeUIView(context: Context) -> Rolle { Rolle() }
    func updateUIView(_ v: Rolle, context: Context) { v.bildfeld.image = bild }

    final class Rolle: UIScrollView, UIScrollViewDelegate {
        let bildfeld = UIImageView()

        override init(frame: CGRect) {
            super.init(frame: frame)
            delegate = self
            maximumZoomScale = 4
            showsVerticalScrollIndicator = false
            showsHorizontalScrollIndicator = false
            contentInsetAdjustmentBehavior = .never
            isScrollEnabled = false     // sonst käme das Blättern nicht durch
            bildfeld.contentMode = .scaleAspectFit
            addSubview(bildfeld)
            let doppelt = UITapGestureRecognizer(target: self, action: #selector(doppeltipp))
            doppelt.numberOfTapsRequired = 2
            addGestureRecognizer(doppelt)
        }
        required init?(coder: NSCoder) { fatalError() }

        private var masse = CGSize.zero
        override func layoutSubviews() {
            super.layoutSubviews()
            guard bounds.size != masse else { return }
            masse = bounds.size
            zoomScale = 1
            bildfeld.frame = CGRect(origin: .zero, size: masse)
            contentSize = masse
        }

        func viewForZooming(in scrollView: UIScrollView) -> UIView? { bildfeld }
        func scrollViewDidZoom(_ scrollView: UIScrollView) { isScrollEnabled = zoomScale > 1.01 }

        @objc private func doppeltipp(_ g: UITapGestureRecognizer) {
            if zoomScale > 1.01 { setZoomScale(1, animated: true); return }
            let p = g.location(in: bildfeld)
            let b = bounds.width / 2.5, h = bounds.height / 2.5
            zoom(to: CGRect(x: p.x - b / 2, y: p.y - h / 2, width: b, height: h), animated: true)
        }
    }
}
