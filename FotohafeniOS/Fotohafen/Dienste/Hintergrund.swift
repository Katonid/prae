@preconcurrency import BackgroundTasks
import Photos
import UIKit

/// Alles, womit die App ohne Zutun weiterläuft.
///
/// 1. Übertragungen gehören dem System (`Bote`) und laufen ohne die App.
/// 2. iOS weckt die App gelegentlich, damit sie nach neuen Bildern sieht.
///    WANN, entscheidet iOS — nach Gewohnheit, Akku und Netz.
/// 3. Der Kurzbefehl „Fotos sichern“ lässt sich in der App „Kurzbefehle“
///    fest an ein Ereignis hängen (Laden, WLAN, Uhrzeit).
enum Hintergrund {
    static let nachsehen = "de.familie.fotohafen.nachsehen"
    static let sichern = "de.familie.fotohafen.sichern"
    static let jetzt = "de.familie.fotohafen.jetzt"

    static func anmelden() {
        for kennung in [nachsehen, sichern] {
            BGTaskScheduler.shared.register(forTaskWithIdentifier: kennung, using: nil) { aufgabe in
                planen()
                let arbeit = Task {
                    await Sicherung.geteilt.einrichten()
                    let lauf = await Sicherung.geteilt.starten()
                    // Kurz nachsehen: fertig, wenn alles übergeben ist. Beim
                    // langen Lauf am Ladegerät auch noch die Übertragung abwarten.
                    await lauf?.value
                    if kennung == sichern { await Sicherung.geteilt.bisAllesDaIst { _, _ in } }
                    aufgabe.setTaskCompleted(success: !Task.isCancelled)
                }
                aufgabe.expirationHandler = {
                    // Die Zeit ist um. Der Lauf selbst bleibt stehen und geht
                    // beim nächsten Wecken weiter.
                    arbeit.cancel()
                    aufgabe.setTaskCompleted(success: true)
                }
            }
        }
    }

    static func planen() {
        guard Einstellungen.laden().automatisch else {
            BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: nachsehen)
            BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: sichern)
            return
        }
        let kurz = BGAppRefreshTaskRequest(identifier: nachsehen)
        kurz.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        try? BGTaskScheduler.shared.submit(kurz)
        let lang = BGProcessingTaskRequest(identifier: sichern)
        lang.requiresNetworkConnectivity = true
        lang.requiresExternalPower = true
        lang.earliestBeginDate = Date(timeIntervalSinceNow: 60 * 60)
        try? BGTaskScheduler.shared.submit(lang)
    }

    /// Ab iOS 26: Eine von Hand gestartete Sicherung läuft weiter, wenn man
    /// die App verlässt, mit Fortschritt als Live-Aktivität. Wichtig für den
    /// ersten Durchgang mit Tausenden Bildern.
    static func weiterlaufenLassen() {
        #if !targetEnvironment(macCatalyst)
        guard #available(iOS 26.0, *) else { return }
        let kennung = jetzt + "." + UUID().uuidString
        BGTaskScheduler.shared.register(forTaskWithIdentifier: kennung, using: nil) { aufgabe in
            nonisolated(unsafe) let aufgabe = aufgabe as! BGContinuedProcessingTask
            let arbeit = Task {
                await Sicherung.geteilt.bisAllesDaIst { fertig, gesamt in
                    aufgabe.progress.totalUnitCount = Int64(max(gesamt, 1))
                    aufgabe.progress.completedUnitCount = Int64(fertig)
                    aufgabe.updateTitle("Fotos sichern", subtitle: "\(fertig) von \(gesamt) auf der DiskStation")
                }
                aufgabe.setTaskCompleted(success: true)
            }
            aufgabe.expirationHandler = {
                arbeit.cancel()
                aufgabe.setTaskCompleted(success: false)
            }
        }
        let wunsch = BGContinuedProcessingTaskRequest(identifier: kennung, title: "Fotos sichern", subtitle: "Wird vorbereitet …")
        wunsch.strategy = .fail
        try? BGTaskScheduler.shared.submit(wunsch)
        #endif
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate, PHPhotoLibraryChangeObserver {
    private var warten: Task<Void, Never>?
    private var restzeit = UIBackgroundTaskIdentifier.invalid

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        try? FileManager.default.removeItem(at: FileManager.default.temporaryDirectory.appendingPathComponent("Ansicht"))
        Hintergrund.anmelden()
        Task { await Sicherung.geteilt.einrichten() }
        if Bestand.darfLesen { PHPhotoLibrary.shared().register(self) }
        NotificationCenter.default.addObserver(self, selector: #selector(verlassen), name: UIApplication.didEnterBackgroundNotification, object: nil)
        return true
    }

    func application(_ application: UIApplication, handleEventsForBackgroundURLSession identifier: String,
                     completionHandler: @escaping () -> Void) {
        nonisolated(unsafe) let fertig = completionHandler
        Task {
            await Sicherung.geteilt.zustellungMerken { DispatchQueue.main.async { fertig() } }
            await Sicherung.geteilt.einrichten()
        }
    }

    /// Beim Verlassen noch ein paar Sekunden Vorrat vorbereiten.
    @objc private func verlassen() {
        Hintergrund.planen()
        guard restzeit == .invalid else { return }
        restzeit = UIApplication.shared.beginBackgroundTask { [weak self] in self?.restzeitBeenden() }
        Task { @MainActor in
            await Sicherung.geteilt.starten()?.value
            restzeitBeenden()
        }
    }
    private func restzeitBeenden() {
        guard restzeit != .invalid else { return }
        UIApplication.shared.endBackgroundTask(restzeit)
        restzeit = .invalid
    }

    /// Neues Bild aufgenommen, während die App läuft.
    nonisolated func photoLibraryDidChange(_ changeInstance: PHChange) {
        Task { @MainActor in
            warten?.cancel()
            warten = Task {
                try? await Task.sleep(for: .seconds(4))
                guard !Task.isCancelled else { return }
                if Einstellungen.laden().automatisch { await Sicherung.geteilt.starten() }
                await Sicherung.geteilt.zaehlen()
            }
        }
    }
}
