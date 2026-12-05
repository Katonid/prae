import SwiftUI

/// Die beiden Oberflächen der App.
enum AppMode: String, CaseIterable, Identifiable {
    case music
    case sounds

    var id: String { rawValue }

    var title: String {
        switch self {
        case .music:  return "Musik"
        case .sounds: return "Geräusche"
        }
    }

    var symbol: String {
        switch self {
        case .music:  return "music.note.list"
        case .sounds: return "square.grid.2x2.fill"
        }
    }
}

struct ContentView: View {
    @EnvironmentObject var store: LibraryStore
    @EnvironmentObject var engine: AudioEngine
    @EnvironmentObject var folder: FolderSync

    @AppStorage("ansicht") private var mode: AppMode = .music
    @State private var showSettings = false

    var body: some View {
        GeometryReader { geo in
            let wide = geo.size.width > 650
            VStack(spacing: 0) {
                header
                switch mode {
                case .music:
                    MusicView(wide: wide)
                case .sounds:
                    SoundboardView(wide: wide) {
                        withAnimation(.spring(duration: 0.3)) { mode = .music }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { StageBackground(accent: accent).allowsHitTesting(false) }
            .overlay(alignment: .top) { importBanner }
            .overlay(alignment: .bottom) { toast }
        }
        .background(alignment: .topLeading) {
            // Bei AirPlay: Lautstärketasten abfangen (siehe AudioEngine.masterVolume).
            if engine.outputIsAirPlay {
                HiddenSystemVolume()
                    .frame(width: 40, height: 20)
                    .opacity(0.02)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showSettings) {
            SettingsView()
                .environmentObject(store)
                .environmentObject(engine)
                .environmentObject(folder)
        }
    }

    private var accent: Color {
        switch mode {
        case .music:  return Color(hex: store.selectedPlaylist?.colorHex ?? "#9b5de5")
        case .sounds: return Color(hex: store.activeBoard?.colorHex ?? "#e63946")
        }
    }

    // MARK: - Kopfbereich

    private var header: some View {
        HStack(spacing: 12) {
            Picker("Ansicht", selection: Binding(
                get: { mode },
                set: { value in
                    Haptics.tap()
                    store.editMode = false
                    withAnimation(.spring(duration: 0.3)) { mode = value }
                }
            )) {
                ForEach(AppMode.allCases) { item in
                    Label(item.title, systemImage: item.symbol).tag(item)
                }
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: 360)

            Spacer(minLength: 0)

            Button {
                showSettings = true
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.title3)
                    .foregroundStyle(.white.opacity(0.85))
                    .padding(8)
                    .background(.white.opacity(0.08), in: Circle())
            }
            .accessibilityLabel("Einstellungen")
        }
        .padding(.horizontal)
        .padding(.top, 6)
        .padding(.bottom, 4)
    }

    // MARK: - Hinweise

    @ViewBuilder
    private var importBanner: some View {
        if let progress = store.progress {
            HStack(spacing: 10) {
                ProgressView()
                    .tint(.white)
                if progress.total > 0 {
                    Text("\(progress.title) \(progress.done) / \(progress.total)")
                        .monospacedDigit()
                } else {
                    Text(progress.title)
                }
            }
            .font(.system(.footnote, design: .rounded, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(.black.opacity(0.85), in: Capsule())
            .padding(.top, 54)
            .transition(.move(edge: .top).combined(with: .opacity))
        }
    }

    @ViewBuilder
    private var toast: some View {
        if let message = store.statusMessage {
            Text(message)
                .font(.system(.footnote, design: .rounded, weight: .medium))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(.black.opacity(0.85), in: Capsule())
                .padding(.horizontal, 24)
                .padding(.bottom, 90)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .animation(.spring(duration: 0.3), value: store.statusMessage)
        }
    }
}

extension UUID: @retroactive Identifiable {
    public var id: UUID { self }
}
