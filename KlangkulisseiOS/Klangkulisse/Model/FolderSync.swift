import Foundation
import UIKit

/// Abgleich über einen **gemeinsamen Ordner** (z. B. in iCloud Drive).
///
/// - Jedes Gerät wählt den Ordner einmal selbst. Die Erlaubnis dafür
///   (Lesezeichen) gilt nur auf diesem Gerät und liegt in den UserDefaults –
///   Apple lässt sie nicht von Gerät zu Gerät wandern.
/// - Playlisten, Boards und Einstellungen liegen als `Klangkulisse.json` im
///   Ordner. Bei Unterschieden gewinnt der jüngere Stand (`savedAt`).
/// - Musik und Geräusche bleiben, wo sie sind; die Titel merken sich nur den
///   Pfad im Ordner. Für den Abend hält jedes Gerät eine Kopie bei sich
///   (`Documents/Musik`, nicht in iCloud) und frischt sie auf, wenn sich
///   die Datei im Ordner ändert. So läuft alles auch ohne Internet.
@MainActor
final class FolderSync: ObservableObject {

    weak var store: LibraryStore?

    @Published private(set) var folderName: String?
    @Published private(set) var lastSync: Date?
    @Published private(set) var syncing = false
    /// Titel/Geräusche aus dem Ordner, deren Datei dort gerade nicht zu finden ist.
    @Published private(set) var missingCount = 0

    private(set) var rootURL: URL?
    private var pushTask: Task<Void, Never>?
    private var pollTask: Task<Void, Never>?

    static let stateFileName = "Klangkulisse.json"
    private static let bookmarkKey = "gemeinsamerOrdnerLesezeichen"

    var isConnected: Bool { rootURL != nil }

    init() {
        restoreBookmark()
    }

    // MARK: - Ordner verbinden

    /// Verbindet den gewählten Ordner. Liegt dort schon ein Stand (von einem
    /// anderen Gerät), wird er übernommen; Playlisten und Boards, die es nur
    /// auf diesem Gerät gibt, kommen dazu.
    func connect(to url: URL) {
        disconnect(silently: true)
        guard url.startAccessingSecurityScopedResource() else {
            store?.showStatus("Kein Zugriff auf diesen Ordner.")
            return
        }
        do {
            let bookmark = try url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
            UserDefaults.standard.set(bookmark, forKey: Self.bookmarkKey)
        } catch {
            url.stopAccessingSecurityScopedResource()
            store?.showStatus("Der Ordner ließ sich nicht dauerhaft merken.")
            return
        }
        rootURL = url
        folderName = url.lastPathComponent
        Task { await firstSync() }
        startPolling()
    }

    /// Trennt den Ordner. Playlisten und Kopien auf dem Gerät bleiben.
    func disconnect(silently: Bool = false) {
        pollTask?.cancel()
        pollTask = nil
        pushTask?.cancel()
        rootURL?.stopAccessingSecurityScopedResource()
        rootURL = nil
        folderName = nil
        missingCount = 0
        if !silently {
            UserDefaults.standard.removeObject(forKey: Self.bookmarkKey)
            store?.showStatus("Ordner getrennt – alles bleibt auf diesem Gerät erhalten.")
        }
    }

    private func restoreBookmark() {
        guard let data = UserDefaults.standard.data(forKey: Self.bookmarkKey) else { return }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: data, options: [], relativeTo: nil,
                                 bookmarkDataIsStale: &stale),
              url.startAccessingSecurityScopedResource() else { return }
        if stale, let fresh = try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil) {
            UserDefaults.standard.set(fresh, forKey: Self.bookmarkKey)
        }
        rootURL = url
        folderName = url.lastPathComponent
    }

    /// Nach dem Start bzw. beim Zurückkehren in den Vordergrund.
    func start() {
        guard isConnected else { return }
        Task { await syncNow(refreshFiles: true) }
        startPolling()
    }

    func appBecameActive() {
        guard isConnected else { return }
        Task { await syncNow(refreshFiles: true) }
        startPolling()
    }

    func appWentToBackground() {
        pollTask?.cancel()
        pollTask = nil
    }

    /// Solange die App offen ist, alle 30 Sekunden nach Änderungen anderer Geräte schauen.
    private func startPolling() {
        guard pollTask == nil else { return }
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(30))
                guard !Task.isCancelled, let self else { return }
                await self.syncNow(refreshFiles: false)
            }
        }
    }

    // MARK: - Pfade im Ordner

    /// Pfad einer Datei relativ zum gemeinsamen Ordner – nil, wenn sie
    /// außerhalb liegt; „“ für den Ordner selbst.
    func relativePath(of url: URL) -> String? {
        guard let rootURL else { return nil }
        let root = Self.normalized(rootURL)
        let file = Self.normalized(url)
        if file == root { return "" }
        if file.hasPrefix(root + "/") {
            return String(file.dropFirst(root.count + 1))
        }
        // Der Dokumentenwähler liefert denselben Ort manchmal unter einem
        // anderen Pfad als das Lesezeichen (1.0.3: so blieben Titel ohne
        // Bezug zum Ordner). Dann am Ordnernamen festmachen und prüfen, ob
        // die Datei dort wirklich liegt.
        let parts = file.split(separator: "/").map(String.init)
        let rootName = rootURL.lastPathComponent
        for index in parts.indices.reversed() where parts[index] == rootName {
            let rest = parts[(index + 1)...].joined(separator: "/")
            if rest.isEmpty { return "" }
            let candidate = rootURL.appendingPathComponent(rest)
            let placeholder = candidate.deletingLastPathComponent()
                .appendingPathComponent("." + candidate.lastPathComponent + ".icloud")
            if FileManager.default.fileExists(atPath: candidate.path)
                || FileManager.default.fileExists(atPath: placeholder.path) {
                return rest
            }
        }
        return nil
    }

    func url(forRelativePath path: String) -> URL? {
        guard let rootURL else { return nil }
        return path.isEmpty ? rootURL : rootURL.appendingPathComponent(path)
    }

    /// Vergleichbare Pfadform: Symlinks aufgelöst, „/private“ vorn entfernt.
    private static func normalized(_ url: URL) -> String {
        var path = url.standardizedFileURL.resolvingSymlinksInPath().path
        if path.hasPrefix("/private/") { path = String(path.dropFirst("/private".count)) }
        while path.hasSuffix("/") { path.removeLast() }
        return path
    }

    // MARK: - Stand abgleichen

    private var stateFileURL: URL? {
        rootURL?.appendingPathComponent(Self.stateFileName)
    }

    /// Nach einer eigenen Änderung den Stand bald in den Ordner schreiben.
    func pushSoon() {
        guard isConnected else { return }
        pushTask?.cancel()
        pushTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled, let self else { return }
            await self.pushNow()
        }
    }

    private func pushNow() async {
        guard let store, let url = stateFileURL else { return }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
        guard let data = try? encoder.encode(store.snapshot) else { return }
        let ok = await Task.detached(priority: .utility) {
            MediaImporter.writeCoordinated(data, to: url)
        }.value
        if ok { lastSync = Date() }
    }

    private func readRemote() async -> AppData? {
        guard let url = stateFileURL else { return nil }
        let data = await Task.detached(priority: .utility) {
            MediaImporter.readCoordinated(url)
        }.value
        guard let data else { return nil }
        return try? JSONDecoder().decode(AppData.self, from: data)
    }

    /// Erster Abgleich nach dem Verbinden: Stand im Ordner hat Vorrang,
    /// nur hier vorhandene Playlisten/Boards mit Inhalt kommen hinzu.
    private func firstSync() async {
        guard let store else { return }
        syncing = true
        defer { syncing = false }
        if var remote = await readRemote() {
            let remotePlaylistIDs = Set(remote.playlists.map(\.id))
            let localOnly = store.playlists.filter { !$0.tracks.isEmpty && !remotePlaylistIDs.contains($0.id) }
            let remoteBoardIDs = Set(remote.boards.map(\.id))
            let localBoards = store.boards.filter { board in
                !remoteBoardIDs.contains(board.id) && board.pads.contains { !$0.isEmpty }
            }
            let merged = !localOnly.isEmpty || !localBoards.isEmpty
            remote.playlists.append(contentsOf: localOnly)
            remote.boards.append(contentsOf: localBoards)
            store.adopt(remote: remote)
            if merged {
                // Den zusammengeführten Stand gleich für die anderen Geräte ablegen.
                store.saveNow(markUserChange: true)
            }
            store.showStatus("Mit „\(folderName ?? "Ordner")“ verbunden – Stand übernommen.")
        } else {
            await pushNow()
            store.showStatus("Mit „\(folderName ?? "Ordner")“ verbunden.")
        }
        lastSync = Date()
        await refreshLocalCopies()
    }

    /// Vergleicht den eigenen Stand mit dem im Ordner. Der jüngere gewinnt.
    func syncNow(refreshFiles: Bool, manual: Bool = false) async {
        guard let store, isConnected, !syncing else { return }
        syncing = true
        defer { syncing = false }

        let remote = await readRemote()
        var adopted = false
        if let remote {
            let remoteDate = remote.savedAt ?? .distantPast
            let localDate = store.savedAt ?? .distantPast
            if remoteDate > localDate {
                store.adopt(remote: remote)
                adopted = true
                if manual { store.showStatus("Neuerer Stand aus dem Ordner übernommen.") }
            } else if localDate > remoteDate {
                await pushNow()
            }
        } else {
            await pushNow()
        }
        lastSync = Date()
        if refreshFiles || adopted {
            await refreshLocalCopies()
        }
        if manual {
            var message = missingCount > 0
                ? "Abgeglichen – \(missingCount) Datei(en) im Ordner nicht gefunden."
                : "Abgeglichen – alles auf diesem Gerät."
            if let addedNote { message = addedNote + " " + message }
            if !adopted || addedNote != nil { store.showStatus(message) }
        }
        addedNote = nil
    }

    // MARK: - Kopien für den Abend

    struct CopyJob: Sendable {
        var source: URL
        var target: URL
        var artworkTarget: URL?
    }

    /// Hinweis auf neu angehängte Titel für die Meldung nach „Jetzt abgleichen“.
    private var addedNote: String?

    /// Lädt alle Titel einer Playliste auf einmal aufs Gerät (1.0.4, Knopf
    /// „Alle laden“). Fehlende oder im Ordner neuere Dateien werden geholt,
    /// mehrere gleichzeitig.
    func loadPlaylist(_ playlistID: UUID) async {
        guard let store, isConnected else {
            store?.showStatus("Erst in den Einstellungen den gemeinsamen Ordner verbinden.")
            return
        }
        guard !syncing else {
            store.showStatus("Der Abgleich läuft gerade – bitte kurz warten.")
            return
        }
        syncing = true
        defer { syncing = false }
        let result = await refreshLocalCopies(onlyPlaylist: playlistID)
        guard let playlist = store.playlist(playlistID) else { return }
        let stillMissing = playlist.tracks.filter { !store.isAvailable($0) }.count
        if stillMissing == 0 {
            store.showStatus(result.copied == 0
                             ? "Alle \(playlist.tracks.count) Titel sind schon auf dem Gerät."
                             : "\(result.copied) Titel geladen – „\(playlist.name)“ ist komplett auf dem Gerät.")
        } else {
            store.showStatus("\(result.copied) Titel geladen, \(stillMissing) nicht im gemeinsamen Ordner gefunden.")
        }
        Haptics.success()
    }

    /// Holt fehlende oder geänderte Dateien aus dem Ordner auf das Gerät –
    /// alles oder nur die Titel einer Playliste.
    @discardableResult
    func refreshLocalCopies(onlyPlaylist: UUID? = nil) async -> (copied: Int, missing: Int) {
        guard let store, let rootURL else { return (0, 0) }
        await linkWithFolder()

        typealias Job = CopyJob
        var jobs: [Job] = []
        var replaced = Set<String>()
        var missing = 0
        let fm = FileManager.default

        func plan(sourcePath: String, target: URL, artworkTarget: URL?) {
            let source = rootURL.appendingPathComponent(sourcePath)
            let placeholder = source.deletingLastPathComponent()
                .appendingPathComponent("." + source.lastPathComponent + ".icloud")
            let sourceExists = fm.fileExists(atPath: source.path) || fm.fileExists(atPath: placeholder.path)
            let localExists = fm.fileExists(atPath: target.path)
            if !sourceExists {
                if !localExists { missing += 1 }
                return
            }
            if !localExists {
                jobs.append(Job(source: source, target: target, artworkTarget: artworkTarget))
            } else if let sourceDate = MediaImporter.modificationDate(source),
                      let localDate = MediaImporter.modificationDate(target),
                      sourceDate > localDate {
                // Datei im Ordner wurde ersetzt – Kopie auffrischen (und neu messen).
                replaced.insert(target.path)
                jobs.append(Job(source: source, target: target, artworkTarget: artworkTarget))
            } else if let artworkTarget, !fm.fileExists(atPath: artworkTarget.path) {
                jobs.append(Job(source: target, target: target, artworkTarget: artworkTarget))
            }
        }

        for playlist in store.playlists where onlyPlaylist == nil || playlist.id == onlyPlaylist {
            for track in playlist.tracks {
                guard let sourcePath = track.sourcePath else { continue }
                plan(sourcePath: sourcePath,
                     target: store.musicFileURL(track),
                     artworkTarget: track.artworkPath.map { LibraryStore.artworkDirURL.appendingPathComponent($0) })
            }
        }
        for board in store.boards where onlyPlaylist == nil {
            for pad in board.pads {
                guard let sourcePath = pad.soundSourcePath, let target = store.soundFileURL(pad) else { continue }
                plan(sourcePath: sourcePath, target: target, artworkTarget: nil)
            }
        }

        if !jobs.isEmpty {
            let title = "Dateien für den Abend werden geladen …"
            store.progress = BusyProgress(title: title, done: 0, total: jobs.count)
            var done = 0
            // Bis zu vier Dateien gleichzeitig – iCloud lädt dann parallel.
            await withTaskGroup(of: Void.self) { group in
                var next = 0
                while next < min(4, jobs.count) {
                    let job = jobs[next]
                    next += 1
                    group.addTask(priority: .utility) { await Self.perform(job) }
                }
                while await group.next() != nil {
                    done += 1
                    store.progress = BusyProgress(title: title, done: done, total: jobs.count)
                    if next < jobs.count {
                        let job = jobs[next]
                        next += 1
                        group.addTask(priority: .utility) { await Self.perform(job) }
                    }
                }
            }
            store.progress = nil
            store.clearArtworkCache()
        }
        if !replaced.isEmpty {
            for p in store.playlists.indices {
                for t in store.playlists[p].tracks.indices
                where replaced.contains(store.musicFileURL(store.playlists[p].tracks[t]).path) {
                    store.playlists[p].tracks[t].loudness = nil
                }
            }
            for b in store.boards.indices {
                for i in store.boards[b].pads.indices {
                    if let url = store.soundFileURL(store.boards[b].pads[i]), replaced.contains(url.path) {
                        store.boards[b].pads[i].soundLoudness = nil
                    }
                }
            }
        }
        store.measureLevelsIfNeeded()
        if onlyPlaylist == nil { missingCount = missing }
        store.removeUnusedLocalFiles()
        store.objectWillChange.send()
        return (jobs.filter { $0.source != $0.target }.count, missing)
    }

    private nonisolated static func perform(_ job: CopyJob) async {
        if job.source != job.target {
            try? MediaImporter.copyCoordinated(from: job.source, to: job.target)
            // Kopie bekommt das Datum der Quelle – sonst gälte sie
            // beim nächsten Vergleich fälschlich als veraltet oder neu.
            if let date = MediaImporter.modificationDate(job.source) {
                try? FileManager.default.setAttributes([.modificationDate: date],
                                                       ofItemAtPath: job.target.path)
            }
        }
        if let artworkTarget = job.artworkTarget,
           !FileManager.default.fileExists(atPath: artworkTarget.path)
            || job.source != job.target {
            await MediaImporter.writeArtwork(of: job.target, to: artworkTarget)
        }
    }

    // MARK: - Ordner einlesen (1.0.3)

    /// 1. Titel und Geräusche ohne Pfad im Ordner (z. B. vor dem Verbinden
    ///    oder über den Dokumentenwähler geladen) am Dateinamen wiederfinden –
    ///    sonst kann kein anderes Gerät sie holen.
    /// 2. Neue Dateien in verknüpften Ordnern hinten an die Playliste hängen.
    private func linkWithFolder() async {
        guard let store, let rootURL else { return }
        let index = await Task.detached(priority: .utility) {
            MediaImporter.audioPaths(under: rootURL)
        }.value
        guard !index.isEmpty else { return }

        var byName: [String: String] = [:]
        for path in index {
            let name = (path as NSString).lastPathComponent.lowercased()
            if byName[name] == nil { byName[name] = path }
        }

        var changed = false
        var linked = 0
        for p in store.playlists.indices {
            for t in store.playlists[p].tracks.indices where store.playlists[p].tracks[t].sourcePath == nil {
                let name = store.playlists[p].tracks[t].fileName.lowercased()
                guard !name.isEmpty, let path = byName[name] else { continue }
                store.playlists[p].tracks[t].sourcePath = path
                linked += 1
                changed = true
            }
        }
        for b in store.boards.indices {
            for i in store.boards[b].pads.indices where store.boards[b].pads[i].soundSourcePath == nil {
                guard let name = store.boards[b].pads[i].soundFileName?.lowercased(),
                      let path = byName[name] else { continue }
                store.boards[b].pads[i].soundSourcePath = path
                changed = true
            }
        }

        // Neue Dateien in verknüpften Ordnern. Was ein Geräuschfeld benutzt,
        // gehört nicht in die Musik.
        let soundPaths = Set(store.boards.flatMap { $0.pads.compactMap(\.soundSourcePath) })
        var notes: [String] = []
        let musicDir = LibraryStore.musicDirURL
        let artworkDir = LibraryStore.artworkDirURL
        for playlist in store.playlists where !playlist.linkedFolders.isEmpty {
            let known = Set(playlist.tracks.compactMap(\.sourcePath))
                .union(playlist.excludedPaths).union(soundPaths)
            let fresh = index.filter { !known.contains($0) && playlist.isLinked($0) }
            guard !fresh.isEmpty else { continue }

            var added = 0
            store.progress = BusyProgress(title: "Neue Titel aus dem Ordner …", done: 0, total: fresh.count)
            for (n, path) in fresh.enumerated() {
                let source = rootURL.appendingPathComponent(path)
                let result = await Task.detached(priority: .utility) {
                    await MediaImporter.importTrack(from: source, musicDir: musicDir, artworkDir: artworkDir)
                }.value
                if let result {
                    let track = Track(fileName: result.fileName, relativePath: result.relativePath,
                                      title: result.title, artist: result.artist, album: result.album,
                                      duration: result.duration, artworkPath: result.artworkPath,
                                      sourcePath: path)
                    if let i = store.playlists.firstIndex(where: { $0.id == playlist.id }) {
                        store.playlists[i].tracks.append(track)
                        added += 1
                        changed = true
                    }
                }
                store.progress = BusyProgress(title: "Neue Titel aus dem Ordner …",
                                              done: n + 1, total: fresh.count)
            }
            store.progress = nil
            if added > 0 {
                notes.append(added == 1
                             ? "1 neuer Titel in „\(playlist.name)“."
                             : "\(added) neue Titel in „\(playlist.name)“.")
            }
        }

        if changed {
            store.saveNow(markUserChange: true)
        }
        if !notes.isEmpty {
            addedNote = notes.joined(separator: " ")
            store.showStatus(notes.joined(separator: " "))
        } else if linked > 0 {
            store.showStatus(linked == 1
                             ? "1 Titel mit dem gemeinsamen Ordner verbunden."
                             : "\(linked) Titel mit dem gemeinsamen Ordner verbunden.")
        }
    }

    /// Verknüpft eine bestehende Playliste mit einem Ordner (1.0.6). Was dort
    /// JETZT liegt, aber nicht in der Playliste steht, wurde bewusst
    /// weggelassen oder gelöscht und bleibt draußen – nur später
    /// hinzukommende Dateien werden angehängt.
    func linkExistingFolder(_ path: String, to playlistID: UUID) async {
        guard let store, let folderURL = url(forRelativePath: path),
              let playlist = store.playlist(playlistID) else { return }
        let prefix = path.isEmpty ? "" : path + "/"
        let present = await Task.detached(priority: .userInitiated) {
            MediaImporter.audioPaths(under: folderURL, prefix: prefix)
        }.value
        let inPlaylist = Set(playlist.tracks.compactMap(\.sourcePath))
        let leftOut = present.filter { !inPlaylist.contains($0) }
        store.updatePlaylist(playlistID) { list in
            for p in leftOut where !list.excludedPaths.contains(p) { list.excludedPaths.append(p) }
            if !list.linkedFolders.contains(path) { list.linkedFolders.append(path) }
        }
        store.showStatus(leftOut.isEmpty
                         ? "Verknüpft – neue Stücke im Ordner kommen ab jetzt automatisch dazu."
                         : "Verknüpft – \(leftOut.count) Datei(en), die schon im Ordner liegen, aber nicht in der Playliste stehen, bleiben draußen. Neue Stücke kommen ab jetzt automatisch dazu.")
    }

    // MARK: - Ordner durchblättern

    /// Unterordner und Audiodateien eines Ordners im gemeinsamen Ordner.
    func list(_ relativePath: String) async -> (folders: [String], files: [String]) {
        guard let url = url(forRelativePath: relativePath) else { return ([], []) }
        return await Task.detached(priority: .userInitiated) {
            MediaImporter.listDirectory(url)
        }.value
    }
}
