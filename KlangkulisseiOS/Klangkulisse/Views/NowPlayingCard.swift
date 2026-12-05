import SwiftUI

/// Der Player: Titelbild, Titel, Fortschritt und die Knöpfe
/// zurück · stopp · abspielen/pause · weiter.
struct NowPlayingCard: View {
    let playlist: Playlist
    @Binding var showQueue: Bool
    @EnvironmentObject var store: LibraryStore
    @EnvironmentObject var engine: AudioEngine

    /// Liegt ein Titel im Player? Sonst zeigt die Karte die gewählte Playliste.
    private var track: Track? { engine.currentTrack }

    private var color: Color {
        Color(hex: engine.currentPlaylist?.colorHex ?? playlist.colorHex)
    }

    var body: some View {
        VStack(spacing: 16) {
            ArtworkView(image: track == nil ? store.cover(for: playlist)
                                            : store.artwork(for: track, in: engine.currentPlaylist ?? playlist),
                        color: color, cornerRadius: 22)
                .frame(maxWidth: 360)
                .shadow(color: color.opacity(engine.isMusicPlaying ? 0.55 : 0.2), radius: 24, y: 10)
                .scaleEffect(engine.isMusicPlaying ? 1 : 0.94)
                .animation(.spring(duration: 0.45), value: engine.isMusicPlaying)
                .padding(.top, 8)

            titleBlock
            if engine.musicHeldForEffect { heldBadge }
            progressBlock
            controls
            optionsRow
            outputRow
            AirPlayVolumeRow()
        }
        .padding(18)
        .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(.white.opacity(0.08), lineWidth: 1)
        )
    }

    // MARK: - Titel

    private var titleBlock: some View {
        VStack(spacing: 4) {
            Text(track?.displayTitle ?? playlist.name)
                .font(.system(.title3, design: .rounded, weight: .bold))
                .foregroundStyle(.white)
                .lineLimit(2)
                .multilineTextAlignment(.center)
            Text(subtitle)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.7))
                .lineLimit(1)
            if let current = engine.currentPlaylist, current.id != playlist.id {
                Text("läuft aus „\(current.name)“")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.55))
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var subtitle: String {
        guard let track else {
            let count = playlist.tracks.count
            return "\(count) Titel · \(formatLongTime(playlist.totalDuration))"
        }
        let parts = [track.artist, track.album].filter { !$0.isEmpty }
        return parts.isEmpty ? " " : parts.joined(separator: " · ")
    }

    private var heldBadge: some View {
        HStack(spacing: 6) {
            Image(systemName: "speaker.wave.2.bubble.fill")
            Text(store.settings.duckMode == .pause
                 ? "Geräusch läuft – Musik wartet"
                 : "Geräusch läuft – Musik leiser")
        }
        .font(.system(.caption, design: .rounded, weight: .semibold))
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Color(hex: "#f7b32b").opacity(0.9), in: Capsule())
        .foregroundStyle(.black)
        .transition(.scale.combined(with: .opacity))
    }

    // MARK: - Fortschritt

    private var progressBlock: some View {
        MusicProgress(clock: engine.clock, color: color, enabled: track != nil)
    }

    // MARK: - Knöpfe

    private var controls: some View {
        HStack(spacing: 0) {
            controlButton("backward.fill", size: 24, label: "Zurück") {
                engine.previous()
            }
            .disabled(track == nil)

            controlButton("stop.fill", size: 22, label: "Stopp") {
                engine.stopMusic()
            }
            .disabled(track == nil)

            Button {
                Haptics.tap()
                playPause()
            } label: {
                Image(systemName: engine.musicActive ? "pause.fill" : "play.fill")
                    .font(.system(size: 30, weight: .bold))
                    .frame(width: 74, height: 74)
                    .background(color, in: Circle())
                    .foregroundStyle(.white)
                    .shadow(color: color.opacity(0.6), radius: 12, y: 4)
            }
            .frame(maxWidth: .infinity)
            .accessibilityLabel(engine.musicActive ? "Pause" : "Abspielen")

            controlButton("forward.fill", size: 24, label: "Weiter") {
                engine.next()
            }
            .disabled(track == nil)

            controlButton(showQueue ? "list.bullet.circle.fill" : "list.bullet.circle", size: 24,
                          label: "Titelfolge") {
                withAnimation(.spring(duration: 0.3)) { showQueue.toggle() }
            }
        }
    }

    private func controlButton(_ symbol: String, size: CGFloat, label: String,
                               action: @escaping () -> Void) -> some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .frame(width: 54, height: 54)
                .contentShape(Rectangle())
                .foregroundStyle(.white.opacity(0.9))
        }
        .frame(maxWidth: .infinity)
        .accessibilityLabel(label)
    }

    /// Spielt die gewählte Playliste – oder setzt fort, was im Player liegt.
    private func playPause() {
        if engine.musicActive {
            engine.pauseMusic()
        } else if engine.currentTrack != nil, engine.currentPlaylistID == playlist.id {
            engine.togglePlayPause()
        } else {
            engine.startPlaylist(playlist.id)
        }
    }

    // MARK: - Optionen

    private var optionsRow: some View {
        HStack(spacing: 14) {
            // Zufall gilt je Playliste – hier für die angezeigte.
            toggleChip("shuffle", active: playlist.shuffle, label: "Zufällige Wiedergabe") {
                store.updatePlaylist(playlist.id) { $0.shuffle.toggle() }
                store.showStatus(store.playlist(playlist.id)?.shuffle == true
                                 ? "Zufällige Wiedergabe für „\(playlist.name)“ an."
                                 : "„\(playlist.name)“ spielt in der festgelegten Reihenfolge.")
            }
            toggleChip("repeat", active: store.settings.repeatPlaylist, label: "Wiederholen") {
                store.settings.repeatPlaylist.toggle()
            }

            HStack(spacing: 6) {
                Image(systemName: "speaker.fill")
                    .font(.caption)
                Slider(value: Binding(
                    get: { store.settings.musicVolume },
                    set: { value in
                        store.settings.musicVolume = value
                        engine.applyMusicVolume()
                    }
                ), in: 0...1)
                .tint(.white.opacity(0.8))
                Image(systemName: "speaker.wave.3.fill")
                    .font(.caption)
            }
            .foregroundStyle(.white.opacity(0.6))

            AirPlayButton()
                .frame(width: 36, height: 36)
                .accessibilityLabel("AirPlay – Lautsprecher wählen")
        }
    }

    /// Wohin der Ton gerade geht – damit man vor dem Abend sieht, ob der
    /// HomePod gewählt ist.
    @ViewBuilder
    private var outputRow: some View {
        if !engine.outputName.isEmpty {
            HStack(spacing: 6) {
                Image(systemName: engine.outputIsAirPlay ? "airplayaudio" : "speaker.wave.2")
                Text("Wiedergabe über: \(engine.outputName)")
                    .lineLimit(1)
            }
            .font(.caption.weight(.medium))
            .foregroundStyle(engine.outputIsAirPlay ? Color(hex: "#f7b32b") : .white.opacity(0.55))
        }
    }

    private func toggleChip(_ symbol: String, active: Bool, label: String,
                            action: @escaping () -> Void) -> some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .bold))
                .frame(width: 36, height: 36)
                .background(active ? color.opacity(0.85) : .white.opacity(0.08), in: Circle())
                .foregroundStyle(Color.white.opacity(active ? 1 : 0.6))
        }
        .accessibilityLabel(label)
        .accessibilityValue(active ? "an" : "aus")
    }
}

/// „1 Std. 12 Min.“ bzw. „48 Min.“
func formatLongTime(_ seconds: TimeInterval) -> String {
    guard seconds.isFinite, seconds > 0 else { return "0 Min." }
    let minutes = Int((seconds / 60).rounded())
    if minutes >= 60 {
        return "\(minutes / 60) Std. \(minutes % 60) Min."
    }
    return "\(max(1, minutes)) Min."
}

/// Fortschritt der Musik – beobachtet als einzige Ansicht den Takt.
private struct MusicProgress: View {
    @ObservedObject var clock: PlaybackClock
    let color: Color
    let enabled: Bool
    @EnvironmentObject var engine: AudioEngine
    @State private var scrubPosition: Double?

    var body: some View {
        let duration = max(engine.musicDuration, 0.1)
        let position = scrubPosition ?? min(engine.musicPosition, duration)
        VStack(spacing: 2) {
            Slider(
                value: Binding(
                    get: { position },
                    set: { scrubPosition = $0 }
                ),
                in: 0...duration,
                onEditingChanged: { editing in
                    if !editing, let target = scrubPosition {
                        engine.seek(to: target)
                        scrubPosition = nil
                    }
                }
            )
            .tint(color)
            .disabled(!enabled)

            HStack {
                Text(formatTime(position))
                Spacer()
                Text("−" + formatTime(max(0, duration - position)))
            }
            .font(.caption2.weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(.white.opacity(0.6))
        }
    }
}
