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

    nonisolated static let stateFileName = "Klangkulisse.json"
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

    /// Nach einer eigenen Änderung bald abgleichen (zusammenführen und schreiben).
    func pushSoon() {
        guard isConnected else { return }
        pushTask?.cancel()
        pushTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled, let self else { return }
            await self.syncNow(refreshFiles: false)
        }
    }

    /// Während eines Abgleichs kam ein weiterer Wunsch dazu – danach nochmal.
    private var syncAgain = false

    /// Hat dieses Gerät schon einmal erfolgreich mit dem Ordner abgeglichen?
    /// Bis dahin kommen leere Vorgaben dieses Geräts (Playliste ohne Titel,
    /// Board ohne Geräusch) nicht in den gemeinsamen Stand.
    private var needsFirstMerge: Bool {
        get { UserDefaults.standard.object(forKey: Self.firstMergeKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: Self.firstMergeKey) }
    }
    private static let firstMergeKey = "gemeinsamerOrdnerErsterAbgleichOffen"

    /// Was im Ordner liegt – zur Anzeige in den Einstellungen.
    @Published private(set) var remoteInfo: String?
    /// Warum der Stand im Ordner gerade nicht gelesen werden konnte (1.0.11).
    @Published private(set) var problem: String?

    private func noteOutcome(_ outcome: MergeOutcome?, problem: String?) {
        self.problem = problem
        guard let outcome else {
            remoteInfo = problem == nil ? "wird noch von iCloud geladen …" : "nicht lesbar"
            return
        }
        needsFirstMerge = false
        remoteInfo = outcome.hadRemote
            ? "\(outcome.remotePlaylists) Playliste(n), \(outcome.remoteBoards) Board(s)"
            : "noch leer – dieses Gerät hat den Stand angelegt"
    }

    /// Ersetzt den Stand dieses Geräts durch den im Ordner (1.0.11, Knopf in
    /// den Einstellungen) – ohne Zusammenführen.
    func replaceWithFolderState() async {
        guard let store, let url = stateFileURL else { return }
        guard !syncing else {
            store.showStatus("Der Abgleich läuft gerade – bitte kurz warten.")
            return
        }
        syncing = true
        defer { syncing = false }
        let read = await Task.detached(priority: .userInitiated) { () -> StateRead in
            Self.waitUntilDownloaded(url)
            var result = StateRead.failed("Die Datei ließ sich nicht öffnen.")
            var coordError: NSError?
            NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordError) { readURL in
                result = Self.readState(readURL, original: url)
            }
            if let coordError, case .failed = result {
                result = .failed("Zugriff verweigert: \(coordError.localizedDescription)")
            }
            return result
        }.value
        switch read {
        case .data(let remote):
            store.adopt(remote: StateMerge.materialized(remote))
            needsFirstMerge = false
            problem = nil
            remoteInfo = "\(remote.playlists.count) Playliste(n), \(remote.boards.count) Board(s)"
            store.showStatus("Stand aus dem Ordner übernommen: \(remote.playlists.count) Playliste(n), \(remote.boards.count) Board(s).")
            await refreshLocalCopies()
        case .absent:
            problem = "Im gewählten Ordner liegt keine „\(Self.stateFileName)“. Ist es derselbe Ordner wie auf den anderen Geräten?"
            store.showStatus("Keine „\(Self.stateFileName)“ im Ordner gefunden.")
        case .failed(let why):
            problem = why
            store.showStatus(why)
        }
    }

    /// Erster Abgleich nach dem Verbinden.
    private func firstSync() async {
        guard let store else { return }
        needsFirstMerge = true
        await syncNow(refreshFiles: true)
        if let problem {
            store.showStatus("Verbunden, aber der Stand im Ordner ist nicht lesbar: \(problem)")
            retryFirstMerge()
        } else if needsFirstMerge {
            store.showStatus("Mit „\(folderName ?? "Ordner")“ verbunden – iCloud lädt den Stand noch, die Playlisten erscheinen gleich von selbst.")
            retryFirstMerge()
        } else {
            store.showStatus("Mit „\(folderName ?? "Ordner")“ verbunden – Playlisten und Felder übernommen.")
        }
    }

    /// Solange iCloud den Stand noch lädt: alle 5 s nachsehen (höchstens 2 min).
    private func retryFirstMerge() {
        Task { [weak self] in
            for _ in 0..<24 {
                try? await Task.sleep(for: .seconds(5))
                guard let self, self.isConnected else { return }
                await self.syncNow(refreshFiles: true)
                if self.needsFirstMerge == false {
                    self.store?.showStatus("Stand aus dem Ordner übernommen.")
                    return
                }
            }
        }
    }

    /// Führt den eigenen Stand mit dem im Ordner zusammen (1.0.7): je
    /// Playliste, Board, Feld und für die Einstellungen gewinnt die jüngere
    /// Fassung (`StateMerge`). Nichts wird mehr im Ganzen überschrieben.
    func syncNow(refreshFiles: Bool, manual: Bool = false) async {
        guard let store, isConnected, let url = stateFileURL else { return }
        guard !syncing else {
            syncAgain = true
            return
        }
        syncing = true
        defer { syncing = false }

        var adopted = false
        var filesChanged = false
        var unavailable = false
        var rounds = 0
        repeat {
            syncAgain = false
            rounds += 1
            store.flushPendingSave()
            let local = store.snapshot
            let dropEmpty = needsFirstMerge
            let outcome: (outcome: MergeOutcome?, problem: String?) = await Task.detached(priority: .utility, operation: {
                Self.mergeFile(at: url, with: local, dropEmptyLocal: dropEmpty)
            }).value
            noteOutcome(outcome.outcome, problem: outcome.problem)
            guard let result = outcome.outcome else {
                unavailable = true
                break
            }
            if !Self.sameContent(result.merged, local) {
                if Self.sameContent(store.snapshot, local) {
                    if Self.fileKey(result.merged) != Self.fileKey(local) { filesChanged = true }
                    store.adopt(remote: result.merged)
                    adopted = true
                    PlaybackLog.shared.add("Abgleich: Stand eines anderen Geräts übernommen\(filesChanged ? " (mit Dateiänderungen)" : "")")
                } else {
                    // Während des Abgleichs wurde hier etwas geändert –
                    // nicht überschreiben, sondern gleich nochmal zusammenführen.
                    syncAgain = true
                }
            }
            lastSync = Date()
        } while syncAgain && rounds < 3

        // Nach einem übernommenen Stand nur dann Dateien prüfen und den Ordner
        // einlesen, wenn sich an Titeln, Feldern oder verknüpften Ordnern
        // etwas geändert hat (1.0.14) – nicht schon, weil ein anderes Gerät
        // Lautheit gemessen hat.
        if refreshFiles || filesChanged {
            await refreshLocalCopies()
        }
        if manual && unavailable {
            store.showStatus("iCloud lädt den Stand im Ordner noch – bitte gleich noch einmal abgleichen.")
        } else if manual {
            var message = missingCount > 0
                ? "Abgeglichen – \(missingCount) Datei(en) im Ordner nicht gefunden."
                : (adopted ? "Abgeglichen – Änderungen der anderen Geräte übernommen."
                           : "Abgeglichen – alles auf diesem Gerät.")
            if let addedNote { message = addedNote + " " + message }
            store.showStatus(message)
        }
        addedNote = nil
        if syncAgain {
            syncAgain = false
            pushSoon()
        }
    }

    /// Alles, was über Dateien auf dem Gerät entscheidet (1.0.14).
    nonisolated static func fileKey(_ data: AppData) -> Set<String> {
        var key = Set<String>()
        for playlist in data.playlists {
            for folder in playlist.linkedFolders { key.insert("l|\(playlist.id)|\(folder)") }
            for track in playlist.tracks {
                key.insert("t|\(track.relativePath)|\(track.sourcePath ?? "")|\(track.artworkPath ?? "")")
            }
        }
        for board in data.boards {
            for pad in board.pads where pad.soundPath != nil {
                key.insert("p|\(pad.soundPath ?? "")|\(pad.soundSourcePath ?? "")")
            }
        }
        return key
    }

    /// Gleicher Inhalt – die Auswahl (Playliste, Board) zählt nicht.
    nonisolated static func sameContent(_ a: AppData, _ b: AppData) -> Bool {
        var a = a, b = b
        a.selectedPlaylistID = nil; a.activeBoardID = nil
        b.selectedPlaylistID = nil; b.activeBoardID = nil
        // `savedAt` ist seit 1.0.7 bedeutungslos – ein Unterschied allein
        // soll weder Schreiben noch Übernehmen auslösen (1.0.13).
        a.savedAt = nil; b.savedAt = nil
        return a == b
    }

    /// Liest `Klangkulisse.json` samt iCloud-Konfliktfassungen, führt alles mit
    /// `local` zusammen und schreibt das Ergebnis zurück, wenn es sich vom
    /// Inhalt der Datei unterscheidet – in **einem** koordinierten Zugriff,
    /// damit kein anderes Gerät dazwischenschreibt. nil = nicht lesbar.
    struct MergeOutcome: Sendable {
        var merged: AppData
        var hadRemote: Bool
        var remotePlaylists: Int
        var remoteBoards: Int
    }

    nonisolated static func mergeFile(at url: URL, with local: AppData,
                                      dropEmptyLocal: Bool) -> (outcome: MergeOutcome?, problem: String?) {
        waitUntilDownloaded(url)
        var result: MergeOutcome?
        var problem: String?
        var coordError: NSError?
        // Lesen UND Schreiben koordiniert: Das Lesen lässt iCloud die Datei
        // erst herunterladen (1.0.10 – vorher galt eine nur als Platzhalter
        // vorhandene Datei als „nicht da“, und ein neues Gerät schrieb seinen
        // leeren Stand hinein).
        NSFileCoordinator().coordinate(readingItemAt: url, options: [],
                                       writingItemAt: url, options: .forMerging,
                                       error: &coordError) { readURL, fileURL in
            let decoder = JSONDecoder()
            var remote: AppData?
            switch readState(readURL, original: url) {
            case .data(let decoded):
                remote = decoded
            case .absent:
                remote = nil
            case .failed(let why):
                // Da, aber nicht lesbar – NIE überschreiben (1.0.11: sonst
                // schrieb ein Gerät, das die Datei nicht lesen konnte, seinen
                // leeren Stand hinein).
                problem = why
                return
            }
            let conflicts = NSFileVersion.unresolvedConflictVersionsOfItem(at: fileURL) ?? []

            var merged = local
            if dropEmptyLocal && remote != nil {
                merged.playlists = merged.playlists.filter { !$0.tracks.isEmpty }
                merged.boards = merged.boards.filter { $0.pads.contains { !$0.isEmpty } }
            }
            if let remote { merged = StateMerge.merge(local: merged, remote: remote) }
            for version in conflicts {
                if let data = try? Data(contentsOf: version.url),
                   let other = try? decoder.decode(AppData.self, from: data) {
                    merged = StateMerge.merge(local: merged, remote: other)
                }
            }
            merged = StateMerge.materialized(merged)

            if remote == nil || !conflicts.isEmpty || !sameContent(merged, remote!) {
                let encoder = JSONEncoder()
                encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
                if let data = try? encoder.encode(merged) {
                    try? data.write(to: fileURL, options: .atomic)
                }
            }
            for version in conflicts { version.isResolved = true }
            if !conflicts.isEmpty { try? NSFileVersion.removeOtherVersionsOfItem(at: fileURL) }
            result = MergeOutcome(merged: merged, hadRemote: remote != nil,
                                  remotePlaylists: remote?.playlists.count ?? 0,
                                  remoteBoards: remote?.boards.count ?? 0)
        }
        if result == nil, problem == nil, let coordError {
            problem = "Zugriff auf „\(stateFileName)“ verweigert: \(coordError.localizedDescription)"
        }
        return (result, problem)
    }

    enum StateRead: Sendable {
        case absent
        case data(AppData)
        case failed(String)
    }

    /// Liest den Stand. „Nicht da“ nur, wenn der Ordner sich lesen lässt und
    /// weder die Datei noch ihr iCloud-Platzhalter darin steht – alles andere
    /// ist ein Fehler, bei dem nichts geschrieben werden darf.
    nonisolated static func readState(_ readURL: URL, original url: URL) -> StateRead {
        let fm = FileManager.default
        let name = url.lastPathComponent
        let names: [String]
        do {
            names = try fm.contentsOfDirectory(atPath: url.deletingLastPathComponent().path)
        } catch {
            return .failed("Der Ordner lässt sich nicht lesen: \(error.localizedDescription)")
        }
        let listed = names.contains(name)
        let placeholder = names.contains("." + name + ".icloud")

        var readError: Error?
        for candidate in [readURL, url] {
            do {
                let data = try Data(contentsOf: candidate)
                do {
                    return .data(try JSONDecoder().decode(AppData.self, from: data))
                } catch {
                    return .failed("„\(name)“ ist nicht lesbar (\(data.count) Bytes): \(describe(error))")
                }
            } catch {
                readError = readError ?? error
            }
        }
        if placeholder && !listed {
            return .failed("iCloud hat „\(name)“ noch nicht auf dieses Gerät geladen.")
        }
        if listed || placeholder || fm.fileExists(atPath: url.path) {
            return .failed("„\(name)“ liegt im Ordner, lässt sich aber nicht öffnen: \(readError?.localizedDescription ?? "unbekannter Fehler")")
        }
        return .absent
    }

    /// Lesbare Beschreibung eines Dekodierfehlers samt Stelle.
    nonisolated static func describe(_ error: Error) -> String {
        guard let error = error as? DecodingError else { return error.localizedDescription }
        func path(_ context: DecodingError.Context) -> String {
            context.codingPath.map { $0.intValue.map(String.init) ?? $0.stringValue }.joined(separator: ".")
        }
        switch error {
        case .typeMismatch(_, let c): return "falscher Typ bei \(path(c)): \(c.debugDescription)"
        case .valueNotFound(_, let c): return "Wert fehlt bei \(path(c))"
        case .keyNotFound(let key, let c): return "Schlüssel \(key.stringValue) fehlt bei \(path(c))"
        case .dataCorrupted(let c): return "beschädigt bei \(path(c)): \(c.debugDescription)"
        @unknown default: return error.localizedDescription
        }
    }

    /// Wartet kurz (bis 10 s), bis iCloud die neueste Fassung der Datei
    /// heruntergeladen hat – sonst läse man einen veralteten Stand.
    nonisolated static func waitUntilDownloaded(_ url: URL) {
        try? FileManager.default.startDownloadingUbiquitousItem(at: url)
        for _ in 0..<40 {
            var fresh = url
            fresh.removeAllCachedResourceValues()
            guard let values = try? fresh.resourceValues(forKeys: [.ubiquitousItemDownloadingStatusKey]),
                  let status = values.ubiquitousItemDownloadingStatus else { return }
            if status == .current { return }
            Thread.sleep(forTimeInterval: 0.25)
        }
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
        let inUse = store.filesInUse?() ?? []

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
            } else if inUse.contains(target.standardizedFileURL.path) {
                // Läuft gerade – nicht unter dem Player austauschen (1.0.15);
                // der nächste Abgleich holt die neue Fassung.
                return
            } else if let sourceDate = MediaImporter.modificationDate(source),
                      let localDate = MediaImporter.modificationDate(target),
                      sourceDate.timeIntervalSince(localDate) > 2 {
                // Spielraum (1.0.14): Ein Dateisystem, das das Datum nur grob
                // speichert, ließe sonst dieselbe Datei bei jedem Abgleich neu
                // kopieren und neu messen.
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
            // Läuft gerade etwas, nur eine (1.0.15): Über AirPlay teilen sich
            // Musik und Downloads dasselbe WLAN.
            let parallel = (store.isPlaybackActive?() == true && onlyPlaylist == nil) ? 1 : 4
            PlaybackLog.shared.add("Kopiere \(jobs.count) Datei(en) aus dem Ordner (\(parallel) gleichzeitig)")
            await withTaskGroup(of: Void.self) { group in
                var next = 0
                while next < min(parallel, jobs.count) {
                    let job = jobs[next]
                    next += 1
                    group.addTask(priority: .utility) { await Self.perform(job) }
                }
                while await group.next() != nil {
                    done += 1
                    store.invalidateAvailability()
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
