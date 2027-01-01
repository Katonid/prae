import AVFoundation
import SwiftUI
#if !os(tvOS)
import WebKit
#endif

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
    /// Ein Rundblick bleibt stehen, solange vergrößert ist.
    var angehalten = false
    @State private var schwenk = Schwenk()
    @Environment(\.accessibilityReduceMotion) private var ruhig

    private var zieht: Bool { quelle.kamera.rundblick == true && !quelle.klein && !ruhig }

    var body: some View {
        GeometryReader { g in
            let seiten = g.size.width / max(g.size.height, 1)
            ZStack {
                if quelle.klein || quelle.bild == nil {
                    quelle.kamera.verlauf.overlay(Color.nacht.opacity(quelle.klein ? 0.35 : 0.7))
                }
                webseite
                if let player = quelle.player {
                    // Auf üblichen Bildschirmen ganz füllen, der Beschnitt bleibt klein.
                    Videoebene(player: player, fuellen: quelle.klein || (1.5...2.0).contains(seiten))
                        .opacity(quelle.zustand == .da ? 1 : 0)
                        .animation(.easeOut(duration: 0.5), value: quelle.zustand)
                } else if let bild = quelle.bild {
                    Group {
                        if zieht { Rundblick(bild: bild.voll, schwenk: schwenk) } else { foto(bild) }
                    }
                        .id(quelle.bildnummer)
                        .transition(.opacity)
                }
            }
            .animation(quelle.kamera.art == .foto ? .easeInOut(duration: 1.2) : nil, value: quelle.bildnummer)
            .modifier(Annaeherung(dauer: quelle.kamera.istFoto && !zieht ? annaehern : nil, los: quelle.sichtbar))
            .frame(width: g.size.width, height: g.size.height)
            .clipped()
        }
        .onChange(of: zieht && quelle.sichtbar && !angehalten, initial: true) { _, an in schwenk.laufe(an) }
    }

    /// YouTube oder der Player des Betreibers.
    @ViewBuilder private var webseite: some View {
        #if !os(tvOS)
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
        }
        #endif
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

/// Zeit eines Schwenks. Liegt außerhalb des Bildes, damit ein neues Foto an
/// derselben Stelle weiterzieht.
private struct Schwenk {
    private var bisher = 0.0
    private(set) var seit: Date?

    mutating func laufe(_ an: Bool) {
        guard an != (seit != nil) else { return }
        if let seit { bisher += Date().timeIntervalSince(seit) }
        seit = an ? Date() : nil
    }
    func zeit(_ jetzt: Date) -> Double { bisher + (seit.map { max(0, jetzt.timeIntervalSince($0)) } ?? 0) }
}

/// Füllt die Höhe und zieht von der Mitte aus hin und her.
private struct Rundblick: View {
    let bild: CGImage
    let schwenk: Schwenk

    var body: some View {
        GeometryReader { g in
            let breite = max(g.size.width, g.size.height * CGFloat(bild.width) / CGFloat(max(bild.height, 1)))
            let weg = breite - g.size.width
            // Im Mittel sieben Hundertstel der Fensterbreite je Sekunde.
            let runde = max(20, 2 * weg / max(g.size.width * 0.07, 1))
            TimelineView(.animation(paused: schwenk.seit == nil)) { t in
                Image(decorative: bild, scale: 1).resizable().interpolation(.high).scaledToFill()
                    .frame(width: breite, height: g.size.height)
                    .offset(x: -weg * (0.5 + 0.5 * sin(schwenk.zeit(t.date) / runde * 2 * .pi)))
            }
            .frame(width: g.size.width, height: g.size.height, alignment: .leading)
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

#if !os(tvOS)
struct WebAnsicht: UIViewRepresentable {
    let adresse: URL
    func makeUIView(context: Context) -> WKWebView { WKWebView.fuerPlayer(adresse) }
    func updateUIView(_ v: WKWebView, context: Context) {}
}
#endif
#endif

private extension AVPlayerLayer {
    func richte(_ p: AVPlayer, _ fuellen: Bool) {
        if player !== p { player = p }
        videoGravity = fuellen ? .resizeAspectFill : .resizeAspect
    }
}

#if !os(tvOS)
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
#endif
