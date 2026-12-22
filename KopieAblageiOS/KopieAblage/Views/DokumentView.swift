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
    @State private var holen = false
    @State private var nacharbeit: Sitzung?
    @State private var mitUebersicht = false
    @State private var letzteNacharbeit: Sitzung?
    @State private var stand = 0
    @State private var nichtDa = false
    @State private var verschieben = false

    init(dokument: Ablagedokument) {
        _dokument = State(initialValue: dokument)
    }

    var body: some View {
        PDFAnsicht(dokument: pdf, suche: suche, treffer: $trefferzahl)
            .ignoresSafeArea(edges: .bottom)
            .overlay {
                if holen {
                    VStack(spacing: 14) {
                        Markenzeichen(groesse: 90, schweben: true)
                        Label(pdf == nil ? "Wird aus iCloud geladen …" : "Originalfotos werden geholt …",
                              systemImage: "icloud.and.arrow.down")
                            .font(.headline)
                            .symbolEffect(.pulse)
                    }
                    .padding(30)
                    .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
                    .transition(.scale(scale: 0.9).combined(with: .opacity))
                } else if nichtDa {
                    ContentUnavailableView("Noch nicht da",
                                           systemImage: "icloud.slash",
                                           description: Text("Das Dokument ließ sich nicht aus iCloud laden. Prüfe die Verbindung und öffne es noch einmal."))
                }
            }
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
                    Button("Teilen", systemImage: "square.and.arrow.up") {
                        Task { await Teilen.pdf(dokument.url, name: dokument.name, anker: .obenRechts) }
                    }
                    .disabled(pdf == nil)
                    Button("Drucken", systemImage: "printer") { Task { await drucken() } }
                    Menu("Mehr", systemImage: "ellipsis.circle") {
                        Button("Seiten ordnen, löschen, hinzufügen", systemImage: "square.grid.2x2") {
                            nachbearbeiten(uebersicht: true)
                        }
                        .disabled(pdf == nil)
                        Button("Seiten nachbearbeiten", systemImage: "crop") { nachbearbeiten() }
                            .disabled(pdf == nil)
                        Button("Umbenennen", systemImage: "pencil") {
                            neuerName = dokument.name
                            umbenennen = true
                        }
                        Button("Verschieben nach …", systemImage: "folder") { verschieben = true }
                            .disabled(pdf == nil)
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
            .sheet(isPresented: $verschieben) {
                OrdnerWahl(titel: dokument.name, aktuell: dokument.ordner) { ziel in
                    do {
                        let url = try ablage.verschieben(dokument, nach: ziel)
                        if let neu = ablage.dokumente.first(where: { $0.url == url }) { dokument = neu }
                        zeigen("Liegt jetzt in „\(Ordnerpfad.anzeige(ziel))“")
                    } catch {
                        zeigen("Ließ sich nicht verschieben")
                    }
                }
                .environment(ablage)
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
            .fullScreenCover(item: $nacharbeit, onDismiss: zurueck) { s in
                BearbeitenView(sitzung: s, seitenZuerst: mitUebersicht) { nacharbeit = nil }
                    .environment(ablage)
            }
            .task(id: "\(dokument.url.path)|\(stand)") {
                if !dokument.geladen {
                    withAnimation { holen = true }
                    let da = await ablage.bereitstellen(dokument)
                    withAnimation { holen = false }
                    guard da else { nichtDa = true; return }
                }
                nichtDa = false
                let url = dokument.url
                pdf = await Task.detached(priority: .userInitiated) { PDFDocument(url: url) }.value
            }
    }

    private func drucken() async {
        guard let daten = try? Data(contentsOf: dokument.url),
              let boegen = Druckwerk.dokumentBoegen(daten, bogen: bogen) else { return }
        _ = await Druckwerk.drucken(boegen, name: dokument.name, bogen: bogen, farbig: farbig)
    }

    /// Das abgelegte Dokument zurück in die Druckvorschau. Gibt es seine
    /// Originalfotos (eigene Kamera, Fotos — seit 1.0.3), kommen die
    /// ganzen, ungefilterten Fotos mit Ecken, Einstellung und Größe:
    /// Alles lässt sich neu setzen. Sonst die PDF-Seiten als Bild in ihrer
    /// echten Größe, Stil „Original" (sie sind schon verbessert).
    /// Beim Ablegen wird das alte Dokument ersetzt (abwählbar).
    private func nachbearbeiten(uebersicht: Bool = false) {
        guard let pdf else { return }
        mitUebersicht = uebersicht
        let kennung = Originale.kennung(in: pdf)
        let daten = pdf.dataRepresentation()
        Task {
            withAnimation { holen = kennung != nil }
            var seiten: [Eingangsbild] = []
            if let kennung {
                seiten = await Originale.laden(kennung: kennung, basis: ablage.originaleOrdner) ?? []
            }
            withAnimation { holen = false }
            if seiten.isEmpty, let daten {
                let roh = Bildeinstellung(stil: .original, schaerfe: 0)
                seiten = Eingangsleser.pdfSeiten(daten).map { e -> Eingangsbild in
                    var e = e
                    e.einstellung = roh
                    e.herkunft = .abgelegt
                    return e
                }
            }
            guard !seiten.isEmpty else {
                zeigen("Seiten ließen sich nicht lesen")
                return
            }
            let s = Sitzung()
            s.ersetzt = dokument
            s.ersetztKennung = kennung
            letzteNacharbeit = s
            nacharbeit = s
            await s.hinzufuegen(eingang: seiten)
        }
    }

    /// Nach dem Nachbearbeiten: das neue PDF zeigen (evtl. neuer Name).
    private func zurueck() {
        defer { letzteNacharbeit = nil }
        guard let url = letzteNacharbeit?.abgelegt else { return }
        if let neu = ablage.dokumente.first(where: { $0.url == url }) { dokument = neu }
        stand += 1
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
