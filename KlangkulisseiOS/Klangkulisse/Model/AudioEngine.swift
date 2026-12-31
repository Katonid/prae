import AVFoundation
import Foundation
import MediaPlayer
import UIKit

/// Spielt die Musik der Playlisten und die Geräusche der Felder ab.
///
/// Das Herzstück ist das Zusammenspiel: Startet ein Geräusch, das die Musik
/// unterbrechen soll, wird die Musik ausgeblendet (und angehalten oder nur
/// leiser gestellt). Ist kein solches Geräusch mehr zu hören – weil es von
/// selbst zu Ende ist oder gestoppt wurde –, blendet die Musik an derselben
/// Stelle wieder ein.
@MainActor
final class AudioEngine: NSObject, ObservableObject {

    weak var store: LibraryStore?

    // MARK: Musik

    private var musicPlayer: AVAudioPlayer?
    private var musicFadeTask: Task<Void, Never>?
    /// Playliste und Titel, die gerade im Player liegen.
    @Published private(set) var currentPlaylistID: UUID?
    @Published private(set) var currentTrackID: UUID?
    /// Die Musik ist wegen eines Geräuschs ausgeblendet/leiser und kommt danach wieder.
    @Published private(set) var musicHeldForEffect = false
    /// Bereits gespielte Titel im Zufallsmodus (damit „zurück“ sinnvoll ist).
    private var shuffleHistory: [UUID] = []
    private var restoreTask: Task<Void, Never>?

    // MARK: Geräusche

    private var effectPlayers: [UUID: AVAudioPlayer] = [:]
    private var effectFadeTasks: [UUID: Task<Void, Never>] = [:]
    /// Felder, die gerade ausblenden (zählen für die Musik schon als beendet).
    private var stoppingPads: Set<UUID> = []
    /// Das zuletzt gestartete Feld, das die Musik unterbricht. Seine
    /// Einstellung „Nach dem Geräusch“ gilt, sobald kein solches Feld mehr läuft.
    private var afterPadID: UUID?

    /// Taktgeber für Fortschrittsanzeigen.
    @Published private(set) var tick: Int = 0
    /// Name des Ausgabegeräts (z. B. „Wohnzimmer“ beim HomePod, „iPhone-Lautsprecher“).
    @Published private(set) var outputName: String = ""
    /// Die Wiedergabe geht gerade über AirPlay.
    @Published private(set) var outputIsAirPlay = false
    private var ticker: Timer?
    private var observers: [NSObjectProtocol] = []

    /// Gesamtlautstärke der App für Musik und Geräusche (1.0.9), gerätelokal.
    /// Bei AirPlay regeln die Lautstärketasten diesen Wert – die
    /// Systemlautstärke erreicht den Lautsprecher dort nicht.
    @Published var masterVolume: Double = UserDefaults.standard.object(forKey: AudioEngine.masterKey) as? Double ?? 1 {
        didSet {
            UserDefaults.standard.set(masterVolume, forKey: Self.masterKey)
            applyLevels()
        }
    }
    private static let masterKey = "gesamtlautstaerke"

    /// Bildschirm wach halten (1.0.14, gerätelokal). Bis 1.0.13 blieb er an,
    /// solange die App offen war – auch ohne Wiedergabe, stundenlang. Jetzt
    /// nur, während Musik oder ein Geräusch läuft und die App sichtbar ist.
    @Published var keepScreenAwake: Bool = UserDefaults.standard.object(forKey: AudioEngine.awakeKey) as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(keepScreenAwake, forKey: Self.awakeKey)
            updateIdleTimer()
        }
    }
    private static let awakeKey = "bildschirmWachHalten"

    private func updateIdleTimer() {
        let awake = keepScreenAwake && uiVisible && (anyActivity || musicHeldForEffect)
        if UIApplication.shared.isIdleTimerDisabled != awake {
            UIApplication.shared.isIdleTimerDisabled = awake
        }
    }
    private var volumeObservation: NSKeyValueObservation?

    override init() {
        super.init()
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default, options: [])
        try? session.setActive(true)

        startTicker()

        observers.append(NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: session,
            queue: .main
        ) { [weak self] note in
            let typeValue = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            let optionsValue = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt
            Task { @MainActor [weak self] in
                self?.handleInterruption(typeValue: typeValue, optionsValue: optionsValue)
            }
        })

        observers.append(NotificationCenter.default.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: session,
            queue: .main
        ) { [weak self] note in
            let reason = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
            Task { @MainActor [weak self] in
                self?.updateOutput()
                self?.logRouteChange(reason)
            }
        })
        updateOutput()

        // Mediendienste neu gestartet (selten, z. B. nach AirPlay-Abbrüchen):
        // Alle Player sind danach unbrauchbar und können Störgeräusche oder
        // Stille liefern – Sitzung und Player neu aufbauen (1.0.15).
        observers.append(NotificationCenter.default.addObserver(
            forName: AVAudioSession.mediaServicesWereResetNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in self?.rebuildAfterMediaReset() }
        })

        // Lautstärketasten: Jede Änderung der Systemlautstärke kommt hier an.
        volumeObservation = session.observe(\.outputVolume, options: [.old, .new]) { [weak self] _, change in
            guard let old = change.oldValue, let new = change.newValue else { return }
            Task { @MainActor [weak self] in self?.systemVolumeChanged(from: old, to: new) }
        }

        setupRemoteCommands()
    }

    /// Bei AirPlay: Tastendruck → Gesamtlautstärke in Sechzehntel-Schritten
    /// (wie die Systemanzeige). Nähert sich die Systemlautstärke einem Ende,
    /// wird sie auf die Mitte gesetzt, damit weitere Tastendrücke ankommen.
    private func systemVolumeChanged(from old: Float, to new: Float) {
        guard outputIsAirPlay, Date() > SystemVolume.shared.ignoreUntil, abs(new - old) > 0.001 else { return }
        let step = 1.0 / 16
        masterVolume = min(1, max(0, masterVolume + (new > old ? step : -step)))
        if new < 0.2 || new > 0.8 { SystemVolume.shared.set(0.5) }
    }

    /// Liest das aktuelle Ausgabegerät (AirPlay, Bluetooth, Lautsprecher …).
    private func updateOutput() {
        let outputs = AVAudioSession.sharedInstance().currentRoute.outputs
        outputIsAirPlay = outputs.contains { $0.portType == .airPlay }
        outputName = outputs.map(\.portName).joined(separator: ", ")
    }

    private func logRouteChange(_ reason: UInt?) {
        let why: String
        switch reason.flatMap(AVAudioSession.RouteChangeReason.init(rawValue:)) {
        case .newDeviceAvailable: why = "neues Gerät"
        case .oldDeviceUnavailable: why = "Gerät weg"
        case .categoryChange: why = "Kategorie"
        case .override: why = "umgeleitet"
        case .wakeFromSleep: why = "aufgewacht"
        case .noSuitableRouteForCategory: why = "keine Ausgabe"
        case .routeConfigurationChange: why = "Konfiguration"
        default: why = "sonstiges"
        }
        PlaybackLog.shared.add("Ausgabe gewechselt (\(why)): \(outputName.isEmpty ? "–" : outputName)")
    }

    /// Nach `mediaServicesWereReset`: Sitzung neu einrichten, Geräusch-Player
    /// verwerfen, Musik an derselben Stelle neu laden und ggf. weiterspielen.
    private func rebuildAfterMediaReset() {
        PlaybackLog.shared.add("Mediendienste neu gestartet – Wiedergabe wird neu aufgebaut")
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default, options: [])
        try? session.setActive(true)
        for task in effectFadeTasks.values { task.cancel() }
        effectFadeTasks.removeAll()
        stoppingPads.removeAll()
        effectPlayers.removeAll()
        afterPadID = nil
        let wasPlaying = musicPlayer?.isPlaying == true || musicHeldForEffect
        let position = musicPlayer?.currentTime ?? 0
        musicHeldForEffect = false
        if let track = currentTrack, let playlistID = currentPlaylistID {
            load(track: track, playlistID: playlistID)
            musicPlayer?.currentTime = position
            if wasPlaying { startMusic(fadeIn: 0.5) }
        }
        updateOutput()
        changed()
    }

    /// Dateien, die gerade in einem Player stecken – die darf der Abgleich
    /// nicht ersetzen (1.0.15).
    var filesInUse: Set<String> {
        var paths = Set(effectPlayers.values.compactMap { $0.url?.standardizedFileURL.path })
        if let url = musicPlayer?.url { paths.insert(url.standardizedFileURL.path) }
        return paths
    }

    /// Läuft gerade Musik oder ein Geräusch?
    var isPlayingAnything: Bool { anyActivity || musicHeldForEffect }

    private var anyActivity: Bool {
        if musicPlayer?.isPlaying == true { return true }
        return effectPlayers.values.contains { $0.isPlaying }
    }

    // MARK: - Zustand Musik

    var currentTrack: Track? {
        guard let currentTrackID else { return nil }
        return store?.track(currentTrackID, in: currentPlaylistID)
    }

    var currentPlaylist: Playlist? { store?.playlist(currentPlaylistID) }

    var isMusicPlaying: Bool { musicPlayer?.isPlaying ?? false }

    /// Die Musik soll laufen (spielt gerade oder ist nur fürs Geräusch angehalten).
    var musicActive: Bool { isMusicPlaying || musicHeldForEffect }

    var musicPosition: TimeInterval { musicPlayer?.currentTime ?? 0 }

    var musicDuration: TimeInterval {
        if let player = musicPlayer, player.duration > 0 { return player.duration }
        return currentTrack?.duration ?? 0
    }

    /// Musiklautstärke samt Angleichung an den Zielpegel (1.0.5) und
    /// Absenkung unter überlagernde Geräusche (1.0.8).
    private var targetMusicVolume: Float {
        Float((store?.settings.musicVolume ?? 0.8) * (store?.levelGain(for: currentTrack) ?? 1) * masterVolume) * overlayFactor
    }

    /// Absenkung der Musik, solange überlagernde Geräusche laufen (1 = keine).
    private var overlayFactor: Float = 1

    /// Wie weit die Musik herunter muss, damit jedes laufende überlagernde
    /// Geräusch um `overlayHeadroom` dB lauter ist. Grundlage sind die
    /// gemessenen Lautheiten samt Reglern; ohne Messwert wird pauschal um
    /// den Abstand abgesenkt.
    private func requiredOverlayFactor() -> Float {
        guard let store else { return 1 }
        let overlays = effectPlayers.compactMap { padID, player -> SoundPad? in
            guard player.isPlaying, !stoppingPads.contains(padID),
                  let pad = store.pad(padID), !pad.interruptsMusic else { return nil }
            return pad
        }
        guard !overlays.isEmpty else { return 1 }
        let headroom = store.settings.overlayHeadroom
        let musicGain = store.settings.musicVolume * store.levelGain(for: currentTrack)
        func measured(_ value: Double?) -> Double? {
            guard let value, value > LoudnessMeter.unmeasurable + 1 else { return nil }
            return value
        }
        var factor = 1.0
        for pad in overlays {
            let need: Double
            if let music = measured(currentTrack?.loudness), let effect = measured(pad.soundLoudness), musicGain > 0 {
                let musicLevel = music + 20 * log10(musicGain)
                let effectLevel = effect + 20 * log10(max(0.001, pad.volume * store.levelGain(for: pad)))
                need = pow(10, min(0, effectLevel - headroom - musicLevel) / 20)
            } else {
                need = pow(10, -headroom / 20)
            }
            factor = min(factor, need)
        }
        return Float(max(0.03, factor))
    }

    /// Musik unter überlagernde Geräusche absenken bzw. danach zurückholen.
    private func updateOverlay() {
        let factor = requiredOverlayFactor()
        guard abs(factor - overlayFactor) > 0.002 else { return }
        let lowering = factor < overlayFactor
        overlayFactor = factor
        guard let player = musicPlayer, player.isPlaying, !musicHeldForEffect else { return }
        let back = min(2.0, store?.settings.musicFadeIn ?? 2.5)
        fadeMusic(to: targetMusicVolume, duration: lowering ? 0.25 : back, completion: nil)
    }

    /// Lautstärke eines Felds samt Angleichung an den Zielpegel (1.0.5).
    private func effectVolume(_ pad: SoundPad?) -> Float {
        Float((pad?.volume ?? 1) * (store?.levelGain(for: pad) ?? 1) * masterVolume)
    }

    /// Nach neuen Messwerten oder geändertem Zielpegel: laufende Player nachziehen.
    func applyLevels() {
        overlayFactor = requiredOverlayFactor()
        applyMusicVolume()
        for (padID, player) in effectPlayers where effectFadeTasks[padID] == nil {
            player.volume = effectVolume(store?.pad(padID))
        }
    }

    private var duckedMusicVolume: Float {
        targetMusicVolume * Float(store?.settings.duckLevel ?? 0.2)
    }

    // MARK: - Musik steuern

    /// Startet einen Titel einer Playliste.
    func play(playlistID: UUID, trackID: UUID, fadeIn: Double = 0) {
        guard let track = store?.track(trackID, in: playlistID) else { return }
        if currentPlaylistID != playlistID { shuffleHistory.removeAll() }
        load(track: track, playlistID: playlistID)
        startMusic(fadeIn: fadeIn)
    }

    /// Abspielen/Pause. Ist noch nichts geladen, startet die gewählte Playliste.
    func togglePlayPause() {
        if musicActive {
            pauseMusic()
        } else if musicPlayer != nil {
            startMusic(fadeIn: 0.4)
        } else if let playlist = store?.selectedPlaylist {
            startPlaylist(playlist.id)
        }
    }

    /// Startet eine Playliste von vorn (bzw. mit zufälligem Titel).
    func startPlaylist(_ playlistID: UUID, fadeIn: Double = 0) {
        guard let playlist = store?.playlist(playlistID), !playlist.tracks.isEmpty else {
            store?.showStatus("Diese Playliste ist noch leer – über „Bearbeiten“ Musik laden.")
            return
        }
        shuffleHistory.removeAll()
        let first = playlist.shuffle ? playlist.tracks.randomElement()! : playlist.tracks[0]
        play(playlistID: playlistID, trackID: first.id, fadeIn: fadeIn)
    }

    func pauseMusic() {
        PlaybackLog.shared.add("Musik angehalten")
        cancelMusicFade()
        restoreTask?.cancel()
        musicHeldForEffect = false
        musicPlayer?.pause()
        musicPlayer?.volume = targetMusicVolume
        changed()
    }

    /// Stoppt die Musik (weich ausgeblendet) und setzt den Titel auf Anfang.
    func stopMusic() {
        PlaybackLog.shared.add("Musik gestoppt")
        restoreTask?.cancel()
        let wasHeld = musicHeldForEffect
        musicHeldForEffect = false
        guard let player = musicPlayer else { return }
        let fade = store?.settings.stopFade ?? 1.5
        if player.isPlaying && !wasHeld {
            fadeMusic(to: 0, duration: fade) { [weak self] in
                guard let self else { return }
                player.pause()
                player.currentTime = 0
                player.volume = self.targetMusicVolume
                self.changed()
            }
        } else {
            cancelMusicFade()
            player.pause()
            player.currentTime = 0
            player.volume = targetMusicVolume
            changed()
        }
    }

    func next() {
        advance(automatic: false)
    }

    /// Zurück: innerhalb der ersten 3 Sekunden zum vorigen Titel, sonst an den Anfang.
    func previous() {
        guard let player = musicPlayer else { return }
        if player.currentTime > 3 {
            player.currentTime = 0
            changed()
            return
        }
        guard let playlist = currentPlaylist, let currentTrackID,
              let index = playlist.tracks.firstIndex(where: { $0.id == currentTrackID }) else { return }
        var target: Track?
        if playlist.shuffle, let last = shuffleHistory.popLast() {
            target = playlist.tracks.first { $0.id == last }
        } else if index > 0 {
            target = playlist.tracks[index - 1]
        } else if store?.settings.repeatPlaylist == true {
            target = playlist.tracks.last
        }
        guard let target else {
            player.currentTime = 0
            changed()
            return
        }
        let keepPlaying = musicActive
        load(track: target, playlistID: playlist.id)
        if keepPlaying { startMusic(fadeIn: 0) } else { changed() }
    }

    func seek(to time: TimeInterval) {
        guard let player = musicPlayer else { return }
        player.currentTime = max(0, min(time, player.duration))
        changed()
    }

    /// Lautstärke live anpassen (Regler im Player).
    func applyMusicVolume() {
        guard let player = musicPlayer, musicFadeTask == nil else { return }
        player.volume = musicHeldForEffect ? duckedMusicVolume : targetMusicVolume
    }

    /// Zum nächsten Titel – automatisch am Titelende oder per Knopf.
    private func advance(automatic: Bool) {
        PlaybackLog.shared.add(automatic ? "Titel zu Ende" : "Nächster Titel (Knopf)")
        guard let playlist = currentPlaylist, !playlist.tracks.isEmpty else {
            if automatic { stopAfterEnd() }
            return
        }
        let settings = store?.settings ?? PlaybackSettings()
        let index = playlist.tracks.firstIndex(where: { $0.id == currentTrackID }) ?? -1
        var target: Track?
        if playlist.shuffle {
            let others = playlist.tracks.filter { $0.id != currentTrackID }
            target = others.randomElement() ?? playlist.tracks.first
            if let currentTrackID { shuffleHistory.append(currentTrackID) }
        } else if index + 1 < playlist.tracks.count {
            target = playlist.tracks[index + 1]
        } else if settings.repeatPlaylist || !automatic {
            target = playlist.tracks.first
        }
        guard let target else {
            stopAfterEnd()
            return
        }
        let keepPlaying = automatic || musicActive
        load(track: target, playlistID: playlist.id)
        if keepPlaying {
            // Im Modus „leiser“ läuft die Musik während eines Geräuschs weiter
            // und wechselt auch den Titel – dann leise weitermachen.
            if musicHeldForEffect && settings.duckMode == .duck {
                musicPlayer?.volume = duckedMusicVolume
                musicPlayer?.play()
                changed()
            } else if musicHeldForEffect {
                changed()
            } else {
                startMusic(fadeIn: 0)
            }
        } else {
            changed()
        }
    }

    private func stopAfterEnd() {
        musicHeldForEffect = false
        musicPlayer?.currentTime = 0
        changed()
    }

    private func load(track: Track, playlistID: UUID) {
        cancelMusicFade()
        musicPlayer?.stop()
        musicPlayer = nil
        currentPlaylistID = playlistID
        currentTrackID = track.id
        guard let url = store?.musicFileURL(track) else { return }
        do {
            let player = try AVAudioPlayer(contentsOf: url)
            player.delegate = self
            player.prepareToPlay()
            player.volume = targetMusicVolume
            musicPlayer = player
            PlaybackLog.shared.add("Titel geladen: \(track.displayTitle) (\(Int(player.duration)) s, \(Int(player.format.sampleRate)) Hz)")
        } catch {
            PlaybackLog.shared.add("Titel NICHT ladbar: \(track.displayTitle) – \(error.localizedDescription)")
            store?.showStatus("Titel konnte nicht geladen werden: \(track.displayTitle)")
        }
        updateNowPlaying()
    }

    private func startMusic(fadeIn: Double) {
        guard let player = musicPlayer else { return }
        try? AVAudioSession.sharedInstance().setActive(true)
        restoreTask?.cancel()
        musicHeldForEffect = false
        // Läuft gerade ein Geräusch, das die Musik unterbricht, nicht dagegen anspielen.
        if hasInterruptingEffect {
            musicHeldForEffect = true
            if store?.settings.duckMode == .duck {
                player.volume = duckedMusicVolume
                player.play()
            }
            changed()
            return
        }
        if fadeIn > 0.05 {
            player.volume = 0
            player.play()
            fadeMusic(to: targetMusicVolume, duration: fadeIn, completion: nil)
        } else {
            musicFadeTask?.cancel()
            musicFadeTask = nil
            player.volume = targetMusicVolume
            player.play()
        }
        changed()
    }

    private func cancelMusicFade() {
        musicFadeTask?.cancel()
        musicFadeTask = nil
    }

    /// Blendet die Musiklautstärke gleichmäßig auf `target`.
    private func fadeMusic(to target: Float, duration: Double, completion: (() -> Void)?) {
        musicFadeTask?.cancel()
        guard let player = musicPlayer else { return }
        guard duration > 0.05 else {
            player.volume = target
            musicFadeTask = nil
            completion?()
            return
        }
        let start = player.volume
        musicFadeTask = Task { [weak self] in
            let steps = max(1, Int(duration * 30))
            for step in 1...steps {
                if Task.isCancelled { return }
                player.volume = start + (target - start) * Float(step) / Float(steps)
                try? await Task.sleep(for: .seconds(duration / Double(steps)))
            }
            guard !Task.isCancelled else { return }
            self?.musicFadeTask = nil
            completion?()
        }
    }

    /// Vergisst den Player, wenn sein Titel gelöscht wurde.
    func tracksRemoved(_ ids: Set<UUID>) {
        guard let currentTrackID, ids.contains(currentTrackID) else { return }
        cancelMusicFade()
        musicPlayer?.stop()
        musicPlayer = nil
        self.currentTrackID = nil
        musicHeldForEffect = false
        changed()
    }

    // MARK: - Zusammenspiel Geräusch ↔ Musik

    /// Läuft ein Geräusch, das die Musik unterbrechen soll?
    private var hasInterruptingEffect: Bool {
        effectPlayers.contains { padID, player in
            player.isPlaying
                && !stoppingPads.contains(padID)
                && (store?.pad(padID)?.interruptsMusic ?? true)
        }
    }

    /// Nach jeder Änderung an den Geräuschen: Musik aus- oder wieder einblenden.
    private func effectsChanged() {
        defer { updateOverlay() }
        let settings = store?.settings ?? PlaybackSettings()
        if hasInterruptingEffect {
            restoreTask?.cancel()
            restoreTask = nil
            guard !musicHeldForEffect, let player = musicPlayer, player.isPlaying else { return }
            musicHeldForEffect = true
            if settings.duckMode == .pause {
                fadeMusic(to: 0, duration: settings.musicFadeOut) { [weak self] in
                    guard let self, self.musicHeldForEffect else { return }
                    player.pause()
                    self.changed()
                }
            } else {
                fadeMusic(to: duckedMusicVolume, duration: settings.musicFadeOut, completion: nil)
            }
            changed()
        } else if musicHeldForEffect || afterPadID != nil, restoreTask == nil {
            // Kurz warten: Wer gleich das nächste Geräusch antippt, soll nicht
            // erst die Musik aufblitzen hören.
            restoreTask = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(350))
                guard let self, !Task.isCancelled else { return }
                self.restoreTask = nil
                guard !self.hasInterruptingEffect else { return }
                self.finishEffect()
            }
        }
    }

    /// Alle unterbrechenden Geräusche sind vorbei: tun, was am zuletzt
    /// gestarteten Feld eingestellt ist.
    private func finishEffect() {
        let pad = afterPadID.flatMap { store?.pad($0) }
        afterPadID = nil
        // Wurde „Musik ausblenden“ inzwischen abgeschaltet, gilt die Vorgabe.
        let action = (pad?.interruptsMusic ?? true) ? (pad?.afterEffect ?? .resume) : .resume
        switch action {
        case .resume:
            if musicHeldForEffect { restoreMusic() }
        case .nothing:
            silenceAfterEffect()
        case .startPlaylist:
            if let id = pad?.afterPlaylistID,
               let playlist = store?.playlist(id), !playlist.tracks.isEmpty {
                musicHeldForEffect = false
                startPlaylist(id, fadeIn: store?.settings.musicFadeIn ?? 2.5)
            } else if musicHeldForEffect {
                // Playliste gelöscht oder leer: lieber weiter wie bisher als Stille.
                restoreMusic()
            }
        }
    }

    /// „Musik bleibt aus“: ganz ausblenden und anhalten, Stelle merken.
    private func silenceAfterEffect() {
        guard musicHeldForEffect else { return }
        musicHeldForEffect = false
        guard let player = musicPlayer else { changed(); return }
        if player.isPlaying {
            // Modus „leiser“ oder noch im Ausblenden.
            fadeMusic(to: 0, duration: store?.settings.musicFadeOut ?? 1) { [weak self] in
                guard let self else { return }
                player.pause()
                player.volume = self.targetMusicVolume
                self.changed()
            }
        } else {
            cancelMusicFade()
            player.volume = targetMusicVolume
        }
        changed()
    }

    private func restoreMusic() {
        musicHeldForEffect = false
        guard let player = musicPlayer else { changed(); return }
        let fadeIn = store?.settings.musicFadeIn ?? 2.5
        if !player.isPlaying {
            player.volume = 0
            try? AVAudioSession.sharedInstance().setActive(true)
            player.play()
        }
        fadeMusic(to: targetMusicVolume, duration: fadeIn, completion: nil)
        changed()
    }

    // MARK: - Geräusche

    func isPlaying(_ pad: SoundPad) -> Bool {
        guard let player = effectPlayers[pad.id] else { return false }
        return player.isPlaying && !stoppingPads.contains(pad.id)
    }

    func progress(_ pad: SoundPad) -> (current: TimeInterval, duration: TimeInterval)? {
        guard let player = effectPlayers[pad.id] else { return nil }
        return (player.currentTime, player.duration)
    }

    func perform(_ action: GestureAction, pad: SoundPad) {
        guard action != .none else { return }
        guard !pad.isEmpty else {
            store?.showStatus("Dieses Feld ist leer – über „Bearbeiten“ ein Geräusch zuweisen.")
            return
        }
        let playing = isPlaying(pad)
        let position = effectPlayers[pad.id]?.currentTime ?? 0

        switch action {
        case .restartOrResume:
            if playing {
                effectPlayers[pad.id]?.currentTime = 0
            } else {
                playEffect(pad, fromStart: position < 0.05)
            }
        case .restart:
            playEffect(pad, fromStart: true)
        case .startOrReset:
            if playing { stopEffect(pad, fade: true) } else { playEffect(pad, fromStart: true) }
        case .resume:
            if !playing { playEffect(pad, fromStart: false) }
        case .pause:
            cancelEffectFade(pad.id)
            effectPlayers[pad.id]?.pause()
        case .stopReset:
            stopEffect(pad, fade: true)
        case .toggle:
            if playing {
                cancelEffectFade(pad.id)
                effectPlayers[pad.id]?.pause()
            } else {
                playEffect(pad, fromStart: false)
            }
        case .none:
            break
        }
        effectsChanged()
        changed()
    }

    /// Stoppt alle Geräusche sofort (die Musik blendet danach wieder ein).
    func stopAllEffects() {
        for task in effectFadeTasks.values { task.cancel() }
        effectFadeTasks.removeAll()
        stoppingPads.removeAll()
        for (padID, player) in effectPlayers {
            player.pause()
            player.currentTime = 0
            player.volume = effectVolume(store?.pad(padID))
        }
        effectsChanged()
        changed()
    }

    /// Vergisst den Player eines Feldes (z. B. wenn das Geräusch ersetzt wurde).
    func discardEffect(padID: UUID) {
        // Ersetzen oder Löschen eines Feldes soll keine Nachwirkung auslösen.
        if afterPadID == padID { afterPadID = nil }
        cancelEffectFade(padID)
        effectPlayers[padID]?.stop()
        effectPlayers[padID] = nil
        effectsChanged()
        changed()
    }

    /// Nach einem neuen Stand von einem anderen Gerät: Player stiller
    /// Felder vergessen, damit geänderte Geräusche frisch geladen werden.
    func discardIdleEffects() {
        for (padID, player) in effectPlayers where !player.isPlaying {
            effectPlayers[padID] = nil
            if afterPadID == padID { afterPadID = nil }
        }
        changed()
    }

    /// Lautstärke/Schleife eines geladenen Players live anpassen.
    func applyPadSettings(_ pad: SoundPad) {
        guard let player = effectPlayers[pad.id] else { return }
        if effectFadeTasks[pad.id] == nil { player.volume = effectVolume(pad) }
        player.numberOfLoops = pad.loops ? -1 : 0
        effectsChanged()
    }

    private func playEffect(_ pad: SoundPad, fromStart: Bool) {
        cancelEffectFade(pad.id)
        try? AVAudioSession.sharedInstance().setActive(true)
        guard let player = effectPlayer(for: pad) else { return }
        player.volume = effectVolume(pad)
        player.numberOfLoops = pad.loops ? -1 : 0
        if fromStart { player.currentTime = 0 }
        PlaybackLog.shared.add("Geräusch: \(pad.displayLabel)\(pad.interruptsMusic ? "" : " (überlagert)")")
        if !player.play() {
            PlaybackLog.shared.add("Geräusch ließ sich nicht abspielen: \(pad.displayLabel)")
            store?.showStatus("Abspielen fehlgeschlagen: \(pad.displayLabel)")
        } else if pad.interruptsMusic {
            afterPadID = pad.id
        }
    }

    private func stopEffect(_ pad: SoundPad, fade: Bool) {
        cancelEffectFade(pad.id)
        guard let player = effectPlayers[pad.id] else { return }
        let seconds = fade ? pad.fadeOutSeconds : 0
        let volume = effectVolume(pad)
        guard seconds > 0.05, player.isPlaying else {
            player.pause()
            player.currentTime = 0
            player.volume = volume
            return
        }
        let padID = pad.id
        stoppingPads.insert(padID)
        effectFadeTasks[padID] = Task { [weak self] in
            let steps = max(1, Int(seconds * 30))
            for step in 0..<steps {
                if Task.isCancelled { return }
                player.volume = volume * (1 - Float(step + 1) / Float(steps))
                try? await Task.sleep(for: .seconds(seconds / Double(steps)))
            }
            guard !Task.isCancelled else { return }
            player.pause()
            player.currentTime = 0
            player.volume = volume
            guard let self else { return }
            self.effectFadeTasks[padID] = nil
            self.stoppingPads.remove(padID)
            self.effectsChanged()
            self.changed()
        }
    }

    private func cancelEffectFade(_ padID: UUID) {
        effectFadeTasks[padID]?.cancel()
        effectFadeTasks[padID] = nil
        stoppingPads.remove(padID)
    }

    private func effectPlayer(for pad: SoundPad) -> AVAudioPlayer? {
        if let existing = effectPlayers[pad.id] { return existing }
        guard let url = store?.soundFileURL(pad) else { return nil }
        do {
            let player = try AVAudioPlayer(contentsOf: url)
            player.delegate = self
            player.prepareToPlay()
            effectPlayers[pad.id] = player
            return player
        } catch {
            store?.showStatus("Geräusch konnte nicht geladen werden: \(pad.displayLabel)")
            return nil
        }
    }

    // MARK: - Unterbrechungen (Anruf, Wecker …)

    private func handleInterruption(typeValue: UInt?, optionsValue: UInt?) {
        guard let typeValue, let type = AVAudioSession.InterruptionType(rawValue: typeValue) else { return }
        PlaybackLog.shared.add(type == .began ? "Unterbrechung durch das System (Anruf, Wecker, andere App …)"
                                              : "Unterbrechung vorbei")
        if type == .ended {
            let options = AVAudioSession.InterruptionOptions(rawValue: optionsValue ?? 0)
            if options.contains(.shouldResume), musicPlayer != nil, !musicHeldForEffect {
                try? AVAudioSession.sharedInstance().setActive(true)
                musicPlayer?.play()
            }
        }
        changed()
    }

    // MARK: - Sperrbildschirm & Kontrollzentrum

    private func setupRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.addTarget { [weak self] _ in
            guard let self else { return .commandFailed }
            if !self.musicActive { self.togglePlayPause() }
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            guard let self else { return .commandFailed }
            if self.musicActive { self.pauseMusic() }
            return .success
        }
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            self?.togglePlayPause()
            return .success
        }
        center.nextTrackCommand.addTarget { [weak self] _ in
            self?.next()
            return .success
        }
        center.previousTrackCommand.addTarget { [weak self] _ in
            self?.previous()
            return .success
        }
        center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            self?.seek(to: event.positionTime)
            return .success
        }
    }

    private func updateNowPlaying() {
        guard let track = currentTrack else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: track.displayTitle,
            MPMediaItemPropertyPlaybackDuration: musicDuration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: musicPosition,
            MPNowPlayingInfoPropertyPlaybackRate: isMusicPlaying ? 1.0 : 0.0
        ]
        if !track.artist.isEmpty { info[MPMediaItemPropertyArtist] = track.artist }
        if !track.album.isEmpty { info[MPMediaItemPropertyAlbumTitle] = track.album }
        if let image = store?.artwork(for: track, in: currentPlaylist) {
            info[MPMediaItemPropertyArtwork] = Self.makeArtwork(image)
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    /// Außerhalb des Main-Actors gebaut: Das System fragt das Bild auf einem
    /// Hintergrund-Thread ab, ein dem Main-Actor zugeordneter Block stürzte dort ab.
    nonisolated private static func makeArtwork(_ image: UIImage) -> MPMediaItemArtwork {
        MPMediaItemArtwork(boundsSize: image.size) { _ in image }
    }

    /// Anzeige auffrischen und den Sperrbildschirm nachziehen.
    private func changed() {
        tick &+= 1
        updateNowPlaying()
        updateIdleTimer()
    }

    // MARK: - Takt für Fortschrittsanzeigen (1.0.13)

    /// Der Takt für Fortschrittsbalken liegt in einem EIGENEN Objekt: Bis
    /// 1.0.12 war er `tick` der Engine, und viermal pro Sekunde zeichnete
    /// sich jede Ansicht neu, die die Engine beobachtet – die Titelfolge mit
    /// allen Zeilen samt Dateiprüfung, auch im Hintergrund. Akku und Wärme.
    let clock = PlaybackClock()
    private var uiVisible = true

    /// Nur solange die App sichtbar ist, gibt es etwas zu zeichnen.
    func setUIVisible(_ visible: Bool) {
        uiVisible = visible
        updateIdleTimer()
        if visible {
            startTicker()
            changed()
        } else {
            ticker?.invalidate()
            ticker = nil
        }
    }

    private func startTicker() {
        guard ticker == nil, uiVisible else { return }
        ticker = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.anyActivity else { return }
                self.clock.tick &+= 1
            }
        }
        ticker?.tolerance = 0.1
    }
}

// MARK: - AVAudioPlayerDelegate

extension AudioEngine: AVAudioPlayerDelegate {
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            if player === self.musicPlayer {
                self.advance(automatic: true)
            } else {
                player.currentTime = 0
                self.effectsChanged()
                self.changed()
            }
        }
    }

    /// Defekte Stelle in einer Datei (1.0.15): bisher unbemerkt – genau so
    /// etwas klingt wie „Geräuschmüll“. Ins Protokoll und zum nächsten Titel.
    nonisolated func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        let file = player.url?.lastPathComponent ?? "?"
        let why = error?.localizedDescription ?? "unbekannt"
        Task { @MainActor [weak self] in
            guard let self else { return }
            if player === self.musicPlayer {
                PlaybackLog.shared.add("Dekodierfehler im Titel \(self.currentTrack?.displayTitle ?? file): \(why)")
                self.store?.showStatus("Titel beschädigt – weiter zum nächsten.")
                self.advance(automatic: true)
            } else {
                PlaybackLog.shared.add("Dekodierfehler im Geräusch \(file): \(why)")
                player.stop()
                self.effectsChanged()
                self.changed()
            }
        }
    }
}

/// Takt für Fortschrittsanzeigen – nur die Anzeigen selbst beobachten ihn.
@MainActor
final class PlaybackClock: ObservableObject {
    @Published var tick: Int = 0
}
