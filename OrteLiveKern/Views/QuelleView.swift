import AVFoundation
import SwiftUI
import WebKit

extension Color {
    init(hex: String) {
        let n = UInt32(hex.dropFirst(), radix: 16) ?? 0
        self.init(red: Double(n >> 16 & 255) / 255, green: Double(n >> 8 & 255) / 255, blue: Double(n & 255) / 255)
    }
}

extension Kamera {
    var verlauf: LinearGradient {
        LinearGradient(colors: farben.map { Color(hex: $0) }, startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

/// Zeigt, was eine Quelle gerade liefert.
struct QuelleView: View {
    let quelle: Quelle
    /// Langsame Annäherung in der Show, Dauer in Sekunden.
    var annaehern: Double?

    var body: some View {
        GeometryReader { g in
            let seiten = g.size.width / max(g.size.height, 1)
            ZStack {
                if quelle.klein || quelle.bild == nil {
                    quelle.kamera.verlauf.overlay(Color.nacht.opacity(quelle.klein ? 0.35 : 0.7))
                }
                if let y = quelle.youtube {
                    YoutubeAnsicht(steuerung: y)
                        .id(ObjectIdentifier(y))
                        .aspectRatio(16 / 9, contentMode: .fit)
                        .opacity(quelle.zustand == .da ? 1 : 0)
                        .animation(.easeOut(duration: 0.5), value: quelle.zustand)
                        .allowsHitTesting(false)
                } else if let web = quelle.web {
                    // Der Player zieht das Bild sonst auf das ganze Hochformat.
                    WebAnsicht(adresse: web)
                        .aspectRatio(16 / 9, contentMode: .fit)
                        .allowsHitTesting(false)
                } else if let player = quelle.player {
                    // Auf üblichen Bildschirmen ganz füllen, der Beschnitt bleibt klein.
                    Videoebene(player: player, fuellen: quelle.klein || (1.5...2.0).contains(seiten))
                        .opacity(quelle.zustand == .da ? 1 : 0)
                        .animation(.easeOut(duration: 0.5), value: quelle.zustand)
                } else if let bild = quelle.bild {
                    foto(bild)
                        .id(quelle.bildnummer)
                        .transition(.opacity)
                }
            }
            .animation(quelle.kamera.art == .foto ? .easeInOut(duration: 1.2) : nil, value: quelle.bildnummer)
            .modifier(Annaeherung(dauer: quelle.kamera.istFoto ? annaehern : nil, los: quelle.sichtbar))
            .frame(width: g.size.width, height: g.size.height)
            .clipped()
        }
    }

    private func foto(_ bild: Bild) -> some View {
        ZStack {
            if !quelle.klein {
                Color.clear.overlay {
                    Image(decorative: bild.grund, scale: 1).resizable().interpolation(.high).scaledToFill()
                }
                .clipped()
                .blur(radius: 30, opaque: true)
                .overlay(Color.black.opacity(0.4))
            }
            Color.clear.overlay {
                Image(decorative: bild.voll, scale: 1).resizable().interpolation(.high)
                    .aspectRatio(contentMode: quelle.klein ? .fill : .fit)
            }
            .clipped()
        }
    }
}

private struct Annaeherung: ViewModifier {
    let dauer: Double?
    let los: Bool
    @Environment(\.accessibilityReduceMotion) private var ruhig

    func body(content: Content) -> some View {
        let an = dauer != nil && !ruhig
        content
            .scaleEffect(an && los ? 1.05 : 1)
            .animation(an ? .linear(duration: (dauer ?? 0) + 6) : nil, value: los)
    }
}

#if os(macOS)
struct Videoebene: NSViewRepresentable {
    let player: AVPlayer
    let fuellen: Bool

    final class Flaeche: NSView {
        let ebene = AVPlayerLayer()
        override init(frame: NSRect) {
            super.init(frame: frame)
            layer = ebene
            wantsLayer = true
        }
        required init?(coder: NSCoder) { nil }
        // Klicks gehören der Kachel oder der Bühne darunter.
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
    func makeNSView(context: Context) -> Flaeche { Flaeche() }
    func updateNSView(_ v: Flaeche, context: Context) { v.ebene.richte(player, fuellen) }
    static func dismantleNSView(_ v: Flaeche, coordinator: ()) { v.ebene.player = nil }
}

struct WebAnsicht: NSViewRepresentable {
    let adresse: URL
    func makeNSView(context: Context) -> WKWebView { WKWebView.fuerPlayer(adresse) }
    func updateNSView(_ v: WKWebView, context: Context) {}
}
#else
struct Videoebene: UIViewRepresentable {
    let player: AVPlayer
    let fuellen: Bool

    final class Flaeche: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var ebene: AVPlayerLayer { layer as! AVPlayerLayer }
    }
    func makeUIView(context: Context) -> Flaeche {
        let v = Flaeche()
        v.isUserInteractionEnabled = false
        return v
    }
    func updateUIView(_ v: Flaeche, context: Context) { v.ebene.richte(player, fuellen) }
    static func dismantleUIView(_ v: Flaeche, coordinator: ()) { v.ebene.player = nil }
}

struct WebAnsicht: UIViewRepresentable {
    let adresse: URL
    func makeUIView(context: Context) -> WKWebView { WKWebView.fuerPlayer(adresse) }
    func updateUIView(_ v: WKWebView, context: Context) {}
}
#endif

private extension AVPlayerLayer {
    func richte(_ p: AVPlayer, _ fuellen: Bool) {
        if player !== p { player = p }
        videoGravity = fuellen ? .resizeAspectFill : .resizeAspect
    }
}

/// Tippen, Wischen und Zoomen gehören der App, nicht dem fremden Player.
final class StilleWebView: WKWebView {
    #if os(macOS)
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    #endif
}

private extension WKWebView {
    /// Stößt den Player an, bis er einmal läuft.
    static let anstoss = """
    (() => { let n = 0; const t = setInterval(() => {
      const v = document.querySelector("video");
      if (v && !v.paused && v.currentTime > 0 || ++n > 40) return clearInterval(t);
      if (v && v.paused) { v.muted = true; v.play().catch(() => {}); }
    }, 500); })();
    """

    static func fuerPlayer(_ adresse: URL) -> WKWebView {
        let c = WKWebViewConfiguration()
        c.websiteDataStore = .nonPersistent()
        c.mediaTypesRequiringUserActionForPlayback = []
        #if os(iOS)
        c.allowsInlineMediaPlayback = true
        #endif
        c.userContentController.addUserScript(
            WKUserScript(source: anstoss, injectionTime: .atDocumentEnd, forMainFrameOnly: false))
        let v = StilleWebView(frame: .zero, configuration: c)
        #if os(iOS)
        v.isUserInteractionEnabled = false
        v.isOpaque = false
        v.backgroundColor = .clear
        #endif
        v.load(URLRequest(url: adresse))
        return v
    }
}
