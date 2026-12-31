import Foundation
import SwiftUI
import UIKit

/// Fortschritt einer längeren Dateiarbeit (Laden, Abgleich) für die Anzeige.
struct BusyProgress: Equatable {
    var title: String
    var done: Int
    var total: Int
}

/// Verwaltet Playlisten, Geräusch-Boards und Einstellungen. Alles liegt im
/// Documents-Verzeichnis der App: eine JSON-Datei plus Kopien der Musik-,
/// Geräusch- und Bilddateien. Damit läuft am Abend alles offline.
///
/// Ist ein gemeinsamer Ordner verbunden (`FolderSync`), stammen die Dateien
/// von dort, und derselbe Stand liegt zusätzlich als Datei in diesem Ordner –
/// so sehen alle Geräte mit Zugriff auf den Ordner dieselben Playlisten.
@MainActor
final class LibraryStore: ObservableObject {

    @Published var playlists: [Playlist] = []
    @Published var selectedPlaylistID: UUID?
    @Published var boards: [SoundBoard] = []
    @Published var activeBoardID: UUID?
    @Published var settings = PlaybackSettings() {
        didSet { if settings != oldValue && !isAdopting { scheduleSave() } }
    }
    @Published var editMode: Bool = false
    @Published var statusMessage: String?
    /// Fortschritt einer laufenden Dateiarbeit – nil, wenn keine läuft.
    @Published var progress: BusyProgress?

    /// Zeitpunkt der letzten inhaltlichen Änderung (für den Abgleich).
    private(set) var savedAt: Date?
    /// Zeitstempel je Bereich und Gelöschtes (1.0.7, siehe `StateMerge`).
    private var settingsModifiedAt: Date?
    private var playlistOrderModifiedAt: Date?
    private var boardOrderModifiedAt: Date?
    private var deletedPlaylists: [String: Date] = [:]
    private var deletedBoards: [String: Date] = [:]
    /// Stand beim letzten Stempeln – Vergleichsbasis für `stampChanges`.
    private var baseline: AppData?

    /// Wird aufgerufen, bevor Titel gelöscht werden (damit der Player sie loslässt).
    var onTracksRemoved: ((Set<UUID>) -> Void)?
    /// Nach dem Übernehmen eines Stands von einem anderen Gerät.
    var onAdoptedRemote: (() -> Void)?
    /// Nach jedem Speichern einer inhaltlichen Änderung (Abgleich anstoßen).
    var onUserSave: (() -> Void)?
    /// Läuft gerade Musik oder ein Geräusch? (1.0.15: Messen und Kopieren
    /// halten sich dann zurück, damit die Wiedergabe – gerade über AirPlay –
    /// nicht um Rechenzeit und WLAN kämpfen muss.)
    var isPlaybackActive: (() -> Bool)?
    /// Dateien, die gerade in einem Player stecken (nicht ersetzen).
    var filesInUse: (() -> Set<String>)?
    /// Liefert zu einer gewählten Datei den Pfad im gemeinsamen Ordner
    /// (nil, wenn kein Ordner verbunden ist oder die Datei außerhalb liegt).
    var sourcePathResolver: ((URL) -> String?)?
    /// Ist gerade ein gemeinsamer Ordner verbunden?
    var folderConnected: (() -> Bool)?
    /// Nach neuen Lautheitswerten (Player-Lautstärke nachziehen).
    var onLevelsChanged: (() -> Void)?

    /// Läuft gerade die Lautheitsmessung?
    @Published private(set) var measuringLevels = false
    private var levelTask: Task<Void, Never>?
    /// Dateien, deren Messung in dieser Sitzung schon versucht wurde.
    private var levelTried = Set<String>()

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
        // Reine Auswahl: kein neuer Stand für die anderen Geräte.
        scheduleSave(markUserChange: false)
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
        updatePlaylist(playlistID) { list in
            list.tracks.remove(atOffsets: offsets)
            // Bewusst entfernte Titel kommen beim Abgleich nie von selbst
            // wieder – auch nicht, wenn die Playliste erst später mit dem
            // Ordner verknüpft wird (1.0.6: früher nur bei schon verknüpften).
            for track in removed {
                guard let path = track.sourcePath,
                      !list.excludedPaths.contains(path) else { continue }
                list.excludedPaths.append(path)
            }
        }
    }

    // MARK: - Verknüpfte Ordner

    /// Neue Dateien in diesem Ordner (Pfad im gemeinsamen Ordner, „“ = der
    /// Ordner selbst) landen beim Abgleich hinten in der Playliste.
    func linkFolder(_ path: String, to playlistID: UUID) {
        updatePlaylist(playlistID) { list in
            if !list.linkedFolders.contains(path) { list.linkedFolders.append(path) }
        }
    }

    func unlinkFolder(_ path: String, from playlistID: UUID) {
        updatePlaylist(playlistID) { list in
            // Die Liste entfernter Titel bleibt – wird wieder verknüpft,
            // kommen sie trotzdem nicht zurück.
            list.linkedFolders.removeAll { $0 == path }
        }
    }

    func sortTracksByName(in playlistID: UUID) {
        updatePlaylist(playlistID) { list in
            list.tracks.sort { $0.fileName.localizedStandardCompare($1.fileName) == .orderedAscending }
        }
    }

    private func deleteFiles(of track: Track) {
        availability[track.relativePath] = nil
        try? FileManager.default.removeItem(at: musicFileURL(track))
        if let art = track.artworkPath {
            try? FileManager.default.removeItem(at: Self.artworkDirURL.appendingPathComponent(art))
            artworkCache.removeObject(forKey: art as NSString)
        }
    }

    func musicFileURL(_ track: Track) -> URL {
        Self.musicDirURL.appendingPathComponent(track.relativePath)
    }

    func clearArtworkCache() {
        artworkCache.removeAllObjects()
    }

    /// Liegt die Datei des Titels auf diesem Gerät?
    /// Liegt die Kopie auf dem Gerät? Zwischengespeichert (1.0.13) – die
    /// Titelfolge fragt das für jede Zeile bei jedem Neuzeichnen.
    func isAvailable(_ track: Track) -> Bool {
        if let known = availability[track.relativePath] { return known }
        let exists = FileManager.default.fileExists(atPath: musicFileURL(track).path)
        availability[track.relativePath] = exists
        return exists
    }

    private var availability: [String: Bool] = [:]

    /// Nach Kopieren/Löschen von Dateien neu nachsehen lassen.
    func invalidateAvailability() {
        availability.removeAll()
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

    // MARK: - Titelbild der Playliste (1.0.12)

    private let coverCache = NSCache<NSString, UIImage>()

    func cover(for playlist: Playlist?) -> UIImage? {
        guard let playlist, let data = playlist.cover else { return nil }
        let key = "\(playlist.id.uuidString)-\(data.count)-\(data.hashValue)" as NSString
        if let cached = coverCache.object(forKey: key) { return cached }
        guard let image = UIImage(data: data) else { return nil }
        coverCache.setObject(image, forKey: key)
        return image
    }

    /// Bild verkleinern (600 px, JPEG) und als Titelbild setzen; nil entfernt es.
    func setCover(_ data: Data?, for playlistID: UUID) {
        guard let data else {
            updatePlaylist(playlistID) { $0.cover = nil }
            return
        }
        Task {
            let jpeg = await Task.detached(priority: .userInitiated) {
                MediaImporter.downscaledJPEG(from: data, maxDimension: 600)
            }.value
            guard let jpeg else {
                showStatus("Das Bild ließ sich nicht lesen.")
                return
            }
            updatePlaylist(playlistID) { $0.cover = jpeg }
            showStatus("Titelbild gesetzt.")
        }
    }

    /// Titelbild eines Titels, sonst das der Playliste.
    func artwork(for track: Track?, in playlist: Playlist?) -> UIImage? {
        artwork(for: track) ?? cover(for: playlist)
    }

    // MARK: - Musik laden

    var isImporting: Bool { progress != nil }

    /// Übernimmt Musikdateien und/oder ganze Ordner in eine Playliste.
    /// Liegen sie im gemeinsamen Ordner, merkt sich der Titel den Pfad dort.
    func importMusic(from urls: [URL], into playlistID: UUID) {
        guard !isImporting else {
            showStatus("Es wird bereits geladen – bitte kurz warten.")
            return
        }
        progress = BusyProgress(title: "Ordner wird gelesen …", done: 0, total: 0)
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
                progress = nil
                showStatus("Keine Audiodateien gefunden (MP3, M4A, WAV, AIFF, FLAC …).")
                return
            }

            // Ganze Ordner aus dem gemeinsamen Ordner merken: Was dort später
            // dazukommt, wird beim Abgleich automatisch angehängt.
            for url in urls where MediaImporter.isDirectoryURL(url) {
                if let path = sourcePathResolver?(url) { linkFolder(path, to: playlistID) }
            }

            var added = 0
            var failed = 0
            var outside = 0
            progress = BusyProgress(title: "Musik wird geladen …", done: 0, total: files.count)
            for file in files {
                let sourcePath = sourcePathResolver?(file)
                if (folderConnected?() ?? false) && sourcePath == nil { outside += 1 }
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
                        artworkPath: result.artworkPath,
                        sourcePath: sourcePath
                    )
                    updatePlaylist(playlistID) { list in
                        list.tracks.append(track)
                        if let sourcePath { list.excludedPaths.removeAll { $0 == sourcePath } }
                    }
                    added += 1
                } else {
                    failed += 1
                }
                progress = BusyProgress(title: "Musik wird geladen …", done: added + failed, total: files.count)
            }
            progress = nil
            if failed > 0 {
                showStatus("\(added) Titel geladen, \(failed) nicht lesbar.")
            } else if outside > 0 {
                showStatus("\(added) Titel geladen – \(outside) davon liegen außerhalb des gemeinsamen Ordners und sind nur auf diesem Gerät.")
            } else {
                showStatus(added == 1 ? "1 Titel geladen." : "\(added) Titel geladen.")
            }
            Haptics.success()
            measureLevelsIfNeeded()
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
        scheduleSave(markUserChange: false)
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
            let sourcePath = sourcePathResolver?(url)
            if (folderConnected?() ?? false) && sourcePath == nil {
                showStatus("Liegt außerhalb des gemeinsamen Ordners – nur auf diesem Gerät.")
            }
            if let old = pad(padID) { deleteSoundFile(of: old) }
            updatePad(padID) { pad in
                pad.soundFileName = result.fileName
                pad.soundPath = result.relativePath
                pad.soundSourcePath = sourcePath
                pad.soundLoudness = nil
                if pad.label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    pad.label = (result.fileName as NSString).deletingPathExtension
                }
            }
            completion()
            Haptics.success()
            measureLevelsIfNeeded()
        }
    }

    // MARK: - Lautstärke angleichen (1.0.5)

    /// Lautstärkefaktor eines Titels bzw. Geräuschs (1 = unverändert).
    func levelGain(for track: Track?) -> Double {
        settings.levelGain(for: track?.loudness)
    }

    func levelGain(for pad: SoundPad?) -> Double {
        settings.levelGain(for: pad?.soundLoudness)
    }

    /// Alles, was auf dem Gerät liegt und noch keinen Messwert hat, messen –
    /// eins nach dem anderen im Hintergrund. Die Werte wandern mit dem Stand
    /// in den gemeinsamen Ordner, die anderen Geräte messen also nicht nochmal.
    func measureLevelsIfNeeded() {
        guard levelTask == nil else { return }
        levelTask = Task { [weak self] in
            await self?.measureLevels()
            self?.levelTask = nil
            self?.measuringLevels = false
        }
    }

    /// Alle Messwerte verwerfen und neu messen.
    func remeasureLevels() {
        for p in playlists.indices {
            for t in playlists[p].tracks.indices { playlists[p].tracks[t].loudness = nil }
        }
        for b in boards.indices {
            for i in boards[b].pads.indices { boards[b].pads[i].soundLoudness = nil }
        }
        levelTried.removeAll()
        scheduleSave()
        onLevelsChanged?()
        measureLevelsIfNeeded()
    }

    /// Wie viele Dateien gemessen sind bzw. leiser als der Zielpegel liegen.
    var levelSummary: (measured: Int, total: Int, tooQuiet: Int) {
        let values = playlists.flatMap { $0.tracks.map(\.loudness) }
            + boards.flatMap { $0.pads.filter { $0.soundPath != nil }.map(\.soundLoudness) }
        let measured = values.compactMap { $0 }.filter { $0 > LoudnessMeter.unmeasurable + 1 }
        let quiet = measured.filter { $0 < settings.levelTarget - 1 }.count
        return (values.filter { $0 != nil }.count, values.count, quiet)
    }

    private enum LevelJob {
        case track(playlistID: UUID, trackID: UUID, url: URL)
        case pad(padID: UUID, url: URL)

        var url: URL {
            switch self {
            case .track(_, _, let url), .pad(_, let url): return url
            }
        }
    }

    private func nextLevelJob() -> LevelJob? {
        let fm = FileManager.default
        for playlist in playlists {
            for track in playlist.tracks where track.loudness == nil {
                let url = musicFileURL(track)
                guard !levelTried.contains(url.path), fm.fileExists(atPath: url.path) else { continue }
                return .track(playlistID: playlist.id, trackID: track.id, url: url)
            }
        }
        for board in boards {
            for pad in board.pads where pad.soundLoudness == nil {
                guard let url = soundFileURL(pad), !levelTried.contains(url.path),
                      fm.fileExists(atPath: url.path) else { continue }
                return .pad(padID: pad.id, url: url)
            }
        }
        return nil
    }

    private func measureLevels() async {
        var sinceSave = 0
        while !Task.isCancelled, let job = nextLevelJob() {
            // Während der Wiedergabe nicht messen (1.0.15): Das Messen
            // dekodiert die ganze Datei und belastet das Gerät.
            if isPlaybackActive?() == true {
                measuringLevels = false
                try? await Task.sleep(for: .seconds(15))
                continue
            }
            measuringLevels = true
            levelTried.insert(job.url.path)
            let url = job.url
            let value = await Task.detached(priority: .utility) {
                LoudnessMeter.integratedLoudness(of: url)
            }.value
            switch job {
            case .track(let playlistID, let trackID, _):
                PlaybackLog.shared.add("Lautheit gemessen: \(url.lastPathComponent) = \(Int(value.rounded())) LUFS")
                if let p = playlists.firstIndex(where: { $0.id == playlistID }),
                   let t = playlists[p].tracks.firstIndex(where: { $0.id == trackID }) {
                    playlists[p].tracks[t].loudness = value
                }
            case .pad(let padID, _):
                for b in boards.indices {
                    if let i = boards[b].pads.firstIndex(where: { $0.id == padID }) {
                        boards[b].pads[i].soundLoudness = value
                    }
                }
            }
            onLevelsChanged?()
            sinceSave += 1
            // Messwerte sind keine Änderung des Nutzers (1.0.14): kein
            // sofortiger Abgleich je zehn Messungen – bis 1.0.13 schrieb jedes
            // Speichern hier die ganze JSON in den Ordner, iCloud lud sie auf
            // alle Geräte, und die lasen daraufhin den Ordner neu ein. Die
            // Werte wandern mit dem nächsten regulären Abgleich (30 s).
            if sinceSave >= 10 {
                scheduleSave(markUserChange: false)
                sinceSave = 0
            }
        }
        if sinceSave > 0 { scheduleSave(markUserChange: false) }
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
            // Alte Stände bekommen einmalig Zeitstempel je Eintrag.
            apply(StateMerge.materialized(decoded))
            selectedPlaylistID = decoded.selectedPlaylistID
            activeBoardID = decoded.activeBoardID
        }
        if playlists.isEmpty {
            playlists = [Defaults.makePlaylist(index: 0)]
        }
        if boards.isEmpty {
            boards = [Defaults.makeBoard(index: 0)]
        }
        if playlist(selectedPlaylistID) == nil { selectedPlaylistID = playlists.first?.id }
        if activeBoardID == nil { activeBoardID = boards.first?.id }
        baseline = snapshot
        saveNow(markUserChange: false)
    }

    /// Setzt den Inhalt eines Stands (ohne Auswahl).
    private func apply(_ data: AppData) {
        isAdopting = true
        playlists = data.playlists
        boards = data.boards
        settings = data.settings
        isAdopting = false
        savedAt = data.savedAt
        settingsModifiedAt = data.settingsModifiedAt
        playlistOrderModifiedAt = data.playlistOrderModifiedAt
        boardOrderModifiedAt = data.boardOrderModifiedAt
        deletedPlaylists = data.deletedPlaylists
        deletedBoards = data.deletedBoards
    }

    /// Vergleicht mit dem zuletzt gestempelten Stand und versieht alles, was
    /// der Nutzer seitdem geändert hat, mit „jetzt“ (1.0.7). Hintergrundwerte
    /// (Lautheit, Ordnerpfade) zählen nicht – siehe `StateMerge.signature`.
    private func stampChanges() {
        let now = Date()
        guard let base = baseline else { baseline = snapshot; return }

        let oldPlaylists = Dictionary(base.playlists.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for i in playlists.indices {
            if let old = oldPlaylists[playlists[i].id],
               StateMerge.signature(old) == StateMerge.signature(playlists[i]) { continue }
            playlists[i].modifiedAt = now
        }
        let playlistIDs = Set(playlists.map(\.id))
        for old in base.playlists where !playlistIDs.contains(old.id) {
            deletedPlaylists[old.id.uuidString] = now
        }
        if playlists.map(\.id) != base.playlists.map(\.id) { playlistOrderModifiedAt = now }

        let oldBoards = Dictionary(base.boards.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for b in boards.indices {
            let old = oldBoards[boards[b].id]
            if old == nil || StateMerge.signature(old!) != StateMerge.signature(boards[b]) {
                boards[b].modifiedAt = now
            }
            let oldPads = Dictionary((old?.pads ?? []).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            for i in boards[b].pads.indices {
                if let oldPad = oldPads[boards[b].pads[i].id],
                   StateMerge.signature(oldPad) == StateMerge.signature(boards[b].pads[i]) { continue }
                boards[b].pads[i].modifiedAt = now
            }
        }
        let boardIDs = Set(boards.map(\.id))
        for old in base.boards where !boardIDs.contains(old.id) {
            deletedBoards[old.id.uuidString] = now
        }
        if boards.map(\.id) != base.boards.map(\.id) { boardOrderModifiedAt = now }

        if settings != base.settings { settingsModifiedAt = now }

        // Sehr alte Löschvermerke (über 90 Tage) vergessen.
        let cutoff = now.addingTimeInterval(-90 * 86_400)
        deletedPlaylists = deletedPlaylists.filter { $0.value > cutoff }
        deletedBoards = deletedBoards.filter { $0.value > cutoff }

        baseline = snapshot
    }

    /// Steht noch ein verzögertes Speichern aus, jetzt sofort – damit der
    /// Abgleich die neuesten Änderungen samt Zeitstempel sieht.
    func flushPendingSave() {
        guard saveTask != nil || pendingUserChange else { return }
        saveTask?.cancel()
        saveTask = nil
        saveNow(markUserChange: pendingUserChange)
    }

    func scheduleSave(markUserChange: Bool = true) {
        // Eine inhaltliche Änderung bleibt eine, auch wenn gleich danach
        // nur noch die Auswahl wechselt.
        let mark = markUserChange || pendingUserChange
        pendingUserChange = mark
        saveTask?.cancel()
        saveTask = Task {
            try? await Task.sleep(for: .milliseconds(400))
            if !Task.isCancelled { saveNow(markUserChange: mark) }
        }
    }

    private var pendingUserChange = false

    /// Der Stand, wie er gespeichert und mit den anderen Geräten geteilt wird.
    var snapshot: AppData {
        AppData(
            playlists: playlists,
            selectedPlaylistID: selectedPlaylistID,
            boards: boards,
            activeBoardID: activeBoardID,
            settings: settings,
            savedAt: savedAt,
            settingsModifiedAt: settingsModifiedAt,
            playlistOrderModifiedAt: playlistOrderModifiedAt,
            boardOrderModifiedAt: boardOrderModifiedAt,
            deletedPlaylists: deletedPlaylists,
            deletedBoards: deletedBoards
        )
    }

    func saveNow(markUserChange: Bool = true) {
        pendingUserChange = false
        saveTask = nil
        // Immer stempeln: auch ein Speichern „ohne Nutzeränderung“ (Auswahl)
        // kann eine vorher gemachte Änderung enthalten.
        let before = snapshot
        stampChanges()
        let changed = markUserChange || snapshot != before
        if changed { savedAt = Date() }
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            try encoder.encode(snapshot).write(to: Self.dataFileURL, options: .atomic)
            if changed { onUserSave?() }
        } catch {
            showStatus("Speichern fehlgeschlagen – Speicher voll?")
        }
    }

    /// Übernimmt den Stand eines anderen Geräts aus dem gemeinsamen Ordner.
    /// Die Auswahl (Playliste, Board) bleibt die dieses Geräts.
    func adopt(remote: AppData) {
        let oldTrackIDs = Set(playlists.flatMap { $0.tracks.map(\.id) })
        let newTrackIDs = Set(remote.playlists.flatMap { $0.tracks.map(\.id) })
        let removed = oldTrackIDs.subtracting(newTrackIDs)
        if !removed.isEmpty { onTracksRemoved?(removed) }

        saveTask?.cancel()
        saveTask = nil
        pendingUserChange = false
        apply(remote)
        if playlists.isEmpty { playlists = [Defaults.makePlaylist(index: 0)] }
        if boards.isEmpty { boards = [Defaults.makeBoard(index: 0)] }
        baseline = snapshot
        if playlist(selectedPlaylistID) == nil { selectedPlaylistID = playlists.first?.id }
        if !boards.contains(where: { $0.id == activeBoardID }) { activeBoardID = boards.first?.id }
        artworkCache.removeAllObjects()
        saveNow(markUserChange: false)
        onAdoptedRemote?()
        // Neue Werte vom anderen Gerät anwenden, Fehlendes selbst messen.
        levelTried.removeAll()
        onLevelsChanged?()
        measureLevelsIfNeeded()
    }

    /// Verhindert, dass das Übernehmen der Einstellungen als eigene Änderung zählt.
    private var isAdopting = false

    /// Löscht Kopien auf dem Gerät, die kein Titel und kein Feld mehr braucht.
    func removeUnusedLocalFiles() {
        invalidateAvailability()
        let music = Set(playlists.flatMap { $0.tracks.map(\.relativePath) })
        let art = Set(playlists.flatMap { $0.tracks.compactMap(\.artworkPath) })
        let sounds = Set(boards.flatMap { $0.pads.compactMap(\.soundPath) })
        let fm = FileManager.default
        for (dir, keep) in [(Self.musicDirURL, music), (Self.artworkDirURL, art), (Self.soundDirURL, sounds)] {
            for name in (try? fm.contentsOfDirectory(atPath: dir.path)) ?? [] where !keep.contains(name) {
                try? fm.removeItem(at: dir.appendingPathComponent(name))
            }
        }
    }
}
