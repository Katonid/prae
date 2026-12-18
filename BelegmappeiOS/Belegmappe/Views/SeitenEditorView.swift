import PDFKit
import PhotosUI
import SwiftUI
import VisionKit

/// Die Seiten einer schon erfassten Rechnung nachträglich ändern (Ansage
/// des Nutzers, 12/2026): eine vergessene Seite nachscannen, eine falsch
/// gescannte löschen, drehen, umstellen — und seit 1.0.20 die Ecken einer
/// Seite nachträglich neu setzen und das Blatt gerade ziehen (`EckenView`).
///
/// Neue Seiten werden gelesen; was die Rechnung bisher NICHT wusste (oft
/// stehen IBAN und Gesamtbetrag erst auf Seite 2), wird ergänzt. Was schon
/// eingetragen war, bleibt unangetastet.
struct SeitenEditorView: View {
    @Environment(Belegwerk.self) private var werk
    @Environment(\.dismiss) private var schliessen
    let rechnung: Rechnung
    let scan: URL

    struct Seite: Identifiable {
        let id = UUID()
        var vorschau: UIImage
        /// Seite des bisherigen PDFs — oder ein neues Bild.
        var alt: Int?
        /// Neues Bild. Mit `alt` zusammen: eine bisherige Seite, gerade
        /// gezogen — sie behält ihre Angaben (Art, Format) und wird nicht
        /// neu gelesen.
        var neu: UIImage?
        var istNeu: Bool { neu != nil && alt == nil }
        var zurechtgerueckt: Bool { neu != nil && alt != nil }
        var drehung = 0
    }

    @State private var seiten: [Seite] = []
    @State private var dokument: PDFDocument?
    @State private var scanner = false
    @State private var fotosOffen = false
    @State private var fotoauswahl: [PhotosPickerItem] = []
    @State private var dateienOffen = false
    @State private var sichert = false
    @State private var eckenAuftrag: EckenAuftrag?
    @State private var laedtBild: UUID?

    struct EckenAuftrag: Identifiable {
        let id: UUID
        let bild: UIImage
    }

    private var geaendert: Bool {
        seiten.count != dokument?.pageCount
            || seiten.enumerated().contains { i, s in s.alt != i || s.drehung != 0 || s.neu != nil }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(Array(seiten.enumerated()), id: \.element.id) { i, s in
                        zeile(s, nummer: i + 1)
                            .swipeActions(edge: .leading) {
                                Button { drehen(s.id) } label: { Label("Drehen", systemImage: "rotate.right") }
                                    .tint(Stil.petrol)
                                Button { eckenOeffnen(s.id) } label: { Label("Ecken", systemImage: "crop") }
                                    .tint(Stil.violett)
                            }
                    }
                    .onDelete { stellen in
                        guard seiten.count - stellen.count >= 1 else { return }
                        withAnimation { seiten.remove(atOffsets: stellen) }
                    }
                    .onMove { von, nach in seiten.move(fromOffsets: von, toOffset: nach) }
                } footer: {
                    Text("Zum Umstellen an den Griffen ziehen, zum Löschen nach links wischen, zum Drehen nach rechts. Mit \(Image(systemName: "crop")) die Ecken einer Seite neu setzen und das Blatt gerade ziehen. Die letzte Seite lässt sich nicht löschen.")
                }

                Section {
                    if VNDocumentCameraViewController.isSupported {
                        Button { scanner = true } label: { Label("Seite scannen", systemImage: "doc.viewfinder") }
                    }
                    Button { fotosOffen = true } label: { Label("Aus Fotos", systemImage: "photo.on.rectangle") }
                    Button { dateienOffen = true } label: { Label("Aus Dateien", systemImage: "folder") }
                } header: {
                    Text("Seiten hinzufügen")
                }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle("Seiten")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { schliessen() } }
                ToolbarItem(placement: .confirmationAction) {
                    if sichert {
                        ProgressView()
                    } else {
                        Button("Sichern") { Task { await sichern() } }
                            .fontWeight(.bold)
                            .disabled(!geaendert || seiten.isEmpty)
                    }
                }
            }
            .overlay { if dokument == nil { ProgressView() } }
        }
        .interactiveDismissDisabled(geaendert)
        .task { await laden() }
        .fullScreenCover(isPresented: $scanner) {
            Dokumentscanner { bilder in
                scanner = false
                hinzufuegen(bilder, entzerren: false)
            } abbruch: {
                scanner = false
            }
            .ignoresSafeArea()
        }
        .fullScreenCover(item: $eckenAuftrag) { auftrag in
            EckenView(bild: auftrag.bild) { gerade in
                eckenAuftrag = nil
                eckenUebernehmen(auftrag.id, gerade)
            } abbruch: {
                eckenAuftrag = nil
            }
        }
        .photosPicker(isPresented: $fotosOffen, selection: $fotoauswahl, maxSelectionCount: 12, matching: .images)
        .onChange(of: fotoauswahl) { _, neu in
            guard !neu.isEmpty else { return }
            Task {
                var bilder: [UIImage] = []
                for e in neu {
                    if let d = try? await e.loadTransferable(type: Data.self), let b = UIImage(data: d) { bilder.append(b) }
                }
                fotoauswahl = []
                hinzufuegen(bilder, entzerren: true)
            }
        }
        .fileImporter(isPresented: $dateienOffen, allowedContentTypes: [.pdf, .image], allowsMultipleSelection: true) { ergebnis in
            guard case .success(let urls) = ergebnis else { return }
            var bilder: [UIImage] = []
            for url in urls {
                let zugriff = url.startAccessingSecurityScopedResource()
                defer { if zugriff { url.stopAccessingSecurityScopedResource() } }
                guard let d = try? Data(contentsOf: url) else { continue }
                if d.starts(with: Array("%PDF".utf8)) {
                    bilder += PDFWerk.seitenbilder(d, breite: 2000)
                } else if let b = UIImage(data: d) {
                    bilder.append(b)
                }
            }
            hinzufuegen(bilder, entzerren: false)
        }
    }

    private func zeile(_ s: Seite, nummer: Int) -> some View {
        HStack(spacing: 14) {
            Image(uiImage: s.vorschau)
                .resizable()
                .scaledToFit()
                .rotationEffect(.degrees(Double(s.drehung)))
                .frame(width: 64, height: 84)
                .background(Color(.tertiarySystemFill))
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text("Seite \(nummer)").font(.body.weight(.semibold))
                if s.istNeu {
                    Label("neu", systemImage: "sparkles").font(.caption.weight(.semibold)).foregroundStyle(Stil.violett)
                } else if s.zurechtgerueckt {
                    Label("gerade gezogen", systemImage: "crop").font(.caption.weight(.semibold)).foregroundStyle(Stil.violett)
                }
                if s.drehung != 0 {
                    Text("gedreht um \(s.drehung)°").font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            if laedtBild == s.id {
                ProgressView()
            } else {
                Button { eckenOeffnen(s.id) } label: {
                    Image(systemName: "crop").font(.title3)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Ecken von Seite \(nummer) setzen")
            }
            Button { drehen(s.id) } label: {
                Image(systemName: "rotate.right").font(.title3)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Seite \(nummer) drehen")
        }
    }

    private func drehen(_ id: UUID) {
        guard let i = seiten.firstIndex(where: { $0.id == id }) else { return }
        withAnimation(.spring) { seiten[i].drehung = (seiten[i].drehung + 90) % 360 }
    }

    // MARK: Ecken

    /// Holt die Seite in voller Größe (gedreht, wie sie in der Liste
    /// steht) und öffnet den Eckeneditor.
    private func eckenOeffnen(_ id: UUID) {
        guard laedtBild == nil, let i = seiten.firstIndex(where: { $0.id == id }) else { return }
        let s = seiten[i]
        let seite = s.alt.flatMap { dokument?.page(at: $0) }
        laedtBild = id
        Task {
            let bild = await Task.detached(priority: .userInitiated) { () -> UIImage? in
                var b: UIImage?
                if let neu = s.neu {
                    b = neu
                } else if let seite {
                    b = PDFWerk.bild(von: seite, breite: 2000)
                }
                guard var fertig = b else { return nil }
                for _ in 0..<(s.drehung / 90) { fertig = PDFWerk.gedreht(fertig) }
                return Bildwerk.aufrecht(fertig)
            }.value
            laedtBild = nil
            if let bild { eckenAuftrag = EckenAuftrag(id: id, bild: bild) }
        }
    }

    /// Das gerade gezogene Bild ersetzt die Seite; die Drehung steckt schon
    /// darin. Eine bisherige Seite bleibt mit `alt` verbunden.
    private func eckenUebernehmen(_ id: UUID, _ bild: UIImage) {
        guard let i = seiten.firstIndex(where: { $0.id == id }) else { return }
        let vorschau = Bildwerk.verkleinert(bild, kante: 300)
        withAnimation(.spring) {
            seiten[i].neu = Bildwerk.verkleinert(bild)
            seiten[i].vorschau = vorschau
            seiten[i].drehung = 0
        }
    }

    // MARK: Laden und Hinzufügen

    private func laden() async {
        guard dokument == nil else { return }
        let url = scan
        let geladen = await Task.detached(priority: .userInitiated) { () -> (PDFDocument?, [UIImage]) in
            guard let d = PDFDocument(url: url) else { return (nil, []) }
            let bilder = (0..<d.pageCount).compactMap { i in d.page(at: i).flatMap { PDFWerk.bild(von: $0, breite: 200) } }
            return (d, bilder)
        }.value
        dokument = geladen.0
        seiten = geladen.1.enumerated().map { Seite(vorschau: $1, alt: $0) }
    }

    private func hinzufuegen(_ bilder: [UIImage], entzerren: Bool) {
        guard !bilder.isEmpty else { return }
        Task {
            for b in bilder {
                var gerade = b
                if entzerren { gerade = await Bildwerk.entzerrt(b) }
                let fertig = Bildwerk.anwenden(werk.einstellungen.filter, auf: Bildwerk.verkleinert(gerade))
                withAnimation(.spring) {
                    seiten.append(Seite(vorschau: fertig, alt: nil, neu: fertig))
                }
            }
        }
    }

    // MARK: Sichern

    private func sichern() async {
        guard let dokument else { return }
        sichert = true
        let art = rechnung.art
        let folge = seiten
        let ergebnis = await Task.detached(priority: .userInitiated) { () -> (Data?, [UIImage]) in
            let neu = PDFDocument()
            var neueBilder: [UIImage] = []
            for s in folge {
                var seite: PDFPage?
                if let bild = s.neu {
                    if s.alt == nil { neueBilder.append(bild) }
                    var b = bild
                    for _ in 0..<(s.drehung / 90) { b = PDFWerk.gedreht(b) }
                    seite = PDFDocument(data: PDFWerk.pdf(aus: [b], art: art))?.page(at: 0)
                } else if let i = s.alt, let alt = dokument.page(at: i) {
                    if s.drehung == 0 {
                        seite = alt.copy() as? PDFPage
                    } else if var b = PDFWerk.bild(von: alt, breite: 2000) {
                        // Gedreht wird das Bild, nicht die Seite: Eine gedrehte
                        // Seite (`rotation`) zeigt nicht jede App richtig.
                        for _ in 0..<(s.drehung / 90) { b = PDFWerk.gedreht(b) }
                        seite = PDFDocument(data: PDFWerk.pdf(aus: [b], art: art))?.page(at: 0)
                    }
                }
                if let seite { neu.insert(seite, at: neu.pageCount) }
            }
            return (neu.pageCount > 0 ? neu.dataRepresentation() : nil, neueBilder)
        }.value
        guard var daten = ergebnis.0 else {
            sichert = false
            return
        }
        var r = werk.rechnung(rechnung.id) ?? rechnung
        // Neue Seiten lesen — je Seite, um sie einzuordnen.
        var neueTexte: [String] = []
        if !ergebnis.1.isEmpty { neueTexte = await Texterkennung.seiten(aus: ergebnis.1) }
        // Angaben je Seite in der neuen Reihenfolge: Alte Seiten behalten
        // ihre (Art und Format), neue werden erkannt.
        let groessen = PDFWerk.seitengroessen(daten)
        var angaben: [Blatt] = []
        var lesbar: [String] = []
        var n = 0
        for (k, s) in folge.enumerated() {
            let g = k < groessen.count ? groessen[k] : CGSize(width: 595, height: 842)
            if s.istNeu {
                let text = n < neueTexte.count ? neueTexte[n] : ""
                n += 1
                let art = Seitenart.erkennen(text: text, breite: Double(g.width), hoehe: Double(g.height),
                                             vorherige: angaben.last?.art, belegart: r.art)
                angaben.append(Blatt(art: art, format: Papierformat.vorschlag(fuer: art, breite: Double(g.width),
                                                                              hoehe: Double(g.height))))
                if art.zaehltFuerLeser { lesbar.append(text) }
            } else if let i = s.alt {
                angaben.append(r.blatt(i))
            }
        }
        // Jede Seite in ihre Größe bringen (neue und gedrehte vor allem).
        let roh = daten
        let fertig = angaben
        daten = await Task.detached(priority: .userInitiated) {
            PDFWerk.formatieren(roh, blaetter: fertig)
        }.value
        r.blaetter = angaben
        r.format = nil
        r.formatBreiteMM = nil
        // Nur ergänzen, was bisher fehlte — und nur aus neuen Seiten, die
        // Rechnung oder Quittung sind (eine nachgereichte Verordnung soll
        // kein Datum stellen).
        let zusatz = neueTexte.joined(separator: "\n\n")
        var ergaenzt: [String] = []
        if !lesbar.isEmpty {
            ergaenzt = ergaenzen(&r, aus: lesbar.joined(separator: "\n\n"))
        }
        werk.scanErsetzen(daten, seiten: PDFWerk.seitenzahl(daten), rechnung: r, zusatztext: zusatz)
        werk.meldung = ergaenzt.isEmpty
            ? .init(text: "Seiten gesichert", symbol: "doc.on.doc.fill")
            : .init(text: "Seiten gesichert · ergänzt: " + ergaenzt.joined(separator: ", "), symbol: "sparkles")
        sichert = false
        schliessen()
    }

    /// Trägt aus dem Text der neuen Seiten nur ein, was bisher fehlte, und
    /// sagt, was es war.
    private func ergaenzen(_ r: inout Rechnung, aus neuerText: String) -> [String] {
        let v = Rechnungsleser.lesen(r.texterkennung + "\n" + neuerText, apotheke: r.istApotheke)
        var ergaenzt: [String] = []
        var kopie = r
        func leer(_ pfad: WritableKeyPath<Rechnung, String>, _ wert: String?, _ name: String) {
            guard let wert, !wert.isEmpty, kopie[keyPath: pfad].trimmingCharacters(in: .whitespaces).isEmpty else { return }
            kopie[keyPath: pfad] = wert
            ergaenzt.append(name)
        }
        if !Rechnungsleser.ibanGueltig(kopie.iban), let iban = v.iban {
            kopie.iban = iban
            ergaenzt.append("IBAN")
        }
        leer(\.bic, v.bic, "BIC")
        leer(\.rechnungsnummer, v.rechnungsnummer, "Rechnungsnummer")
        leer(\.empfaenger, v.empfaenger, "Empfänger")
        leer(\.aussteller, v.aussteller, kopie.istApotheke ? "Apotheke" : "Arzt")
        if kopie.betragCent == nil, let b = v.betragCent { kopie.betragCent = b; ergaenzt.append("Betrag") }
        if kopie.rechnungsdatum == nil, let d = v.rechnungsdatum { kopie.rechnungsdatum = d; ergaenzt.append("Datum") }
        if !kopie.istApotheke, kopie.faelligAm == nil || kopie.faelligAngenommen, let f = v.faelligAm, !v.faelligAngenommen {
            kopie.faelligAm = f
            kopie.faelligAngenommen = false
            ergaenzt.append("Zahlungsziel")
        }
        r = kopie
        return ergaenzt
    }
}
