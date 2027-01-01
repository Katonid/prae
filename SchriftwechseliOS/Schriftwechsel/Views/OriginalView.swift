import SwiftUI
import WebKit

/// Die Mail, wie der Absender sie gestaltet hat. Ohne JavaScript, und aus dem
/// Netz lädt nichts nach — Zählpixel verrieten sonst das Öffnen.
struct OriginalView: View {
    @Environment(Zentrale.self) private var zentrale
    @Environment(\.dismiss) private var schliessen
    var mail: Mailzeile
    @State private var html: String?
    @State private var fehler: String?
    @State private var ausDemNetz = false

    var body: some View {
        NavigationStack {
            Group {
                if let html { Webansicht(html: Self.seite(html, ausDemNetz: ausDemNetz)) }
                else if let fehler { ContentUnavailableView("Nicht geladen", systemImage: "exclamationmark.triangle", description: Text(fehler)) }
                else { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity) }
            }
            .navigationTitle(mail.titel)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Fertig") { schliessen() } }
                if let html, !ausDemNetz, html.range(of: "src\\s*=\\s*[\"']?https?:", options: [.regularExpression, .caseInsensitive]) != nil {
                    ToolbarItem(placement: .automatic) { Button("Bilder laden") { ausDemNetz = true }.help("Der Absender kann dadurch erfahren, dass du die Mail ansiehst.") }
                }
            }
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
        }
        #if os(macOS)
        .frame(minWidth: 680, idealWidth: 820, minHeight: 520, idealHeight: 680)
        #endif
        .task { await laden() }
    }

    private func laden() async {
        do {
            let l = try zentrale.lader(mail.konto)
            var s = ""
            for t in mail.aufbau.original {
                let text = Kodierung.text([UInt8](try await l.teil(ordner: mail.ordner, nummer: mail.nummer, t)), zeichensatz: t.zeichensatz)
                s += t.art == "text/html" ? text : "<pre style='white-space:pre-wrap;font:inherit'>" + text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;") + "</pre>"
            }
            for b in mail.aufbau.eingebettet where s.contains("cid:\(b.kennung)") {
                let d = try await l.teil(ordner: mail.ordner, nummer: mail.nummer, b)
                s = s.replacingOccurrences(of: "cid:\(b.kennung)", with: "data:\(b.art);base64,\(d.base64EncodedString())")
            }
            html = s
        } catch { if !(error is CancellationError) { fehler = error.localizedDescription } }
    }

    private static func seite(_ html: String, ausDemNetz: Bool) -> String {
        // Die erste Richtlinie gilt; eine in der Mail kann sie nur verschärfen.
        "<!DOCTYPE html><meta charset='utf-8'><meta http-equiv='Content-Security-Policy' content=\"default-src 'none'; style-src 'unsafe-inline'; img-src data:\(ausDemNetz ? " https: http:" : "")\">"
            + "<meta name='viewport' content='width=device-width'><meta name='referrer' content='no-referrer'><style>body{font:-apple-system-body;margin:16px;background:#fff;color:#000}img{max-width:100%}</style>" + html
    }
}

private struct Webansicht {
    var html: String

    @MainActor final class Waechter: NSObject, WKNavigationDelegate {
        var geladen = ""
        func webView(_ w: WKWebView, decidePolicyFor a: WKNavigationAction) async -> WKNavigationActionPolicy {
            if a.navigationType == .linkActivated, let u = a.request.url, ["http", "https", "mailto"].contains(u.scheme?.lowercased()) {
                #if os(macOS)
                NSWorkspace.shared.open(u)
                #else
                await UIApplication.shared.open(u)
                #endif
                return .cancel
            }
            return a.request.url?.absoluteString == "about:blank" ? .allow : .cancel
        }
    }
    @MainActor func bauen(_ c: Waechter) -> WKWebView {
        let k = WKWebViewConfiguration()
        k.websiteDataStore = .nonPersistent()
        k.defaultWebpagePreferences.allowsContentJavaScript = false
        let w = WKWebView(frame: .zero, configuration: k)
        w.navigationDelegate = c
        return w
    }
    @MainActor func setzen(_ w: WKWebView, _ c: Waechter) { if c.geladen != html { c.geladen = html; w.loadHTMLString(html, baseURL: nil) } }
}

#if os(macOS)
extension Webansicht: NSViewRepresentable {
    func makeCoordinator() -> Waechter { Waechter() }
    func makeNSView(context: Context) -> WKWebView { bauen(context.coordinator) }
    func updateNSView(_ w: WKWebView, context: Context) { setzen(w, context.coordinator) }
}
#else
extension Webansicht: UIViewRepresentable {
    func makeCoordinator() -> Waechter { Waechter() }
    func makeUIView(context: Context) -> WKWebView { bauen(context.coordinator) }
    func updateUIView(_ w: WKWebView, context: Context) { setzen(w, context.coordinator) }
}
#endif
