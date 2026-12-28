import SwiftUI

struct Strukturwahl: View {
    @Binding var struktur: Struktur
    var body: some View {
        Picker("Unterordner", selection: $struktur) {
            Text("Jahr und Monat").tag(Struktur.jahrMonat)
            Text("Jahr").tag(Struktur.jahr)
            Text("Keine").tag(Struktur.flach)
        }
    }
}

/// Aus welcher Zeit gesichert wird. Alte Bilder nur auf ausdrücklichen Wunsch.
struct Zeitraumwahl: View {
    @Binding var ab: Date?
    @Binding var bis: Date?

    var body: some View {
        Section {
            Toggle("Erst ab einem Datum", isOn: schalter($ab, vorgabe: Calendar.current.startOfDay(for: .now)))
            if let ab {
                DatePicker("Aufgenommen ab", selection: Binding(get: { ab }, set: { self.ab = Calendar.current.startOfDay(for: $0) }),
                           displayedComponents: .date)
            }
            Toggle("Nur bis zu einem Datum", isOn: schalter($bis, vorgabe: .now))
            if let bis {
                DatePicker("Aufgenommen bis", selection: Binding(get: { bis }, set: { self.bis = $0 }),
                           in: (ab ?? .distantPast)..., displayedComponents: .date)
            }
        } header: { Text("Welcher Zeitraum?") } footer: {
            if ab == nil {
                Label("Ohne Startdatum wird die ganze Mediathek gesichert, auch sehr alte Bilder.", systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange)
            } else {
                Text("Es zählt das Aufnahmedatum. Ältere Bilder werden nicht angerührt.")
            }
        }
    }

    private func schalter(_ datum: Binding<Date?>, vorgabe: Date) -> Binding<Bool> {
        Binding(get: { datum.wrappedValue != nil }, set: { datum.wrappedValue = $0 ? vorgabe : nil })
    }
}

/// Ordner, in denen nach schon vorhandenen Bildern gesucht wird.
struct Vergleichsordner: View {
    @Binding var ordner: [String]
    @State private var wahl = false

    var body: some View {
        Section {
            ForEach(ordner, id: \.self) { pfad in
                HStack {
                    Label(pfad, systemImage: "folder")
                    Spacer()
                    Button("Entfernen", systemImage: "minus.circle") { ordner.removeAll { $0 == pfad } }
                        .labelStyle(.iconOnly).buttonStyle(.borderless).foregroundStyle(.red)
                }
            }
            Button("Ordner hinzufügen", systemImage: "plus") { wahl = true }
        } header: { Text("Schon vorhandene Bilder suchen in") } footer: {
            Text("Was hier oder in einem Unterordner liegt, wird nicht noch einmal übertragen, auch wenn eine andere App es gesichert hat.")
        }
        .sheet(isPresented: $wahl) {
            OrdnerwahlView { neu in if !ordner.contains(neu) { ordner.append(neu) } }
        }
    }
}

/// Blättert durch die Ordner der DiskStation.
struct OrdnerwahlView: View {
    @Environment(\.dismiss) private var schliessen
    var gewaehlt: (String) -> Void

    var body: some View {
        NavigationStack {
            Ordnerebene(pfad: nil) { gewaehlt($0); schliessen() }
                .navigationDestination(for: Eintrag.self) { e in
                    Ordnerebene(pfad: e.pfad) { gewaehlt($0); schliessen() }
                }
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { schliessen() } } }
        }
    }
}

private struct Ordnerebene: View {
    var pfad: String?
    var waehlen: (String) -> Void
    @State private var ordner: [Eintrag]?
    @State private var fehler: String?
    @State private var neuFragen = false
    @State private var neuerName = ""

    var body: some View {
        List {
            if let fehler { Label(fehler, systemImage: "exclamationmark.triangle").foregroundStyle(.red) }
            ForEach(ordner ?? []) { e in
                NavigationLink(value: e) { Label(e.name, systemImage: "folder") }
            }
        }
        .overlay {
            if ordner == nil, fehler == nil { ProgressView() }
            if ordner?.isEmpty == true { ContentUnavailableView("Keine Unterordner", systemImage: "folder") }
        }
        .navigationTitle(pfad.map { ($0 as NSString).lastPathComponent } ?? "DiskStation")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let pfad {
                ToolbarItem(placement: .primaryAction) { Button("Neuer Ordner", systemImage: "folder.badge.plus") { neuFragen = true } }
                ToolbarItem(placement: .bottomBar) {
                    Button("Diesen Ordner nehmen") { waehlen(pfad) }.buttonStyle(.borderedProminent)
                }
            }
        }
        .alert("Neuer Ordner", isPresented: $neuFragen) {
            TextField("Name", text: $neuerName)
            Button("Anlegen") { Task { await anlegen() } }
            Button("Abbrechen", role: .cancel) {}
        }
        .task { await laden() }
    }

    private func laden() async {
        do {
            let fund = try await pfad == nil ? DiskStation.geteilt.freigaben() : DiskStation.geteilt.inhalt(pfad!, nurOrdner: true)
            ordner = fund.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            fehler = nil
        } catch is CancellationError {} catch { fehler = fehlertext(error) }
    }

    private func anlegen() async {
        guard let pfad, !neuerName.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        do {
            try await DiskStation.geteilt.ordnerAnlegen(pfad + "/" + Ziel.sauber(neuerName))
            neuerName = ""
            await laden()
        } catch { fehler = fehlertext(error) }
    }
}
