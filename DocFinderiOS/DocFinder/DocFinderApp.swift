import SwiftUI

@main
struct DocFinderApp: App {
    @State private var zentrale: Zentrale
    @State private var suche: Suchmodell
    @Environment(\.scenePhase) private var phase
    #if os(macOS)
    @NSApplicationDelegateAdaptor(MacDelegat.self) private var delegat
    @AppStorage("menueleiste") private var menueleiste = true
    #endif

    init() {
        let z = Zentrale()
        _zentrale = State(initialValue: z)
        _suche = State(initialValue: Suchmodell(z))
    }

    var body: some Scene {
        #if os(macOS)
        Window("DocFinder", id: "haupt") { haupt.frame(minWidth: 860, minHeight: 520) }
            .defaultSize(width: 1240, height: 800)
            .commands {
                CommandGroup(after: .newItem) {
                    Button("Alle Quellen aktualisieren") { zentrale.alleIndizieren() }.keyboardShortcut("r")
                }
            }
        Settings { EinstellungenView().environment(zentrale).environment(suche).frame(width: 560, height: 640) }
        MenuBarExtra("DocFinder", systemImage: zentrale.laufend == nil ? "doc.text.magnifyingglass" : "arrow.triangle.2.circlepath",
                     isInserted: $menueleiste) { Menueleiste().environment(zentrale) }
        #else
        WindowGroup { haupt }
        #endif
    }

    private var haupt: some View {
        HauptView()
            .environment(zentrale)
            .environment(suche)
            .task { await zentrale.start() }
            .onChange(of: phase) { _, neu in if neu == .active { zentrale.aktivGeworden() } }
            .onChange(of: zentrale.indexfassung) { suche.suchen(sofort: true) }
    }
}

#if os(macOS)
import AppKit

final class MacDelegat: NSObject, NSApplicationDelegate {
    /// Fenster zu heißt nicht Schluss: Die App indiziert im Hintergrund
    /// weiter — solange sie über die Menüleiste erreichbar bleibt.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        !(UserDefaults.standard.object(forKey: "menueleiste") as? Bool ?? true)
    }
}

struct Menueleiste: View {
    @Environment(Zentrale.self) private var zentrale
    @Environment(\.openWindow) private var fenster

    var body: some View {
        if let id = zentrale.laufend, let q = zentrale.quelle(id) {
            let f = zentrale.fortschritt[id]
            Text("\(q.name): \(f?.erledigt ?? 0) von \(f?.gesamt ?? 0)")
            Button("Indizierung anhalten") { zentrale.allesAnhalten() }
        } else {
            Text("Alles aktuell")
            Button("Jetzt aktualisieren") { zentrale.alleIndizieren() }
        }
        Divider()
        Button("DocFinder öffnen") { fenster(id: "haupt"); NSApp.activate() }
        Button("Beenden") { NSApp.terminate(nil) }
    }
}
#endif
