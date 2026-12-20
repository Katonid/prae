import SwiftUI

// Fotos, die zu keinem Tag gehören.
//
// Sie entstehen bei jedem Import: Bilder ohne Aufnahmedatum, aus einem
// Scanner, aus einer Nachricht weitergeleitet. Sie hier zu zeigen ist keine
// Bequemlichkeit — ohne diese Liste verschwänden sie stillschweigend, und
// niemand käme je wieder an sie heran.
struct AblageView: View {
    @ObservedObject var werk: Reisewerk
    @Environment(\.dismiss) private var schliessen
    @State private var gewaehlt: Set<UUID> = []
    @State private var zielTag: UUID?

    // KAPITELWEISE (ab 1.0.83, Ansage des Nutzers 12/2026: Fotos ohne
    // Zeitstempel aus einem Ordner — „alle Fotos gleichzeitig ausgewählt …
    // Die Dateinamen … enthalten zum Teil fortlaufende Nummern … in derselben
    // Reihenfolge in das Buch einfügen"). Die Liste steht nach Dateinamen,
    // mit Zahlen als Zahlen („Bild 2" vor „Bild 10", `localizedStandardCompare`);
    // Fotos ohne gemerkten Namen (vor 1.0.50 eingelesen) dahinter, in der
    // Reihenfolge des Einlesens. In GENAU dieser Folge kommen sie ins Kapitel.
    private var heimatlose: [Foto] { Self.nachDateiname(werk.reise.heimatlose) }

    static func nachDateiname(_ fotos: [Foto]) -> [Foto] {
        let nummeriert = fotos.enumerated().map { ($0.offset, $0.element) }
        return nummeriert.sorted { a, b in
            switch (a.1.name, b.1.name) {
            case let (x?, y?):
                let vergleich = x.localizedStandardCompare(y)
                if vergleich != .orderedSame { return vergleich == .orderedAscending }
                return a.0 < b.0
            case (_?, nil): return true
            case (nil, _?): return false
            default: return a.0 < b.0
            }
        }.map(\.1)
    }

    private var kapitel: [Reisetag] { werk.reise.tage.filter { !$0.sonderteil } }

    private func kapitelname(_ tag: Reisetag) -> String {
        let name = tag.ueberschrift.isEmpty ? tag.datum.mittel : tag.ueberschrift
        return tag.gesperrt ? name + " (gesperrt)" : name
    }

    var body: some View {
        NavigationStack {
            Group {
                if heimatlose.isEmpty {
                    ContentUnavailableView {
                        Label("Nichts in der Ablage", systemImage: "tray")
                    } description: {
                        Text("Jedes Foto gehört zu einem Kapitel.")
                    }
                } else {
                    liste
                }
            }
            .navigationTitle("Fotoablage")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") { schliessen() }
                }
                if !heimatlose.isEmpty {
                    ToolbarItem(placement: .topBarLeading) {
                        if gewaehlt.count == heimatlose.count {
                            Button("Auswahl aufheben") { gewaehlt = [] }
                        } else {
                            Button("Alle auswählen") { gewaehlt = Set(heimatlose.map(\.id)) }
                        }
                    }
                }
            }
            .onAppear {
                if zielTag == nil, kapitel.count == 1 { zielTag = kapitel.first?.id }
            }
        }
    }

    private var zuordnenText: String {
        gewaehlt.isEmpty ? "Alle \(heimatlose.count) Fotos zuordnen"
                         : "\(gewaehlt.count) gewählte Fotos zuordnen"
    }

    private func zuordnen() {
        guard let ziel = zielTag else { return }
        let folge = heimatlose.map(\.id).filter { gewaehlt.isEmpty || gewaehlt.contains($0) }
        werk.fotosZuTag(folge, tag: ziel)
        if werk.hatHandarbeit(ziel), let t = werk.reise.tage.firstIndex(where: { $0.id == ziel }) {
            // Gestaltete Seiten bleiben stehen; die neuen Fotos kommen hinten
            // auf freie oder neue Seiten (wie beim Nachladen, 1.0.43).
            _ = werk.neueFotosEinordnen(kapitel: t, neu: folge)
        } else {
            werk.neuAnordnen(ziel, erzwingen: false)
        }
        gewaehlt = []
    }

    private var liste: some View {
        List {
            Section {
                Picker("Einem Kapitel zuordnen", selection: $zielTag) {
                    Text("Kapitel wählen").tag(UUID?.none)
                    ForEach(kapitel) { tag in
                        Text(kapitelname(tag)).tag(UUID?.some(tag.id))
                    }
                }
                Button(zuordnenText) { zuordnen() }
                    .disabled(zielTag == nil)
            } footer: {
                Text("Ohne Auswahl kommen alle Fotos ins Kapitel. Reihenfolge: nach Dateinamen, Zahlen der Größe nach (2 vor 10). Fotos mit Aufnahmezeit ordnet das Kapitel danach ihrer Zeit nach ein, Fotos ohne Zeit bleiben in dieser Folge am Ende des Kapitels.")
            }
            Section {
                ForEach(heimatlose) { foto in
                    HStack {
                        Image(systemName: gewaehlt.contains(foto.id) ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(gewaehlt.contains(foto.id) ? Color.accentColor : Color.secondary)
                        FotoZeile(werk: werk, foto: foto)
                        if let name = foto.name {
                            Spacer(minLength: 4)
                            Text(name)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture {
                        if gewaehlt.contains(foto.id) { gewaehlt.remove(foto.id) } else { gewaehlt.insert(foto.id) }
                    }
                    .swipeActions {
                        Button("Endgültig löschen", role: .destructive) {
                            gewaehlt.remove(foto.id)
                            werk.fotoEntfernen(foto.id)
                        }
                    }
                }
            } header: {
                Text("\(heimatlose.count) Fotos ohne Kapitel · nach Dateinamen")
            }
        }
    }
}
