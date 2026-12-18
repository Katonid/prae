import PDFKit
import PhotosUI
import SwiftUI

/// Startseite: oben Scannen, darunter die Ablage mit Suche im Text.
struct StartView: View {
    @Environment(Ablage.self) private var ablage

    @State private var vollbild = false
    @State private var sitzung: Sitzung?
    @State private var fotoAuswahl: [PhotosPickerItem] = []
    @State private var fotosLaden = false
    @State private var suche = ""
    @State private var einstellungenOffen = false
    @State private var keinScanner = false
    @State private var loeschen: Ablagedokument?
    @State private var textOffen = false
    @State private var eingangLaeuft = false
    @State private var eingangLeer = false
    @State private var textDanach = false
    @AppStorage("textEntwurf") private var textEntwurf = ""

    private var treffer: [Ablagedokument] {
        ablage.dokumente.filter { ablage.passt($0, zu: suche) }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Aktionskarte(scannen: scannen, fotoAuswahl: $fotoAuswahl, laedt: fotosLaden || eingangLaeuft,
                                 text: { textOffen = true })
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }

                Section {
                    if ablage.dokumente.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Label("Noch nichts abgelegt", systemImage: "tray")
                                .font(.headline)
                            Text("Nach dem Drucken fragt die App, ob die Seiten als PDF abgelegt werden sollen – mit erkanntem Text, den du markieren und durchsuchen kannst.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 6)
                    } else if treffer.isEmpty {
                        Label("Nichts gefunden für „\(suche)“", systemImage: "magnifyingglass")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(treffer) { d in
                            NavigationLink(value: d) {
                                DokumentZeile(dokument: d, fundstelle: ablage.fundstelle(d, suche: suche))
                            }
                            .swipeActions {
                                Button("Löschen", systemImage: "trash", role: .destructive) { loeschen = d }
                            }
                            .contextMenu {
                                ShareLink(item: d.url) { Label("Teilen", systemImage: "square.and.arrow.up") }
                                Button("Löschen", systemImage: "trash", role: .destructive) { loeschen = d }
                            }
                        }
                    }
                } header: {
                    HStack {
                        Text("Ablage")
                        Spacer()
                        if !ablage.dokumente.isEmpty {
                            Text("\(ablage.dokumente.count) \(ablage.dokumente.count == 1 ? "Dokument" : "Dokumente")")
                        }
                    }
                }
            }
            .navigationTitle("Kopie & Ablage")
            .navigationDestination(for: Ablagedokument.self) { DokumentView(dokument: $0) }
            .searchable(text: $suche, prompt: "Name oder Text im Dokument")
            .refreshable { ablage.neuLaden() }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Einstellungen", systemImage: "gearshape") { einstellungenOffen = true }
                }
            }
            .sheet(isPresented: $einstellungenOffen) { EinstellungenView().environment(ablage) }
            .fullScreenCover(isPresented: $textOffen) {
                TextDruckView { textOffen = false }
                    .environment(ablage)
            }
            .alert("Nichts zum Drucken gefunden", isPresented: $eingangLeer) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Die Datei ist kein Bild, kein PDF und kein Text – oder sie ließ sich nicht lesen.")
            }
            .alert("Kein Scanner verfügbar", isPresented: $keinScanner) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Dieses Gerät hat keine passende Kamera. Wähle stattdessen ein Foto aus der Mediathek.")
            }
            .confirmationDialog("„\(loeschen?.name ?? "")“ löschen?", isPresented: Binding(
                get: { loeschen != nil }, set: { if !$0 { loeschen = nil } }), titleVisibility: .visible) {
                Button("Löschen", role: .destructive) {
                    if let d = loeschen { ablage.loeschen(d) }
                    loeschen = nil
                }
            }
        }
        .fullScreenCover(isPresented: $vollbild, onDismiss: {
            sitzung = nil
            if textDanach { textDanach = false; textOffen = true }
        }) {
            if let sitzung {
                BearbeitenView(sitzung: sitzung) { vollbild = false }
                    .environment(ablage)
            } else {
                Dokumentscanner { bilder in
                    let s = Sitzung()
                    sitzung = s
                    Task { await s.hinzufuegen(bilder) }
                } abbruch: {
                    vollbild = false
                }
                .ignoresSafeArea()
            }
        }
        .onChange(of: fotoAuswahl) { _, auswahl in
            guard !auswahl.isEmpty else { return }
            fotosLaden = true
            Task {
                let bilder = await Fotoleser.bilder(auswahl)
                fotoAuswahl = []
                fotosLaden = false
                guard !bilder.isEmpty else { return }
                let s = Sitzung()
                sitzung = s
                vollbild = true
                await s.hinzufuegen(eingang: bilder)
            }
        }
        .onAppear { ablage.neuLaden() }
        // Von anderen Apps gesendet (Teilen, „Öffnen in", Dateien).
        .onOpenURL { url in
            eingangLaeuft = true
            Task {
                let ergebnis = await Eingangsleser.lesen(url)
                eingangLaeuft = false
                switch ergebnis {
                case let .seiten(seiten):
                    annehmen(seiten)
                case let .text(t):
                    textEntwurf = textEntwurf.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        ? t : textEntwurf + "\n\n" + t
                    // Eine offene Vorschau nicht verwerfen — der Text
                    // wartet, bis sie geschlossen ist.
                    if vollbild { textDanach = true } else { textOffen = true }
                case .nichts:
                    eingangLeer = true
                }
            }
        }
    }

    /// Gesendete Seiten: in die offene Vorschau dazu — oder eine neue.
    private func annehmen(_ seiten: [Eingangsbild]) {
        textOffen = false
        if let s = sitzung, vollbild {
            Task { await s.hinzufuegen(eingang: seiten) }
            return
        }
        let s = Sitzung()
        sitzung = s
        vollbild = true
        Task { await s.hinzufuegen(eingang: seiten) }
    }

    private func scannen() {
        guard Dokumentscanner.verfuegbar else { keinScanner = true; return }
        sitzung = nil
        vollbild = true
    }
}

/// Die große Karte oben: Scannen oder Foto wählen.
private struct Aktionskarte: View {
    var scannen: () -> Void
    @Binding var fotoAuswahl: [PhotosPickerItem]
    var laedt: Bool
    var text: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: "doc.on.doc.fill")
                    .font(.title)
                    .foregroundStyle(.white)
                    .frame(width: 52, height: 52)
                    .background(.white.opacity(0.18), in: RoundedRectangle(cornerRadius: 14))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Beleg kopieren")
                        .font(.title3.bold())
                        .foregroundStyle(.white)
                    Text("Ecken finden, gerade ziehen, in Originalgröße drucken")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.85))
                }
            }

            Button(action: scannen) {
                Label("Scannen", systemImage: "doc.viewfinder")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .tint(.white)
            .foregroundStyle(Color.accentColor)

            PhotosPicker(selection: $fotoAuswahl, maxSelectionCount: 20, matching: .images) {
                HStack {
                    if laedt { ProgressView().tint(.white) }
                    Label(laedt ? "Wird geladen …" : "Aus Fotos", systemImage: "photo.on.rectangle")
                }
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
            }
            .buttonStyle(.bordered)
            .tint(.white)
            .disabled(laedt)

            Button(action: text) {
                Label("Text drucken", systemImage: "text.alignleft")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
            }
            .buttonStyle(.bordered)
            .tint(.white)

            Text("Tipp: Bilder, PDFs und Texte lassen sich aus anderen Apps über „Teilen“ hierher senden.")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.8))
        }
        .padding(18)
        .background(
            LinearGradient(colors: [Color.accentColor, Color.accentColor.opacity(0.75)],
                           startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 22)
        )
        .padding(.vertical, 4)
    }
}

/// Eine Zeile der Ablage mit Vorschaubild.
struct DokumentZeile: View {
    let dokument: Ablagedokument
    var fundstelle: String?
    @State private var vorschau: UIImage?
    @State private var seiten = 0

    var body: some View {
        HStack(spacing: 12) {
            Group {
                if let vorschau {
                    Image(uiImage: vorschau).resizable().scaledToFit()
                } else {
                    Image(systemName: "doc.text").foregroundStyle(.secondary)
                }
            }
            .frame(width: 44, height: 56)
            .background(Color(.secondarySystemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .overlay(RoundedRectangle(cornerRadius: 4).stroke(.quaternary))

            VStack(alignment: .leading, spacing: 3) {
                Text(dokument.name)
                    .font(.body.weight(.medium))
                    .lineLimit(2)
                Text(unterzeile)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if let fundstelle {
                    Text(fundstelle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .italic()
                }
            }
        }
        .task(id: dokument.url) {
            let url = dokument.url
            let (bild, zahl) = await Task.detached(priority: .utility) { () -> (UIImage?, Int) in
                (PDFBau.vorschau(url, breite: 120), PDFDocument(url: url)?.pageCount ?? 0)
            }.value
            vorschau = bild
            seiten = zahl
        }
    }

    private var unterzeile: String {
        var teile = [dokument.datum.formatted(date: .abbreviated, time: .shortened)]
        if seiten > 0 { teile.append(seiten == 1 ? "1 Seite" : "\(seiten) Seiten") }
        teile.append(ByteCountFormatter.string(fromByteCount: Int64(dokument.bytes), countStyle: .file))
        return teile.joined(separator: " · ")
    }
}
