import PDFKit
import SwiftUI

struct VorschauView: View {
    @Environment(Zentrale.self) private var zentrale
    @Environment(Suchmodell.self) private var suche
    @Environment(\.openURL) private var oeffnen
    var dokument: Dokument
    var anfrage: Suchanfrage

    enum Reiter: Hashable { case fundstellen, text, original }
    @State private var reiter = Reiter.fundstellen
    @State private var fundstellen: [Fundstelle] = []
    @State private var stellen: [Textstelle] = []
    @State private var geladen = false
    @State private var ziel: Int?
    @State private var original: URL?
    @State private var originalfehler: String?
    @State private var laedt = false
    @State private var ladeaufgabe: Task<Void, Never>?
    @State private var ordnerwahl = false

    var body: some View {
        VStack(spacing: 0) {
            kopf
            Picker("Ansicht", selection: $reiter) {
                if !fundstellen.isEmpty { Text("Fundstellen (\(fundstellen.count))").tag(Reiter.fundstellen) }
                Text("Text").tag(Reiter.text)
                Text("Original").tag(Reiter.original)
            }
            .pickerStyle(.segmented).labelsHidden().padding(.horizontal).padding(.bottom, 10)
            Divider()
            Group {
                switch reiter {
                case .fundstellen: fundstellenliste
                case .text: textansicht
                case .original: originalansicht
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .navigationTitle(dokument.name)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar { werkzeuge }
        .task(id: anfrage) { await laden() }
        // Hier und nicht an der Originalansicht: Die wechselt beim Laden ihr
        // Aussehen und bräche damit ihre eigene Aufgabe ab (bis 1.0.2 schlug
        // deshalb jeder erste Versuch fehl).
        .onChange(of: reiter, initial: true) {
            if reiter == .original, original == nil, originalfehler == nil, zentrale.originalErreichbar(dokument) { Task { await originalLaden() } }
        }
        .ordnerwahl($ordnerwahl) {
            if case .success(let u) = $0 { zentrale.zuordnen(dokument.quelle, u); Task { await originalLaden() } }
        }
    }

    private var kopf: some View {
        HStack(alignment: .top, spacing: 12) {
            Formatsymbol(endung: dokument.endung, groesse: 46)
            VStack(alignment: .leading, spacing: 4) {
                Text(dokument.name).font(.title3.bold()).textSelection(.enabled).lineLimit(3)
                if let q = zentrale.quelle(dokument.quelle) {
                    Label([q.name, Anzeige.ordner(dokument.pfad)].filter { !$0.isEmpty }.joined(separator: " › "), systemImage: q.art.symbol)
                        .font(.callout).foregroundStyle(.secondary)
                }
                Text("Geändert \(Anzeige.datum(dokument.geaendert)) · \(Anzeige.groesse(dokument.groesse))\(dokument.ocrSeiten > 0 ? " · Texterkennung auf \(dokument.ocrSeiten) Seiten" : "")")
                    .font(.caption).foregroundStyle(.secondary)
                if !dokument.fehler.isEmpty { Label(dokument.fehler, systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(.orange) }
                else if dokument.status == .ausstehend { Label("Wird noch gelesen", systemImage: "hourglass").font(.caption).foregroundStyle(.secondary) }
                else if dokument.status == .ohneText { Label("Enthält keinen erkennbaren Text", systemImage: "text.badge.xmark").font(.caption).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 0)
        }
        .padding()
    }

    // MARK: Fundstellen und Text

    private var fundstellenliste: some View {
        ScrollView {
            LazyVStack(spacing: 10) {
                ForEach(fundstellen) { f in
                    Button { springen(f) } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                if !f.bezeichnung.isEmpty { Text(f.bezeichnung).font(.caption.bold()) }
                                if f.ocr { Image(systemName: "text.viewfinder").font(.caption).accessibilityLabel("Texterkennung") }
                                Spacer()
                                Text(f.anzahl == 1 ? "1 Fundstelle" : "\(f.anzahl) Fundstellen").font(.caption).foregroundStyle(.secondary)
                            }
                            Hervorgehoben(schnipsel: f.schnipsel).multilineTextAlignment(.leading)
                        }
                        .karte()
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding()
        }
    }

    private var textansicht: some View {
        ScrollViewReader { leser in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    let markierer = Markierer(anfrage)
                    ForEach(Array(stellen.enumerated()), id: \.offset) { i, s in
                        VStack(alignment: .leading, spacing: 6) {
                            if !s.bezeichnung.isEmpty { Text(s.bezeichnung).font(.caption.bold()).foregroundStyle(.secondary) }
                            Text(Hervorgehoben.text(markierer.zerlegt(s.text))).textSelection(.enabled)
                        }
                        .id(i)
                        Divider()
                    }
                }
                .padding()
            }
            .overlay {
                if geladen, stellen.isEmpty { ContentUnavailableView("Kein Text", systemImage: "text.badge.xmark", description: Text("Zu diesem Dokument ist nur der Name im Index.")) }
            }
            .task(id: ziel) { if let ziel { leser.scrollTo(ziel, anchor: .top) } }
        }
    }

    private func springen(_ f: Fundstelle) {
        ziel = stellen.firstIndex { $0.art.rawValue == f.art && $0.nummer == f.nummer && $0.titel == f.titel }
        reiter = [.pdf, .bild].contains(Originaldokument.art(dokument.endung)) && zentrale.originalErreichbar(dokument) ? .original : .text
    }

    private func laden() async {
        guard let index = zentrale.index(dokument.quelle) else { return }
        let d = dokument, a = anfrage
        let (f, s) = await Task.detached(priority: .userInitiated) {
            ((try? Suche.fundstellen(d, a, in: index)) ?? [], (try? index.stellen(d.id)) ?? [])
        }.value
        if Task.isCancelled { return }
        fundstellen = f
        stellen = s
        geladen = true
        if f.isEmpty, reiter == .fundstellen { reiter = .text }
    }

    // MARK: Original

    @ViewBuilder private var originalansicht: some View {
        if let original {
            Originaldokument(url: original, endung: dokument.endung, markierung: markierung, hatFundstellen: !fundstellen.isEmpty) { reiter = .text }
        } else if laedt || (originalfehler == nil && zentrale.originalErreichbar(dokument)) {
            VStack(spacing: 12) {
                ProgressView()
                Text("Original wird bereitgestellt …").foregroundStyle(.secondary)
            }
        } else if !zentrale.originalErreichbar(dokument) { zuordnungshinweis }
        else {
            ContentUnavailableView {
                Label("Original nicht erreichbar", systemImage: "wifi.exclamationmark")
            } description: { Text(originalfehler ?? "") } actions: {
                Button("Erneut versuchen") { Task { await originalLaden() } }
                if zentrale.quelle(dokument.quelle)?.art != .onedriveKonto { Button("Ordner neu zuordnen") { ordnerwahl = true } }
            }
        }
    }

    private var markierung: Markierung {
        let seiten = fundstellen.filter { $0.art == Textstelle.Art.seite.rawValue }
        let gewaehlt = ziel.flatMap { stellen.indices.contains($0) ? stellen[$0].nummer : nil }
        return Markierung(anfrage: anfrage, seiten: seiten.map { .init(nummer: $0.nummer, ocr: $0.ocr) }, start: gewaehlt ?? seiten.first?.nummer ?? 1)
    }

    private var zuordnungshinweis: some View {
        let q = zentrale.quelle(dokument.quelle)
        return ContentUnavailableView {
            Label("Original auf diesem Gerät öffnen", systemImage: "folder.badge.questionmark")
        } description: {
            if q?.art == .onedriveKonto { Text("Das Dokument liegt in OneDrive (\(q?.ort ?? "")).") }
            else { Text("Der Index kommt von einem anderen Gerät. Zeige DocFinder einmal, wo der Ordner „\(q?.name ?? "")“ hier liegt (\(q?.ort ?? "")).") }
        } actions: {
            if q?.art == .onedriveKonto { if let u = URL(string: dokument.link) { Button("In OneDrive öffnen") { oeffnen(u) } } }
            else { Button("Ordner zuordnen") { ordnerwahl = true }.buttonStyle(.borderedProminent) }
        }
    }

    private func originalLaden() async {
        // Wer während des Ladens fragt, wartet auf dasselbe Ergebnis.
        if let ladeaufgabe { await ladeaufgabe.value; return }
        laedt = true
        originalfehler = nil
        let aufgabe = Task {
            do { original = try await zentrale.original(dokument) } catch { originalfehler = error.localizedDescription }
        }
        ladeaufgabe = aufgabe
        await aufgabe.value
        ladeaufgabe = nil
        laedt = false
    }

    /// Holt das Original, falls nötig, und tut etwas damit.
    private func mitOriginal(_ tun: @escaping @MainActor (URL) -> Void) {
        Task {
            if original == nil { await originalLaden() }
            if let original { tun(original) } else { zentrale.hinweis = originalfehler }
        }
    }

    @ToolbarContentBuilder private var werkzeuge: some ToolbarContent {
        ToolbarItemGroup {
            Button(suche.istGemerkt(dokument) ? "Nicht mehr merken" : "Merken", systemImage: suche.istGemerkt(dokument) ? "star.fill" : "star") {
                suche.merken(dokument)
            }
            if zentrale.originalErreichbar(dokument) {
                #if os(macOS)
                Button("Öffnen", systemImage: "arrow.up.forward.app") { mitOriginal { NSWorkspace.shared.open($0) } }
                #endif
                Button("Teilen", systemImage: "square.and.arrow.up") { mitOriginal(Teilen.zeigen) }
            }
            Menu("Mehr", systemImage: "ellipsis.circle") {
                if zentrale.originalErreichbar(dokument), zentrale.quelle(dokument.quelle)?.art != .onedriveKonto {
                    #if os(macOS)
                    Button("Im Finder zeigen", systemImage: "folder") { mitOriginal { NSWorkspace.shared.activateFileViewerSelecting([$0]) } }
                    #else
                    Button("In Dateien zeigen", systemImage: "folder") { mitOriginal(Teilen.inDateien) }
                    #endif
                }
                if let u = URL(string: dokument.link), !dokument.link.isEmpty {
                    Button("In OneDrive öffnen", systemImage: "cloud") { oeffnen(u) }
                    Button("Link kopieren", systemImage: "link") { Anzeige.kopieren(dokument.link) }
                }
                Button("Pfad kopieren", systemImage: "doc.on.doc") {
                    let ort = zentrale.quelle(dokument.quelle).map { "\($0.name)/" } ?? ""
                    Anzeige.kopieren(original.map(\.path) ?? ort + dokument.pfad)
                }
            }
        }
    }
}
