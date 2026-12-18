import SwiftUI

/// Alle Namen, die beim Tippen vorgeschlagen werden (1.0.18). Wischen nach
/// links → „Vergessen": Der Name wird nicht mehr vorgeschlagen, bis er in
/// einem neu erfassten Beleg wieder vorkommt. Die Rechnungen selbst bleiben,
/// wie sie sind — ein Tippfehler darin wird in der Rechnung korrigiert.
struct NamensbuchView: View {
    @Environment(Belegwerk.self) private var werk
    @State private var feld: Namensfeld = .arzt
    @State private var suche = ""

    var body: some View {
        let alle = werk.namen(feld)
        let liste = suche.isEmpty ? alle : Namensbuch.vorschlaege(suche, in: alle, hoechstens: 500)
        List {
            Section {
                Picker("Feld", selection: $feld) {
                    ForEach(Namensfeld.allCases) { f in Text(f.titel).tag(f) }
                }
            } footer: {
                Text("Beim Erfassen erscheinen diese Namen als Vorschlag, sobald du die ersten Buchstaben tippst. Nach links wischen, um einen falschen Eintrag nicht mehr vorzuschlagen.")
            }
            if liste.isEmpty {
                ContentUnavailableView {
                    Label("Keine Einträge", systemImage: "text.book.closed")
                } description: {
                    Text(suche.isEmpty ? "Noch nichts eingegeben." : "Nichts passt zu „\(suche)\u{201C}.")
                }
            } else {
                Section {
                    ForEach(liste) { e in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(e.name)
                            Text(e.anzahl == 1 ? "in 1 Beleg" : "in \(e.anzahl) Belegen")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        .swipeActions {
                            Button(role: .destructive) {
                                withAnimation { werk.vergiss(e, feld: feld) }
                            } label: {
                                Label("Vergessen", systemImage: "text.badge.minus")
                            }
                        }
                    }
                } footer: {
                    Text("Vergessene Namen kommen zurück, sobald sie in einem neu erfassten Beleg stehen. Die Rechnungen selbst ändern sich dabei nicht – steht der Fehler in einer Rechnung, korrigiere ihn dort.")
                }
            }
        }
        .searchable(text: $suche, prompt: "Namen suchen")
        .navigationTitle("Gemerkte Namen")
        .navigationBarTitleDisplayMode(.inline)
    }
}
