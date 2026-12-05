import SwiftUI

/// Die Titelfolge einer Playliste. Antippen startet den Titel.
struct TrackListView: View {
    let playlist: Playlist
    /// Eigene Scrollansicht (breite Darstellung) oder Teil einer äußeren.
    let scrolls: Bool
    @EnvironmentObject var store: LibraryStore
    @EnvironmentObject var engine: AudioEngine
    @EnvironmentObject var folder: FolderSync

    @State private var showOrder = false

    var body: some View {
        list
            .sheet(isPresented: $showOrder) {
                TrackOrderSheet(playlistID: playlist.id)
                    .environmentObject(store)
                    .environmentObject(engine)
                    .environmentObject(folder)
            }
    }

    @ViewBuilder
    private var list: some View {
        if scrolls {
            ScrollViewReader { proxy in
                ScrollView {
                    content
                        .padding(.bottom, 24)
                }
                .onChange(of: engine.currentTrackID) {
                    guard let id = engine.currentTrackID else { return }
                    withAnimation { proxy.scrollTo(id, anchor: .center) }
                }
            }
        } else {
            content
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Titelfolge")
                    .font(.system(.headline, design: .rounded, weight: .bold))
                    .foregroundStyle(.white)
                if playlist.shuffle {
                    Image(systemName: "shuffle")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color(hex: playlist.colorHex))
                        .accessibilityLabel("Zufällige Wiedergabe")
                }
                Spacer()
                Text("\(playlist.tracks.count) Titel · \(formatLongTime(playlist.totalDuration))")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.6))
                Button {
                    showOrder = true
                } label: {
                    Label("Reihenfolge", systemImage: "arrow.up.arrow.down")
                        .font(.system(.caption, design: .rounded, weight: .semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(.white.opacity(0.1), in: Capsule())
                        .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 4)
            .padding(.bottom, 4)

            missingBanner

            LazyVStack(spacing: 4) {
                ForEach(Array(playlist.tracks.enumerated()), id: \.element.id) { index, track in
                    row(track, number: index + 1)
                        .id(track.id)
                }
            }
        }
    }

    /// Fehlen Titel auf dem Gerät: alle auf einmal holen (1.0.4).
    @ViewBuilder
    private var missingBanner: some View {
        let missing = playlist.tracks.filter { !store.isAvailable($0) }.count
        if missing > 0 {
            HStack(spacing: 10) {
                Image(systemName: "icloud.and.arrow.down")
                    .foregroundStyle(Color(hex: "#f7b32b"))
                Text(missing == 1 ? "1 Titel fehlt auf diesem Gerät" : "\(missing) Titel fehlen auf diesem Gerät")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.white.opacity(0.85))
                    .lineLimit(2)
                Spacer(minLength: 4)
                if folder.isConnected {
                    Button {
                        Haptics.tap()
                        Task { await folder.loadPlaylist(playlist.id) }
                    } label: {
                        Label("Alle laden", systemImage: "arrow.down.circle.fill")
                            .font(.system(.caption, design: .rounded, weight: .bold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Color(hex: "#f7b32b"), in: Capsule())
                            .foregroundStyle(.black)
                    }
                    .buttonStyle(.plain)
                    .disabled(folder.syncing || store.progress != nil)
                } else {
                    Text("Ordner in den Einstellungen verbinden")
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.6))
                        .multilineTextAlignment(.trailing)
                }
            }
            .padding(10)
            .background(Color(hex: "#f7b32b").opacity(0.12),
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .padding(.bottom, 4)
        }
    }

    private func row(_ track: Track, number: Int) -> some View {
        let isCurrent = engine.currentPlaylistID == playlist.id && engine.currentTrackID == track.id
        let color = Color(hex: playlist.colorHex)
        return Button {
            Haptics.tap()
            engine.play(playlistID: playlist.id, trackID: track.id)
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    if isCurrent {
                        Image(systemName: engine.musicActive ? "waveform" : "pause.fill")
                            .symbolEffect(.variableColor.iterative, isActive: engine.isMusicPlaying)
                            .foregroundStyle(color)
                    } else {
                        Text("\(number)")
                            .monospacedDigit()
                            .foregroundStyle(.white.opacity(0.5))
                    }
                }
                .font(.system(.footnote, design: .rounded, weight: .bold))
                .frame(width: 28)

                ArtworkView(image: store.artwork(for: track, in: playlist), color: color, cornerRadius: 8)
                    .frame(width: 44, height: 44)

                VStack(alignment: .leading, spacing: 2) {
                    Text(track.displayTitle)
                        .font(.system(.subheadline, design: .rounded, weight: isCurrent ? .bold : .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    if !track.artist.isEmpty {
                        Text(track.artist)
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.6))
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 4)
                if !store.isAvailable(track) {
                    // Datei (noch) nicht auf dem Gerät – z. B. Abgleich läuft
                    // oder im gemeinsamen Ordner nicht mehr vorhanden.
                    Image(systemName: "icloud.and.arrow.down")
                        .font(.caption)
                        .foregroundStyle(Color(hex: "#f7b32b"))
                        .accessibilityLabel("Datei fehlt auf diesem Gerät")
                }
                Text(formatTime(track.duration))
                    .font(.caption.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.55))
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(
                isCurrent ? color.opacity(0.28) : Color.white.opacity(0.04),
                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
            )
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

/// Schmale Musik-Leiste in der Geräusche-Ansicht: Was läuft gerade, und
/// zurück · abspielen/pause · weiter, ohne die Ansicht zu wechseln.
struct MiniPlayerBar: View {
    @EnvironmentObject var store: LibraryStore
    @EnvironmentObject var engine: AudioEngine
    let onOpen: () -> Void

    var body: some View {
        let track = engine.currentTrack
        let playlist = engine.currentPlaylist ?? store.selectedPlaylist
        let color = Color(hex: playlist?.colorHex ?? "#9b5de5")

        VStack(spacing: 4) {
        HStack(spacing: 10) {
            Button(action: onOpen) {
                HStack(spacing: 10) {
                    ArtworkView(image: track == nil ? store.cover(for: playlist)
                                                    : store.artwork(for: track, in: playlist),
                                color: color, cornerRadius: 8)
                        .frame(width: 42, height: 42)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(track?.displayTitle ?? (playlist.map { "Playliste „\($0.name)“" } ?? "Keine Musik"))
                            .font(.system(.subheadline, design: .rounded, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        MiniStatusText(clock: engine.clock, text: { statusText(track: track) })
                            .foregroundStyle(engine.musicHeldForEffect ? Color(hex: "#f7b32b") : .white.opacity(0.6))
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            miniButton("backward.fill") { engine.previous() }
                .disabled(track == nil)
            Button {
                Haptics.tap()
                if engine.currentTrack == nil, let playlist = store.selectedPlaylist {
                    engine.startPlaylist(playlist.id)
                } else {
                    engine.togglePlayPause()
                }
            } label: {
                Image(systemName: engine.musicActive ? "pause.fill" : "play.fill")
                    .font(.system(size: 18, weight: .bold))
                    .frame(width: 44, height: 44)
                    .background(color, in: Circle())
                    .foregroundStyle(.white)
            }
            .accessibilityLabel(engine.musicActive ? "Musik pausieren" : "Musik abspielen")
            miniButton("forward.fill") { engine.next() }
                .disabled(track == nil)
            AirPlayButton()
                .frame(width: 36, height: 44)
                .accessibilityLabel("AirPlay – Lautsprecher wählen")
        }
            AirPlayVolumeRow()
                .padding(.horizontal, 6)
        }
        .padding(8)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(engine.musicHeldForEffect ? Color(hex: "#f7b32b").opacity(0.7) : .white.opacity(0.08),
                              lineWidth: 1)
        )
    }

    private func statusText(track: Track?) -> String {
        if engine.musicHeldForEffect {
            return store.settings.duckMode == .pause
                ? "Geräusch läuft – Musik kommt gleich wieder"
                : "Geräusch läuft – Musik leiser"
        }
        guard track != nil else { return "Antippen zum Starten" }
        if engine.isMusicPlaying {
            return "\(formatTime(engine.musicPosition)) / \(formatTime(engine.musicDuration))"
        }
        return "Pausiert"
    }

    private func miniButton(_ symbol: String, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .frame(width: 38, height: 44)
                .foregroundStyle(.white.opacity(0.9))
        }
    }
}

/// Zeit in der Musik-Leiste – beobachtet den Takt, damit nicht die ganze
/// Leiste viermal pro Sekunde neu gezeichnet wird.
private struct MiniStatusText: View {
    @ObservedObject var clock: PlaybackClock
    let text: () -> String

    var body: some View {
        Text(text())
            .font(.caption2.weight(.medium))
            .lineLimit(1)
    }
}
