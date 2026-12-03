import SwiftUI

/// Wofür im gemeinsamen Ordner gewählt wird.
enum FolderPickMode {
    /// Musik für eine Playliste (mehrere Dateien oder ganze Ordner).
    case music(playlistID: UUID)
    /// Ein Geräusch für ein Feld (genau eine Datei).
    case sound(padID: UUID)
}

/// Fenster zum Durchblättern des gemeinsamen Ordners.
struct FolderBrowserSheet: View {
    let mode: FolderPickMode
    @EnvironmentObject var store: LibraryStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            FolderBrowserView(path: "", mode: mode) { dismiss() }
        }
        .statusToast(store)
    }
}

/// Eine Ebene des gemeinsamen Ordners: Unterordner zum Hineingehen,
/// Audiodateien zum Auswählen.
struct FolderBrowserView: View {
    let path: String
    let mode: FolderPickMode
    let close: () -> Void

    @EnvironmentObject var store: LibraryStore
    @EnvironmentObject var engine: AudioEngine
    @EnvironmentObject var folder: FolderSync

    @State private var folders: [String] = []
    @State private var files: [String] = []
    @State private var loading = true
    @State private var selected: Set<String> = []

    private var isMusic: Bool {
        if case .music = mode { return true }
        return false
    }

    private var title: String {
        path.isEmpty ? (folder.folderName ?? "Ordner") : (path as NSString).lastPathComponent
    }

    private func child(_ name: String) -> String {
        path.isEmpty ? name : path + "/" + name
    }

    var body: some View {
        List {
            if loading {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Ordner wird gelesen …")
                        .foregroundStyle(.secondary)
                }
            } else if folders.isEmpty && files.isEmpty {
                Text("Hier liegen keine Unterordner oder Audiodateien.")
                    .foregroundStyle(.secondary)
            }

            if !folders.isEmpty {
                Section {
                    ForEach(folders, id: \.self) { name in
                        NavigationLink {
                            FolderBrowserView(path: child(name), mode: mode, close: close)
                        } label: {
                            Label(name, systemImage: "folder.fill")
                        }
                    }
                } header: {
                    Text("Ordner")
                }
            }

            if !files.isEmpty {
                Section {
                    ForEach(files, id: \.self) { name in
                        Button {
                            tap(name)
                        } label: {
                            HStack {
                                Image(systemName: "waveform")
                                    .foregroundStyle(.secondary)
                                Text(name)
                                    .foregroundStyle(.primary)
                                    .lineLimit(2)
                                Spacer()
                                if isMusic {
                                    Image(systemName: selected.contains(name) ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(selected.contains(name) ? Color.accentColor : Color.secondary)
                                }
                            }
                        }
                    }
                } header: {
                    Text(isMusic ? "Musik – antippen zum Auswählen" : "Geräusch antippen zum Übernehmen")
                }
            }

            if isMusic && !loading && !(folders.isEmpty && files.isEmpty) {
                Section {
                    if !files.isEmpty {
                        Button {
                            if selected.count == files.count {
                                selected.removeAll()
                            } else {
                                selected = Set(files)
                            }
                        } label: {
                            Label(selected.count == files.count ? "Auswahl aufheben" : "Alle Titel hier auswählen",
                                  systemImage: "checklist")
                        }
                    }
                    Button {
                        addWholeFolder()
                    } label: {
                        Label("Ganzen Ordner „\(title)“ hinzufügen", systemImage: "plus.rectangle.on.folder")
                    }
                } footer: {
                    Text("„Ganzer Ordner“ nimmt auch alle Unterordner mit, sortiert nach Dateinamen.")
                }
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Abbrechen", action: close)
            }
            ToolbarItem(placement: .confirmationAction) {
                if isMusic {
                    Button("Hinzufügen (\(selected.count))") { addSelected() }
                        .disabled(selected.isEmpty)
                }
            }
        }
        .task {
            let listing = await folder.list(path)
            folders = listing.folders
            files = listing.files
            loading = false
        }
    }

    private func tap(_ name: String) {
        switch mode {
        case .music:
            if selected.contains(name) { selected.remove(name) } else { selected.insert(name) }
        case .sound(let padID):
            guard let url = folder.url(forRelativePath: child(name)) else { return }
            engine.discardEffect(padID: padID)
            store.assignSound(from: url, to: padID) {}
            close()
        }
    }

    private func addSelected() {
        guard case .music(let playlistID) = mode else { return }
        let urls = files.filter { selected.contains($0) }
            .compactMap { folder.url(forRelativePath: child($0)) }
        store.importMusic(from: urls, into: playlistID)
        close()
    }

    private func addWholeFolder() {
        guard case .music(let playlistID) = mode,
              let url = folder.url(forRelativePath: path) else { return }
        store.importMusic(from: [url], into: playlistID)
        close()
    }
}

/// Knopf „Aus dem gemeinsamen Ordner wählen …“ samt Fenster. Erscheint nur,
/// wenn ein Ordner verbunden ist.
struct FolderPickButton: View {
    let mode: FolderPickMode
    @EnvironmentObject var store: LibraryStore
    @EnvironmentObject var engine: AudioEngine
    @EnvironmentObject var folder: FolderSync
    @State private var showBrowser = false

    var body: some View {
        if folder.isConnected {
            Button {
                showBrowser = true
            } label: {
                Label("Aus „\(folder.folderName ?? "Ordner")“ wählen …", systemImage: "folder.badge.person.crop")
            }
            .disabled(store.isImporting)
            .sheet(isPresented: $showBrowser) {
                FolderBrowserSheet(mode: mode)
                    .environmentObject(store)
                    .environmentObject(engine)
                    .environmentObject(folder)
            }
        }
    }
}
