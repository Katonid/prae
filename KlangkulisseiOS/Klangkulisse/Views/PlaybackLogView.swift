import SwiftUI

/// Zeigt das Wiedergabe-Protokoll (1.0.15) – neueste Einträge oben.
struct PlaybackLogView: View {
    @State private var entries: [PlaybackLog.Entry] = []
    @State private var confirmClear = false

    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "dd.MM. HH:mm:ss"
        return f
    }()

    var body: some View {
        List {
            Section {
                if entries.isEmpty {
                    Text("Noch keine Einträge.").foregroundStyle(.secondary)
                }
                ForEach(entries.reversed()) { entry in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(Self.formatter.string(from: entry.date))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                        Text(entry.text)
                            .font(.callout)
                            .textSelection(.enabled)
                    }
                }
            } footer: {
                Text("Treten Störgeräusche auf: Uhrzeit merken, hier nachsehen und das Protokoll über „Teilen“ weitergeben.")
            }
        }
        .navigationTitle("Wiedergabe-Protokoll")
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                ShareLink(item: PlaybackLog.shared.text) {
                    Image(systemName: "square.and.arrow.up")
                }
                Button(role: .destructive) {
                    confirmClear = true
                } label: {
                    Image(systemName: "trash")
                }
            }
        }
        .confirmationDialog("Protokoll leeren?", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Leeren", role: .destructive) {
                PlaybackLog.shared.clear()
                entries = []
            }
        }
        .onAppear { entries = PlaybackLog.shared.all }
        .refreshable { entries = PlaybackLog.shared.all }
    }
}
