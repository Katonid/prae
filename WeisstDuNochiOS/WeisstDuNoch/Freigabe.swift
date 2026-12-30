import CloudKit
import SwiftUI
import UIKit

/// Einladung über Apples Teilen-Blatt. Lehren aus Tafelbild: Die Freigabe steht, bevor das
/// Blatt aufgeht, weitergereicht wird das vom Server zurückgemeldete Objekt, und UIKit
/// zeigt das Blatt selbst (in einem SwiftUI-`.sheet` bleibt es schwarz).
@MainActor
final class Freigabe: NSObject, UICloudSharingControllerDelegate {
    static let shared = Freigabe()
    private var titel = ""

    func oeffne(_ wolke: CKWolke, name: String) async {
        // Hochladen und Einladen kämen sich im selben Bereich in die Quere, auch solange das Blatt offen ist.
        Verteiler.shared.pausiert = true
        defer { Verteiler.shared.pausiert = false }
        do {
            let share = try await vorbereiten(wolke, name: name)
            guard share.url != nil else {
                Verteiler.shared.meldung = "iCloud hat keinen Einladungslink geliefert. Bitte gleich noch einmal versuchen."
                return
            }
            guard var halter = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first?.rootViewController else { return }
            while let oben = halter.presentedViewController { halter = oben }
            titel = "Weißt du noch, \(name)?"
            let blatt = UICloudSharingController(share: share, container: CKWolke.container)
            // Nur namentlich Eingeladene, nur lesend.
            blatt.availablePermissions = [.allowPrivate, .allowReadOnly]
            blatt.delegate = self
            if let p = blatt.popoverPresentationController {
                p.sourceView = halter.view
                p.sourceRect = CGRect(x: halter.view.bounds.midX, y: halter.view.bounds.midY, width: 1, height: 1)
                p.permittedArrowDirections = []
            }
            halter.present(blatt, animated: true)
            try? await Task.sleep(for: .seconds(2))
            for _ in 0..<600 where blatt.presentingViewController != nil { try? await Task.sleep(for: .seconds(1)) }
        } catch { Verteiler.shared.meldung = Fehlertext.von(error) }
    }

    private func vorbereiten(_ w: CKWolke, name: String) async throws -> CKShare {
        let id = CKRecord.ID(recordName: CKRecordNameZoneWideShare, zoneID: w.zone)
        do {
            if let da = try await Geduld.mit({ try await w.datenbank.record(for: id) }) as? CKShare { return da }
        } catch let f as CKError where f.code == .unknownItem {}
        let neu = CKShare(recordZoneID: w.zone)
        neu[CKShare.SystemFieldKey.title] = "Weißt du noch, \(name)?"
        neu.publicPermission = .none
        return try await Geduld.mit {
            let (gesichert, _) = try await w.datenbank.modifyRecords(saving: [neu], deleting: [])
            try Geduld.pruefe(gesichert)
            return try gesichert[neu.recordID]?.get() as? CKShare ?? neu
        }
    }

    func itemTitle(for controller: UICloudSharingController) -> String? { titel }
    func cloudSharingController(_ controller: UICloudSharingController, failedToSaveShareWithError error: Error) {
        Verteiler.shared.meldung = Fehlertext.von(error)
    }
}

/// Nimmt den angetippten Einladungslink entgegen.
@MainActor @Observable
final class Einladung {
    static let shared = Einladung()
    private(set) var laeuft = false
    var fehler: String?
    /// Zählt angenommene Einladungen, damit die Oberfläche umschaltet.
    private(set) var angenommen = 0

    func nimmAn(_ metadaten: CKShare.Metadata) {
        guard metadaten.participantRole != .owner else {
            fehler = "Das ist deine eigene Einladung. Öffnen muss sie der Empfänger auf seinem Gerät."
            return
        }
        laeuft = true
        Task {
            defer { laeuft = false }
            do {
                _ = try await CKWolke.container.accept(metadaten)
                Einstellungen.rolle = .empfangen
                angenommen += 1
            } catch { fehler = Fehlertext.von(error) }
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, configurationForConnecting szene: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        // War die App ganz beendet, kommt die Einladung nur hier an, nicht am Szenen-Delegaten.
        if let m = options.cloudKitShareMetadata { Task { @MainActor in Einladung.shared.nimmAn(m) } }
        let k = UISceneConfiguration(name: nil, sessionRole: szene.role)
        if szene.role == .windowApplication { k.delegateClass = Einladungsszene.self }
        return k
    }
}

/// `scene(_:willConnectTo:options:)` bleibt unbeantwortet, sonst verdrängt es die
/// `WindowGroup` von SwiftUI (Lehre aus Tafelbild).
final class Einladungsszene: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    func windowScene(_ windowScene: UIWindowScene, userDidAcceptCloudKitShareWith metadaten: CKShare.Metadata) {
        Einladung.shared.nimmAn(metadaten)
    }
}
