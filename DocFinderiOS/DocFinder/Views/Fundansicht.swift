import PDFKit
import SwiftUI
import WebKit

/// Springt im geöffneten Dokument von Fundstelle zu Fundstelle.
@MainActor @Observable
final class Treffersprung {
    private(set) var anzahl = 0
    private(set) var aktuell = 0
    private(set) var sucht = false
    @ObservationIgnored var zeigen: (Int) -> Void = { _ in }

    func melden(_ n: Int, aktuell a: Int = 0, sucht s: Bool = false) {
        if anzahl != n { anzahl = n }
        if aktuell != a { aktuell = a }
        if sucht != s { sucht = s }
    }
    func weiter(_ schritt: Int) {
        guard anzahl > 0 else { return }
        aktuell = (aktuell + schritt + anzahl) % anzahl
        zeigen(aktuell)
    }
}

/// Was die Ansichten zum Markieren brauchen.
struct Markierung: Equatable {
    var anfrage: Suchanfrage
    /// Seiten mit Fundstellen laut Index; `ocr` = der Text kam aus der Texterkennung.
    var seiten: [Seite]
    /// Hierhin zuerst.
    var start: Int
    struct Seite: Equatable, Sendable { var nummer: Int; var ocr: Bool }
}

/// Das Original mit markierten Fundstellen, soweit sich das Format öffnen lässt.
struct Originaldokument: View {
    var url: URL
    var endung: String
    var markierung: Markierung
    var hatFundstellen: Bool
    var zumText: () -> Void
    @State private var sprung = Treffersprung()
    @State private var layout = false
    @State private var gescheitert = false

    enum Art { case pdf, bild, text, web, schnell }
    static func art(_ endung: String) -> Art {
        if endung == "pdf" { return .pdf }
        if Formate.bilder.contains(endung) { return .bild }
        if ["html", "htm", "xhtml"].contains(endung) { return .web }
        if ["txt", "log", "md", "markdown", "csv", "tsv", "tex", "rtf"].contains(endung) { return .text }
        #if os(macOS)
        if ["docx", "doc", "odt"].contains(endung) { return .text }
        #else
        // Apples Übersicht wandelt diese Formate in der Web-Ansicht um; der
        // Mac kann das nicht. Excel steckt dort in Unterfenstern ohne Zugriff.
        if ["docx", "docm", "doc", "pptx", "ppt"].contains(endung) { return .web }
        #endif
        return .schnell
    }
    /// Auf dem Mac zeigt die markierte Fassung von Word-Dateien keine Bilder.
    private var vereinfacht: Bool {
        #if os(macOS)
        ["docx", "doc", "odt"].contains(endung)
        #else
        false
        #endif
    }
    private var gewaehlt: Art {
        let a = Self.art(endung)
        if gescheitert || (vereinfacht && (layout || !hatFundstellen)) { return .schnell }
        return a
    }

    var body: some View {
        VStack(spacing: 0) {
            if hatFundstellen { leiste; Divider() }
            switch gewaehlt {
            case .pdf, .bild: PDFAnsicht(url: url, istBild: gewaehlt == .bild, markierung: markierung, sprung: sprung)
            case .text: Textdokument(url: url, endung: endung, markierung: markierung, sprung: sprung) { gescheitert = true }
            case .web: Webdokument(url: url, markierung: markierung, sprung: sprung) { gescheitert = true }
            case .schnell: Schnellansicht(url: url)
            }
        }
    }

    private var leiste: some View {
        HStack(spacing: 12) {
            if gewaehlt == .schnell {
                if vereinfacht, !gescheitert {
                    Text("Originallayout, ohne Markierungen").foregroundStyle(.secondary)
                } else {
                    Text("Hier nicht markierbar").lineLimit(1).foregroundStyle(.secondary)
                    Button("Im Text zeigen", action: zumText)
                }
            } else if sprung.anzahl > 0 {
                Text("Fundstelle \(sprung.aktuell + 1) von \(sprung.anzahl)").monospacedDigit()
                Button("Vorige Fundstelle", systemImage: "chevron.up") { sprung.weiter(-1) }.keyboardShortcut("g", modifiers: [.command, .shift])
                Button("Nächste Fundstelle", systemImage: "chevron.down") { sprung.weiter(1) }.keyboardShortcut("g")
                if sprung.sucht { ProgressView().controlSize(.small) }
            } else if sprung.sucht {
                ProgressView().controlSize(.small)
                Text("Fundstellen werden gesucht …").foregroundStyle(.secondary)
            } else {
                Text("Im Original nicht markierbar.").foregroundStyle(.secondary)
                Button("Im Text zeigen", action: zumText)
            }
            Spacer(minLength: 0)
            if vereinfacht, !gescheitert {
                Button(layout ? "Fundstellen markieren" : "Originallayout") { sprung.melden(0); layout.toggle() }
            }
        }
        .labelStyle(.iconOnly).font(.callout).buttonStyle(.bordered).controlSize(.small)
        .padding(.horizontal).padding(.vertical, 8)
    }
}

// MARK: PDF und Bilder

/// Eine Fundstelle auf einer Seite; `rahmen` in Seitenkoordinaten.
struct Seitenfund: Sendable {
    var seite: Int
    var lfd: Int
    var rahmen: [CGRect]
}

/// Sucht abseits des Hauptfadens mit einem EIGENEN Dokument — PDFKit
/// verträgt keine zwei Fäden am selben.
enum Seitensuche {
    static func pdf(_ url: URL, _ seite: Markierung.Seite, in pdf: PDFDocument, _ m: Markierer) -> [Seitenfund] {
        guard let s = pdf.page(at: seite.nummer - 1) else { return [] }
        let text = s.string ?? ""
        var funde: [Seitenfund] = m.bereiche(text, hoechstens: 500).enumerated().compactMap { i, b in
            guard let wahl = s.selection(for: NSRange(b, in: text)) else { return nil }
            return Seitenfund(seite: seite.nummer, lfd: i, rahmen: wahl.selectionsByLine().map { $0.bounds(for: s) }.filter { !$0.isEmpty })
        }
        if seite.ocr, let (bild, zurueck) = PDFAuszug.bildMitLage(s) {
            for r in Bildtext.rahmen(bild, m) {
                funde.append(Seitenfund(seite: seite.nummer, lfd: funde.count, rahmen: r.map { $0.applying(zurueck) }))
            }
        }
        // Gefunden laut Index, aber nicht zu orten: wenigstens die Seite zeigen.
        return funde.isEmpty ? [Seitenfund(seite: seite.nummer, lfd: 0, rahmen: [])] : funde
    }

    static func bild(_ url: URL, _ seite: Markierung.Seite, masse: CGSize, _ m: Markierer) -> [Seitenfund] {
        guard let bild = Bildtext.bild(url, seite.nummer - 1) else { return [] }
        let gross = CGAffineTransform(scaleX: masse.width, y: masse.height)
        return Bildtext.rahmen(bild, m).enumerated().map { Seitenfund(seite: seite.nummer, lfd: $0, rahmen: $1.map { $0.applying(gross) }) }
    }
}

struct PDFAnsicht {
    var url: URL
    var istBild: Bool
    var markierung: Markierung
    var sprung: Treffersprung

    @MainActor fileprivate func anlegen(_ stand: Stand) -> PDFView {
        let v = PDFView()
        v.autoScales = true
        v.displayMode = .singlePageContinuous
        stand.ansicht = v
        return v
    }

    @MainActor fileprivate func anwenden(_ stand: Stand) {
        if stand.url != url {
            stand.url = url
            stand.markierung = nil
            stand.ansicht?.document = istBild ? Self.bilddokument(url) : PDFDocument(url: url)
            if let d = stand.ansicht?.document, d.isLocked { d.unlock(withPassword: "") }
            stand.ansicht?.autoScales = true
        }
        guard stand.markierung != markierung else { return }
        stand.suchen(markierung, url, istBild, sprung)
    }

    /// Bilder bekommen eine Seite und verhalten sich dann wie ein PDF.
    private static func bilddokument(_ url: URL) -> PDFDocument? {
        let d = PDFDocument()
        for i in 0..<min(50, Bildtext.seitenzahl(url)) {
            guard let b = Bildtext.bild(url, i, kante: i == 0 ? 3000 : 1800) else { continue }
            let faktor = CGFloat(max(b.width, b.height)) / 1000
            #if os(macOS)
            let bild = NSImage(cgImage: b, size: NSSize(width: CGFloat(b.width) / faktor, height: CGFloat(b.height) / faktor))
            #else
            let bild = UIImage(cgImage: b, scale: faktor, orientation: .up)
            #endif
            if let s = PDFPage(image: bild) { d.insert(s, at: d.pageCount) }
        }
        return d.pageCount > 0 ? d : nil
    }

    @MainActor final class Stand {
        weak var ansicht: PDFView?
        var url: URL?
        var markierung: Markierung?
        private var funde: [Seitenfund] = []
        private var marken: [[PDFAnnotation]] = []
        private var gezeigt: Int?
        private var aufgabe: Task<Void, Never>?

        func suchen(_ m: Markierung, _ url: URL, _ istBild: Bool, _ sprung: Treffersprung) {
            beenden()
            markierung = m
            for a in marken.joined() { a.page?.removeAnnotation(a) }
            marken = []; funde = []; gezeigt = nil
            sprung.zeigen = { [weak self] in self?.zeigen($0) }
            sprung.melden(0, sucht: !m.seiten.isEmpty)
            // Gleich zur Seite; die Texterkennung eines Scans braucht Sekunden.
            if m.start > 1 { DispatchQueue.main.async { [weak self] in self?.seiteZeigen(m.start) } }
            guard let dokument = ansicht?.document, !m.seiten.isEmpty else { return }
            // Erst die gewünschte Seite, dann alles mit echtem Text, zuletzt
            // die Seiten, für die der Text neu erkannt werden muss.
            let folge = m.seiten.sorted { ($0.nummer != m.start ? 1 : 0, $0.ocr ? 1 : 0, $0.nummer) < ($1.nummer != m.start ? 1 : 0, $1.ocr ? 1 : 0, $1.nummer) }
            let masse = istBild ? (0..<dokument.pageCount).map { dokument.page(at: $0)?.bounds(for: .mediaBox).size ?? .zero } : []
            let (strom, zufluss) = AsyncStream.makeStream(of: [Seitenfund].self)
            let arbeit = Task.detached(priority: .userInitiated) {
                let markierer = Markierer(m.anfrage)
                let pdf = istBild ? nil : PDFDocument(url: url)
                if let pdf, pdf.isLocked { pdf.unlock(withPassword: "") }
                var summe = 0
                for s in folge where summe < 3000 && !Task.isCancelled {
                    let f = autoreleasepool {
                        if let pdf { return Seitensuche.pdf(url, s, in: pdf, markierer) }
                        return masse.indices.contains(s.nummer - 1) ? Seitensuche.bild(url, s, masse: masse[s.nummer - 1], markierer) : []
                    }
                    summe += f.count
                    if !f.isEmpty { zufluss.yield(f) }
                }
                zufluss.finish()
            }
            aufgabe = Task { [weak self] in
                await withTaskCancellationHandler {
                    for await f in strom {
                        guard let self, !Task.isCancelled else { return }
                        self.aufnehmen(f, sprung)
                    }
                } onCancel: { arbeit.cancel() }
                guard let self, !Task.isCancelled else { return }
                sprung.melden(self.funde.count, aktuell: sprung.aktuell)
            }
        }

        func beenden() { aufgabe?.cancel(); aufgabe = nil }

        private func aufnehmen(_ neue: [Seitenfund], _ sprung: Treffersprung) {
            guard let d = ansicht?.document, let erste = neue.first, let seite = d.page(at: erste.seite - 1) else { return }
            let stelle = funde.firstIndex { $0.seite > erste.seite } ?? funde.count
            let neueMarken = neue.map { f in
                f.rahmen.map { r in
                    // Nur in der Anzeige; die Datei wird nie geschrieben.
                    let a = PDFAnnotation(bounds: r.insetBy(dx: -1, dy: -1), forType: .highlight, withProperties: nil)
                    a.color = Self.gelb
                    seite.addAnnotation(a)
                    return a
                }
            }
            funde.insert(contentsOf: neue, at: stelle)
            marken.insert(contentsOf: neueMarken, at: stelle)
            let ersterFund = gezeigt == nil
            if let g = gezeigt, stelle <= g { gezeigt = g + neue.count }
            let aktuell = gezeigt ?? stelle
            sprung.melden(funde.count, aktuell: aktuell, sucht: true)
            // Erst nach dem Einmessen springen, sonst bleibt die erste Seite stehen.
            if ersterFund { gezeigt = aktuell; DispatchQueue.main.async { [weak self] in self?.zeigen(self?.gezeigt ?? 0) } }
        }

        private static let gelb = Farbe.systemYellow.withAlphaComponent(0.55)
        private static let orange = Farbe.systemOrange.withAlphaComponent(0.8)
        #if os(macOS)
        private typealias Farbe = NSColor
        #else
        private typealias Farbe = UIColor
        #endif

        private func zeigen(_ i: Int) {
            guard let v = ansicht, funde.indices.contains(i), let seite = v.document?.page(at: funde[i].seite - 1) else { return }
            if let g = gezeigt, marken.indices.contains(g) { for a in marken[g] { a.color = Self.gelb } }
            gezeigt = i
            for a in marken[i] { a.color = Self.orange }
            if let r = funde[i].rahmen.first { v.go(to: r.insetBy(dx: -40, dy: -90), on: seite) } else { v.go(to: seite) }
            #if os(macOS)
            v.needsDisplay = true
            #else
            v.setNeedsDisplay()
            #endif
        }
        private func seiteZeigen(_ n: Int) { if let s = ansicht?.document?.page(at: n - 1) { ansicht?.go(to: s) } }
    }
    @MainActor func makeCoordinator() -> Stand { Stand() }
}

// MARK: Text und Word

/// Reiner Text, RTF und (auf dem Mac) Word: Apples Textansicht mit Marken.
struct Textdokument {
    var url: URL
    var endung: String
    var markierung: Markierung
    var sprung: Treffersprung
    var gescheitert: () -> Void

    /// Darüber wird die Textansicht zäh; dann lieber die Übersicht.
    private static let hoechstens = 3_000_000

    @MainActor fileprivate static func inhalt(_ url: URL, _ endung: String) -> NSAttributedString? {
        if endung != "rtf", Formatgruppe.zu(endung) != nil, !["docx", "doc", "odt"].contains(endung) {
            guard let d = try? Klartext.daten(url), d.count < hoechstens else { return nil }
            #if os(macOS)
            let schrift = NSFont.monospacedSystemFont(ofSize: 13, weight: .regular)
            #else
            let schrift = UIFont.monospacedSystemFont(ofSize: 14, weight: .regular)
            #endif
            return NSAttributedString(string: Klartext.dekodieren(d), attributes: [.font: schrift])
        }
        guard let a = try? NSAttributedString(url: url, options: [:], documentAttributes: nil), a.length > 0, a.length < hoechstens else { return nil }
        return a
    }

    @MainActor final class Stand {
        var url: URL?
        var markierung: Markierung?
        var bereiche: [NSRange] = []
        var gezeigt: Int?

        /// Liefert den Text mit gelben Marken.
        func vorbereiten(_ roh: NSAttributedString, _ m: Markierung) -> NSAttributedString {
            markierung = m
            let text = roh.string
            bereiche = Markierer(m.anfrage).bereiche(text, hoechstens: 3000).map { NSRange($0, in: text) }
            gezeigt = nil
            let a = NSMutableAttributedString(attributedString: roh)
            for b in bereiche { a.addAttribute(.backgroundColor, value: Self.gelb, range: b) }
            return a
        }
        func wechseln(_ i: Int, _ text: NSTextStorage) -> NSRange? {
            guard bereiche.indices.contains(i), NSMaxRange(bereiche[i]) <= text.length else { return nil }
            if let g = gezeigt, bereiche.indices.contains(g) { text.addAttribute(.backgroundColor, value: Self.gelb, range: bereiche[g]) }
            text.addAttribute(.backgroundColor, value: Self.orange, range: bereiche[i])
            gezeigt = i
            return bereiche[i]
        }
        #if os(macOS)
        static let gelb = NSColor.systemYellow, orange = NSColor.systemOrange
        #else
        static let gelb = UIColor.systemYellow, orange = UIColor.systemOrange
        #endif
    }
    @MainActor func makeCoordinator() -> Stand { Stand() }

    /// Immer schwarz auf weiß wie Papier: Word-Dateien bringen feste Farben mit.
    @MainActor fileprivate func fuellen(_ stand: Stand, setzen: (NSAttributedString) -> Void, zeigen: @escaping @MainActor (Int) -> Void) {
        guard stand.url != url || stand.markierung != markierung else { return }
        stand.url = url
        guard let roh = Self.inhalt(url, endung) else {
            stand.markierung = markierung
            DispatchQueue.main.async { gescheitert() }
            return
        }
        setzen(stand.vorbereiten(roh, markierung))
        let n = stand.bereiche.count, sprung = sprung
        sprung.zeigen = zeigen
        DispatchQueue.main.async { sprung.melden(n); if n > 0 { zeigen(0) } }
    }
}

// MARK: Web

/// HTML überall; Word und PowerPoint auf iPhone und iPad. Markiert wird mit
/// „CSS Highlights“ — die Seite selbst bleibt unverändert.
struct Webdokument {
    var url: URL
    var markierung: Markierung
    var sprung: Treffersprung
    var gescheitert: () -> Void

    @MainActor fileprivate func anlegen(_ stand: Stand) -> WKWebView {
        let k = WKWebViewConfiguration()
        k.defaultWebpagePreferences.allowsContentJavaScript = false
        k.websiteDataStore = .nonPersistent()
        let w = WKWebView(frame: .zero, configuration: k)
        w.navigationDelegate = stand
        stand.ansicht = w
        return w
    }
    @MainActor fileprivate func anwenden(_ stand: Stand) {
        stand.gescheitert = gescheitert
        if stand.url != url { stand.url = url; stand.markierung = markierung; stand.laden(url, sprung) }
        else if stand.markierung != markierung { stand.markierung = markierung; stand.markieren() }
    }

    @MainActor final class Stand: NSObject, WKNavigationDelegate {
        weak var ansicht: WKWebView?
        var url: URL?
        var markierung: Markierung?
        var gescheitert: () -> Void = {}
        private var sprung: Treffersprung?
        private var fertig = false
        private var frist: Task<Void, Never>?

        /// Nichts nachladen: Fremde Bilder verrieten, dass gelesen wird.
        /// Je Muster eine Regel — ein „oder“ kennen diese Filter nicht.
        private static let sperre = "[" + ["^https?:", "^wss?:", "^ftp:"].map {
            "{\"trigger\":{\"url-filter\":\"\($0)\"},\"action\":{\"type\":\"block\"}}"
        }.joined(separator: ",") + "]"

        func laden(_ url: URL, _ s: Treffersprung) {
            sprung = s
            fertig = false
            s.zeigen = { [weak self] in self?.zeigen($0) }
            s.melden(0, sucht: true)
            frist?.cancel()
            frist = Task { [weak self] in
                guard let regeln = try? await WKContentRuleListStore.default().compileContentRuleList(forIdentifier: "nurOertlich", encodedContentRuleList: Self.sperre)
                else { self?.aufgeben(); return }
                guard let self, let w = self.ansicht else { return }
                w.configuration.userContentController.add(regeln)
                w.loadFileURL(url, allowingReadAccessTo: url)
                try? await Task.sleep(for: .seconds(25))
                if !Task.isCancelled, !self.fertig { self.aufgeben() }
            }
        }
        func beenden() { frist?.cancel(); ansicht?.stopLoading() }

        private func aufgeben() { guard !fertig else { return }; fertig = true; frist?.cancel(); gescheitert() }
        func webView(_ w: WKWebView, didFail n: WKNavigation!, withError e: any Error) { aufgeben() }
        func webView(_ w: WKWebView, didFailProvisionalNavigation n: WKNavigation!, withError e: any Error) { aufgeben() }
        func webView(_ w: WKWebView, didFinish n: WKNavigation!) { fertig = true; frist?.cancel(); markieren() }
        func webView(_ w: WKWebView, decidePolicyFor a: WKNavigationAction) async -> WKNavigationActionPolicy {
            a.navigationType == .linkActivated && a.request.url?.isFileURL != true ? .cancel : .allow
        }

        private static let welt = WKContentWorld.world(name: "docfinder")
        /// Aller sichtbarer Text; Wörter dürfen über Formatwechsel hinweggehen.
        private static let sammeln = """
            const weg = /^(SCRIPT|STYLE|NOSCRIPT|TITLE)$/i, block = 'p,div,li,td,th,tr,h1,h2,h3,h4,h5,h6,section,article,pre,blockquote,body';
            const gang = document.createTreeWalker(document.body || document.documentElement, NodeFilter.SHOW_TEXT);
            let text = '', knoten = [], vorher = null, n;
            while (n = gang.nextNode()) {
                const e = n.parentElement;
                if (!e || weg.test(e.tagName)) continue;
                const b = e.closest(block);
                if (vorher && b !== vorher) text += '\\n';
                vorher = b;
                knoten.push([text.length, n]);
                text += n.data;
            }
            window.dfKnoten = knoten;
            return text;
            """
        private static let faerben = """
            const k = window.dfKnoten;
            const suche = p => { let a = 0, b = k.length - 1; while (a < b) { const m = (a + b + 1) >> 1; if (k[m][0] <= p) a = m; else b = m - 1; } return k[a]; };
            window.dfBereiche = bereiche.map(([von, bis]) => {
                const x = suche(von), y = suche(bis - 1), r = new Range();
                r.setStart(x[1], Math.min(von - x[0], x[1].length));
                r.setEnd(y[1], Math.min(bis - y[0], y[1].length));
                return r;
            });
            if (!window.dfStil) {
                window.dfStil = new CSSStyleSheet();
                window.dfStil.replaceSync('::highlight(df){background-color:#ffe14d;color:#000}::highlight(dfaktuell){background-color:#ff9f0a;color:#000}');
                document.adoptedStyleSheets = [...document.adoptedStyleSheets, window.dfStil];
            }
            CSS.highlights.set('df', new Highlight(...window.dfBereiche));
            return CSS.highlights.get('df').size;
            """
        private static let springen = """
            const r = window.dfBereiche[i];
            if (!r) return;
            const h = new Highlight(r); h.priority = 1;
            CSS.highlights.set('dfaktuell', h);
            r.startContainer.parentElement.scrollIntoView({block: 'center'});
            """

        func markieren() {
            guard fertig, let w = ansicht, let m = markierung, let s = sprung else { return }
            Task {
                let text = try? await w.callAsyncJavaScript(Self.sammeln, contentWorld: Self.welt) as? String
                guard let text, self.markierung == m else { s.melden(0); return }
                let b = await Task.detached { Markierer(m.anfrage).bereiche(text, hoechstens: 3000).map { NSRange($0, in: text) } }.value
                let zahlen = b.map { [$0.location, NSMaxRange($0)] }
                let n = (try? await w.callAsyncJavaScript(Self.faerben, arguments: ["bereiche": zahlen], contentWorld: Self.welt)) as? Int ?? 0
                guard self.markierung == m else { return }
                s.melden(n)
                if n > 0 { self.zeigen(0) }
            }
        }
        private func zeigen(_ i: Int) {
            guard let w = ansicht else { return }
            Task { _ = try? await w.callAsyncJavaScript(Self.springen, arguments: ["i": i], contentWorld: Self.welt) }
        }
    }
    @MainActor func makeCoordinator() -> Stand { Stand() }
}

// MARK: Anbindung an Mac und iPhone

#if os(macOS)
extension PDFAnsicht: NSViewRepresentable {
    func makeNSView(context: Context) -> PDFView { anlegen(context.coordinator) }
    func updateNSView(_ v: PDFView, context: Context) { let s = context.coordinator; DispatchQueue.main.async { anwenden(s) } }
    static func dismantleNSView(_ v: PDFView, coordinator: Stand) { coordinator.beenden() }
}
extension Webdokument: NSViewRepresentable {
    func makeNSView(context: Context) -> WKWebView { anlegen(context.coordinator) }
    func updateNSView(_ v: WKWebView, context: Context) { let s = context.coordinator; DispatchQueue.main.async { anwenden(s) } }
    static func dismantleNSView(_ v: WKWebView, coordinator: Stand) { coordinator.beenden() }
}
extension Textdokument: NSViewRepresentable {
    func makeNSView(context: Context) -> NSScrollView {
        let rolle = NSTextView.scrollableTextView()
        rolle.appearance = NSAppearance(named: .aqua)
        if let t = rolle.documentView as? NSTextView {
            t.isEditable = false
            t.isSelectable = true
            t.drawsBackground = true
            t.backgroundColor = .white
            t.textContainerInset = NSSize(width: 24, height: 24)
        }
        return rolle
    }
    func updateNSView(_ rolle: NSScrollView, context: Context) {
        guard let t = rolle.documentView as? NSTextView, let ablage = t.textStorage else { return }
        let stand = context.coordinator
        fuellen(stand) { ablage.setAttributedString($0) } zeigen: { [weak t, weak stand] i in
            guard let t, let ablage = t.textStorage, let r = stand?.wechseln(i, ablage) else { return }
            let umfeld = NSRange(location: r.location, length: min(ablage.length - r.location, r.length + 300))
            t.scrollRangeToVisible(umfeld)
            t.scrollRangeToVisible(r)
            t.showFindIndicator(for: r)
        }
    }
}
#else
extension PDFAnsicht: UIViewRepresentable {
    func makeUIView(context: Context) -> PDFView { anlegen(context.coordinator) }
    func updateUIView(_ v: PDFView, context: Context) { let s = context.coordinator; DispatchQueue.main.async { anwenden(s) } }
    static func dismantleUIView(_ v: PDFView, coordinator: Stand) { coordinator.beenden() }
}
extension Webdokument: UIViewRepresentable {
    func makeUIView(context: Context) -> WKWebView { anlegen(context.coordinator) }
    func updateUIView(_ v: WKWebView, context: Context) { let s = context.coordinator; DispatchQueue.main.async { anwenden(s) } }
    static func dismantleUIView(_ v: WKWebView, coordinator: Stand) { coordinator.beenden() }
}
extension Textdokument: UIViewRepresentable {
    func makeUIView(context: Context) -> UITextView {
        let t = UITextView()
        t.isEditable = false
        t.overrideUserInterfaceStyle = .light
        t.backgroundColor = .white
        t.textContainerInset = UIEdgeInsets(top: 20, left: 14, bottom: 20, right: 14)
        return t
    }
    func updateUIView(_ t: UITextView, context: Context) {
        let stand = context.coordinator
        fuellen(stand) { t.attributedText = $0 } zeigen: { [weak t, weak stand] i in
            guard let t, let r = stand?.wechseln(i, t.textStorage) else { return }
            t.scrollRangeToVisible(NSRange(location: r.location, length: min(t.textStorage.length - r.location, r.length + 300)))
            t.scrollRangeToVisible(r)
        }
    }
}
#endif
