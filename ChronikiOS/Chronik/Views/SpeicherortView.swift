import SwiftUI
import UniformTypeIdentifiers

// SPEICHERORT JE BUCH UND GETEILTE ORDNER (ab 1.0.88).
//
// Ansage des Nutzers 12/2026: „Das mit dem geteilten Ordner finde ich gut,
// aber dann möchte ich das so, dass man für jedes Buch den Speicherordner
// auswählen kann. Damit nicht jedes in der App angelegte Buch automatisch
// geteilt wird."
//
// Mit Buch: Wohin soll DIESES Buch? (Eigene Ablage oder ein eingebundener
// Ordner — es wird samt Bildern verschoben.) Ohne Buch: nur die Liste der
// eingebundenen Ordner — so bindet die zweite Person den geteilten Ordner
// auf ihrem Gerät ein und sieht danach die Bücher darin im Regal.
struct SpeicherortView: View {
    @EnvironmentObject private var regal: Regal
    @Environment(\.dismiss) private var schliessen

    let reise: Reise?

    @State private var ordner: [URL] = []
    @State private var waehler = false
    @State private var nachWahlVerschieben = false
    @State private var umzugsziel: Umzugsziel?
    @State private var arbeit: Buchdatei.Fortschritt?
    @State private var meldung: String?

    struct Umzugsziel: Identifiable {
        let id = UUID()
        let ordner: URL?
    }

    private var aktuell: URL? {
        reise.flatMap { Buchorte.ordner(fuer: $0.id) }
    }

    var body: some View {
        NavigationStack {
            Form {
                if let reise {
                    buchabschnitt(reise)
                }
                ordnerabschnitt
                Section {
                    Text("1. In der App \u{201E}Dateien\u{201C} unter iCloud Drive einen Ordner anlegen, etwa \u{201E}Gemeinsame Bücher\u{201C}.")
                    Text("2. Den Ordner gedrückt halten \u{2192} \u{201E}Teilen\u{201C} \u{2192} \u{201E}Personen hinzufügen\u{201C} (oder \u{201E}Freigeben\u{201C}) und die andere Apple-ID einladen, mit Änderungsrecht.")
                    Text("3. Hier \u{201E}Ordner einbinden\u{2026}\u{201C} und den Ordner wählen. Dann das Buch über \u{201E}Speicherort\u{2026}\u{201C} hineinlegen.")
                    Text("4. Die andere Person nimmt die Einladung an, bindet denselben Ordner in ihrer App ein und sieht das Buch im Regal.")
                } header: {
                    Text("So teilst du ein Buch")
                } footer: {
                    Text("Ein Buch ist EINE Datei. Arbeitet bitte abwechselnd daran, nicht gleichzeitig: Bei gleichzeitigem Arbeiten setzt sich eine Fassung durch, die andere bleibt als Konfliktfassung in den Einstellungen erhalten. Den Platz für die Fotos zahlt das iCloud der Person, der der Ordner gehört.")
                }
            }
            .navigationTitle(reise == nil ? "Geteilte Ordner" : "Speicherort")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") { schliessen() }
                }
            }
            .onAppear { ordner = Buchorte.alleOrdner }
            .fileImporter(isPresented: $waehler, allowedContentTypes: [.folder]) { ergebnis in
                guard case let .success(ort) = ergebnis else { return }
                do {
                    let zahl = try Buchorte.einbinden(ort)
                    ordner = Buchorte.alleOrdner
                    regal.neuLesen()
                    if nachWahlVerschieben {
                        nachWahlVerschieben = false
                        let eingebunden = ordner.first { Buchorte.gleich($0, ort) } ?? ort
                        umzugsziel = Umzugsziel(ordner: eingebunden)
                    } else {
                        meldung = zahl == 1
                            ? "Ordner eingebunden. Darin liegt 1 Buch."
                            : "Ordner eingebunden. Darin liegen \(zahl) Bücher."
                    }
                } catch {
                    meldung = "Der Ordner ließ sich nicht einbinden: \(error.localizedDescription)"
                }
            }
            .confirmationDialog(
                "Buch verschieben?",
                isPresented: .init(get: { umzugsziel != nil },
                                   set: { if !$0 { umzugsziel = nil } }),
                titleVisibility: .visible,
                presenting: umzugsziel
            ) { ziel in
                Button(ziel.ordner == nil ? "In die eigene Ablage verschieben"
                                          : "In \u{201E}\(ziel.ordner!.lastPathComponent)\u{201C} verschieben") {
                    if let reise { umziehen(reise, nach: ziel.ordner) }
                }
                Button("Abbrechen", role: .cancel) {}
            } message: { ziel in
                Text(ziel.ordner == nil
                     ? "Das Buch wird samt allen Fotos aus dem geteilten Ordner in deine eigene Ablage gelegt. Wer den Ordner sonst nutzt, sieht es danach nicht mehr."
                     : "Das Buch wird samt allen Fotos in diesen Ordner gelegt. Alle, mit denen der Ordner geteilt ist, können es danach öffnen und ändern. Bei vielen Fotos dauert das eine Weile; die App muss dabei geöffnet bleiben.")
            }
            .alert("Speicherort", isPresented: .init(get: { meldung != nil },
                                                     set: { if !$0 { meldung = nil } })) {
                Button("Gut") { meldung = nil }
            } message: {
                Text(meldung ?? "")
            }
            .arbeitsanzeige(arbeit, titel: "Buch wird verschoben")
            .interactiveDismissDisabled(arbeit != nil)
        }
    }

    @ViewBuilder
    private func buchabschnitt(_ reise: Reise) -> some View {
        Section {
            ortzeile(titel: "Eigene Ablage", unter: Wolke.stand.text, gewaehlt: aktuell == nil) {
                umzugsziel = Umzugsziel(ordner: nil)
            }
            ForEach(ordner, id: \.path) { ort in
                ortzeile(titel: ort.lastPathComponent,
                         unter: Buchorte.istGeteilt(ort) ? "Geteilter Ordner in iCloud Drive"
                                                         : "Ordner (noch nicht geteilt)",
                         gewaehlt: aktuell.map { Buchorte.gleich($0, ort) } ?? false) {
                    umzugsziel = Umzugsziel(ordner: ort)
                }
            }
            Button {
                nachWahlVerschieben = true
                waehler = true
            } label: {
                Label("Anderen Ordner wählen\u{2026}", systemImage: "folder.badge.plus")
            }
        } header: {
            Text("Wo liegt \u{201E}\(reise.anzeigename)\u{201C}?")
        } footer: {
            Text("Nur Bücher, die du in einen geteilten Ordner legst, sehen auch andere. Alle übrigen bleiben in deiner eigenen Ablage.")
        }
    }

    private var ordnerabschnitt: some View {
        Section {
            if ordner.isEmpty {
                Text("Noch kein Ordner eingebunden.")
                    .foregroundStyle(.secondary)
            }
            ForEach(ordner, id: \.path) { ort in
                VStack(alignment: .leading, spacing: 2) {
                    Label(ort.lastPathComponent,
                          systemImage: Buchorte.istGeteilt(ort) ? "folder.badge.person.crop" : "folder")
                    Text(buchzahl(ort))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .swipeActions {
                    Button("Nicht mehr einbinden", role: .destructive) {
                        Buchorte.entfernen(ort)
                        ordner = Buchorte.alleOrdner
                        regal.neuLesen()
                    }
                }
            }
            Button {
                nachWahlVerschieben = false
                waehler = true
            } label: {
                Label("Ordner einbinden\u{2026}", systemImage: "folder.badge.plus")
            }
        } header: {
            Text("Eingebundene Ordner")
        } footer: {
            Text("Bücher in eingebundenen Ordnern stehen im Regal mit dem Ordnernamen. \u{201E}Nicht mehr einbinden\u{201C} (nach links wischen) nimmt sie nur aus dem Regal; die Dateien bleiben im Ordner.")
        }
    }

    private func buchzahl(_ ort: URL) -> String {
        let zahl = regal.reisen.filter { r in
            Buchorte.ordner(fuer: r.id).map { Buchorte.gleich($0, ort) } ?? false
        }.count
        return zahl == 1 ? "1 Buch" : "\(zahl) Bücher"
    }

    private func ortzeile(titel: String, unter: String, gewaehlt: Bool,
                          aktion: @escaping () -> Void) -> some View {
        Button {
            if !gewaehlt { aktion() }
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(titel).foregroundStyle(.primary)
                    Text(unter).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if gewaehlt {
                    Image(systemName: "checkmark").foregroundStyle(Color.accentColor)
                }
            }
        }
    }

    private func umziehen(_ reise: Reise, nach ziel: URL?) {
        arbeit = Buchdatei.Fortschritt(text: "Wird vorbereitet\u{2026}")
        let kennung = reise.id
        Task { @MainActor in
            let lauf = Task.detached(priority: .userInitiated) { () throws -> Void in
                try Buchorte.umziehen(kennung, nach: ziel) { getan, gesamt in
                    DispatchQueue.main.async {
                        arbeit = Buchdatei.Fortschritt(text: "Datei \(getan) von \(gesamt)",
                                                       getan: Int64(getan), gesamt: Int64(gesamt))
                    }
                }
            }
            do {
                try await lauf.value
                arbeit = nil
                regal.neuLesen()
                meldung = ziel == nil
                    ? "Das Buch liegt jetzt in deiner eigenen Ablage."
                    : "Das Buch liegt jetzt in \u{201E}\(ziel!.lastPathComponent)\u{201C}. iCloud lädt es im Hintergrund hoch; bis es bei der anderen Person ankommt, kann es bei vielen Fotos dauern."
            } catch {
                arbeit = nil
                meldung = error.localizedDescription
            }
        }
    }
}
