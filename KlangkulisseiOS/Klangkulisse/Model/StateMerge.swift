import Foundation

/// Abgleich zweier Stände (1.0.7).
///
/// Bis 1.0.6 gewann beim Abgleich der **ganze** Stand mit dem jüngeren
/// `savedAt`. Hintergrundarbeit (Lautheit messen, Pfade reparieren) auf einem
/// Gerät mit altem Stand setzte `savedAt` aber auf „jetzt“ – und dieser alte
/// Stand überschrieb dann neuere Einstellungen der anderen Geräte.
///
/// Jetzt trägt jeder Eintrag seinen eigenen Zeitstempel (Playliste, Board,
/// Feld, Einstellungen, Reihenfolgen), gesetzt nur bei Änderungen durch den
/// Nutzer (`LibraryStore.stampChanges`). Beim Abgleich wird zusammengeführt:
/// je Eintrag gewinnt die jüngere Fassung, Gelöschtes bleibt gelöscht, und
/// Messwerte/Pfade, die nur eine Seite kennt, werden ergänzt.
enum StateMerge {

    /// Zeitpunkt für Einträge, die gar keinen kennen.
    static let epoch = Date(timeIntervalSince1970: 0)

    /// Einträge ohne eigenen Zeitstempel bekommen den des ganzen Stands –
    /// so bleiben alte Stände (vor 1.0.7) vergleichbar, und ein später
    /// erhöhtes `savedAt` wirkt nicht mehr rückwirkend auf sie.
    static func materialized(_ data: AppData) -> AppData {
        var d = data
        let fallback = data.savedAt ?? epoch
        for p in d.playlists.indices where d.playlists[p].modifiedAt == nil {
            d.playlists[p].modifiedAt = fallback
        }
        for b in d.boards.indices {
            if d.boards[b].modifiedAt == nil { d.boards[b].modifiedAt = fallback }
            for i in d.boards[b].pads.indices where d.boards[b].pads[i].modifiedAt == nil {
                d.boards[b].pads[i].modifiedAt = fallback
            }
        }
        if d.settingsModifiedAt == nil { d.settingsModifiedAt = fallback }
        if d.playlistOrderModifiedAt == nil { d.playlistOrderModifiedAt = fallback }
        if d.boardOrderModifiedAt == nil { d.boardOrderModifiedAt = fallback }
        return d
    }

    /// Führt zwei Stände zusammen. Bei Gleichstand gewinnt `local`.
    /// Auswahl (Playliste, Board) bleibt immer die von `local`.
    static func merge(local rawLocal: AppData, remote rawRemote: AppData) -> AppData {
        let local = materialized(rawLocal)
        let remote = materialized(rawRemote)
        var result = local

        // Gelöschtes: jeweils der spätere Zeitpunkt.
        let deletedPlaylists = local.deletedPlaylists.merging(remote.deletedPlaylists) { max($0, $1) }
        let deletedBoards = local.deletedBoards.merging(remote.deletedBoards) { max($0, $1) }
        result.deletedPlaylists = deletedPlaylists
        result.deletedBoards = deletedBoards

        // Playlisten
        let localPlaylists = Dictionary(local.playlists.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let remotePlaylists = Dictionary(remote.playlists.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let playlistOrderLocal = (local.playlistOrderModifiedAt ?? epoch) >= (remote.playlistOrderModifiedAt ?? epoch)
        let playlistOrder = mergedOrder(
            primary: playlistOrderLocal ? local.playlists.map(\.id) : remote.playlists.map(\.id),
            secondary: playlistOrderLocal ? remote.playlists.map(\.id) : local.playlists.map(\.id))
        result.playlists = playlistOrder.compactMap { id -> Playlist? in
            let chosen: Playlist
            switch (localPlaylists[id], remotePlaylists[id]) {
            case let (l?, r?):
                chosen = prefersFirst(l, r, l.modifiedAt, r.modifiedAt) ? filled(l, from: r) : filled(r, from: l)
            case let (l?, nil): chosen = l
            case let (nil, r?): chosen = r
            default: return nil
            }
            if let deleted = deletedPlaylists[id.uuidString], deleted >= (chosen.modifiedAt ?? epoch) {
                return nil
            }
            return chosen
        }
        result.playlistOrderModifiedAt = max(local.playlistOrderModifiedAt ?? epoch,
                                             remote.playlistOrderModifiedAt ?? epoch)

        // Boards (Felder einzeln)
        let localBoards = Dictionary(local.boards.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let remoteBoards = Dictionary(remote.boards.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let boardOrderLocal = (local.boardOrderModifiedAt ?? epoch) >= (remote.boardOrderModifiedAt ?? epoch)
        let boardOrder = mergedOrder(
            primary: boardOrderLocal ? local.boards.map(\.id) : remote.boards.map(\.id),
            secondary: boardOrderLocal ? remote.boards.map(\.id) : local.boards.map(\.id))
        result.boards = boardOrder.compactMap { id -> SoundBoard? in
            let chosen: SoundBoard
            switch (localBoards[id], remoteBoards[id]) {
            case let (l?, r?): chosen = mergedBoard(l, r)
            case let (l?, nil): chosen = l
            case let (nil, r?): chosen = r
            default: return nil
            }
            let newest = ([chosen.modifiedAt ?? epoch] + chosen.pads.map { $0.modifiedAt ?? epoch }).max() ?? epoch
            if let deleted = deletedBoards[id.uuidString], deleted >= newest {
                return nil
            }
            return chosen
        }
        result.boardOrderModifiedAt = max(local.boardOrderModifiedAt ?? epoch,
                                          remote.boardOrderModifiedAt ?? epoch)

        // Einstellungen
        if !prefersFirst(local.settings, remote.settings, local.settingsModifiedAt, remote.settingsModifiedAt) {
            result.settings = remote.settings
            result.settingsModifiedAt = remote.settingsModifiedAt
        }

        result.savedAt = max(local.savedAt ?? epoch, remote.savedAt ?? epoch)
        result.version = max(local.version, remote.version)
        result.selectedPlaylistID = rawLocal.selectedPlaylistID
        result.activeBoardID = rawLocal.activeBoardID
        return result
    }

    /// Welche Fassung gewinnt? Die jüngere. Bei gleichem Zeitstempel und
    /// verschiedenem Inhalt entscheidet der Inhalt selbst (1.0.13) – auf jedem
    /// Gerät gleich. Bis 1.0.12 gewann bei Gleichstand „lokal“: Zwei Geräte
    /// hätten sich dann gegenseitig ewig überschrieben.
    static func prefersFirst<T: Encodable & Equatable>(_ a: T, _ b: T, _ aStamp: Date?, _ bStamp: Date?) -> Bool {
        let sa = aStamp ?? epoch, sb = bStamp ?? epoch
        if sa != sb { return sa > sb }
        if a == b { return true }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let da = (try? encoder.encode(a)) ?? Data()
        let db = (try? encoder.encode(b)) ?? Data()
        return !db.lexicographicallyPrecedes(da)
    }

    /// Reihenfolge der Seite mit der jüngeren Anordnung; was nur die andere
    /// kennt, kommt hinter seinen Vorgänger (sonst ans Ende).
    static func mergedOrder(primary: [UUID], secondary: [UUID]) -> [UUID] {
        var order = primary
        var seen = Set(primary)
        for (index, id) in secondary.enumerated() where !seen.contains(id) {
            if index > 0, let anchor = order.firstIndex(of: secondary[index - 1]) {
                order.insert(id, at: anchor + 1)
            } else if index == 0 {
                order.insert(id, at: 0)
            } else {
                order.append(id)
            }
            seen.insert(id)
        }
        return order
    }

    /// Board: Name/Farbe/Anordnung von der jüngeren Fassung, jedes Feld einzeln.
    private static func mergedBoard(_ l: SoundBoard, _ r: SoundBoard) -> SoundBoard {
        let localNewer = prefersFirst(signature(l), signature(r), l.modifiedAt, r.modifiedAt)
        var board = localNewer ? l : r
        let other = localNewer ? r : l
        let otherPads = Dictionary(other.pads.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        board.pads = board.pads.map { pad in
            guard let twin = otherPads[pad.id] else { return pad }
            // Bei Gleichstand gewinnt das lokale Feld.
            let padIsLocal = localNewer
            let mine = padIsLocal ? pad : twin
            let theirs = padIsLocal ? twin : pad
            return prefersFirst(mine, theirs, mine.modifiedAt, theirs.modifiedAt)
                ? filled(mine, from: theirs) : filled(theirs, from: mine)
        }
        return board
    }

    /// Ergänzt Messwerte und Ordnerpfade, die nur die andere Fassung kennt
    /// (Hintergrundarbeit, kein Grund für einen Zeitstempel).
    private static func filled(_ playlist: Playlist, from other: Playlist) -> Playlist {
        var p = playlist
        let twins = Dictionary(other.tracks.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for t in p.tracks.indices {
            guard let twin = twins[p.tracks[t].id], twin.relativePath == p.tracks[t].relativePath else { continue }
            if p.tracks[t].loudness == nil { p.tracks[t].loudness = twin.loudness }
            if p.tracks[t].sourcePath == nil { p.tracks[t].sourcePath = twin.sourcePath }
        }
        return p
    }

    private static func filled(_ pad: SoundPad, from other: SoundPad) -> SoundPad {
        var p = pad
        guard p.soundPath != nil, p.soundPath == other.soundPath else { return p }
        if p.soundLoudness == nil { p.soundLoudness = other.soundLoudness }
        if p.soundSourcePath == nil { p.soundSourcePath = other.soundSourcePath }
        return p
    }

    // MARK: - Was zählt als Änderung des Nutzers?

    /// Playliste ohne Zeitstempel und Hintergrundwerte.
    static func signature(_ playlist: Playlist) -> Playlist {
        var p = playlist
        p.modifiedAt = nil
        for t in p.tracks.indices {
            p.tracks[t].loudness = nil
            p.tracks[t].sourcePath = nil
        }
        return p
    }

    static func signature(_ pad: SoundPad) -> SoundPad {
        var p = pad
        p.modifiedAt = nil
        p.soundLoudness = nil
        p.soundSourcePath = nil
        return p
    }

    /// Board ohne Feldinhalte – nur die Anordnung der Felder zählt.
    static func signature(_ board: SoundBoard) -> SoundBoard {
        var b = board
        b.modifiedAt = nil
        b.pads = board.pads.map { pad in
            var p = SoundPad(colorHex: "")
            p.id = pad.id
            return p
        }
        return b
    }
}
