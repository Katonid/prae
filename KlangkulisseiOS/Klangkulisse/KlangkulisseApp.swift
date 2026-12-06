import SwiftUI

@main
struct KlangkulisseApp: App {
    @StateObject private var store: LibraryStore
    @StateObject private var engine: AudioEngine
    @StateObject private var folder: FolderSync
    @Environment(\.scenePhase) private var scenePhase

    init() {
        let store = LibraryStore()
        let engine = AudioEngine()
        let folder = FolderSync()
        engine.store = store
        folder.store = store
        store.onTracksRemoved = { [weak engine] ids in
            engine?.tracksRemoved(ids)
        }
        store.onAdoptedRemote = { [weak engine] in
            engine?.discardIdleEffects()
        }
        store.onUserSave = { [weak folder] in
            folder?.pushSoon()
        }
        store.sourcePathResolver = { [weak folder] url in
            folder?.relativePath(of: url)
        }
        store.folderConnected = { [weak folder] in
            folder?.isConnected ?? false
        }
        store.onLevelsChanged = { [weak engine] in
            engine?.applyLevels()
        }
        store.isPlaybackActive = { [weak engine] in
            engine?.isPlayingAnything ?? false
        }
        store.filesInUse = { [weak engine] in
            engine?.filesInUse ?? []
        }
        _store = StateObject(wrappedValue: store)
        _engine = StateObject(wrappedValue: engine)
        _folder = StateObject(wrappedValue: folder)
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .environmentObject(engine)
                .environmentObject(folder)
                .onAppear {
                    folder.start()
                    store.measureLevelsIfNeeded()
                }
                .onChange(of: scenePhase) {
                    switch scenePhase {
                    case .active:
                        engine.setUIVisible(true)
                        folder.appBecameActive()
                    case .background:
                        engine.setUIVisible(false)
                        PlaybackLog.shared.save()
                        folder.appWentToBackground()
                    default:          break
                    }
                }
        }
    }
}
