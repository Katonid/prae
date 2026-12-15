import SwiftUI

// STATISTIK DES BUCHES (KAPITELWEISE, ab 1.0.71) — Zählung in
// `Dienste/Buchstatistik.swift`. Erreichbar über „Mehr" und die
// Funktionssuche.
struct StatistikView: View {
    @ObservedObject var werk: Reisewerk
    @Environment(\.dismiss) private var schliessen
    @State private var stand: Buchstatistik?

    var body: some View {
        NavigationStack {
            Group {
                if let s = stand {
                    liste(s)
                } else {
                    ProgressView("Zähle …")
                }
            }
            .navigationTitle("Statistik")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") { schliessen() }
                }
            }
        }
        .task {
            // Einen Durchlauf Zeit lassen, damit das Blatt zuerst steht.
            await Task.yield()
            stand = Buchstatistik(folge: werk.seitenfolge, reise: werk.reise)
        }
    }

    private func liste(_ s: Buchstatistik) -> some View {
        List {
            Section {
                zeile("Fotos", s.fotos, symbol: "photo.on.rectangle")
                zeile("Wörter", s.woerter, symbol: "text.word.spacing")
                zeile("Buchstaben", s.buchstaben, symbol: "character")
                zeile("Seiten", s.seiten, symbol: "book.pages")
            } header: {
                Text("Im Buch")
            } footer: {
                Text("Gezählt wird, was auf den Seiten steht und gedruckt wird — Umschlag, Vorwort, alle Kapitel und Nachwort. Ein Foto, das auf zwei Seiten steht, zählt einmal.")
            }

            Section("Fotos genauer") {
                if s.fotoplaetze != s.fotos {
                    zeile("Fotos auf den Seiten (mit Kopien)", s.fotoplaetze)
                }
                zeile("Grafiken (Zeitung, Meldungen, Vor- und Nachwort …)", s.grafiken)
                zeile("Fotos im Buch insgesamt", s.fotosBekannt)
                if s.fotosBekannt > s.fotos {
                    Text("\((s.fotosBekannt - s.fotos).formatted()) Fotos gehören zum Buch, stehen aber auf keiner Seite (zum Beispiel in der Fotoablage).")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }

            Section("Text genauer") {
                zeile("Zeichen mit Leerzeichen", s.zeichen)
                zeile("Zeichen ohne Leerzeichen", s.zeichenOhneLeer)
                zeile("Textfelder", s.textkaesten)
            }

            Section("Je Abschnitt") {
                ForEach(s.abschnitte) { a in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(a.name).font(.headline)
                        Text("\(a.seiten.formatted()) Seiten · \(a.fotos.formatted()) Fotos · \(a.woerter.formatted()) Wörter · \(a.buchstaben.formatted()) Buchstaben")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 2)
                }
            }
        }
    }

    private func zeile(_ titel: String, _ wert: Int, symbol: String? = nil) -> some View {
        LabeledContent {
            Text(wert.formatted()).monospacedDigit()
        } label: {
            if let symbol {
                Label(titel, systemImage: symbol)
            } else {
                Text(titel)
            }
        }
    }
}
