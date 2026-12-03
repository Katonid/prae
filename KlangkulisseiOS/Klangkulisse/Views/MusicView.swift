import SwiftUI

/// Die Musik-Oberfläche: Playlisten-Leiste, Player mit Titelbild und
/// (auf Wunsch) die Titelfolge.
struct MusicView: View {
    @EnvironmentObject var store: LibraryStore
    @EnvironmentObject var engine: AudioEngine
    @EnvironmentObject var folder: FolderSync
    let wide: Bool

    @AppStorage("titelfolgeZeigen") private var showQueue = true
    @State private var editingPlaylistID: UUID?

    var body: some View {
        VStack(spacing: 0) {
            playlistChips
            if let playlist = store.selectedPlaylist {
                if playlist.tracks.isEmpty {
                    EmptyPlaylistView(playlist: playlist) {
                        editingPlaylistID = playlist.id
                    }
                } else if wide {
                    HStack(alignment: .top, spacing: 20) {
                        ScrollView {
                            NowPlayingCard(playlist: playlist, showQueue: $showQueue)
                                .frame(maxWidth: 480)
                                .padding(.bottom, 16)
                        }
                        .frame(maxWidth: showQueue ? 480 : CGFloat.infinity)
                        if showQueue {
                            TrackListView(playlist: playlist, scrolls: true)
                        }
                    }
                    .padding(.horizontal)
                } else {
                    ScrollViewReader { proxy in
                        ScrollView {
                            VStack(spacing: 18) {
                                NowPlayingCard(playlist: playlist, showQueue: $showQueue)
                                if showQueue {
                                    TrackListView(playlist: playlist, scrolls: false)
                                }
                            }
                            .padding(.horizontal)
                            .padding(.bottom, 24)
                        }
                        .onChange(of: engine.currentTrackID) {
                            guard showQueue, let id = engine.currentTrackID else { return }
                            withAnimation { proxy.scrollTo(id, anchor: .center) }
                        }
                    }
                }
            }
        }
        .sheet(item: $editingPlaylistID) { id in
            PlaylistEditorSheet(playlistID: id)
                .environmentObject(store)
                .environmentObject(engine)
                .environmentObject(folder)
        }
    }

    // MARK: - Playlisten-Leiste

    private var playlistChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(store.playlists) { playlist in
                    let selected = playlist.id == store.selectedPlaylist?.id
                    let playing = playlist.id == engine.currentPlaylistID && engine.musicActive
                    let color = Color(hex: playlist.colorHex)
                    Button {
                        Haptics.tap()
                        store.selectPlaylist(playlist.id)
                    } label: {
                        HStack(spacing: 6) {
                            Text(playlist.displayIcon)
                                .font(.footnote)
                            Text(playlist.name)
                                .font(.system(.footnote, design: .rounded, weight: selected ? .bold : .medium))
                            if playing {
                                Image(systemName: "waveform")
                                    .font(.caption2)
                                    .symbolEffect(.variableColor.iterative, isActive: engine.isMusicPlaying)
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(color.opacity(selected ? 0.45 : 0.16), in: Capsule())
                        .overlay(
                            Capsule().strokeBorder(color.opacity(selected ? 0.95 : 0.4),
                                                   lineWidth: selected ? 1.5 : 1)
                        )
                        .foregroundStyle(.white)
                    }
                    .contextMenu {
                        Button {
                            editingPlaylistID = playlist.id
                        } label: {
                            Label("Playliste bearbeiten", systemImage: "pencil")
                        }
                    }
                }

                Button {
                    Haptics.tap()
                    editingPlaylistID = store.addPlaylist()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "plus")
                        Text("Playliste")
                    }
                    .font(.system(.footnote, design: .rounded, weight: .semibold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(.white.opacity(0.06), in: Capsule())
                    .overlay(
                        Capsule().strokeBorder(.white.opacity(0.3),
                                               style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    )
                    .foregroundStyle(.white.opacity(0.85))
                }

                if let playlist = store.selectedPlaylist {
                    Button {
                        editingPlaylistID = playlist.id
                    } label: {
                        Image(systemName: "pencil")
                            .font(.footnote.weight(.semibold))
                            .padding(8)
                            .background(.white.opacity(0.08), in: Circle())
                            .foregroundStyle(.white.opacity(0.85))
                    }
                    .accessibilityLabel("Playliste bearbeiten")
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
        }
    }
}

// MARK: - Leere Playliste

private struct EmptyPlaylistView: View {
    let playlist: Playlist
    let onEdit: () -> Void
    @EnvironmentObject var store: LibraryStore
    @EnvironmentObject var folder: FolderSync

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                Image(systemName: "music.note.list")
                    .font(.system(size: 54, weight: .semibold))
                    .foregroundStyle(Color(hex: playlist.colorHex))
                    .padding(.top, 40)
                Text("„\(playlist.name)“ ist noch leer")
                    .font(.system(.title3, design: .rounded, weight: .bold))
                    .foregroundStyle(.white)
                Text(folder.isConnected
                     ? "Wähle Musik aus dem gemeinsamen Ordner „\(folder.folderName ?? "")“ – einzelne Titel oder ganze Unterordner. Alle Geräte, die mit dem Ordner verbunden sind, sehen die Playliste."
                     : "Lege die Musik in einen Ordner in iCloud Drive und wähle hier den ganzen Ordner – oder einzelne Dateien. Tipp: In den Einstellungen einen gemeinsamen Ordner verbinden, dann haben alle deine Geräte dieselben Playlisten.")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.7))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 460)

                VStack(spacing: 10) {
                    MusicImportButtons(playlistID: playlist.id)
                        .buttonStyle(ProminentRowButtonStyle(color: Color(hex: playlist.colorHex)))
                }
                .frame(maxWidth: 420)

                Button("Playliste umbenennen / einfärben …", action: onEdit)
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.7))
            }
            .padding(.horizontal, 24)
        }
    }
}

/// Breiter, farbiger Knopf für die leere Playliste.
struct ProminentRowButtonStyle: ButtonStyle {
    var color: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.subheadline, design: .rounded, weight: .semibold))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(color.opacity(configuration.isPressed ? 0.55 : 0.8),
                        in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .foregroundStyle(.white)
    }
}
