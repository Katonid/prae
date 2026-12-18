import PDFKit
import SwiftUI
import UniformTypeIdentifiers

/// Ein abgelegtes Dokument: ansehen, im Text suchen, teilen, drucken.
struct DokumentView: View {
    @State private var dokument: Ablagedokument

    @Environment(Ablage.self) private var ablage
    @Environment(\.dismiss) private var dismiss
    @AppStorage("farbig") private var farbig = false
    @AppStorage("bogen") private var bogen: Bogen = .a4

    @State private var pdf: PDFDocument?
    @State private var suche = ""
    @State private var trefferzahl = 0
    @State private var umbenennen = false
    @State private var neuerName = ""
    @State private var loeschenFragen = false
    @State private var exportieren = false
    @State private var hinweis: String?

    init(dokument: Ablagedokument) {
        _dokument = State(initialValue: dokument)
    }

    var body: some View {
        PDFAnsicht(dokument: pdf, suche: suche, treffer: $trefferzahl)
            .ignoresSafeArea(edges: .bottom)
            .navigationTitle(dokument.name)
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $suche, placement: .navigationBarDrawer(displayMode: .always), prompt: "Im Text suchen")
            .overlay(alignment: .bottom) {
                if !suche.trimmingCharacters(in: .whitespaces).isEmpty || hinweis != nil {
                    Text(hinweis ?? (trefferzahl == 0 ? "Nicht gefunden" : "\(trefferzahl) Treffer"))
                        .font(.caption.weight(.medium))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(.regularMaterial, in: Capsule())
                        .padding(.bottom, 14)
                }
            }
            .toolbar {
                ToolbarItemGroup(placement: .primaryAction) {
                    ShareLink(item: dokument.url)
                    Button("Drucken", systemImage: "printer") { Task { await drucken() } }
                    Menu("Mehr", systemImage: "ellipsis.circle") {
                        Button("Umbenennen", systemImage: "pencil") {
                            neuerName = dokument.name
                            umbenennen = true
                        }
                        Button("Text kopieren", systemImage: "doc.on.clipboard") { textKopieren() }
                        Button("In Dateien sichern …", systemImage: "folder") { exportieren = true }
                        Divider()
                        Button("Löschen", systemImage: "trash", role: .destructive) { loeschenFragen = true }
                    }
                }
            }
            .alert("Umbenennen", isPresented: $umbenennen) {
                TextField("Name", text: $neuerName)
                Button("Abbrechen", role: .cancel) {}
                Button("Sichern") {
                    if let url = try? ablage.umbenennen(dokument, in: neuerName),
                       let neu = ablage.dokumente.first(where: { $0.url == url }) {
                        dokument = neu
                    }
                }
            }
            .confirmationDialog("Dokument löschen?", isPresented: $loeschenFragen, titleVisibility: .visible) {
                Button("Löschen", role: .destructive) {
                    ablage.loeschen(dokument)
                    dismiss()
                }
            }
            .fileExporter(isPresented: $exportieren,
                          document: try? PDFDatei(url: dokument.url),
                          contentType: .pdf,
                          defaultFilename: dokument.name) { _ in }
            .task(id: dokument.url) {
                let url = dokument.url
                pdf = await Task.detached(priority: .userInitiated) { PDFDocument(url: url) }.value
            }
    }

    private func drucken() async {
        guard let daten = try? Data(contentsOf: dokument.url),
              let boegen = Druckwerk.dokumentBoegen(daten, bogen: bogen) else { return }
        _ = await Druckwerk.drucken(boegen, name: dokument.name, bogen: bogen, farbig: farbig)
    }

    private func textKopieren() {
        let text = pdf?.string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !text.isEmpty else {
            zeigen("Kein Text erkannt")
            return
        }
        UIPasteboard.general.string = text
        zeigen("Text kopiert")
    }

    private func zeigen(_ text: String) {
        hinweis = text
        Task {
            try? await Task.sleep(for: .seconds(1.8))
            hinweis = nil
        }
    }
}

/// PDFKit in SwiftUI, mit hervorgehobenen Suchtreffern.
private struct PDFAnsicht: UIViewRepresentable {
    let dokument: PDFDocument?
    let suche: String
    @Binding var treffer: Int

    func makeUIView(context: Context) -> PDFView {
        let v = PDFView()
        v.autoScales = true
        v.displayMode = .singlePageContinuous
        v.displayDirection = .vertical
        v.backgroundColor = .secondarySystemBackground
        v.pageShadowsEnabled = true
        return v
    }

    func updateUIView(_ v: PDFView, context: Context) {
        if v.document !== dokument {
            v.document = dokument
            context.coordinator.letzteSuche = ""
        }
        let s = suche.trimmingCharacters(in: .whitespaces)
        guard s != context.coordinator.letzteSuche, let dokument else { return }
        context.coordinator.letzteSuche = s
        guard !s.isEmpty else {
            v.highlightedSelections = nil
            DispatchQueue.main.async { treffer = 0 }
            return
        }
        let funde = dokument.findString(s, withOptions: [.caseInsensitive, .diacriticInsensitive])
        for f in funde { f.color = .systemYellow }
        v.highlightedSelections = funde
        if let erster = funde.first { v.go(to: erster) }
        DispatchQueue.main.async { treffer = funde.count }
    }

    func makeCoordinator() -> Koordinator { Koordinator() }

    final class Koordinator {
        var letzteSuche = ""
    }
}
