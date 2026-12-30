import Photos
import SwiftUI

@main
struct WeisstDuNochApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup {
            WurzelView().preferredColorScheme(.dark).tint(.glasblau)
        }
    }
}

struct WurzelView: View {
    @State private var rolle = Einstellungen.rolle
    @State private var empfang = Empfang()
    @State private var einladung = Einladung.shared
    @Environment(\.scenePhase) private var phase

    var body: some View {
        Group {
            switch rolle {
            case .verteilen: VerteilerView()
            case .empfangen: Aufnahmeschutz { TagView().environment(empfang) }
            case nil: StartView(laeuft: einladung.laeuft) { Einstellungen.rolle = .verteilen; rolle = .verteilen }
            }
        }
        .task {
            #if DEBUG
            await Probe.einrichten()
            #endif
            rolle = Einstellungen.rolle
            // Neu installiert, aber die Einladung ist längst angenommen?
            if rolle == nil, (try? await CKWolke.bereiche(geteilt: true).isEmpty) == false {
                Einstellungen.rolle = .empfangen
                rolle = .empfangen
            }
            los()
        }
        .onChange(of: phase) { _, neu in if neu == .active { los() } }
        .onChange(of: einladung.angenommen) { rolle = .empfangen; los() }
        .onChange(of: rolle) { los() }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in los() }
        .alert("Einladung", isPresented: Binding(get: { einladung.fehler != nil }, set: { if !$0 { einladung.fehler = nil } })) {
            Button("OK") {}
        } message: { Text(einladung.fehler ?? "") }
    }

    private func los() {
        switch rolle {
        case .verteilen:
            Verteiler.shared.starte()
            Verteiler.shared.laufeBald()
        case .empfangen: empfang.aktualisiere()
        case nil: break
        }
    }
}

#if DEBUG
/// Zum Ausprobieren im Simulator, der keine iCloud hat: `-probe` stellt auf die Ordnerwolke um
/// und legt aus allen Fotos ein Album samt Empfänger an, `-rolle empfangen` wählt die Seite.
enum Probe {
    static func einrichten() async {
        #if targetEnvironment(simulator)
        let a = CommandLine.arguments
        guard a.contains("-probe") else { return }
        Einstellungen.ablage.set(true, forKey: "probe")
        if let i = a.firstIndex(of: "-rolle"), i + 1 < a.count { Einstellungen.rolle = Rolle(rawValue: a[i + 1]) }
        guard Einstellungen.rolle == .verteilen,
              await PHPhotoLibrary.requestAuthorization(for: .readWrite) == .authorized,
              (try? await Ordnerwolke.probe.hole([Namen.person]).isEmpty) == true else { return }
        let titel = "Für Alex \(UUID().uuidString.prefix(4))"   // eindeutig, auch nach Neuinstallation
        try? await PHPhotoLibrary.shared().performChanges {
            let alle = PHAsset.fetchAssets(with: nil)
            PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: titel).addAssets(alle)
            #if compiler(>=6.4)
            if #available(iOS 27, *) {
                alle.enumerateObjects { f, i, _ in
                    if i % 3 == 0 { PHAssetChangeRequest(for: f).caption = "Weißt du noch, wie kalt das Wasser war?" }
                }
            }
            #endif
        }
        let p = Person(name: "Alex", albumTitel: titel)
        try? await Ordnerwolke.probe.speichere(Namen.person, daten: JSONEncoder().encode(p), bild: nil, film: nil)
        #endif
    }
}
#endif
