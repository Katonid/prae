import CloudKit
import Photos
import PhotosUI
import SwiftUI
#if targetEnvironment(macCatalyst)
import ServiceManagement
#endif

/// Startseite des Verteilers: wer bekommt was, und ist alles versorgt?
struct VerteilerView: View {
    @State private var verteiler = Verteiler.shared
    @State private var zugriff = PHPhotoLibrary.authorizationStatus(for: .readWrite)
    @State private var neu = false
    @Environment(\.openURL) private var oeffne
    @Environment(\.scenePhase) private var phase

    var body: some View {
        NavigationStack {
            Form { Group {
                if zugriff != .authorized {
                    Section {
                        Text("Damit die App deine Alben sieht, braucht sie den vollen Zugriff auf die Fotos.")
                        Button(zugriff == .notDetermined ? "Zugriff erlauben" : "Einstellungen öffnen") {
                            if zugriff == .notDetermined {
                                Task {
                                    zugriff = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
                                    await verteiler.laufe()
                                }
                            } else if let u = URL(string: UIApplication.openSettingsURLString) { oeffne(u) }
                        }
                    }
                }
                Section {
                    ForEach(verteiler.empfaenger) { e in
                        NavigationLink(value: e.id) { Zeile(e: e) }
                    }
                    if !verteiler.geladen {
                        HStack(spacing: 12) { ProgressView(); Text("iCloud wird gelesen …") }
                    }
                    Button { neu = true } label: { Label("Person hinzufügen", systemImage: "person.badge.plus") }
                        .disabled(zugriff != .authorized)
                } header: { Text("Empfänger") } footer: {
                    Text("Alle Fotos des Albums liegen in deiner iCloud, dazu der Plan für ein Jahr im Voraus. So geht es auch weiter, wenn dieses Gerät aus ist. Zu sehen sind immer nur heute und die letzten \(Fenster.zurueck) Tage.")
                }
                #if targetEnvironment(macCatalyst)
                Section { Anmeldestart() } footer: {
                    Text("So verteilt dieser Mac auch nach einem Neustart weiter. Das Fenster darfst du schließen, nur beenden solltest du die App nicht.")
                }
                #endif
            }.listRowBackground(Color.flaeche.opacity(0.7)) }
            .scrollContentBackground(.hidden)
            .background(Licht(bild: nil))
            .navigationTitle("Weißt du noch?")
            .navigationDestination(for: String.self) { PersonView(id: $0) }
            .toolbar {
                Button { Task { await verteiler.laufe() } } label: {
                    if verteiler.laeuft { ProgressView() } else { Image(systemName: "arrow.clockwise") }
                }
                .disabled(verteiler.laeuft)
                .accessibilityLabel("Jetzt abgleichen")
            }
            .sheet(isPresented: $neu) { NavigationStack { PersonBearbeiten(vorhanden: nil) } }
        }
        .onChange(of: phase) { zugriff = PHPhotoLibrary.authorizationStatus(for: .readWrite) }
        .onChange(of: verteiler.laeuft) { zugriff = PHPhotoLibrary.authorizationStatus(for: .readWrite) }
        .alert("Weißt du noch?", isPresented: Binding(get: { verteiler.meldung != nil && !neu }, set: { if !$0 { verteiler.meldung = nil } })) {
            Button("OK") {}
        } message: { Text(verteiler.meldung ?? "") }
    }

    private struct Zeile: View {
        let e: Verteiler.Empfaenger
        var body: some View {
            VStack(alignment: .leading, spacing: 4) {
                Text(e.person.name).font(.system(.title3, design: .rounded, weight: .bold))
                Label(e.zustand, systemImage: e.fehler ? "exclamationmark.triangle.fill" : "checkmark.icloud.fill")
                    .font(.subheadline).foregroundStyle(e.fehler ? Color.rosa : Color.leise)
            }
            .padding(.vertical, 4)
        }
    }
}

#if targetEnvironment(macCatalyst)
private struct Anmeldestart: View {
    @State private var an = SMAppService.mainApp.status == .enabled
    @State private var fehler: String?
    var body: some View {
        Toggle("Beim Anmelden am Mac starten", isOn: $an)
            .onChange(of: an) { _, neu in
                guard neu != (SMAppService.mainApp.status == .enabled) else { return }
                do {
                    if neu { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                    fehler = nil
                } catch { fehler = error.localizedDescription }
                an = SMAppService.mainApp.status == .enabled
            }
        if let fehler { Text(fehler).font(.footnote).foregroundStyle(Color.rosa) }
    }
}
#endif

private struct PersonView: View {
    let id: String
    @State private var verteiler = Verteiler.shared
    @State private var wahl: [PhotosPickerItem] = []
    @State private var picker = false
    @State private var bearbeiten = false
    @State private var vorschau = false
    @State private var fragt = false
    @State private var laedtEin = false
    @Environment(\.dismiss) private var zurueck

    var body: some View {
        if let e = verteiler.empfaenger.first(where: { $0.id == id }) {
            Form { Group {
                Section {
                    LabeledContent("Album", value: e.person.albumTitel)
                    Text(e.zustand).foregroundStyle(e.fehler ? Color.rosa : Color.leise)
                    if e.albumFehlt { Button("Album auf diesem Gerät auswählen") { bearbeiten = true } }
                }
                Section {
                    Button { picker = true } label: { Label("Fotos hinzufügen", systemImage: "photo.badge.plus") }
                    Button { vorschau = true } label: { Label("Ansehen, was \(e.person.name) heute sieht", systemImage: "eye") }
                } footer: {
                    Text("Hinzugefügte Fotos kommen in das Album „\(e.person.albumTitel)“. Du kannst sie auch direkt in der App „Fotos“ dort hineinlegen. \(e.person.name) sieht jedes erst an seinem Jahrestag.")
                }
                Section {
                    Button {
                        guard let w = e.wolke as? CKWolke else { return }
                        laedtEin = true
                        Task { await Freigabe.shared.oeffne(w, name: e.person.name); laedtEin = false }
                    } label: {
                        HStack {
                            Label("Einladung senden oder verwalten", systemImage: "envelope")
                            if laedtEin { Spacer(); ProgressView() }
                        }
                    }
                    .disabled(laedtEin)
                } footer: {
                    Text("Lade nur \(e.person.name) ein, am besten mit der E-Mail-Adresse oder Telefonnummer des Apple-Accounts. Vorher muss die App dort installiert sein.")
                }
                Section { Button("\(e.person.name) entfernen", role: .destructive) { fragt = true } }
            }.listRowBackground(Color.flaeche.opacity(0.7)) }
            .scrollContentBackground(.hidden)
            .background(Licht(bild: nil))
            .navigationTitle(e.person.name)
            .toolbar { Button("Bearbeiten") { bearbeiten = true } }
            .photosPicker(isPresented: $picker, selection: $wahl, photoLibrary: .shared())
            .onChange(of: wahl) { _, neu in
                let ids = neu.compactMap(\.itemIdentifier)
                guard !ids.isEmpty else { return }
                wahl = []
                Task { await verteiler.fuegeHinzu(ids, zu: e) }
            }
            .sheet(isPresented: $bearbeiten) { NavigationStack { PersonBearbeiten(vorhanden: e) } }
            .fullScreenCover(isPresented: $vorschau) { Vorschau(e: e) }
            .confirmationDialog("\(e.person.name) entfernen?", isPresented: $fragt, titleVisibility: .visible) {
                Button("Entfernen", role: .destructive) { Task { await verteiler.entferne(e); zurueck() } }
            } message: {
                Text("Die Freigabe endet, und die Fotos verschwinden aus der App von \(e.person.name). Dein Album bleibt, wie es ist.")
            }
        } else {
            Text("Diese Person gibt es nicht mehr.")
        }
    }
}

private struct Vorschau: View {
    @State private var empfang: Empfang
    @Environment(\.dismiss) private var zu
    init(e: Verteiler.Empfaenger) { _empfang = State(initialValue: Empfang(vorschau: (e.id, e.wolke))) }
    var body: some View {
        TagView(schliessen: { zu() }).environment(empfang).task { empfang.aktualisiere() }
            // Die Vorschau hinterlässt keine zweite Kopie der Fotos.
            .onDisappear { empfang.ablage.leere() }
    }
}

private struct PersonBearbeiten: View {
    let vorhanden: Verteiler.Empfaenger?
    @State private var name = ""
    @State private var alben: [Album]?
    @State private var wahl: Album?
    @State private var sichert = false
    @State private var verteiler = Verteiler.shared
    @Environment(\.dismiss) private var zu

    var body: some View {
        Form { Group {
            Section("Name") { TextField("Wie heißt die Person?", text: $name) }
            Section {
                if let alben {
                    ForEach(alben) { a in
                        Button { wahl = a } label: {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(a.titel).foregroundStyle(.white)
                                    Text(a.anzahl == 1 ? "1 Aufnahme" : "\(a.anzahl) Aufnahmen").font(.caption).foregroundStyle(Color.leise)
                                }
                                Spacer()
                                if wahl == a { Image(systemName: "checkmark").foregroundStyle(Color.glasblau) }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(wahl == a ? .isSelected : [])
                    }
                    if alben.isEmpty { Text("Lege zuerst in der App „Fotos“ ein Album an.").foregroundStyle(Color.leise) }
                } else { ProgressView() }
            } header: { Text("Album") } footer: {
                Text("Nimm ein Album, das du nicht teilst. Geteilte Alben könnte der Empfänger in „Fotos“ ganz ansehen.")
            }
        }.listRowBackground(Color.flaeche.opacity(0.7)) }
        .scrollContentBackground(.hidden)
        .background(Licht(bild: nil))
        .navigationTitle(vorhanden == nil ? "Neue Person" : "Bearbeiten")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { zu() } }
            ToolbarItem(placement: .confirmationAction) {
                if sichert { ProgressView() } else {
                    Button("Sichern", action: sichere)
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || (vorhanden == nil && wahl == nil))
                }
            }
        }
        .task {
            name = vorhanden?.person.name ?? ""
            let a = await Task.detached { Mediathek.alben() }.value
            alben = a
            if let t = vorhanden?.person.albumTitel { wahl = a.first { $0.titel == t } }
        }
        .alert("Nicht gesichert", isPresented: Binding(get: { verteiler.meldung != nil }, set: { if !$0 { verteiler.meldung = nil } })) {
            Button("OK") {}
        } message: { Text(verteiler.meldung ?? "") }
    }

    private func sichere() {
        sichert = true
        let n = name.trimmingCharacters(in: .whitespaces)
        Task {
            let gut: Bool
            if let vorhanden { gut = await verteiler.aendere(vorhanden, name: n, album: wahl) }
            else { gut = await verteiler.legeAn(name: n, album: wahl!) }
            sichert = false
            if gut { zu() }
        }
    }
}
