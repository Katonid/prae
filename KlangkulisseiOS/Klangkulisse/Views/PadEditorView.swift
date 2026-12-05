import SwiftUI
import UniformTypeIdentifiers

/// Editor für ein Geräusch-Feld: Beschriftung, Farbe, Tondatei, Wiedergabe,
/// Verhalten gegenüber der Musik und Gesten.
struct PadEditorView: View {
    let padID: UUID
    @EnvironmentObject var store: LibraryStore
    @EnvironmentObject var engine: AudioEngine
    @Environment(\.dismiss) private var dismiss

    @State private var showFileImporter = false

    private var pad: SoundPad {
        store.pad(padID) ?? SoundPad(colorHex: "#4361ee")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Beschriftung") {
                    TextField("Name des Feldes", text: binding(\.label))
                }

                Section("Farbe") {
                    ColorSwatchPicker(selectedHex: pad.colorHex) { hex in
                        update { $0.colorHex = hex }
                    }
                }

                soundSection

                if !pad.isEmpty {
                    musicSection
                    playbackSection
                    gestureSection
                }

                Section {
                    Toggle("Im Wiedergabemodus ausblenden", isOn: binding(\.hidden))
                }

                Section {
                    Button(role: .destructive) {
                        removeSound()
                        update { pad in
                            pad.label = ""
                            pad.volume = 1
                            pad.fadeOutSeconds = 0.5
                            pad.loops = false
                            pad.interruptsMusic = true
                            pad.afterEffect = .resume
                            pad.afterPlaylistID = nil
                            pad.hidden = false
                            pad.singleTap = .restartOrResume
                            pad.doubleTap = .none
                            pad.longPress = .stopReset
                        }
                        store.showStatus("Feld zurückgesetzt.")
                    } label: {
                        Label("Feld komplett zurücksetzen", systemImage: "arrow.counterclockwise")
                    }
                }
            }
            .navigationTitle("Feld bearbeiten")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") { dismiss() }
                }
            }
            .fileImporter(
                isPresented: $showFileImporter,
                allowedContentTypes: [.audio],
                allowsMultipleSelection: false
            ) { result in
                if case .success(let urls) = result, let url = urls.first {
                    engine.discardEffect(padID: padID)
                    store.assignSound(from: url, to: padID) {}
                }
            }
            .statusToast(store)
        }
        .presentationDetents([.large])
    }

    // MARK: - Abschnitte

    private var soundSection: some View {
        Section {
            if let name = pad.soundFileName, !pad.isEmpty {
                Label(name, systemImage: "waveform")
            } else {
                Label("Kein Geräusch zugewiesen", systemImage: "speaker.slash")
                    .foregroundStyle(.secondary)
            }
            FolderPickButton(mode: .sound(padID: padID))
            Button {
                showFileImporter = true
            } label: {
                Label(pad.isEmpty ? "Audiodatei wählen …" : "Andere Audiodatei wählen …", systemImage: "folder")
            }
            if !pad.isEmpty {
                Button {
                    Haptics.tap()
                    engine.perform(.restart, pad: pad)
                } label: {
                    Label("Probehören", systemImage: "play.circle")
                }
                Button(role: .destructive) {
                    removeSound()
                } label: {
                    Label("Geräusch entfernen", systemImage: "trash")
                }
            }
        } header: {
            Text("Geräusch")
        } footer: {
            if let source = pad.soundSourcePath {
                Text("Aus dem gemeinsamen Ordner: \(source). Alle Geräte holen sich das Geräusch von dort; auf diesem Gerät liegt eine Kopie für den Abend.")
            } else {
                Text("Die Datei kann in iCloud Drive oder „Auf meinem iPhone/iPad“ liegen. Sie wird in die App kopiert und funktioniert danach auch ohne Internet. Liegt sie im gemeinsamen Ordner, bekommen sie auch die anderen Geräte.")
            }
        }
    }

    private var musicSection: some View {
        Section {
            Picker("Während des Geräuschs", selection: Binding(
                get: { pad.interruptsMusic },
                set: { value in
                    update { $0.interruptsMusic = value }
                    if let fresh = store.pad(padID) { engine.applyPadSettings(fresh) }
                }
            )) {
                Text("Musik unterbrechen").tag(true)
                Text("Überlagern").tag(false)
            }
            .pickerStyle(.segmented)
            if pad.interruptsMusic {
                Picker("Nach dem Geräusch", selection: Binding(
                    get: { pad.afterEffect },
                    set: { value in
                        update { pad in
                            pad.afterEffect = value
                            // Beim ersten Wählen gleich eine Playliste vorbelegen.
                            if value == .startPlaylist, pad.afterPlaylistID == nil {
                                pad.afterPlaylistID = store.playlists.first?.id
                            }
                        }
                    }
                )) {
                    ForEach(AfterEffect.allCases) { Text($0.title).tag($0) }
                }
                if pad.afterEffect == .startPlaylist {
                    Picker("Playliste", selection: Binding(
                        get: { pad.afterPlaylistID ?? store.playlists.first?.id ?? UUID() },
                        set: { value in update { $0.afterPlaylistID = value } }
                    )) {
                        ForEach(store.playlists) { playlist in
                            Text("\(playlist.displayIcon) \(playlist.name)").tag(playlist.id)
                        }
                    }
                }
            }
            Toggle("Endlos wiederholen (bis zum Stoppen)", isOn: Binding(
                get: { pad.loops },
                set: { value in
                    update { $0.loops = value }
                    if let fresh = store.pad(padID) { engine.applyPadSettings(fresh) }
                }
            ))
        } header: {
            Text("Zusammenspiel mit der Musik")
        } footer: {
            Text(pad.interruptsMusic
                 ? "Unterbrechen: Beim Start des Geräuschs blendet die Musik aus. Ist das Geräusch zu Ende oder gestoppt, passiert, was unter „Nach dem Geräusch“ steht: die bisherige Musik an derselben Stelle weiter, eine andere Playliste von vorn – oder die Musik bleibt aus."
                 : "Überlagern: Die Musik läuft weiter, wird aber so weit leiser, dass das Geräusch immer deutlich lauter ist (Abstand in den Einstellungen unter „Musik und Geräusche“). Danach kommt die Musik von selbst wieder auf ihre Lautstärke.")
        }
    }

    private var playbackSection: some View {
        Section("Wiedergabe") {
            VStack(alignment: .leading) {
                Text("Lautstärke: \(Int(pad.volume * 100)) %")
                    .font(.subheadline)
                Slider(value: Binding(
                    get: { pad.volume },
                    set: { value in
                        update { $0.volume = value }
                        if let fresh = store.pad(padID) { engine.applyPadSettings(fresh) }
                    }
                ), in: 0...1)
            }
            VStack(alignment: .leading) {
                Text("Ausblenden beim Stoppen: \(pad.fadeOutSeconds, specifier: "%.1f") s")
                    .font(.subheadline)
                Slider(value: binding(\.fadeOutSeconds), in: 0...10, step: 0.5)
            }
        }
    }

    private var gestureSection: some View {
        Section {
            Picker("Einfacher Tipp", selection: binding(\.singleTap)) {
                ForEach(GestureAction.allCases) { Text($0.title).tag($0) }
            }
            Picker("Doppeltipp", selection: binding(\.doubleTap)) {
                ForEach(GestureAction.allCases) { Text($0.title).tag($0) }
            }
            Picker("Langes Drücken", selection: binding(\.longPress)) {
                ForEach(GestureAction.allCases) { Text($0.title).tag($0) }
            }
        } header: {
            Text("Gesten")
        } footer: {
            Text("Ohne Doppeltipp-Aktion reagiert der einfache Tipp sofort – im Ernstfall die bessere Wahl.")
        }
    }

    // MARK: - Änderungen

    private func update(_ change: (inout SoundPad) -> Void) {
        store.updatePad(padID, change)
    }

    private func binding<T>(_ keyPath: WritableKeyPath<SoundPad, T>) -> Binding<T> {
        Binding(
            get: { pad[keyPath: keyPath] },
            set: { value in update { $0[keyPath: keyPath] = value } }
        )
    }

    private func removeSound() {
        engine.discardEffect(padID: padID)
        store.deleteSoundFile(of: pad)
        update { pad in
            pad.soundPath = nil
            pad.soundLoudness = nil
            pad.soundFileName = nil
        }
    }
}
