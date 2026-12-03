import SwiftUI

/// Reihenfolge einer Playliste schnell festlegen: Die Ziehgriffe sind sofort
/// da (kein „Bearbeiten“ nötig), dazu Zufall an/aus und Sortierhilfen.
struct TrackOrderSheet: View {
    let playlistID: UUID
    @EnvironmentObject var store: LibraryStore
    @EnvironmentObject var engine: AudioEngine
    @Environment(\.dismiss) private var dismiss

    private var playlist: Playlist {
        store.playlist(playlistID) ?? Playlist(name: "", colorHex: "#9b5de5")
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Toggle(isOn: Binding(
                        get: { playlist.shuffle },
                        set: { value in store.updatePlaylist(playlistID) { $0.shuffle = value } }
                    )) {
                        Label("Zufällige Wiedergabe", systemImage: "shuffle")
                    }
                } footer: {
                    Text(playlist.shuffle
                         ? "Die Titel kommen in zufälliger Folge. Die Reihenfolge unten gilt, sobald du Zufall ausschaltest."
                         : "Die Titel laufen genau in der Reihenfolge unten.")
                }

                Section {
                    ForEach(Array(playlist.tracks.enumerated()), id: \.element.id) { index, track in
                        HStack(spacing: 12) {
                            Text("\(index + 1)")
                                .font(.system(.footnote, design: .rounded, weight: .bold))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                                .frame(width: 26, alignment: .trailing)
                            ArtworkView(image: store.artwork(for: track),
                                        color: Color(hex: playlist.colorHex), cornerRadius: 6)
                                .frame(width: 36, height: 36)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(track.displayTitle)
                                    .lineLimit(1)
                                if !track.artist.isEmpty {
                                    Text(track.artist)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                            }
                            Spacer(minLength: 0)
                            if engine.currentTrackID == track.id {
                                Image(systemName: "speaker.wave.2.fill")
                                    .foregroundStyle(Color(hex: playlist.colorHex))
                            }
                        }
                    }
                    .onMove { store.moveTracks(in: playlistID, fromOffsets: $0, toOffset: $1) }
                } header: {
                    Text("Reihenfolge – am Griff rechts ziehen")
                }

                Section {
                    Button {
                        store.updatePlaylist(playlistID) { $0.tracks.shuffle() }
                        Haptics.success()
                    } label: {
                        Label("Einmal neu durchmischen (als feste Folge)", systemImage: "dice")
                    }
                    Button {
                        store.updatePlaylist(playlistID) { list in
                            list.tracks.sort { $0.displayTitle.localizedStandardCompare($1.displayTitle) == .orderedAscending }
                        }
                    } label: {
                        Label("Nach Titel sortieren", systemImage: "textformat")
                    }
                    Button {
                        store.sortTracksByName(in: playlistID)
                    } label: {
                        Label("Nach Dateinamen sortieren", systemImage: "doc.text")
                    }
                    Button {
                        store.updatePlaylist(playlistID) { $0.tracks.reverse() }
                    } label: {
                        Label("Umkehren", systemImage: "arrow.up.arrow.down")
                    }
                } header: {
                    Text("Schnell ordnen")
                }
            }
            // Ziehgriffe sofort sichtbar, ohne erst „Bearbeiten“ zu tippen.
            .environment(\.editMode, .constant(.active))
            .navigationTitle(playlist.name.isEmpty ? "Reihenfolge" : playlist.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") { dismiss() }
                }
            }
        }
        .statusToast(store)
    }
}
