import PDFKit
import SwiftUI
#if os(macOS)
import QuickLookUI
#else
import QuickLook
#endif

/// PDF-Seite mit markierten Suchwörtern.
struct PDFAnsicht {
    var url: URL
    var seite: Int
    var woerter: [String]

    @MainActor fileprivate func anlegen() -> PDFView {
        let v = PDFView()
        v.autoScales = true
        v.displayMode = .singlePageContinuous
        return v
    }

    @MainActor fileprivate func anwenden(_ v: PDFView, _ stand: Stand) {
        if stand.url != url {
            stand.url = url
            stand.seite = 0
            v.document = PDFDocument(url: url)
            v.autoScales = true
        }
        guard let d = v.document, stand.seite != seite, let ziel = d.page(at: seite - 1) else { return }
        stand.seite = seite
        // Nur die Zielseite absuchen: Bei tausend Seiten stünde sonst alles.
        let text = (ziel.string ?? "") as NSString
        var marken: [PDFSelection] = []
        for wort in woerter where !wort.isEmpty {
            var ab = 0
            while ab < text.length, marken.count < 200 {
                let r = text.range(of: wort, options: [.caseInsensitive, .diacriticInsensitive], range: NSRange(location: ab, length: text.length - ab))
                guard r.location != NSNotFound, r.length > 0 else { break }
                if let s = ziel.selection(for: r) { s.color = .systemYellow; marken.append(s) }
                ab = r.location + r.length
            }
        }
        v.highlightedSelections = marken
        // Erst nach dem Einmessen springen, sonst bleibt die erste Seite stehen.
        DispatchQueue.main.async {
            if let m = marken.first { v.go(to: m) } else { v.go(to: ziel) }
        }
    }

    final class Stand { var url: URL?; var seite = 0 }
    func makeCoordinator() -> Stand { Stand() }
}

#if os(macOS)
extension PDFAnsicht: NSViewRepresentable {
    func makeNSView(context: Context) -> PDFView { anlegen() }
    func updateNSView(_ v: PDFView, context: Context) { anwenden(v, context.coordinator) }
}

struct Schnellansicht: NSViewRepresentable {
    var url: URL
    func makeNSView(context: Context) -> QLPreviewView { QLPreviewView(frame: .zero, style: .normal) ?? QLPreviewView() }
    func updateNSView(_ v: QLPreviewView, context: Context) { if v.previewItem?.previewItemURL != url { v.previewItem = url as NSURL } }
    static func dismantleNSView(_ v: QLPreviewView, coordinator: ()) { v.close() }
}

@MainActor
enum Teilen {
    static func zeigen(_ url: URL) {
        guard let v = NSApp.keyWindow?.contentView else { return }
        // Unterhalb der Werkzeugleiste, rechts oben — dort sitzt der Knopf.
        NSSharingServicePicker(items: [url]).show(relativeTo: NSRect(x: v.bounds.maxX - 80, y: v.bounds.maxY - 50, width: 1, height: 1),
                                                  of: v, preferredEdge: .minY)
    }
}
#else
extension PDFAnsicht: UIViewRepresentable {
    func makeUIView(context: Context) -> PDFView { anlegen() }
    func updateUIView(_ v: PDFView, context: Context) { anwenden(v, context.coordinator) }
}

struct Schnellansicht: UIViewControllerRepresentable {
    var url: URL
    func makeUIViewController(context: Context) -> QLPreviewController {
        let c = QLPreviewController()
        c.dataSource = context.coordinator
        return c
    }
    func updateUIViewController(_ c: QLPreviewController, context: Context) {
        if context.coordinator.url != url { context.coordinator.url = url; c.reloadData() }
    }
    func makeCoordinator() -> Quelle { Quelle(url) }

    final class Quelle: NSObject, QLPreviewControllerDataSource {
        var url: URL
        init(_ u: URL) { url = u }
        func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }
        func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> any QLPreviewItem { url as NSURL }
    }
}

@MainActor
enum Teilen {
    /// Geteilt wird eine Kopie: Die URL einer Datei in iCloud Drive zeigt nur
    /// „Zusammenarbeiten“, aber keine Apps (Lehre aus Kopie & Ablage 1.0.7).
    static func zeigen(_ url: URL) {
        let ordner = Zentrale.arbeitsordner.appendingPathComponent("teilen-\(UUID().uuidString)")
        let kopie = ordner.appendingPathComponent(url.lastPathComponent)
        guard (try? FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)) != nil,
              (try? FileManager.default.copyItem(at: url, to: kopie)) != nil, let oben = oberste else { return }
        let blatt = UIActivityViewController(activityItems: [kopie], applicationActivities: nil)
        blatt.completionWithItemsHandler = { _, _, _, _ in try? FileManager.default.removeItem(at: ordner) }
        blatt.popoverPresentationController?.sourceView = oben.view
        blatt.popoverPresentationController?.sourceRect = CGRect(x: oben.view.bounds.maxX - 90, y: oben.view.safeAreaInsets.top, width: 1, height: 1)
        oben.present(blatt, animated: true)
    }

    static func inDateien(_ url: URL) {
        var u = URLComponents(url: url.deletingLastPathComponent(), resolvingAgainstBaseURL: false)
        u?.scheme = "shareddocuments"
        if let ziel = u?.url { UIApplication.shared.open(ziel) }
    }

    private static var oberste: UIViewController? {
        let szenen = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        var c = (szenen.first { $0.activationState == .foregroundActive } ?? szenen.first)?.keyWindow?.rootViewController
        while let n = c?.presentedViewController { c = n }
        return c
    }
}
#endif
