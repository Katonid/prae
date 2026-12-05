import AVKit
import SwiftUI
import MediaPlayer
import UniformTypeIdentifiers

// MARK: - Titelbild

/// Titelbild eines Titels; ohne eingebettetes Bild ein Farbverlauf mit Note.
struct ArtworkView: View {
    let image: UIImage?
    var color: Color = Color(hex: "#9b5de5")
    var cornerRadius: CGFloat = 16

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            ZStack {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                } else {
                    LinearGradient(
                        colors: [color.opacity(0.95), color.opacity(0.45), Color(hex: "#191537")],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    Image(systemName: "music.note")
                        .font(.system(size: side * 0.38, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.85))
                        .shadow(color: .black.opacity(0.3), radius: side * 0.04, y: side * 0.02)
                }
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(.white.opacity(0.12), lineWidth: 1)
        )
    }
}

// MARK: - AirPlay

/// Der AirPlay-Knopf des Systems. Öffnet dieselbe Geräteliste wie das
/// Kontrollzentrum (HomePod, Apple TV, Bluetooth …). Eine App darf das
/// Ziel nicht selbst wählen – nur diese Liste anbieten.
struct AirPlayButton: UIViewRepresentable {
    var tint: UIColor = UIColor.white.withAlphaComponent(0.85)
    var activeTint: UIColor = UIColor(red: 0.969, green: 0.702, blue: 0.169, alpha: 1)

    func makeUIView(context: Context) -> AVRoutePickerView {
        let view = AVRoutePickerView()
        view.prioritizesVideoDevices = false
        view.backgroundColor = .clear
        view.tintColor = tint
        view.activeTintColor = activeTint
        return view
    }

    func updateUIView(_ view: AVRoutePickerView, context: Context) {
        view.tintColor = tint
        view.activeTintColor = activeTint
    }
}

// MARK: - Statusmeldung in Fenstern

/// Zeigt die Statusmeldungen auch in Fenstern (Sheets) an – der Hinweis der
/// Hauptansicht läge sonst unsichtbar dahinter.
struct StatusToast: ViewModifier {
    @ObservedObject var store: LibraryStore

    func body(content: Content) -> some View {
        content.overlay(alignment: .bottom) {
            VStack(spacing: 8) {
                if let progress = store.progress {
                    HStack(spacing: 10) {
                        ProgressView().tint(.white)
                        Text(progress.total > 0
                             ? "\(progress.title) \(progress.done) / \(progress.total)"
                             : progress.title)
                            .monospacedDigit()
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(.black.opacity(0.85), in: Capsule())
                }
                if let message = store.statusMessage {
                    Text(message)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(.black.opacity(0.85), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
            }
            .font(.system(.footnote, design: .rounded, weight: .medium))
            .foregroundStyle(.white)
            .padding(.horizontal, 24)
            .padding(.bottom, 16)
            .animation(.spring(duration: 0.3), value: store.statusMessage)
        }
    }
}

extension View {
    func statusToast(_ store: LibraryStore) -> some View {
        modifier(StatusToast(store: store))
    }
}

// MARK: - Farbwahl

/// 16 Farbvorschläge plus freier Farbmischer (wie in der Soundboard-App).
struct ColorSwatchPicker: View {
    let selectedHex: String
    var customTitle: String = "Eigene Farbe"
    let onSelect: (String) -> Void

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 8), spacing: 10) {
            ForEach(Defaults.swatchColors, id: \.self) { hex in
                let selected = selectedHex.lowercased() == hex.lowercased()
                Circle()
                    .fill(Color(hex: hex))
                    .frame(width: 30, height: 30)
                    .overlay {
                        if selected {
                            Circle().strokeBorder(.white, lineWidth: 2.5)
                            Image(systemName: "checkmark")
                                .font(.caption2.bold())
                                .foregroundStyle(.white)
                        }
                    }
                    .onTapGesture {
                        Haptics.tap()
                        onSelect(hex)
                    }
            }
        }
        .padding(.vertical, 4)

        ColorPicker(customTitle, selection: Binding(
            get: { Color(hex: selectedHex) },
            set: { onSelect($0.toHex()) }
        ), supportsOpacity: false)
    }
}

// MARK: - Emoji-Feld

/// Eingabefeld für genau ein Emoji als Symbol.
struct EmojiField: View {
    let placeholder: String
    let value: String?
    let onPick: (String?) -> Void

    var body: some View {
        HStack {
            Text("Symbol")
            Spacer()
            TextField(placeholder, text: Binding(
                get: { value ?? "" },
                set: { text in
                    // Nur das zuletzt eingegebene Zeichen behalten (ein Emoji).
                    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                    onPick(trimmed.isEmpty ? nil : String(trimmed.suffix(1)))
                }
            ))
            .multilineTextAlignment(.trailing)
            .frame(width: 80)
            .font(.title2)
        }
    }
}

// MARK: - Musik laden

/// Zwei Knöpfe zum Laden von Musik: ganzer Ordner (z. B. aus iCloud Drive)
/// oder einzelne Dateien. Ein einziger `fileImporter` mit wechselndem
/// Dateityp – zwei davon an einer Ansicht vertragen sich in SwiftUI nicht.
struct MusicImportButtons: View {
    let playlistID: UUID
    @EnvironmentObject var store: LibraryStore

    private enum Kind { case folder, files }
    @State private var kind: Kind = .folder
    @State private var showImporter = false

    var body: some View {
        // Ist ein gemeinsamer Ordner verbunden, zuerst der: nur so kennen
        // die anderen Geräte die Titel.
        FolderPickButton(mode: .music(playlistID: playlistID))

        // Der Importer hängt nur am ersten Knopf: Ein Modifier an einer
        // Group gälte für jedes Kind einzeln – dann wären es wieder zwei.
        Button {
            kind = .folder
            showImporter = true
        } label: {
            Label("Ordner wählen (z. B. aus iCloud Drive) …", systemImage: "folder.badge.plus")
        }
        .disabled(store.isImporting)
        .fileImporter(
            isPresented: $showImporter,
            allowedContentTypes: kind == .folder ? [.folder] : [.audio],
            allowsMultipleSelection: true
        ) { result in
            if case .success(let urls) = result, !urls.isEmpty {
                store.importMusic(from: urls, into: playlistID)
            }
        }

        Button {
            kind = .files
            showImporter = true
        } label: {
            Label("Einzelne Musikdateien wählen …", systemImage: "music.note.list")
        }
        .disabled(store.isImporting)
    }
}

/// Unsichtbarer Systemlautstärke-Regler (1.0.9). Er hält die Systemanzeige
/// beim Tastendruck fern und erlaubt `SystemVolume.set`, die
/// Systemlautstärke zurückzusetzen, damit die Tasten weiter ankommen.
struct HiddenSystemVolume: UIViewRepresentable {
    func makeUIView(context: Context) -> MPVolumeView {
        let view = MPVolumeView(frame: CGRect(x: 0, y: 0, width: 40, height: 20))
        register(view)
        return view
    }

    func updateUIView(_ uiView: MPVolumeView, context: Context) {
        register(uiView)
    }

    private func register(_ view: MPVolumeView) {
        DispatchQueue.main.async {
            if let slider = view.subviews.compactMap({ $0 as? UISlider }).first {
                SystemVolume.shared.slider = slider
                // Am Anschlag käme ein Tastendruck in diese Richtung nicht an.
                let current = AVAudioSession.sharedInstance().outputVolume
                if current < 0.2 || current > 0.8 { SystemVolume.shared.set(0.5) }
            }
        }
    }
}

@MainActor
final class SystemVolume {
    static let shared = SystemVolume()
    weak var slider: UISlider?
    /// Bis dahin sind Änderungen der Systemlautstärke eigene, keine Tasten.
    private(set) var ignoreUntil = Date.distantPast

    func set(_ value: Float) {
        guard let slider else { return }
        ignoreUntil = Date().addingTimeInterval(0.6)
        slider.setValue(value, animated: false)
        slider.sendActions(for: .valueChanged)
    }
}

/// Gesamtlautstärke (Musik + Geräusche) – bei AirPlay sichtbar, die
/// Lautstärketasten bewegen diesen Regler.
struct AirPlayVolumeRow: View {
    @EnvironmentObject var engine: AudioEngine

    var body: some View {
        if engine.outputIsAirPlay {
            HStack(spacing: 8) {
                Image(systemName: "hifispeaker.fill")
                    .font(.caption)
                    .foregroundStyle(Color(hex: "#f7b32b"))
                Slider(value: $engine.masterVolume, in: 0...1)
                    .tint(Color(hex: "#f7b32b"))
                Text("Gesamt \(Int((engine.masterVolume * 100).rounded())) %")
                    .font(.caption2.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.7))
                    .frame(width: 78, alignment: .trailing)
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Gesamtlautstärke, auch mit den Lautstärketasten")
        }
    }
}
