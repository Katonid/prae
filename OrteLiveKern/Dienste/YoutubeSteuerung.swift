#if !os(tvOS)
import SwiftUI
import WebKit

/// Ein Livestream im Einbettungs-Player von YouTube. Der Player meldet zu jedem
/// Bild die Aufnahmezeit (`ingestionTime`). Das ist nötig: Eingebettet beginnen
/// manche Streams zwölf Stunden in der Vergangenheit (gemessen 01.01.2027).
@MainActor
final class YoutubeSteuerung: NSObject, WKScriptMessageHandler {
    let ansicht: WKWebView
    /// Wächst nur, solange ein Bild läuft, das wirklich frisch ist.
    private(set) var schlaege = 0
    private(set) var gescheitert = false
    private var letzte = -1.0
    private var spruenge = 0
    private var letzterSprung = Date.distantPast

    private static let hoechstalter = 180.0
    /// YouTube spielt nur, wenn die einbettende Seite eine Herkunft hat.
    private static let herkunft = "https://katonid.github.io"

    init(_ kennung: String) {
        let c = WKWebViewConfiguration()
        c.websiteDataStore = .nonPersistent()
        c.mediaTypesRequiringUserActionForPlayback = []
        #if os(iOS)
        c.allowsInlineMediaPlayback = true
        #endif
        ansicht = StilleWebView(frame: CGRect(x: 0, y: 0, width: 640, height: 360), configuration: c)
        super.init()
        c.userContentController.add(Bote(self), name: "lage")
        #if os(iOS)
        ansicht.isUserInteractionEnabled = false
        ansicht.isOpaque = false
        ansicht.backgroundColor = .clear
        ansicht.scrollView.contentInsetAdjustmentBehavior = .never
        #endif
        ansicht.loadHTMLString(Self.seite(kennung), baseURL: URL(string: Self.herkunft)!)
    }

    /// Hinter anderen Fenstern hält macOS den Player phasenweise an. Das ist kein
    /// Ausfall der Kamera (gemessen 01.01.2027).
    var verdeckt: Bool {
        #if os(macOS)
        ansicht.window.map { !$0.occlusionState.contains(.visible) } ?? false
        #else
        false
        #endif
    }

    func beende() {
        ansicht.configuration.userContentController.removeScriptMessageHandler(forName: "lage")
        ansicht.loadHTMLString("", baseURL: nil)
    }

    func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) {
        guard let d = m.body as? [String: Any] else { return }
        if d["fehler"] != nil { gescheitert = true; return }
        guard let zeit = d["zeit"] as? Double, let aufnahme = d["aufnahme"] as? Double else { return }
        if Date().timeIntervalSince1970 - aufnahme > Self.hoechstalter {
            guard Date().timeIntervalSince(letzterSprung) > 5 else { return }
            letzterSprung = Date()
            spruenge += 1
            if spruenge > 4 { gescheitert = true } else { ansicht.evaluateJavaScript("sprung()") }
        } else if zeit > letzte + 0.05 {
            spruenge = 0
            schlaege += 1
        }
        letzte = zeit
    }

    private static func seite(_ kennung: String) -> String {
        """
        <!doctype html><meta name="viewport" content="width=device-width,initial-scale=1">
        <meta name="referrer" content="strict-origin-when-cross-origin">
        <style>html,body{margin:0;height:100%;background:transparent;overflow:hidden}iframe{border:0;width:100%;height:100%;display:block}</style>
        <iframe id="f" allow="autoplay; encrypted-media" referrerpolicy="strict-origin-when-cross-origin"
          src="https://www.youtube-nocookie.com/embed/\(kennung)?autoplay=1&mute=1&controls=0&playsinline=1&rel=0&disablekb=1&fs=0&enablejsapi=1&origin=\(herkunft)"></iframe>
        <script>
        const f = document.getElementById("f"), melde = o => webkit.messageHandlers.lage.postMessage(o);
        const sende = o => f.contentWindow.postMessage(JSON.stringify(o), "*");
        const befehl = (func, args = []) => sende({ event: "command", func, args });
        let hoert = false, status = -1, stand = 0, ende = 0, puffert = 0;
        // Nicht genau ans Ende: Dort hat der Player keinen Vorrat und bleibt hängen.
        function sprung() { befehl("seekTo", [ende > 60 ? ende - 20 : 1e9, true]); befehl("playVideo"); }
        addEventListener("message", e => {
          if (e.source !== f.contentWindow) return;
          let d; try { d = JSON.parse(e.data); } catch { return; }
          hoert = true;
          if (d.event === "onError") return melde({ fehler: 1 });
          const i = d.info; if (!i || typeof i !== "object") return;
          if (i.playerState !== undefined) status = i.playerState;
          const p = i.progressState;
          if (p && p.seekableEnd) ende = p.seekableEnd;
          if (p && p.ingestionTime && Date.now() - stand > 400) {
            stand = Date.now(); melde({ zeit: p.current, aufnahme: p.ingestionTime });
          }
        });
        // Anmelden, bis der Player antwortet; danach nur noch anstoßen, wenn er steht.
        setInterval(() => {
          if (!hoert) sende({ event: "listening", id: 1, channel: "widget" });
          else if (status !== 1 && status !== 3) befehl("playVideo");
          puffert = status === 3 ? puffert + 1 : 0;
          if (puffert === 7) { puffert = 0; sprung(); }
        }, 1000);
        </script>
        """
    }

    /// Der WKUserContentController hält seinen Empfänger fest.
    private final class Bote: NSObject, WKScriptMessageHandler {
        weak var ziel: YoutubeSteuerung?
        init(_ z: YoutubeSteuerung) { ziel = z }
        func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) {
            ziel?.userContentController(c, didReceive: m)
        }
    }
}

#if os(macOS)
struct YoutubeAnsicht: NSViewRepresentable {
    let steuerung: YoutubeSteuerung
    func makeNSView(context: Context) -> WKWebView { steuerung.ansicht }
    func updateNSView(_ v: WKWebView, context: Context) {}
}
#else
struct YoutubeAnsicht: UIViewRepresentable {
    let steuerung: YoutubeSteuerung
    func makeUIView(context: Context) -> WKWebView { steuerung.ansicht }
    func updateUIView(_ v: WKWebView, context: Context) {}
}
#endif
#endif
