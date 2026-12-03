import SwiftUI

@main
struct KlangkulisseApp: App {
    @StateObject private var store: LibraryStore
    @StateObject private var engine: AudioEngine

    init() {
        let store = LibraryStore()
        let engine = AudioEngine()
        engine.store = store
        store.onTracksRemoved = { [weak engine] ids in
            engine?.tracksRemoved(ids)
        }
        _store = StateObject(wrappedValue: store)
        _engine = StateObject(wrappedValue: engine)
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .environmentObject(engine)
                .onAppear {
                    // Bildschirm während des Abends wach halten.
                    UIApplication.shared.isIdleTimerDisabled = true
                }
        }
    }
}
