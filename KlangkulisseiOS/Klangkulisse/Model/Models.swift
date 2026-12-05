import Foundation

/// Ein unlesbarer Eintrag in einer Liste soll nicht den ganzen Stand kippen
/// (1.0.11): Er fällt einfach weg.
struct Lenient<T: Decodable>: Decodable {
    let value: T?
    init(from decoder: Decoder) throws {
        value = try? T(from: decoder)
    }
}

// MARK: - Musik

/// Ein Musiktitel einer Playliste. Die Datei liegt in der App unter
/// Documents/Musik/<relativePath>, das Titelbild (falls die Datei eins
/// enthält) unter Documents/Titelbilder/<artworkPath>.
struct Track: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    /// Ursprünglicher Dateiname (z. B. „03 Spannung.mp3“).
    var fileName: String = ""
    var relativePath: String = ""
    var title: String = ""
    var artist: String = ""
    var album: String = ""
    var duration: TimeInterval = 0
    var artworkPath: String? = nil
    /// Pfad im gemeinsamen Ordner (z. B. „Akt 1/03 Spannung.mp3“). Ist er
    /// gesetzt, holt sich jedes Gerät die Datei von dort; `relativePath` ist
    /// dann nur der Name der Kopie auf dem Gerät (auf allen Geräten gleich).
    /// nil = Titel liegt nur auf diesem Gerät.
    var sourcePath: String? = nil
    /// Gemessene Lautheit der Datei in LUFS (1.0.5) – nil = noch nicht
    /// gemessen, `LoudnessMeter.unmeasurable` = ließ sich nicht messen.
    /// Wird mit abgeglichen, also nur auf einem Gerät gemessen.
    var loudness: Double? = nil

    init(id: UUID = UUID(), fileName: String, relativePath: String,
         title: String, artist: String, album: String,
         duration: TimeInterval, artworkPath: String?, sourcePath: String? = nil) {
        self.id = id
        self.fileName = fileName
        self.relativePath = relativePath
        self.title = title
        self.artist = artist
        self.album = album
        self.duration = duration
        self.artworkPath = artworkPath
        self.sourcePath = sourcePath
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        fileName = try c.decodeIfPresent(String.self, forKey: .fileName) ?? ""
        relativePath = try c.decodeIfPresent(String.self, forKey: .relativePath) ?? ""
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        artist = try c.decodeIfPresent(String.self, forKey: .artist) ?? ""
        album = try c.decodeIfPresent(String.self, forKey: .album) ?? ""
        duration = try c.decodeIfPresent(TimeInterval.self, forKey: .duration) ?? 0
        artworkPath = try c.decodeIfPresent(String.self, forKey: .artworkPath)
        sourcePath = try c.decodeIfPresent(String.self, forKey: .sourcePath)
        loudness = try c.decodeIfPresent(Double.self, forKey: .loudness)
    }

    /// Titel aus den Metadaten, sonst der Dateiname ohne Endung.
    var displayTitle: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
        return (fileName as NSString).deletingPathExtension
    }
}

/// Eine Playliste mit beliebig vielen Titeln.
struct Playlist: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var name: String = "Playliste"
    var colorHex: String = "#7209b7"
    /// Eigenes Emoji (nil = Standardsymbol 🎵).
    var icon: String? = nil
    var tracks: [Track] = []
    /// Zufällige Wiedergabe – je Playliste (1.0.2). Aus = die festgelegte Reihenfolge.
    var shuffle: Bool = false
    /// Ordner im gemeinsamen Ordner, aus denen die Playliste befüllt wurde
    /// („“ = der gemeinsame Ordner selbst). Neue Dateien darin werden beim
    /// Abgleich automatisch hinten angehängt (1.0.3).
    var linkedFolders: [String] = []
    /// Aus der Playliste entfernte Titel verknüpfter Ordner – die sollen beim
    /// nächsten Abgleich nicht wiederkommen.
    var excludedPaths: [String] = []
    /// Zeitpunkt der letzten Änderung durch den Nutzer (1.0.7) – beim
    /// Abgleich gewinnt je Playliste die jüngere Fassung.
    var modifiedAt: Date? = nil
    /// Eigenes Titelbild der Playliste als kleines JPEG (1.0.12) – steht im
    /// Stand selbst und kommt so ohne weitere Datei auf alle Geräte.
    var cover: Data? = nil

    init(id: UUID = UUID(), name: String, colorHex: String, icon: String? = nil, tracks: [Track] = []) {
        self.id = id
        self.name = name
        self.colorHex = colorHex
        self.icon = icon
        self.tracks = tracks
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? "Playliste"
        colorHex = try c.decodeIfPresent(String.self, forKey: .colorHex) ?? "#7209b7"
        icon = try c.decodeIfPresent(String.self, forKey: .icon)
        tracks = (try c.decodeIfPresent([Lenient<Track>].self, forKey: .tracks) ?? []).compactMap(\.value)
        shuffle = try c.decodeIfPresent(Bool.self, forKey: .shuffle) ?? false
        linkedFolders = try c.decodeIfPresent([String].self, forKey: .linkedFolders) ?? []
        excludedPaths = try c.decodeIfPresent([String].self, forKey: .excludedPaths) ?? []
        modifiedAt = try c.decodeIfPresent(Date.self, forKey: .modifiedAt)
        cover = try? c.decodeIfPresent(Data.self, forKey: .cover)
    }

    var displayIcon: String {
        if let icon, !icon.isEmpty { return icon }
        return "🎵"
    }

    var totalDuration: TimeInterval {
        tracks.reduce(0) { $0 + $1.duration }
    }

    /// Liegt dieser Pfad (im gemeinsamen Ordner) in einem verknüpften Ordner?
    func isLinked(_ path: String) -> Bool {
        linkedFolders.contains { $0.isEmpty || path.hasPrefix($0 + "/") }
    }

    /// Der Ordner, aus dem die Titel stammen (für den Vorschlag „verknüpfen“):
    /// der tiefste gemeinsame Ordner aller Titel mit Pfad im gemeinsamen Ordner.
    var commonSourceFolder: String? {
        let folders = tracks.compactMap(\.sourcePath).map { path -> [String] in
            Array(path.split(separator: "/").dropLast().map(String.init))
        }
        guard var common = folders.first else { return nil }
        for parts in folders.dropFirst() {
            var n = 0
            while n < min(common.count, parts.count), common[n] == parts[n] { n += 1 }
            common = Array(common.prefix(n))
        }
        return common.joined(separator: "/")
    }
}

// MARK: - Geräusche (Soundboard)

/// Aktion, die eine Geste (Tipp, Doppeltipp, langes Drücken) auf einem Feld auslöst.
/// Gleiche Namen wie in der Soundboard-App.
enum GestureAction: String, Codable, CaseIterable, Identifiable {
    case restartOrResume
    case restart
    case startOrReset
    case resume
    case pause
    case stopReset
    case toggle
    case none

    var id: String { rawValue }

    var title: String {
        switch self {
        case .restartOrResume: return "Starten / fortsetzen"
        case .restart:         return "Immer von vorn starten"
        case .startOrReset:    return "Starten / stoppen"
        case .resume:          return "Nur fortsetzen"
        case .pause:           return "Pause"
        case .stopReset:       return "Stoppen und auf Anfang"
        case .toggle:          return "Abspielen / Pause"
        case .none:            return "Keine Aktion"
        }
    }
}

/// Was nach einem Geräusch mit der Musik geschieht.
enum AfterEffect: String, Codable, CaseIterable, Identifiable {
    /// Die bisherige Playliste an derselben Stelle weiterspielen.
    case resume
    /// Eine bestimmte Playliste von vorn beginnen.
    case startPlaylist
    /// Nichts – die Musik bleibt aus, bis man sie selbst wieder startet.
    case nothing

    var id: String { rawValue }

    var title: String {
        switch self {
        case .resume:        return "Bisherige Musik weiterspielen"
        case .startPlaylist: return "Andere Playliste beginnen"
        case .nothing:       return "Musik bleibt aus"
        }
    }
}

/// Ein Geräusch-Feld. Die Tondatei liegt unter Documents/Geraeusche/<soundPath>.
struct SoundPad: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var label: String = ""
    var colorHex: String = "#4361ee"
    /// Ursprünglicher Dateiname (nur zur Anzeige).
    var soundFileName: String? = nil
    var soundPath: String? = nil
    /// Pfad der Geräuschdatei im gemeinsamen Ordner (nil = nur auf diesem Gerät).
    var soundSourcePath: String? = nil
    /// Gemessene Lautheit des Geräuschs in LUFS (1.0.5), wie `Track.loudness`.
    var soundLoudness: Double? = nil
    /// Letzte Änderung durch den Nutzer (1.0.7), je Feld abgeglichen.
    var modifiedAt: Date? = nil
    /// Lautstärke 0…1.
    var volume: Double = 1.0
    /// Ausblenddauer in Sekunden beim Stoppen (0 = sofort).
    var fadeOutSeconds: Double = 0.5
    /// Endlos wiederholen, bis man es stoppt (z. B. Regen, Gewitter).
    var loops: Bool = false
    /// Während das Geräusch läuft, wird die Musik ausgeblendet (oder leiser)
    /// und danach wieder eingeblendet.
    var interruptsMusic: Bool = true
    /// Was nach dem Geräusch mit der Musik passiert (nur bei `interruptsMusic`).
    var afterEffect: AfterEffect = .resume
    /// Playliste, die bei `.startPlaylist` von vorn beginnt.
    var afterPlaylistID: UUID? = nil
    /// Im Wiedergabemodus ausgeblendet.
    var hidden: Bool = false
    var singleTap: GestureAction = .restartOrResume
    var doubleTap: GestureAction = .none
    var longPress: GestureAction = .stopReset

    init(colorHex: String) {
        self.colorHex = colorHex
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        label = try c.decodeIfPresent(String.self, forKey: .label) ?? ""
        colorHex = try c.decodeIfPresent(String.self, forKey: .colorHex) ?? "#4361ee"
        soundFileName = try c.decodeIfPresent(String.self, forKey: .soundFileName)
        soundPath = try c.decodeIfPresent(String.self, forKey: .soundPath)
        soundSourcePath = try c.decodeIfPresent(String.self, forKey: .soundSourcePath)
        soundLoudness = try c.decodeIfPresent(Double.self, forKey: .soundLoudness)
        modifiedAt = try c.decodeIfPresent(Date.self, forKey: .modifiedAt)
        volume = try c.decodeIfPresent(Double.self, forKey: .volume) ?? 1
        fadeOutSeconds = try c.decodeIfPresent(Double.self, forKey: .fadeOutSeconds) ?? 0.5
        loops = try c.decodeIfPresent(Bool.self, forKey: .loops) ?? false
        interruptsMusic = try c.decodeIfPresent(Bool.self, forKey: .interruptsMusic) ?? true
        afterEffect = (try? c.decodeIfPresent(AfterEffect.self, forKey: .afterEffect)) ?? .resume
        afterPlaylistID = try c.decodeIfPresent(UUID.self, forKey: .afterPlaylistID)
        hidden = try c.decodeIfPresent(Bool.self, forKey: .hidden) ?? false
        singleTap = (try? c.decodeIfPresent(GestureAction.self, forKey: .singleTap)) ?? .restartOrResume
        doubleTap = (try? c.decodeIfPresent(GestureAction.self, forKey: .doubleTap)) ?? .none
        longPress = (try? c.decodeIfPresent(GestureAction.self, forKey: .longPress)) ?? .stopReset
    }

    var isEmpty: Bool { soundPath == nil }

    var displayLabel: String {
        let trimmed = label.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
        if let soundFileName { return (soundFileName as NSString).deletingPathExtension }
        return ""
    }
}

/// Ein Board mit 16 Geräusch-Feldern.
struct SoundBoard: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var name: String = "Board"
    var colorHex: String = "#f7b32b"
    var hidden: Bool = false
    /// Eigenes Emoji (nil = Standardsymbol 🔍).
    var icon: String? = nil
    var pads: [SoundPad] = []
    /// Letzte Änderung an Name, Farbe, Symbol, Sichtbarkeit oder der
    /// Anordnung der Felder (1.0.7). Inhalte der Felder stempeln die Felder.
    var modifiedAt: Date? = nil

    init(name: String, colorHex: String, hidden: Bool = false, icon: String? = nil, pads: [SoundPad]) {
        self.name = name
        self.colorHex = colorHex
        self.hidden = hidden
        self.icon = icon
        self.pads = pads
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? "Board"
        colorHex = try c.decodeIfPresent(String.self, forKey: .colorHex) ?? "#f7b32b"
        hidden = try c.decodeIfPresent(Bool.self, forKey: .hidden) ?? false
        icon = try c.decodeIfPresent(String.self, forKey: .icon)
        pads = (try c.decodeIfPresent([Lenient<SoundPad>].self, forKey: .pads) ?? []).compactMap(\.value)
        modifiedAt = try c.decodeIfPresent(Date.self, forKey: .modifiedAt)
    }

    var displayIcon: String {
        if let icon, !icon.isEmpty { return icon }
        return "🔍"
    }
}

// MARK: - Einstellungen

/// Was mit der Musik passiert, während ein Geräusch läuft.
enum DuckMode: String, Codable, CaseIterable, Identifiable {
    /// Musik ausblenden und anhalten, danach an derselben Stelle weiter.
    case pause
    /// Musik nur leiser stellen und weiterlaufen lassen.
    case duck

    var id: String { rawValue }

    var title: String {
        switch self {
        case .pause: return "Ausblenden und anhalten"
        case .duck:  return "Nur leiser stellen"
        }
    }
}

struct PlaybackSettings: Codable, Equatable {
    var duckMode: DuckMode = .pause
    /// Lautstärke der Musik während eines Geräuschs im Modus „leiser“ (Anteil 0…1).
    var duckLevel: Double = 0.2
    /// Ausblenden der Musik, wenn ein Geräusch startet (Sekunden).
    var musicFadeOut: Double = 1.0
    /// Wieder-Einblenden der Musik nach dem Geräusch (Sekunden).
    var musicFadeIn: Double = 2.5
    /// Lautstärke der Musik 0…1.
    var musicVolume: Double = 0.8
    /// Am Ende der Playliste wieder von vorn beginnen.
    var repeatPlaylist: Bool = true
    /// Nicht mehr benutzt (bis 1.0.1 global) – Zufall steht jetzt je Playliste.
    var shuffle: Bool = false
    /// Weiches Überblenden beim Stoppen der Musik (Sekunden).
    var stopFade: Double = 1.5
    /// Alle Titel und Geräusche auf gleiche Lautheit bringen (1.0.5).
    var levelMatching: Bool = true
    /// Zielpegel in LUFS. Lautere Dateien werden leiser gespielt; leisere
    /// laufen mit voller Lautstärke (lauter als das Original geht nicht).
    var levelTarget: Double = -20
    /// Überlagernde Geräusche sind mindestens so viel lauter als die Musik
    /// (dB, 1.0.8). Die Musik wird dafür so weit nötig abgesenkt.
    var overlayHeadroom: Double = 8

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = PlaybackSettings()
        duckMode = (try? c.decodeIfPresent(DuckMode.self, forKey: .duckMode)) ?? d.duckMode
        duckLevel = try c.decodeIfPresent(Double.self, forKey: .duckLevel) ?? d.duckLevel
        musicFadeOut = try c.decodeIfPresent(Double.self, forKey: .musicFadeOut) ?? d.musicFadeOut
        musicFadeIn = try c.decodeIfPresent(Double.self, forKey: .musicFadeIn) ?? d.musicFadeIn
        musicVolume = try c.decodeIfPresent(Double.self, forKey: .musicVolume) ?? d.musicVolume
        repeatPlaylist = try c.decodeIfPresent(Bool.self, forKey: .repeatPlaylist) ?? d.repeatPlaylist
        shuffle = try c.decodeIfPresent(Bool.self, forKey: .shuffle) ?? d.shuffle
        stopFade = try c.decodeIfPresent(Double.self, forKey: .stopFade) ?? d.stopFade
        levelMatching = try c.decodeIfPresent(Bool.self, forKey: .levelMatching) ?? d.levelMatching
        levelTarget = try c.decodeIfPresent(Double.self, forKey: .levelTarget) ?? d.levelTarget
        overlayHeadroom = try c.decodeIfPresent(Double.self, forKey: .overlayHeadroom) ?? d.overlayHeadroom
    }

    /// Lautstärkefaktor (0…1) für eine Datei mit dieser Lautheit.
    func levelGain(for loudness: Double?) -> Double {
        guard levelMatching, let loudness, loudness > LoudnessMeter.unmeasurable + 1 else { return 1 }
        let gain = pow(10, (levelTarget - loudness) / 20)
        return min(1, max(0.02, gain))
    }

}

// MARK: - Gespeicherter Stand

/// Wurzelobjekt der gespeicherten Daten (Documents/klangkulisse.json).
struct AppData: Codable, Equatable {
    var version: Int = 1
    var playlists: [Playlist] = []
    var selectedPlaylistID: UUID? = nil
    var boards: [SoundBoard] = []
    var activeBoardID: UUID? = nil
    var settings: PlaybackSettings = PlaybackSettings()
    /// Zeitpunkt der letzten inhaltlichen Änderung. Seit 1.0.7 nur noch
    /// Vorgabe für Einträge ohne eigenen Zeitstempel (alte Stände).
    var savedAt: Date? = nil
    /// Zeitstempel je Bereich (1.0.7): Einstellungen, Reihenfolge der
    /// Playlisten bzw. Boards.
    var settingsModifiedAt: Date? = nil
    var playlistOrderModifiedAt: Date? = nil
    var boardOrderModifiedAt: Date? = nil
    /// Gelöschte Playlisten/Boards (UUID → Zeitpunkt), damit ein anderes
    /// Gerät sie nicht wieder einschleppt.
    var deletedPlaylists: [String: Date] = [:]
    var deletedBoards: [String: Date] = [:]

    init(playlists: [Playlist], selectedPlaylistID: UUID?, boards: [SoundBoard],
         activeBoardID: UUID?, settings: PlaybackSettings, savedAt: Date?,
         settingsModifiedAt: Date? = nil, playlistOrderModifiedAt: Date? = nil,
         boardOrderModifiedAt: Date? = nil, deletedPlaylists: [String: Date] = [:],
         deletedBoards: [String: Date] = [:]) {
        self.playlists = playlists
        self.selectedPlaylistID = selectedPlaylistID
        self.boards = boards
        self.activeBoardID = activeBoardID
        self.settings = settings
        self.savedAt = savedAt
        self.settingsModifiedAt = settingsModifiedAt
        self.playlistOrderModifiedAt = playlistOrderModifiedAt
        self.boardOrderModifiedAt = boardOrderModifiedAt
        self.deletedPlaylists = deletedPlaylists
        self.deletedBoards = deletedBoards
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? 1
        playlists = (try c.decodeIfPresent([Lenient<Playlist>].self, forKey: .playlists) ?? []).compactMap(\.value)
        selectedPlaylistID = try c.decodeIfPresent(UUID.self, forKey: .selectedPlaylistID)
        boards = (try c.decodeIfPresent([Lenient<SoundBoard>].self, forKey: .boards) ?? []).compactMap(\.value)
        activeBoardID = try c.decodeIfPresent(UUID.self, forKey: .activeBoardID)
        settings = (try? c.decodeIfPresent(PlaybackSettings.self, forKey: .settings)) ?? PlaybackSettings()
        savedAt = try c.decodeIfPresent(Date.self, forKey: .savedAt)
        settingsModifiedAt = try c.decodeIfPresent(Date.self, forKey: .settingsModifiedAt)
        playlistOrderModifiedAt = try c.decodeIfPresent(Date.self, forKey: .playlistOrderModifiedAt)
        boardOrderModifiedAt = try c.decodeIfPresent(Date.self, forKey: .boardOrderModifiedAt)
        deletedPlaylists = try c.decodeIfPresent([String: Date].self, forKey: .deletedPlaylists) ?? [:]
        deletedBoards = try c.decodeIfPresent([String: Date].self, forKey: .deletedBoards) ?? [:]
    }
}

enum Defaults {
    static let padCount = 16

    static let padColors: [String] = [
        "#e63946", "#f4845f", "#f7b32b", "#8ac926",
        "#2a9d8f", "#4cc9f0", "#4361ee", "#7209b7",
        "#f72585", "#ff6b6b", "#ffd166", "#06d6a0",
        "#118ab2", "#9b5de5", "#ef476f", "#83c5be"
    ]

    static let swatchColors: [String] = [
        "#e63946", "#f4845f", "#f7b32b", "#ffd166",
        "#8ac926", "#06d6a0", "#2a9d8f", "#83c5be",
        "#4cc9f0", "#118ab2", "#4361ee", "#7209b7",
        "#9b5de5", "#f72585", "#ef476f", "#6c757d"
    ]

    static let collectionColors: [String] = [
        "#9b5de5", "#e63946", "#2a9d8f", "#f7b32b", "#4361ee", "#f72585"
    ]

    static func makePads() -> [SoundPad] {
        (0..<padCount).map { SoundPad(colorHex: padColors[$0 % padColors.count]) }
    }

    static func makeBoard(index: Int) -> SoundBoard {
        SoundBoard(
            name: index == 0 ? "Krimi-Dinner" : "Board \(index + 1)",
            colorHex: collectionColors[(index + 1) % collectionColors.count],
            pads: makePads()
        )
    }

    static func makePlaylist(index: Int) -> Playlist {
        Playlist(
            name: index == 0 ? "Hintergrundmusik" : "Playliste \(index + 1)",
            colorHex: collectionColors[index % collectionColors.count]
        )
    }

    /// Dateiendungen, die als Musik/Geräusch übernommen werden.
    static let audioExtensions: Set<String> = [
        "mp3", "m4a", "m4b", "aac", "wav", "aif", "aiff", "aifc", "caf", "flac", "mp4"
    ]
}
