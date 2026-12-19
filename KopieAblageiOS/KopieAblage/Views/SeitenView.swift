import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// Alle Seiten auf einen Blick: Reihenfolge durch Ziehen ändern, Seiten
/// löschen, weitere scannen oder aus Fotos dazunehmen. Für frische Scans
/// wie für abgelegte Dokumente („Seiten ordnen" in der Dokumentansicht).
struct SeitenView: View {
    enum Ergebnis {
        case schliessen
        /// Diese Seite in der Vorschau zeigen.
        case zeigen(Scanseite)
        /// Ecken dieser Seite anpassen.
        case ecken(Scanseite)
        /// Gleich ablegen (bei einem abgelegten Dokument: ersetzen).
        case ablegen
    }

    @Bindable var sitzung: Sitzung
    var fertig: (Ergebnis) -> Void

    @State private var gezogen: Scanseite?
    @State private var scannerOffen = false
    @State private var fotoAuswahl: [PhotosPickerItem] = []
    @State private var laedt = false
    @State private var loeschen: Scanseite?

    private let spalten = [GridItem(.adaptive(minimum: 130, maximum: 200), spacing: 18, alignment: .top)]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(hinweis)
                        .font(.footnote)
                        .foregroundStyle(.secondary)

                    LazyVGrid(columns: spalten, spacing: 22) {
                        ForEach(Array(sitzung.seiten.enumerated()), id: \.element.id) { i, s in
                            karte(s, nummer: i + 1)
                                .onDrag {
                                    gezogen = s
                                    return NSItemProvider(object: s.id.uuidString as NSString)
                                } preview: {
                                    Image(uiImage: s.anzeige)
                                        .resizable()
                                        .scaledToFit()
                                        .frame(width: 120)
                                }
                                .onDrop(of: [.text], delegate: Umsortieren(ziel: s, sitzung: sitzung, gezogen: $gezogen))
                        }
                        hinzufuegenKarte
                    }
                    .animation(.snappy, value: sitzung.seiten.map(\.id))
                    // Losgelassen neben den Karten: Ziehen beenden.
                    .onDrop(of: [.text], isTargeted: nil) { _ in
                        gezogen = nil
                        return true
                    }
                }
                .padding(20)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle(titel)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fertig") { fertig(.schliessen) }
                }
                if sitzung.ersetzt != nil {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Sichern") { fertig(.ablegen) }
                            .buttonStyle(.glassProminent)
                            .disabled(sitzung.seiten.isEmpty || !sitzung.alleBereit || laedt)
                    }
                }
            }
            .overlay {
                if sitzung.seiten.isEmpty {
                    ContentUnavailableView("Keine Seiten mehr", systemImage: "doc",
                                           description: Text("Scanne eine Seite oder nimm eine aus den Fotos."))
                }
            }
            .confirmationDialog("Seite \(nummer(loeschen)) löschen?",
                                isPresented: Binding(get: { loeschen != nil }, set: { if !$0 { loeschen = nil } }),
                                titleVisibility: .visible) {
                Button("Löschen", role: .destructive) {
                    if let s = loeschen { withAnimation(.snappy) { sitzung.entfernen(s) } }
                    loeschen = nil
                }
            }
            .fullScreenCover(isPresented: $scannerOffen) {
                ScanAnsicht { seiten in
                    scannerOffen = false
                    Task { await sitzung.hinzufuegen(eingang: seiten) }
                } abbruch: {
                    scannerOffen = false
                }
            }
            .onChange(of: fotoAuswahl) { _, auswahl in
                guard !auswahl.isEmpty else { return }
                laedt = true
                Task {
                    let bilder = await Fotoleser.bilder(auswahl)
                    fotoAuswahl = []
                    laedt = false
                    await sitzung.hinzufuegen(eingang: bilder)
                }
            }
            .sensoryFeedback(.selection, trigger: sitzung.seiten.map(\.id))
        }
    }

    private var titel: String {
        let n = sitzung.seiten.count
        return n == 1 ? "1 Seite" : "\(n) Seiten"
    }

    private var hinweis: String {
        var t = "Zum Umsortieren eine Seite gedrückt halten und an ihren neuen Platz ziehen. Antippen zeigt sie in der Vorschau."
        if let alt = sitzung.ersetzt {
            t += " „Sichern“ ersetzt „\(alt.name)“."
        }
        return t
    }

    private func nummer(_ s: Scanseite?) -> Int {
        guard let s, let i = sitzung.seiten.firstIndex(where: { $0.id == s.id }) else { return 0 }
        return i + 1
    }

    // MARK: Karten

    private func karte(_ s: Scanseite, nummer: Int) -> some View {
        let letzte = nummer == sitzung.seiten.count
        return VStack(spacing: 8) {
            Button {
                fertig(.zeigen(s))
            } label: {
                Papierblatt(seitenverhaeltnis: CGFloat(max(0.3, min(s.seitenverhaeltnis, 3)))) {
                    Image(uiImage: s.anzeige)
                        .resizable()
                        .scaledToFill()
                }
                .overlay {
                    if !s.bereit { Scanstrahl() }
                }
                .frame(maxHeight: 200)
                .opacity(gezogen?.id == s.id ? 0.35 : 1)
                .scaleEffect(gezogen?.id == s.id ? 0.94 : 1)
            }
            .buttonStyle(.plain)

            HStack(spacing: 6) {
                Text("\(nummer)")
                    .font(.caption.bold())
                    .foregroundStyle(Farbe.tinte)
                    .frame(minWidth: 22, minHeight: 22)
                    .background(Farbe.bernstein, in: Circle())
                Text(s.bereit ? "\(Int(s.originalBreite.rounded())) × \(Int(s.originalHoehe.rounded())) mm" : "wird gelesen …")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer(minLength: 0)
                Menu {
                    Button("Nach vorn", systemImage: "arrow.left") { withAnimation(.snappy) { sitzung.verschieben(s, um: -1) } }
                        .disabled(nummer == 1)
                    Button("Nach hinten", systemImage: "arrow.right") { withAnimation(.snappy) { sitzung.verschieben(s, um: 1) } }
                        .disabled(letzte)
                    Button("An den Anfang", systemImage: "arrow.left.to.line") { withAnimation(.snappy) { sitzung.bewegen(s, an: 0) } }
                        .disabled(nummer == 1)
                    Button("Ans Ende", systemImage: "arrow.right.to.line") {
                        withAnimation(.snappy) { sitzung.bewegen(s, an: sitzung.seiten.count - 1) }
                    }
                    .disabled(letzte)
                    Divider()
                    Button("Ecken anpassen", systemImage: "crop") { fertig(.ecken(s)) }
                        .disabled(!s.bereit)
                    Button("Drehen", systemImage: "rotate.right") { s.drehen(bogen: sitzung.bogen) }
                    Divider()
                    Button("Seite löschen", systemImage: "trash", role: .destructive) { loeschen = s }
                } label: {
                    Image(systemName: "ellipsis.circle.fill")
                        .font(.title3)
                        .symbolRenderingMode(.hierarchical)
                        .frame(width: 32, height: 32)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Seite \(nummer) bearbeiten")
            }
        }
        .contextMenu {
            Button("Ecken anpassen", systemImage: "crop") { fertig(.ecken(s)) }
                .disabled(!s.bereit)
            Button("Seite löschen", systemImage: "trash", role: .destructive) { loeschen = s }
        }
    }

    /// Die letzte Karte: weitere Seiten dazu.
    private var hinzufuegenKarte: some View {
        VStack(spacing: 10) {
            Button {
                scannerOffen = true
            } label: {
                Label("Scannen", systemImage: "doc.viewfinder")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .disabled(!ScanAnsicht.verfuegbar)

            PhotosPicker(selection: $fotoAuswahl, maxSelectionCount: 20, matching: .images) {
                Label(laedt ? "Lädt …" : "Aus Fotos", systemImage: "photo.on.rectangle")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glass)
            .disabled(laedt)
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 150)
        .background {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
                .foregroundStyle(.secondary.opacity(0.6))
        }
        .overlay(alignment: .top) {
            Image(systemName: "plus.circle.fill")
                .font(.title2)
                .foregroundStyle(Farbe.blau)
                .background(Circle().fill(Color(.systemGroupedBackground)))
                .offset(y: -14)
        }
    }
}

/// Umsortieren beim Ziehen: Schwebt die gezogene Seite über einer anderen,
/// rückt sie gleich an deren Platz — man sieht die neue Reihenfolge schon
/// vor dem Loslassen.
private struct Umsortieren: DropDelegate {
    let ziel: Scanseite
    let sitzung: Sitzung
    @Binding var gezogen: Scanseite?

    func dropEntered(info: DropInfo) {
        guard let g = gezogen, g.id != ziel.id,
              let z = sitzung.seiten.firstIndex(where: { $0.id == ziel.id }) else { return }
        withAnimation(.snappy) { sitzung.bewegen(g, an: z) }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }

    func performDrop(info: DropInfo) -> Bool {
        gezogen = nil
        return true
    }

    func dropExited(info: DropInfo) {}
}
