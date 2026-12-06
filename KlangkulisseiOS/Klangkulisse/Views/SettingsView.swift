import SwiftUI
import UniformTypeIdentifiers

/// Einstellungen: Playlisten und Boards verwalten, Überblenden einstellen.
struct SettingsView: View {
    @EnvironmentObject var store: LibraryStore
    @EnvironmentObject var engine: AudioEngine
    @EnvironmentObject var folder: FolderSync
    @Environment(\.dismiss) private var dismiss

    @State private var pendingDeleteBoardID: UUID?
    @State private var pendingDeletePlaylistID: UUID?
    @State private var confirmReplace = false

    var body: some View {
        NavigationStack {
            List {
                folderSection
                crossfadeSection
                levelSection
                playlistSection
                boardSection
                infoSection
            }
            .navigationTitle("Einstellungen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") { dismiss() }
                }
                ToolbarItem(placement: .topBarLeading) {
                    EditButton()
                }
            }
            .alert("Board löschen?", isPresented: Binding(
                get: { pendingDeleteBoardID != nil },
                set: { if !$0 { pendingDeleteBoardID = nil } }
            )) {
                Button("Löschen", role: .destructive) {
                    if let boardID = pendingDeleteBoardID,
                       let board = store.boards.first(where: { $0.id == boardID }) {
                        board.pads.forEach { engine.discardEffect(padID: $0.id) }
                        store.deleteBoard(boardID)
                    }
                    pendingDeleteBoardID = nil
                }
                Button("Abbrechen", role: .cancel) { pendingDeleteBoardID = nil }
            } message: {
                Text("Alle Felder und Geräusche dieses Boards werden entfernt.")
            }
            .alert("Playliste löschen?", isPresented: Binding(
                get: { pendingDeletePlaylistID != nil },
                set: { if !$0 { pendingDeletePlaylistID = nil } }
            )) {
                Button("Löschen", role: .destructive) {
                    if let id = pendingDeletePlaylistID { store.deletePlaylist(id) }
                    pendingDeletePlaylistID = nil
                }
                Button("Abbrechen", role: .cancel) { pendingDeletePlaylistID = nil }
            } message: {
                Text("Die Playliste und alle ihre Titel werden aus der App entfernt. Die Originale in iCloud Drive bleiben erhalten.")
            }
        }
        .statusToast(store)
    }

    // MARK: - Gemeinsamer Ordner

    private var folderSection: some View {
        Section {
            if let name = folder.folderName {
                LabeledContent("Verbunden mit", value: name)
                if let info = folder.remoteInfo {
                    LabeledContent("Im Ordner", value: info)
                }
                if let problem = folder.problem {
                    Label(problem, systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                        .textSelection(.enabled)
                }
                if let last = folder.lastSync {
                    LabeledContent("Letzter Abgleich",
                                   value: last.formatted(date: .omitted, time: .shortened))
                }
                if folder.missingCount > 0 {
                    Label("\(folder.missingCount) Datei(en) im Ordner nicht gefunden",
                          systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                }
                Button {
                    Task { await folder.syncNow(refreshFiles: true, manual: true) }
                } label: {
                    if folder.syncing {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text("Wird abgeglichen …")
                        }
                    } else {
                        Label("Jetzt abgleichen", systemImage: "arrow.triangle.2.circlepath")
                    }
                }
                .disabled(folder.syncing || store.isImporting)
                Button {
                    confirmReplace = true
                } label: {
                    Label("Stand aus dem Ordner übernehmen …", systemImage: "square.and.arrow.down.on.square")
                }
                .disabled(folder.syncing)
                .alert("Stand aus dem Ordner übernehmen?", isPresented: $confirmReplace) {
                    Button("Übernehmen", role: .destructive) {
                        Task { await folder.replaceWithFolderState() }
                    }
                    Button("Abbrechen", role: .cancel) {}
                } message: {
                    Text("Playlisten, Felder und Einstellungen dieses Geräts werden durch den Stand in „Klangkulisse.json“ ersetzt. Gedacht für ein neues Gerät, das nichts anzeigt.")
                }
                folderPickerButton("Anderen Ordner wählen …", symbol: "folder")
                Button(role: .destructive) {
                    folder.disconnect()
                } label: {
                    Label("Ordner trennen", systemImage: "xmark.circle")
                }
            } else {
                folderPickerButton("Gemeinsamen Ordner verbinden …", symbol: "folder.badge.person.crop")
            }
        } header: {
            Text("Gemeinsamer Ordner (alle Geräte)")
        } footer: {
            Text("Wähle den Ordner in iCloud Drive, in dem deine Musik und Geräusche liegen – auf jedem Gerät einmal denselben. Die App legt dort ihre Playlisten, Felder und Einstellungen ab (Datei „Klangkulisse.json“), so haben alle Geräte denselben Stand; bei Unterschieden gewinnt der zuletzt geänderte. Musik und Geräusche bleiben im Ordner, jedes Gerät hält aber eine Kopie bei sich, damit am Abend alles auch ohne Internet läuft. Beim Verbinden wird ein Stand aus dem Ordner übernommen; was es nur auf diesem Gerät gibt, kommt dazu. Aus dem Ordner gelöscht wird nie etwas.")
        }
    }

    /// Knopf mit eigenem Ordner-Wähler (ein `fileImporter` je Knopf).
    private func folderPickerButton(_ title: String, symbol: String) -> some View {
        FolderConnectButton(title: title, symbol: symbol)
    }

    // MARK: - Überblenden

    private var crossfadeSection: some View {
        Section {
            Picker("Während eines Geräuschs", selection: $store.settings.duckMode) {
                ForEach(DuckMode.allCases) { Text($0.title).tag($0) }
            }
            if store.settings.duckMode == .duck {
                sliderRow("Musik-Lautstärke dabei: \(Int(store.settings.duckLevel * 100)) %",
                          value: $store.settings.duckLevel, range: 0...0.8, step: 0.05)
            }
            sliderRow("Ausblenden der Musik: \(formatSeconds(store.settings.musicFadeOut))",
                      value: $store.settings.musicFadeOut, range: 0...5, step: 0.25)
            sliderRow("Wieder einblenden: \(formatSeconds(store.settings.musicFadeIn))",
                      value: $store.settings.musicFadeIn, range: 0...8, step: 0.5)
            sliderRow("Ausblenden beim Stopp-Knopf: \(formatSeconds(store.settings.stopFade))",
                      value: $store.settings.stopFade, range: 0...6, step: 0.5)
            sliderRow("Überlagernde Geräusche lauter als die Musik um: \(Int(store.settings.overlayHeadroom)) dB",
                      value: $store.settings.overlayHeadroom, range: 3...20, step: 1)
            Toggle("Bildschirm an, solange etwas läuft", isOn: $engine.keepScreenAwake)
        } header: {
            Text("Musik und Geräusche")
        } footer: {
            Text("Startet ein Geräusch, blendet die Musik aus. Ist das Geräusch zu Ende oder gestoppt, kommt die Musik an derselben Stelle zurück. Je Feld lässt sich stattdessen „Überlagern“ wählen: Dann läuft die Musik weiter, aber so viel leiser, dass das Geräusch um den eingestellten Abstand lauter ist (6 dB = deutlich, 10 dB = etwa doppelt so laut empfunden). Der Bildschirm bleibt nur an, während Musik oder ein Geräusch läuft – sonst sperrt sich das Gerät wie gewohnt (spart Akku).")
        }
    }

    // MARK: - Gleiche Lautstärke (1.0.5)

    private var levelSection: some View {
        let summary = store.levelSummary
        return Section {
            Toggle(isOn: $store.settings.levelMatching) {
                Label("Lautstärke angleichen", systemImage: "speaker.wave.2.circle")
            }
            if store.settings.levelMatching {
                Picker("Zielpegel", selection: $store.settings.levelTarget) {
                    Text("Leise (−23 LUFS)").tag(-23.0)
                    Text("Mittel (−20 LUFS)").tag(-20.0)
                    Text("Laut (−16 LUFS)").tag(-16.0)
                }
                HStack {
                    if store.measuringLevels {
                        ProgressView().padding(.trailing, 4)
                    }
                    Text(summary.total == 0
                         ? "Noch keine Dateien."
                         : "\(summary.measured) von \(summary.total) Dateien gemessen")
                        .foregroundStyle(.secondary)
                }
                .font(.subheadline)
                if summary.tooQuiet > 0 {
                    Text(summary.tooQuiet == 1
                         ? "1 Datei ist leiser als der Zielpegel und läuft mit voller Lautstärke. Ein leiserer Zielpegel gleicht sie mit an."
                         : "\(summary.tooQuiet) Dateien sind leiser als der Zielpegel und laufen mit voller Lautstärke. Ein leiserer Zielpegel gleicht sie mit an.")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                }
                Button {
                    store.remeasureLevels()
                } label: {
                    Label("Alle Dateien neu messen", systemImage: "arrow.clockwise")
                }
                .disabled(store.measuringLevels)
            }
        } header: {
            Text("Gleiche Lautstärke")
        } footer: {
            Text("Die App misst die Lautheit jedes Titels und jedes Geräuschs (wie Radio und Streamingdienste) und spielt lautere Dateien entsprechend leiser – so springt die Lautstärke weder zwischen den Stücken noch beim Geräusch. Gemessen wird einmal im Hintergrund; die Werte gelten auf allen Geräten. Die Lautstärke-Regler der Felder wirken zusätzlich. Insgesamt wird es dadurch etwas leiser – einfach am HomePod lauter stellen.")
        }
        .onChange(of: store.settings.levelMatching) { engine.applyLevels() }
        .onChange(of: store.settings.levelTarget) { engine.applyLevels() }
    }

    private func sliderRow(_ title: String, value: Binding<Double>, range: ClosedRange<Double>,
                           step: Double) -> some View {
        VStack(alignment: .leading) {
            Text(title)
                .font(.subheadline)
            Slider(value: value, in: range, step: step)
        }
    }

    private func formatSeconds(_ value: Double) -> String {
        guard value >= 0.05 else { return "sofort" }
        let number = value.formatted(.number.precision(.fractionLength(0...2)).locale(Locale(identifier: "de_DE")))
        return number + " s"
    }

    // MARK: - Playlisten

    private var playlistSection: some View {
        Section {
            ForEach(store.playlists) { playlist in
                NavigationLink {
                    PlaylistEditorForm(playlistID: playlist.id)
                } label: {
                    HStack {
                        Text(playlist.displayIcon)
                        Circle()
                            .fill(Color(hex: playlist.colorHex))
                            .frame(width: 12, height: 12)
                        Text(playlist.name)
                        Spacer()
                        Text("\(playlist.tracks.count)")
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }
            }
            .onMove { store.movePlaylists(fromOffsets: $0, toOffset: $1) }
            .onDelete { offsets in
                guard store.playlists.count > 1 else {
                    store.showStatus("Die letzte Playliste kann nicht gelöscht werden.")
                    return
                }
                if let index = offsets.first, store.playlists.indices.contains(index) {
                    pendingDeletePlaylistID = store.playlists[index].id
                }
            }

            Button {
                store.addPlaylist()
            } label: {
                Label("Neue Playliste", systemImage: "plus.circle.fill")
            }
        } header: {
            Text("Playlisten")
        } footer: {
            Text("Zum Sortieren „Bearbeiten“ antippen und ziehen, zum Löschen nach links wischen.")
        }
    }

    // MARK: - Boards

    private var boardSection: some View {
        Section {
            ForEach(store.boards) { board in
                NavigationLink {
                    BoardDetailView(boardID: board.id)
                } label: {
                    HStack {
                        Text(board.displayIcon)
                        Circle()
                            .fill(Color(hex: board.colorHex))
                            .frame(width: 12, height: 12)
                        Text(board.name)
                        Spacer()
                        if board.hidden {
                            Image(systemName: "eye.slash")
                                .foregroundStyle(.secondary)
                                .font(.caption)
                        }
                    }
                }
            }
            .onMove { store.moveBoards(fromOffsets: $0, toOffset: $1) }
            .onDelete { offsets in
                if let index = offsets.first, store.boards.indices.contains(index) {
                    pendingDeleteBoardID = store.boards[index].id
                }
            }

            Button {
                store.addBoard()
            } label: {
                Label("Neues Board", systemImage: "plus.circle.fill")
            }
        } header: {
            Text("Geräusche-Boards")
        } footer: {
            Text("Jedes Board hat 16 Felder. Ausgeblendete Boards erscheinen nicht in der Auswahlleiste.")
        }
    }

    // MARK: - Info

    private var infoSection: some View {
        Section {
            LabeledContent("Fassung", value: appVersion)
            NavigationLink {
                PlaybackLogView()
            } label: {
                Label("Wiedergabe-Protokoll", systemImage: "list.bullet.rectangle")
            }
        } footer: {
            Text("Tipp für den Abend: Gerät per Kabel oder Bluetooth an die Anlage, „Nicht stören“ einschalten. Die Musik läuft auch im Hintergrund und lässt sich im Kontrollzentrum steuern. Das Protokoll zeigt mit Uhrzeit, was die App beim Abspielen getan hat – hilfreich, wenn Störgeräusche auftreten.")
        }
    }

    private var appVersion: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        return "\(version) (\(build))"
    }
}

/// Öffnet den Ordner-Wähler und verbindet den gewählten Ordner.
private struct FolderConnectButton: View {
    let title: String
    let symbol: String
    @EnvironmentObject var folder: FolderSync
    @State private var showPicker = false

    var body: some View {
        Button {
            showPicker = true
        } label: {
            Label(title, systemImage: symbol)
        }
        .fileImporter(isPresented: $showPicker, allowedContentTypes: [.folder]) { result in
            if case .success(let url) = result {
                folder.connect(to: url)
            }
        }
    }
}

/// Einstellungen eines Geräusche-Boards.
struct BoardDetailView: View {
    let boardID: UUID
    @EnvironmentObject var store: LibraryStore

    private var board: SoundBoard {
        store.boards.first { $0.id == boardID } ?? Defaults.makeBoard(index: 0)
    }

    var body: some View {
        Form {
            Section("Name") {
                TextField("Name des Boards", text: Binding(
                    get: { board.name },
                    set: { value in store.updateBoard(boardID) { $0.name = value } }
                ))
            }

            Section {
                EmojiField(placeholder: "🔍", value: board.icon) { icon in
                    store.updateBoard(boardID) { $0.icon = icon }
                }
                ColorSwatchPicker(selectedHex: board.colorHex, customTitle: "Eigene Farbe mischen") { hex in
                    store.updateBoard(boardID) { $0.colorHex = hex }
                }
            } header: {
                Text("Symbol & Farbe")
            }

            Section {
                Toggle("Board ausblenden", isOn: Binding(
                    get: { board.hidden },
                    set: { value in
                        let visibleCount = store.boards.filter { !$0.hidden }.count
                        if value && visibleCount <= 1 {
                            store.showStatus("Mindestens ein Board muss sichtbar bleiben.")
                            return
                        }
                        store.updateBoard(boardID) { $0.hidden = value }
                    }
                ))
            } footer: {
                Text("Ausgeblendete Boards behalten ihre Felder und Geräusche.")
            }
        }
        .navigationTitle(board.name)
        .navigationBarTitleDisplayMode(.inline)
    }
}
