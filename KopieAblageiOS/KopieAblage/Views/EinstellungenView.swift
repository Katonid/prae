import SwiftUI

struct EinstellungenView: View {
    @Environment(Ablage.self) private var ablage
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @AppStorage("farbig") private var farbig = false
    @AppStorage("bogen") private var bogen: Bogen = .a4
    @AppStorage("nachDruckFragen") private var nachDruckFragen = true
    @AppStorage("datumVoran") private var datumVoran = true
    @State private var bild = Einstellungen.bild

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Bildstil", selection: $bild.stil) {
                        ForEach(Bildstil.allCases) { s in
                            Label(s.titel, systemImage: s.symbol).tag(s)
                        }
                    }
                    if bild.feinVerstellt {
                        Button("Regler auf Standard zurücksetzen") {
                            bild = Bildeinstellung(stil: bild.stil)
                        }
                    }
                } header: {
                    Text("Neue Scans")
                } footer: {
                    Text("\(bild.stil.erklaerung) In der Vorschau lässt sich jede Seite einzeln verstellen; „Als Standard“ merkt sich die Einstellung hier.")
                }

                Section("Drucken") {
                    Picker("Papier", selection: $bogen) {
                        ForEach(Bogen.allCases) { Text($0.titel).tag($0) }
                    }
                    Toggle("Farbig drucken", isOn: $farbig)
                    Toggle("Danach fragen, ob abgelegt wird", isOn: $nachDruckFragen)
                }

                Section {
                    Toggle("Datum vor den Dateinamen", isOn: $datumVoran)
                    LabeledContent("Dokumente", value: "\(ablage.dokumente.count)")
                    Button("Ordner in der Dateien-App öffnen") {
                        if let url = URL(string: "shareddocuments://" + ablage.ordner.path) { openURL(url) }
                    }
                } header: {
                    Text("Ablage")
                } footer: {
                    Text("Die PDFs liegen in der Dateien-App unter „Auf meinem iPhone › Kopie & Ablage“ (auf dem iPad „Auf meinem iPad“). Was du dort hineinlegst, erscheint auch hier.")
                }

                Section {
                    LabeledContent("Fassung", value: fassung)
                } footer: {
                    Text("Scannen, Texterkennung und Ablage laufen auf dem Gerät. Nichts geht ins Netz.")
                }
            }
            .navigationTitle("Einstellungen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") { dismiss() }
                }
            }
            .onChange(of: bild) { _, neu in Einstellungen.bild = neu }
        }
    }

    private var fassung: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let b = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        return "\(v) (\(b))"
    }
}
