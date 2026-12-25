import SwiftUI

/// Eingabemaske für verknüpfte Suchen. Sie schreibt nur den Suchtext.
struct SuchmaskeView: View {
    @Environment(Suchmodell.self) private var suche
    @Environment(\.dismiss) private var schliessen
    @State private var felder = Suchfelder()
    @State private var ersetzt = false

    var body: some View {
        NavigationStack {
            Form {
                feld("Alle diese Wörter", $felder.alle, "Miete Strom", "Jedes Wort muss irgendwo im Dokument vorkommen.")
                feld("Genau diese Wortfolge", $felder.folge, "große Bleiche", "Die Wörter stehen direkt hintereinander.")
                feld("Eines dieser Wörter", $felder.eines, "Miete Pacht", "Mindestens eines davon genügt.")
                feld("Ohne diese Wörter", $felder.ohne, "Telekom", "Dokumente mit einem dieser Wörter werden weggelassen.")
                Section {
                    if felder.text.isEmpty { Text("Noch nichts eingegeben").foregroundStyle(.secondary) }
                    else { Text(verbatim: felder.text).monospaced().textSelection(.enabled) }
                } header: { Text("Ergibt die Suche") } footer: {
                    Text(ersetzt ? "Deine jetzige Eingabe passt nicht in diese Felder. „Suchen“ ersetzt sie."
                         : "Das kannst du auch direkt ins Suchfeld tippen.")
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Verknüpfen")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { schliessen() } }
                ToolbarItem(placement: .confirmationAction) { Button("Suchen", action: suchen).disabled(felder.text.isEmpty) }
            }
        }
        .frame(minWidth: 320, idealWidth: 460, minHeight: 480, idealHeight: 580)
        .onAppear {
            if let f = Suchfelder(suche.anfrage.text) { felder = f } else { ersetzt = !suche.leer }
        }
    }

    private func suchen() {
        guard !felder.text.isEmpty else { return }
        suche.anfrage.text = felder.text
        suche.inVerlauf()
        schliessen()
    }

    private func feld(_ titel: LocalizedStringKey, _ text: Binding<String>, _ beispiel: String, _ hilfe: LocalizedStringKey) -> some View {
        Section {
            TextField(titel, text: text, prompt: Text(verbatim: beispiel))
                .labelsHidden()
                .autocorrectionDisabled()
                #if os(iOS)
                .textInputAutocapitalization(.never)
                #endif
                .submitLabel(.search)
                .onSubmit(suchen)
        } header: { Text(titel) } footer: { Text(hilfe) }
    }
}
