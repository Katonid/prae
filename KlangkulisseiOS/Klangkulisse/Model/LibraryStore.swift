import Foundation
import SwiftUI
import UIKit

/// Verwaltet Playlisten, Geräusch-Boards und Einstellungen. Alles liegt im
/// Documents-Verzeichnis der App: eine JSON-Datei plus die übernommenen
/// Musik-, Geräusch- und Bilddateien. Damit läuft am Abend alles offline –
/// iCloud wird nur beim Laden der Dateien gebraucht.
@MainActor
final class LibraryStore: ObservableObject {

    @Published var playlists: [Playlist] = []
    @Published var selectedPlaylistID: UUID?
    @Published var boards: [SoundBoard] = []
    @Published var activeBoardID: UUID?
    @Published var settings = PlaybackSettings() {
        didSet { if settings != oldValue { scheduleSave() } }
    }
    @Published var editMode: Bool = false
    @Published var statusMessage: String?
    /// Fortschritt eines laufenden Imports (erledigt, gesamt) – nil, wenn keiner läuft.
    @Published private(set) var importProgress: (done: Int, total: Int)?

    /// Wird aufgerufen, bevor Titel gelöscht werden (damit der Player sie loslässt).
    var onTracksRemoved: ((Set<UUID>) -> Void)?

    private var saveTask: Task<Void, Never>?
    private var statusTask: Task<Void, Never>?
    private let artworkCache = NSCache<NSString, UIImage>()

    // MARK: - Pfade

    static var documentsURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }
    static var dataFileURL: URL { documentsURL.appendingPathComponent("klangkulisse.json") }
    static var musicDirURL: URL { documentsURL.appendingPathComponent("Musik", isDirectory: true) }
    static var soundDirURL: URL { documentsURL.appendingPathComponent("Geraeusche", isDirectory: true) }
    static var artworkDirURL: URL { documentsURL.appendingPathComponent("Titelbilder", isDirectory: true) }

    init() {
        for dir in [Self.musicDirURL, Self.soundDirURL, Self.artworkDirURL] {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        artworkCache.countLimit = 120
        load()
    }

    // MARK: - Zugriff Playlisten

    var selectedPlaylist: Playlist? {
        playlists.first { $0.id == selectedPlaylistID } ?? playlists.first
    }

    func playlist(_ id: UUID?) -> Playlist? {
        guard let id else { return nil }
        return playlists.first { $0.id == id }
    }

    func track(_ trackID: UUID, in playlistID: UUID?) -> Track? {
        playlist(playlistID)?.tracks.first { $0.id == trackID }
    }

    func selectPlaylist(_ id: UUID) {
        selectedPlaylistID = id
        scheduleSave()
    }

    func updatePlaylist(_ id: UUID, _ change: (inout Playlist) -> Void) {
        if let i = playlists.firstIndex(where: { $0.id == id }) {
            change(&playlists[i])
            scheduleSave()
        }
    }

    @discardableResult
    func addPlaylist() -> UUID {
        let playlist = Defaults.makePlaylist(index: playlists.count)
        playlists.append(playlist)
        selectedPlaylistID = playlist.id
        scheduleSave()
        return playlist.id
    }

    func deletePlaylist(_ id: UUID) {
        guard let index = playlists.firstIndex(where: { $0.id == id }) else { return }
        let removed = playlists[index]
        onTracksRemoved?(Set(removed.tracks.map(\.id)))
        removed.tracks.forEach(deleteFiles(of:))
        playlists.remove(at: index)
        if selectedPlaylistID == id { selectedPlaylistID = playlists.first?.id }
        scheduleSave()
    }

    func movePlaylists(fromOffsets: IndexSet, toOffset: Int) {
        playlists.move(fromOffsets: fromOffsets, toOffset: toOffset)
        scheduleSave()
    }

    func moveTracks(in playlistID: UUID, fromOffsets: IndexSet, toOffset: Int) {
        updatePlaylist(playlistID) { $0.tracks.move(fromOffsets: fromOffsets, toOffset: toOffset) }
    }

    func deleteTracks(in playlistID: UUID, at offsets: IndexSet) {
        guard let playlist = playlist(playlistID) else { return }
        let removed = offsets.compactMap { playlist.tracks.indices.contains($0) ? playlist.tracks[$0] : nil }
        onTracksRemoved?(Set(removed.map(\.id)))
        removed.forEach(deleteFiles(of:))
        updatePlaylist(playlistID) { $0.tracks.remove(atOffsets: offsets) }
    }

    func sortTracksByName(in playlistID: UUID) {
        updatePlaylist(playlistID) { list in
            list.tracks.sort { $0.fileName.localizedStandardCompare($1.fileName) == .orderedAscending }
        }
    }

    private func deleteFiles(of track: Track) {
        try? FileManager.default.removeItem(at: musicFileURL(track))
        if let art = track.artworkPath {
            try? FileManager.default.removeItem(at: Self.artworkDirURL.appendingPathComponent(art))
            artworkCache.removeObject(forKey: art as NSString)
        }
    }

    func musicFileURL(_ track: Track) -> URL {
        Self.musicDirURL.appendingPathComponent(track.relativePath)
    }

    /// Titelbild eines Titels (einmal geladen, dann aus dem Zwischenspeicher).
    func artwork(for track: Track?) -> UIImage? {
        guard let path = track?.artworkPath else { return nil }
        if let cached = artworkCache.object(forKey: path as NSString) { return cached }
        let url = Self.artworkDirURL.appendingPathComponent(path)
        guard let image = UIImage(contentsOfFile: url.path) else { return nil }
        artworkCache.setObject(image, forKey: path as NSString)
        return image
    }

    // MARK: - Musik laden

    var isImporting: Bool { importProgress != nil }

    /// Übernimmt Musikdateien und/oder ganze Ordner in eine Playliste.
    func importMusic(from urls: [URL], into playlistID: UUID) {
        guard !isImporting else {
            showStatus("Es wird bereits geladen – bitte kurz warten.")
            return
        }
        importProgress = (0, 0)
        let musicDir = Self.musicDirURL
        let artworkDir = Self.artworkDirURL

        Task {
            // Zugriff auf die gewählten Einträge (bei Ordnern gilt er für den Inhalt).
            let secured = urls.map { ($0, $0.startAccessingSecurityScopedResource()) }
            defer { for (url, ok) in secured where ok { url.stopAccessingSecurityScopedResource() } }

            let files = await Task.detached(priority: .userInitiated) {
                MediaImporter.collectAudioFiles(in: urls)
            }.value

            guard !files.isEmpty else {
                importProgress = nil
                showStatus("Keine Audiodateien gefunden (MP3, M4A, WAV, AIFF, FLAC …).")
                return
            }

            importProgress = (0, files.count)
            var added = 0
            var failed = 0
            for file in files {
                let result = await Task.detached(priority: .userInitiated) {
                    await MediaImporter.importTrack(from: file, musicDir: musicDir, artworkDir: artworkDir)
                }.value
                if let result {
                    let track = Track(
                        fileName: result.fileName,
                        relativePath: result.relativePath,
                        title: result.title,
                        artist: result.artist,
                        album: result.album,
                        duration: result.duration,
                        artworkPath: result.artworkPath
                    )
                    updatePlaylist(playlistID) { $0.tracks.append(track) }
                    added += 1
                } else {
                    failed += 1
                }
                importProgress = (added + failed, files.count)
            }
            importProgress = nil
            if failed > 0 {
                showStatus("\(added) Titel geladen, \(failed) nicht lesbar.")
            } else {
                showStatus(added == 1 ? "1 Titel geladen." : "\(added) Titel geladen.")
            }
            Haptics.success()
        }
    }

    // MARK: - Zugriff Boards

    var visibleBoards: [SoundBoard] {
        let visible = boards.filter { !$0.hidden }
        return visible.isEmpty ? Array(boards.prefix(1)) : visible
    }

    var activeBoard: SoundBoard? {
        boards.first { $0.id == activeBoardID && !$0.hidden } ?? visibleBoards.first
    }

    func pad(_ padID: UUID) -> SoundPad? {
        for board in boards {
            if let pad = board.pads.first(where: { $0.id == padID }) { return pad }
        }
        return nil
    }

    func updatePad(_ padID: UUID, _ change: (inout SoundPad) -> Void) {
        for b in boards.indices {
            if let p = boards[b].pads.firstIndex(where: { $0.id == padID }) {
                change(&boards[b].pads[p])
                scheduleSave()
                return
            }
        }
    }

    func updateBoard(_ boardID: UUID, _ change: (inout SoundBoard) -> Void) {
        if let b = boards.firstIndex(where: { $0.id == boardID }) {
            change(&boards[b])
            scheduleSave()
        }
    }

    func selectBoard(_ boardID: UUID) {
        activeBoardID = boardID
        scheduleSave()
    }

    func movePad(inBoard boardID: UUID, from source: UUID, to target: UUID) {
        guard let b = boards.firstIndex(where: { $0.id == boardID }),
              let fromIndex = boards[b].pads.firstIndex(where: { $0.id == source }),
              let toIndex = boards[b].pads.firstIndex(where: { $0.id == target }),
              fromIndex != toIndex else { return }
        withAnimation(.spring(duration: 0.3)) {
            let pad = boards[b].pads.remove(at: fromIndex)
            boards[b].pads.insert(pad, at: toIndex)
        }
        scheduleSave()
    }

    func moveBoards(fromOffsets: IndexSet, toOffset: Int) {
        boards.move(fromOffsets: fromOffsets, toOffset: toOffset)
        scheduleSave()
    }

    func addBoard() {
        let board = Defaults.makeBoard(index: boards.count)
        boards.append(board)
        activeBoardID = board.id
        scheduleSave()
        showStatus("Neues Board angelegt.")
    }

    func deleteBoard(_ boardID: UUID) {
        guard boards.count > 1 else {
            showStatus("Das letzte Board kann nicht gelöscht werden.")
            return
        }
        guard let index = boards.firstIndex(where: { $0.id == boardID }) else { return }
        boards[index].pads.forEach { deleteSoundFile(of: $0) }
        boards.remove(at: index)
        if activeBoardID == boardID { activeBoardID = visibleBoards.first?.id }
        scheduleSave()
    }

    // MARK: - Geräuschdateien

    func soundFileURL(_ pad: SoundPad) -> URL? {
        guard let path = pad.soundPath else { return nil }
        return Self.soundDirURL.appendingPathComponent(path)
    }

    /// Übernimmt eine Geräuschdatei auf ein Feld (ersetzt eine vorhandene).
    func assignSound(from url: URL, to padID: UUID, completion: @escaping () -> Void) {
        let soundDir = Self.soundDirURL
        Task {
            let secured = url.startAccessingSecurityScopedResource()
            defer { if secured { url.stopAccessingSecurityScopedResource() } }
            let result = await Task.detached(priority: .userInitiated) {
                MediaImporter.importSound(from: url, soundDir: soundDir)
            }.value
            guard let result else {
                showStatus("Datei konnte nicht übernommen werden.")
                return
            }
            if let old = pad(padID) { deleteSoundFile(of: old) }
            updatePad(padID) { pad in
                pad.soundFileName = result.fileName
                pad.soundPath = result.relativePath
                if pad.label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    pad.label = (result.fileName as NSString).deletingPathExtension
                }
            }
            completion()
            Haptics.success()
        }
    }

    func deleteSoundFile(of pad: SoundPad) {
        if let url = soundFileURL(pad) {
            try? FileManager.default.removeItem(at: url)
        }
    }

    // MARK: - Statusmeldungen (Toast)

    func showStatus(_ message: String) {
        statusMessage = message
        statusTask?.cancel()
        statusTask = Task {
            try? await Task.sleep(for: .seconds(2.8))
            if !Task.isCancelled { statusMessage = nil }
        }
    }

    // MARK: - Laden & Speichern

    private func load() {
        if let data = try? Data(contentsOf: Self.dataFileURL),
           let decoded = try? JSONDecoder().decode(AppData.self, from: data) {
            playlists = decoded.playlists
            selectedPlaylistID = decoded.selectedPlaylistID
            boards = decoded.boards
            activeBoardID = decoded.activeBoardID
            settings = decoded.settings
        }
        if playlists.isEmpty {
            playlists = [Defaults.makePlaylist(index: 0)]
        }
        if boards.isEmpty {
            boards = [Defaults.makeBoard(index: 0)]
        }
        if playlist(selectedPlaylistID) == nil { selectedPlaylistID = playlists.first?.id }
        if activeBoardID == nil { activeBoardID = boards.first?.id }
        saveNow()
    }

    func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task {
            try? await Task.sleep(for: .milliseconds(400))
            if !Task.isCancelled { saveNow() }
        }
    }

    func saveNow() {
        let data = AppData(
            playlists: playlists,
            selectedPlaylistID: selectedPlaylistID,
            boards: boards,
            activeBoardID: activeBoardID,
            settings: settings
        )
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            try encoder.encode(data).write(to: Self.dataFileURL, options: .atomic)
        } catch {
            showStatus("Speichern fehlgeschlagen – Speicher voll?")
        }
    }
}
