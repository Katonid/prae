import SwiftUI
import UniformTypeIdentifiers

/// Die Geräusche-Oberfläche – wie in der Soundboard-App: Boards mit je 16
/// frei belegbaren Feldern. Unten die Musik-Leiste, damit man die laufende
/// Playliste im Blick behält.
struct SoundboardView: View {
    @EnvironmentObject var store: LibraryStore
    @EnvironmentObject var engine: AudioEngine
    @EnvironmentObject var folder: FolderSync
    let wide: Bool
    let onOpenMusic: () -> Void

    @State private var editingPadID: UUID?
    @State private var draggedPadID: UUID?

    var body: some View {
        VStack(spacing: 0) {
            boardChips
            padGrid(columns: wide ? 4 : 2)
            VStack(spacing: 8) {
                MiniPlayerBar(onOpen: onOpenMusic)
                bottomBar
            }
            .padding(.horizontal)
            .padding(.bottom, 8)
        }
        .sheet(item: $editingPadID) { padID in
            PadEditorView(padID: padID)
                .environmentObject(store)
                .environmentObject(engine)
                .environmentObject(folder)
        }
    }

    // MARK: - Board-Auswahl

    @ViewBuilder
    private var boardChips: some View {
        let visible = store.visibleBoards
        if visible.count > 1 || store.editMode {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(visible) { board in
                        let active = board.id == store.activeBoard?.id
                        let boardColor = Color(hex: board.colorHex)
                        Button {
                            Haptics.tap()
                            store.selectBoard(board.id)
                        } label: {
                            HStack(spacing: 6) {
                                Text(board.displayIcon)
                                    .font(.footnote)
                                Text(board.name)
                                    .font(.system(.footnote, design: .rounded, weight: active ? .bold : .medium))
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(boardColor.opacity(active ? 0.45 : 0.16), in: Capsule())
                            .overlay(
                                Capsule().strokeBorder(boardColor.opacity(active ? 0.95 : 0.4),
                                                       lineWidth: active ? 1.5 : 1)
                            )
                            .foregroundStyle(.white)
                        }
                    }

                    if store.editMode {
                        Button {
                            Haptics.tap()
                            store.addBoard()
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "plus")
                                Text("Board")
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
                    }
                }
                .padding(.horizontal)
                .padding(.vertical, 8)
            }
        } else {
            HStack(spacing: 8) {
                Text(store.activeBoard?.displayIcon ?? "🔍")
                Text(store.activeBoard?.name ?? "Geräusche")
                    .font(.system(.headline, design: .rounded, weight: .bold))
                    .foregroundStyle(.white)
                Spacer()
            }
            .padding(.horizontal)
            .padding(.vertical, 10)
        }
    }

    // MARK: - Raster

    private func padGrid(columns: Int) -> some View {
        // Ausgeblendete Felder hinterlassen im Abspielmodus eine Lücke,
        // statt die übrigen Kacheln aufrücken zu lassen.
        let board = store.activeBoard
        let pads = board?.pads ?? []
        let spacing: CGFloat = 12
        let grid = Array(repeating: GridItem(.flexible(), spacing: spacing), count: columns)

        return Group {
            if columns >= 4 {
                // iPad: das ganze Raster passt ohne Scrollen auf den Schirm.
                GeometryReader { geo in
                    let rows = max(1, (pads.count + columns - 1) / columns)
                    let cellHeight = max(44, (geo.size.height - spacing * CGFloat(rows - 1) - 12) / CGFloat(rows))
                    LazyVGrid(columns: grid, spacing: spacing) {
                        ForEach(pads) { pad in
                            padCell(pad, boardID: board?.id)
                                .frame(height: cellHeight)
                        }
                    }
                    .padding(.horizontal)
                }
            } else {
                ScrollView {
                    LazyVGrid(columns: grid, spacing: spacing) {
                        ForEach(pads) { pad in
                            padCell(pad, boardID: board?.id)
                                .aspectRatio(1.15, contentMode: .fit)
                        }
                    }
                    .padding(.horizontal)
                    .padding(.bottom, 12)
                }
            }
        }
        // Fängt Ablegen außerhalb der Felder ab, damit kein Feld abgedunkelt hängen bleibt.
        .onDrop(of: [.text], isTargeted: nil) { _ in
            draggedPadID = nil
            return true
        }
    }

    @ViewBuilder
    private func padCell(_ pad: SoundPad, boardID: UUID?) -> some View {
        if !store.editMode && pad.hidden {
            Color.clear
        } else {
            let tile = PadView(pad: pad, isEditing: store.editMode, engine: engine,
                               afterPlaylistName: store.playlist(pad.afterPlaylistID)?.name) {
                editingPadID = pad.id
            }
            if store.editMode {
                tile
                    .opacity(draggedPadID == pad.id ? 0.35 : 1)
                    .onDrag {
                        draggedPadID = pad.id
                        return NSItemProvider(object: pad.id.uuidString as NSString)
                    }
                    .onDrop(of: [.text], delegate: PadDropDelegate(
                        targetPadID: pad.id,
                        boardID: boardID,
                        draggedPadID: $draggedPadID,
                        store: store
                    ))
            } else {
                tile
            }
        }
    }

    // MARK: - Fußleiste

    private var bottomBar: some View {
        HStack(spacing: 8) {
            Button {
                Haptics.heavy()
                engine.stopAllEffects()
                store.showStatus("Alle Geräusche gestoppt.")
            } label: {
                Label("Geräusche stoppen", systemImage: "stop.fill")
                    .font(.system(.subheadline, design: .rounded, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .foregroundStyle(.white)
            }

            Button {
                Haptics.tap()
                draggedPadID = nil
                withAnimation(.spring(duration: 0.3)) {
                    store.editMode.toggle()
                }
                if store.editMode {
                    store.showStatus("Feld antippen zum Bearbeiten, gedrückt halten zum Verschieben.")
                }
            } label: {
                Label(store.editMode ? "Fertig" : "Bearbeiten",
                      systemImage: store.editMode ? "checkmark" : "pencil")
                    .font(.system(.subheadline, design: .rounded, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(
                        store.editMode ? AnyShapeStyle(Color(hex: "#f7b32b").opacity(0.9)) : AnyShapeStyle(.white.opacity(0.06)),
                        in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                    )
                    .foregroundStyle(store.editMode ? .black : .white)
            }
        }
        .padding(6)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(.white.opacity(0.08), lineWidth: 1)
        )
    }
}

/// Sortieren per Drag & Drop im Bearbeiten-Modus.
private struct PadDropDelegate: DropDelegate {
    let targetPadID: UUID
    let boardID: UUID?
    @Binding var draggedPadID: UUID?
    let store: LibraryStore

    func dropEntered(info: DropInfo) {
        guard let dragged = draggedPadID, dragged != targetPadID, let boardID else { return }
        store.movePad(inBoard: boardID, from: dragged, to: targetPadID)
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        draggedPadID = nil
        return true
    }
}
