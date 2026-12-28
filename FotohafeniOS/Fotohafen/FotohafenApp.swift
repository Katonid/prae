import SwiftUI

@main
struct FotohafenApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var ablage = Einstellungsablage.geteilt
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            Group {
                if ablage.werte.eingerichtet { HauptView() } else { EinrichtungView() }
            }
            .environmentObject(ablage)
            .environmentObject(Anzeige.geteilt)
        }
        .onChange(of: phase) { _, neu in
            guard neu == .active, ablage.werte.eingerichtet else { return }
            Task {
                if ablage.werte.automatisch { await Sicherung.geteilt.starten() }
                await Sicherung.geteilt.zaehlen()
            }
        }
    }
}

struct HauptView: View {
    @SceneStorage("reiter") private var reiter = "sicherung"
    var body: some View {
        TabView(selection: $reiter) {
            Tab("Sicherung", systemImage: "arrow.up.circle", value: "sicherung") { SicherungView() }
            Tab("DiskStation", systemImage: "externaldrive.connected.to.line.below", value: "station") { StationView() }
            Tab("Einstellungen", systemImage: "gearshape", value: "einstellungen") { EinstellungenView() }
        }
    }
}
