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
    @State private var neuEigen = false
    @State private var ausWidget: Widgetziel?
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
                Section {
                    if let e = verteiler.eigen {
                        NavigationLink(value: e.id) { Zeile(e: e) }
                    } else {
                        Button { neuEigen = true } label: { Label("Eigenen Rückblick anlegen", systemImage: "person.crop.square") }
                            .disabled(zugriff != .authorized)
                    }
                } header: { Text("Für mich") } footer: {
                    if verteiler.eigen == nil { Text("Aus einem Album deiner Wahl, nur für dich. Dafür wird nichts hochgeladen.") }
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
            .sheet(isPresented: $neuEigen) { NavigationStack { PersonBearbeiten(vorhanden: nil, eigen: true) } }
        }
        .onOpenURL { zeige(Widgetziel($0)) }
        .fullScreenCover(item: Binding(get: { ausWidget.flatMap { z in verteiler.finde(z.person) == nil ? nil : z } }, set: { ausWidget = $0 })) { z in
            if let e = verteiler.finde(z.person) { Vorschau(e: e, foto: z.foto) }
        }
        .task { verteiler.ladeEigen() }
        .onChange(of: phase) { zugriff = PHPhotoLibrary.authorizationStatus(for: .readWrite) }
        .onChange(of: verteiler.laeuft) { zugriff = PHPhotoLibrary.authorizationStatus(for: .readWrite) }
        .alert("Weißt du noch?", isPresented: Binding(get: { verteiler.meldung != nil && !neu && !neuEigen }, set: { if !$0 { verteiler.meldung = nil } })) {
            Button("OK") {}
        } message: { Text(verteiler.meldung ?? "") }
    }

    /// Über einem offenen Blatt erschiene nichts; deshalb geht erst zu, was offen ist.
    /// Nur eine Einladung bleibt stehen, sie wird gerade verschickt.
    private func zeige(_ ziel: Widgetziel?) {
        guard let ziel, !verteiler.pausiert else { return }
        let wurzel = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow?.rootViewController }.first
        guard let wurzel, wurzel.presentedViewController != nil else { ausWidget = ziel; return }
        wurzel.dismiss(animated: false) {
            Task {
                try? await Task.sleep(for: .milliseconds(400))      // SwiftUI muss das Schließen erst mitbekommen
                ausWidget = ziel
            }
        }
    }

    private struct Zeile: View {
        let e: Verteiler.Empfaenger
        var body: some View {
            VStack(alignment: .leading, spacing: 4) {
                Text(e.person.name).font(.system(.title3, design: .rounded, weight: .bold))
                Label(e.zustand, systemImage: e.fehler ? "exclamationmark.triangle.fill" : e.istEigen ? "photo.on.rectangle" : "checkmark.icloud.fill")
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
    @State private var info: Fotokennung?
    @State private var heraus: Verteiler.Sorge?
    @Environment(\.dismiss) private var zurueck

    var body: some View {
        if let e = verteiler.finde(id) {
            Form { Group {
                Section {
                    LabeledContent("Album", value: e.person.albumTitel)
                    Text(e.zustand).foregroundStyle(e.fehler ? Color.rosa : Color.leise)
                    if e.albumFehlt { Button("Album auf diesem Gerät auswählen") { bearbeiten = true } }
                }
                if !e.sorgen.isEmpty {
                    Section {
                        ForEach(e.sorgen) { s in
                            if let id = s.ortlich {
                                Button { info = Fotokennung(id: id) } label: { Sorgenzeile(s: s) }.buttonStyle(.plain)
                                    .accessibilityHint("Zeigt, welches Foto das ist")
                                Button("Aus dem Album nehmen", role: .destructive) { heraus = s }
                            } else { Sorgenzeile(s: s) }
                        }
                        Button("Jetzt noch einmal versuchen") { Task { await verteiler.laufe() } }.disabled(verteiler.laeuft)
                    } header: { Text("Nicht geladen") } footer: {
                        Text("Tippe auf das Foto, um Dateiname und Alben zu sehen. Aus dem Album genommen, bleibt es in deiner Mediathek.")
                    }
                }
                Section {
                    Button { picker = true } label: { Label("Fotos hinzufügen", systemImage: "photo.badge.plus") }
                    Button { vorschau = true } label: { Label(e.istEigen ? "Rückblick ansehen" : "Ansehen, was \(e.person.name) heute sieht", systemImage: "eye") }
                    NavigationLink { JahrView(e: e) } label: { Label("Jahresübersicht", systemImage: "calendar") }
                } footer: {
                    Text("Hinzugefügte Fotos kommen in das Album „\(e.person.albumTitel)“. Du kannst sie auch direkt in der App „Fotos“ dort hineinlegen. \(e.istEigen ? "Du siehst" : "\(e.person.name) sieht") jedes erst an seinem Jahrestag.")
                }
                if !e.istEigen { Section {
                    Button {
                        guard let w = e.quelle as? CKWolke else { return }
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
                } }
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
            .sheet(isPresented: $bearbeiten) { NavigationStack { PersonBearbeiten(vorhanden: e, eigen: e.istEigen) } }
            .fullScreenCover(isPresented: $vorschau) { Vorschau(e: e) }
            .sheet(item: $info) { FotoinfoView(id: $0.id) }
            .alert("Aus dem Album nehmen?", isPresented: Binding(get: { heraus != nil }, set: { if !$0 { heraus = nil } }), presenting: heraus) { s in
                Button("Herausnehmen", role: .destructive) { Task { await verteiler.nimmHeraus(s, aus: e) } }
                Button("Abbrechen", role: .cancel) {}
            } message: { s in
                Text("Die Aufnahme vom \(s.aufnahme.tag.text("d. MMMM yyyy")) kommt aus dem Album „\(e.person.albumTitel)“. In deiner Mediathek bleibt sie.")
            }
            .confirmationDialog("\(e.person.name) entfernen?", isPresented: $fragt, titleVisibility: .visible) {
                Button("Entfernen", role: .destructive) {
                    if e.istEigen { verteiler.entferneEigen(); zurueck() } else { Task { await verteiler.entferne(e); zurueck() } }
                }
            } message: {
                Text(e.istEigen ? "Nur der Rückblick verschwindet aus der App. Dein Album bleibt, wie es ist." : "Die Freigabe endet, und die Fotos verschwinden aus der App von \(e.person.name). Dein Album bleibt, wie es ist.")
            }
        } else {
            Text("Diese Person gibt es nicht mehr.")
        }
    }
}

private struct Sorgenzeile: View {
    let s: Verteiler.Sorge
    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            if let id = s.ortlich { Mediathekbild(id: id, kante: 400).frame(width: 84, height: 84).clipShape(RoundedRectangle(cornerRadius: 12)) }
            VStack(alignment: .leading, spacing: 4) {
                Text("\(s.aufnahme.istVideo ? "Video" : s.aufnahme.istLive ? "Live-Foto" : "Foto") vom \(s.aufnahme.tag.text("d. MMMM yyyy")), \(s.aufnahme.uhrzeit) Uhr")
                    .font(.system(.body, design: .rounded, weight: .semibold))
                Text(s.grund).font(.subheadline).foregroundStyle(Color.leise)
            }
            Spacer(minLength: 0)
            if s.ortlich != nil { Image(systemName: "info.circle").foregroundStyle(Color.glasblau) }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

private struct Vorschau: View {
    @State private var empfang: Empfang
    @Environment(\.dismiss) private var zu
    private let e: Verteiler.Empfaenger
    private let foto: String?
    init(e: Verteiler.Empfaenger, foto: String? = nil) {
        (self.e, self.foto) = (e, foto)
        _empfang = State(initialValue: Empfang(vorschau: (e.id, e.quelle)))
    }
    var body: some View {
        TagView(schliessen: { zu() }, startfoto: foto).environment(empfang).task { empfang.aktualisiere() }
            .environment(\.fotosuche, Fotosuche(person: e.id))
            // Die Vorschau hinterlässt keine zweite Kopie der Fotos; beim eigenen Rückblick bleiben die elf Tage liegen.
            .onDisappear { if !e.istEigen { empfang.ablage.leere() } }
    }
}

/// Aus dem Widget angetippt: `weisstdunoch://person/<Bereich>/<Foto>`.
private struct Widgetziel: Identifiable {
    let person: String, foto: String?
    var id: String { person + (foto ?? "") }
    init?(_ u: URL) {
        let t = u.pathComponents.filter { $0 != "/" }
        guard u.host() == "person", let p = t.first else { return nil }
        (person, foto) = (p, t.count > 1 ? t[1] : nil)
    }
}

private struct PersonBearbeiten: View {
    let vorhanden: Verteiler.Empfaenger?
    var eigen = false
    @State private var neuesAlbum = ""
    @State private var name = ""
    @State private var alben: [Album]?
    @State private var wahl: Album?
    @State private var sichert = false
    @State private var verteiler = Verteiler.shared
    @Environment(\.dismiss) private var zu

    var body: some View {
        Form { Group {
            if !eigen { Section("Name") { TextField("Wie heißt die Person?", text: $name) } }
            Section {
                HStack {
                    TextField("Name des neuen Albums", text: $neuesAlbum)
                    Button("Anlegen") {
                        let titel = neuesAlbum.trimmingCharacters(in: .whitespaces)
                        Task {
                            do {
                                let a = try await Mediathek.legeAlbumAn(titel)
                                alben = [a] + (alben ?? [])
                                wahl = a
                                neuesAlbum = ""
                            } catch { verteiler.meldung = error.localizedDescription }
                        }
                    }
                    .disabled(neuesAlbum.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            } header: { Text("Neues Album") } footer: { Text("Es entsteht leer in der App „Fotos“. Füllen kannst du es danach dort oder hier.") }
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
                if !eigen { Text("Nimm ein Album, das du nicht teilst. Geteilte Alben könnte der Empfänger in „Fotos“ ganz ansehen.") }
            }
        }.listRowBackground(Color.flaeche.opacity(0.7)) }
        .scrollContentBackground(.hidden)
        .background(Licht(bild: nil))
        .navigationTitle(eigen ? Eigen.name : vorhanden == nil ? "Neue Person" : "Bearbeiten")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { zu() } }
            ToolbarItem(placement: .confirmationAction) {
                if sichert { ProgressView() } else {
                    Button("Sichern", action: sichere)
                        .disabled((!eigen && name.trimmingCharacters(in: .whitespaces).isEmpty) || ((eigen || vorhanden == nil) && wahl == nil))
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
        if eigen, let wahl { verteiler.waehleEigen(wahl); return zu() }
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
