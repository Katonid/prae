import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// Playliste bearbeiten als eigenes Fenster (aus der Musik-Ansicht).
struct PlaylistEditorSheet: View {
    let playlistID: UUID
    @EnvironmentObject var store: LibraryStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            PlaylistEditorForm(playlistID: playlistID)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Fertig") { dismiss() }
                    }
                }
        }
        .statusToast(store)
    }
}

/// Name, Symbol, Farbe, Musik laden und die Titel sortieren/löschen.
struct PlaylistEditorForm: View {
    let playlistID: UUID
    @EnvironmentObject var store: LibraryStore
    @EnvironmentObject var folder: FolderSync
    /// Schließt nach dem Löschen das Fenster bzw. geht eine Seite zurück.
    @Environment(\.dismiss) private var dismiss

    @State private var confirmDelete = false

    private var playlist: Playlist {
        store.playlist(playlistID) ?? Playlist(name: "", colorHex: "#9b5de5")
    }

    var body: some View {
        Form {
            Section("Name") {
                TextField("Name der Playliste", text: Binding(
                    get: { playlist.name },
                    set: { value in store.updatePlaylist(playlistID) { $0.name = value } }
                ))
            }

            Section {
                EmojiField(placeholder: "🎵", value: playlist.icon) { icon in
                    store.updatePlaylist(playlistID) { $0.icon = icon }
                }
                ColorSwatchPicker(selectedHex: playlist.colorHex, customTitle: "Eigene Farbe mischen") { hex in
                    store.updatePlaylist(playlistID) { $0.colorHex = hex }
                }
            } header: {
                Text("Symbol & Farbe")
            }

            Section {
                CoverPicker(playlistID: playlistID)
            } header: {
                Text("Titelbild")
            } footer: {
                Text("Erscheint im Player, solange kein Titel läuft, und bei Titeln ohne eigenes Bild. Wird mit den anderen Geräten abgeglichen.")
            }

            Section {
                Toggle(isOn: Binding(
                    get: { playlist.shuffle },
                    set: { value in store.updatePlaylist(playlistID) { $0.shuffle = value } }
                )) {
                    Label("Zufällige Wiedergabe", systemImage: "shuffle")
                }
            } footer: {
                Text("Aus: Die Titel laufen in der Reihenfolge unter „Titel“. Zum Ordnen „Bearbeiten“ oben tippen und ziehen – oder in der Titelfolge auf „Reihenfolge“.")
            }

            Section {
                MusicImportButtons(playlistID: playlistID)
            } header: {
                Text("Musik laden")
            } footer: {
                Text("Am einfachsten: In der Dateien-App einen Ordner in iCloud Drive anlegen (z. B. „Krimi-Dinner“), die MP3-Dateien hineinlegen und hier den Ordner wählen. Die Titel werden nach Dateinamen sortiert angehängt und in die App kopiert. Titelbilder, die in den Dateien gespeichert sind, werden automatisch übernommen.")
            }

            if folder.isConnected {
                linkSection
            }

            Section {
                if playlist.tracks.isEmpty {
                    Text("Noch keine Titel.")
                        .foregroundStyle(.secondary)
                }
                ForEach(playlist.tracks) { track in
                    HStack(spacing: 12) {
                        ArtworkView(image: store.artwork(for: track),
                                    color: Color(hex: playlist.colorHex), cornerRadius: 6)
                            .frame(width: 40, height: 40)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(track.displayTitle)
                                .lineLimit(1)
                            Text(track.artist.isEmpty ? track.fileName : track.artist)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Spacer()
                        Text(formatTime(track.duration))
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                }
                .onMove { store.moveTracks(in: playlistID, fromOffsets: $0, toOffset: $1) }
                .onDelete { store.deleteTracks(in: playlistID, at: $0) }

                if playlist.tracks.count > 1 {
                    Button {
                        store.sortTracksByName(in: playlistID)
                    } label: {
                        Label("Nach Dateinamen sortieren", systemImage: "arrow.up.arrow.down")
                    }
                }
            } header: {
                Text("Titel (\(playlist.tracks.count))")
            } footer: {
                Text("Mit „Bearbeiten“ oben die Reihenfolge ziehen; zum Entfernen nach links wischen.")
            }

            Section {
                Button(role: .destructive) {
                    confirmDelete = true
                } label: {
                    Label("Playliste löschen", systemImage: "trash")
                }
                .disabled(store.playlists.count <= 1)
            } footer: {
                if store.playlists.count <= 1 {
                    Text("Die letzte Playliste kann nicht gelöscht werden.")
                }
            }
        }
        .navigationTitle(playlist.name.isEmpty ? "Playliste" : playlist.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            // Zum Ziehen der Titel – im Fenster wie in den Einstellungen.
            ToolbarItem(placement: .primaryAction) {
                EditButton()
            }
        }
        .alert("Playliste löschen?", isPresented: $confirmDelete) {
            Button("Löschen", role: .destructive) {
                store.deletePlaylist(playlistID)
                dismiss()
            }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text("Die Playliste und alle ihre Titel werden aus der App entfernt. Die Originale in iCloud Drive bleiben erhalten.")
        }
    }

    // MARK: - Verknüpfte Ordner (1.0.3)

    private func folderTitle(_ path: String) -> String {
        path.isEmpty ? "„\(folder.folderName ?? "Gemeinsamer Ordner")“ (ganzer Ordner)" : "„\(path)“"
    }

    @ViewBuilder
    private var linkSection: some View {
        Section {
            let missing = playlist.tracks.filter { !store.isAvailable($0) }.count
            Button {
                Task { await folder.loadPlaylist(playlistID) }
            } label: {
                Label(missing > 0 ? "Alle Titel aufs Gerät laden (\(missing) fehlen)" : "Alle Titel aufs Gerät laden",
                      systemImage: "arrow.down.circle")
            }
            .disabled(folder.syncing || store.progress != nil || playlist.tracks.isEmpty)

            ForEach(playlist.linkedFolders, id: \.self) { path in
                Label(folderTitle(path), systemImage: "folder.badge.gearshape")
            }
            .onDelete { offsets in
                let paths = offsets.map { playlist.linkedFolders[$0] }
                paths.forEach { store.unlinkFolder($0, from: playlistID) }
            }

            if let suggestion = playlist.commonSourceFolder,
               !playlist.linkedFolders.contains(suggestion) {
                Button {
                    Task { await folder.linkExistingFolder(suggestion, to: playlistID) }
                } label: {
                    Label("Mit \(folderTitle(suggestion)) verknüpfen", systemImage: "link.badge.plus")
                }
            }

            let leftOut = playlist.excludedPaths.filter { playlist.isLinked($0) }
            if !leftOut.isEmpty {
                Button {
                    store.updatePlaylist(playlistID) { list in
                        let current = list
                        list.excludedPaths.removeAll { current.isLinked($0) }
                    }
                    Task { await folder.syncNow(refreshFiles: true, manual: true) }
                } label: {
                    Label("\(leftOut.count) weggelassene Titel aus dem Ordner aufnehmen",
                          systemImage: "arrow.uturn.backward")
                }
            }
        } header: {
            Text("Gemeinsamer Ordner")
        } footer: {
            Text("„Alle Titel laden“ holt fehlende Dateien aus dem Ordner auf dieses Gerät, mehrere gleichzeitig. " + (playlist.linkedFolders.isEmpty
                 ? "Ist die Playliste mit einem Ordner verknüpft, werden Stücke, die dort später dazukommen, beim Abgleich automatisch hinten angehängt. „Ganzen Ordner hinzufügen“ verknüpft von selbst."
                 : "Neue Stücke in diesem Ordner (auch in Unterordnern) werden beim Abgleich hinten an die Playliste gehängt. Entfernte Titel kommen nicht von selbst wieder. Zum Lösen nach links wischen."))
        }
    }
}

/// Titelbild einer Playliste wählen: aus Fotos oder als Bilddatei (1.0.12).
/// Eigene Ansicht, damit ihr `fileImporter` nicht mit dem der Musik-Knöpfe
/// in derselben Ansicht hängt.
struct CoverPicker: View {
    let playlistID: UUID
    @EnvironmentObject var store: LibraryStore

    @State private var photoItem: PhotosPickerItem?
    @State private var showFiles = false

    private var playlist: Playlist? { store.playlist(playlistID) }

    var body: some View {
        HStack(spacing: 14) {
            ArtworkView(image: store.cover(for: playlist),
                        color: Color(hex: playlist?.colorHex ?? "#9b5de5"), cornerRadius: 10)
                .frame(width: 64, height: 64)
            VStack(alignment: .leading, spacing: 10) {
                PhotosPicker(selection: $photoItem, matching: .images) {
                    Label("Aus Fotos wählen …", systemImage: "photo.on.rectangle")
                }
                Button {
                    showFiles = true
                } label: {
                    Label("Bilddatei wählen …", systemImage: "doc.richtext")
                }
                .fileImporter(isPresented: $showFiles, allowedContentTypes: [.image],
                              allowsMultipleSelection: false) { result in
                    guard case .success(let urls) = result, let url = urls.first else { return }
                    let secured = url.startAccessingSecurityScopedResource()
                    defer { if secured { url.stopAccessingSecurityScopedResource() } }
                    var data: Data?
                    var coordError: NSError?
                    NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordError) { readURL in
                        data = try? Data(contentsOf: readURL)
                    }
                    if let data {
                        store.setCover(data, for: playlistID)
                    } else {
                        store.showStatus("Die Bilddatei ließ sich nicht öffnen.")
                    }
                }
                if playlist?.cover != nil {
                    Button(role: .destructive) {
                        store.setCover(nil, for: playlistID)
                    } label: {
                        Label("Titelbild entfernen", systemImage: "trash")
                    }
                }
            }
            .buttonStyle(.borderless)
        }
        .padding(.vertical, 4)
        .onChange(of: photoItem) {
            guard let item = photoItem else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self) {
                    store.setCover(data, for: playlistID)
                } else {
                    store.showStatus("Das Foto ließ sich nicht laden.")
                }
                photoItem = nil
            }
        }
    }
}
