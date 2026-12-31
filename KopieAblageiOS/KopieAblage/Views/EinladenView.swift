import SwiftUI

/// Auslöser für das Einladen-Blatt.
struct Einladung: Identifiable {
    let id = UUID()
    var pfad: String
}

/// Personen zu einem geteilten Ordner einladen (1.0.11).
///
/// Lehre aus 1.0.10 (Rückmeldung des Nutzers): Über WhatsApp kam eine
/// ZIP-Datei an, über Nachrichten ein Anhang, AirDrop schlug fehl. Das
/// Teilen-Fenster steht oben auf „Kopie senden" — dann wird der Ordner als
/// KOPIE verschickt, nicht geteilt. Auf „Zusammenarbeiten" umstellen kann
/// nur man selbst; vorwählen lässt es sich nicht. Deshalb erst dieser
/// Bildschirm, der genau das zeigt, plus der Weg über die Dateien-App.
struct EinladenView: View {
    let pfad: String
    @Environment(Ablage.self) private var ablage
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    private var name: String { Ordnerpfad.name(pfad) }
    private var inICloud: Bool { ablage.inICloud(pfad) }

    var body: some View {
        NavigationStack {
            List {
                if !inICloud {
                    Section {
                        Label("„\(name)“ liegt nicht in iCloud Drive, sondern auf dem Gerät. Von dort lässt er sich nur als Kopie verschicken. Lege einen neuen geteilten Ordner an und wähle als Ort „iCloud Drive“.",
                              systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                    }
                }
                Section {
                    schritt(1, "Unten auf „Teilen-Fenster öffnen“ tippen.")
                    schritt(2, "Ganz oben im Fenster, unter dem Ordnernamen, steht „Kopie senden“. Darauf tippen und **„Zusammenarbeiten“** wählen.")
                    schritt(3, "Darunter bei der Freigabe festlegen, wer darf (nur Eingeladene oder jeder mit dem Link) und ob Änderungen erlaubt sind.")
                    schritt(4, "Dann Nachrichten oder Mail wählen – für WhatsApp „Link kopieren“ und den Link dort einfügen.")
                } header: {
                    Text("So wird es eine Einladung")
                } footer: {
                    Text("Kommt beim anderen eine ZIP-Datei oder ein Anhang an, war noch „Kopie senden“ eingestellt. Eine Einladung ist immer ein Link.")
                }
                Section {
                    Button {
                        Teilen.datei(ablage.url(fuer: pfad))
                    } label: {
                        Label("Teilen-Fenster öffnen", systemImage: "person.crop.circle.badge.plus")
                    }
                    .disabled(!inICloud)
                    Button {
                        inDateienZeigen()
                    } label: {
                        Label(dateienTitel, systemImage: "folder")
                    }
                } footer: {
                    Text(dateienHinweis)
                }
                Section("Für die eingeladene Person") {
                    schritt(1, "Den Link antippen und „Öffnen“ – der Ordner liegt danach in ihrem iCloud Drive.")
                    schritt(2, "In Kopie & Ablage: Ordner-Symbol oben in der Ablage → „Geteilten Ordner verbinden …“ → den Ordner wählen.")
                }
            }
            .navigationTitle("„\(name)“ teilen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } }
            }
        }
    }

    #if targetEnvironment(macCatalyst)
    private let dateienTitel = "Im Finder zeigen"
    private let dateienHinweis = "Im Finder: Ordner mit gedrückter ctrl-Taste anklicken → „Teilen“ → „Ordner teilen …“."
    private func inDateienZeigen() {
        openURL(ablage.url(fuer: pfad).deletingLastPathComponent())
    }
    #else
    private let dateienTitel = "In der Dateien-App zeigen"
    private let dateienHinweis = "Klappt es so nicht: In der Dateien-App den Ordner lange drücken → „Teilen“ → oben auf „Zusammenarbeiten“ umstellen."
    private func inDateienZeigen() {
        let ort = ablage.url(fuer: pfad).deletingLastPathComponent()
        if let url = URL(string: "shareddocuments://" + ort.path) { openURL(url) }
    }
    #endif

    private func schritt(_ n: Int, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text("\(n)")
                .font(.callout.weight(.bold))
                .foregroundStyle(Farbe.bernstein)
                .frame(width: 18)
            Text(text)
        }
    }
}
