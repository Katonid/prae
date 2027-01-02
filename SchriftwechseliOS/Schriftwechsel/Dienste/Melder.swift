import CloudKit
import UserNotifications
#if os(iOS)
import BackgroundTasks
import UIKit
#else
import AppKit
#endif

/// Verbindung zur Mitteilungszentrale des Systems. Auf dem Hauptfaden: Sonst
/// stürzt die App beim Antippen einer Meldung ab („must be made on main thread“).
@MainActor final class Melder: NSObject, UNUserNotificationCenterDelegate {
    weak var zentrale: Zentrale?
    nonisolated static let art = "mail"
    private static var zentrum: UNUserNotificationCenter { .current() }

    /// Eine Meldung, gleich ob hier erzeugt oder per Push gekommen.
    struct Angaben {
        /// Kennung beim System, Name des iCloud-Eintrags.
        var id: String, name: String, adresse: String, kennung: String, push: Bool
        init?(_ r: UNNotificationRequest) {
            let i = r.content.userInfo
            id = r.identifier
            if let n = i["name"] as? String {
                name = n; push = false
                adresse = i["adresse"] as? String ?? ""; kennung = i["kennung"] as? String ?? ""
            } else if let n = CKNotification(fromRemoteNotificationDictionary: i) as? CKQueryNotification, let e = n.recordID?.recordName {
                name = e; push = true
                adresse = n.recordFields?["adresse"] as? String ?? ""; kennung = n.recordFields?["kennung"] as? String ?? ""
            } else { return nil }
        }
    }

    func anmelden() {
        Self.zentrum.delegate = self
        // Auch Wegwischen soll die Meldung auf den anderen Geräten entfernen.
        Self.zentrum.setNotificationCategories([UNNotificationCategory(identifier: Self.art, actions: [], intentIdentifiers: [], options: .customDismissAction)])
    }

    static func erlaubnis() async -> Bool { (try? await zentrum.requestAuthorization(options: [.alert, .sound])) ?? false }

    static func werte(_ m: Mailzeile, weitere: Int = 0) -> [String: String] {
        let text = Zitat.trennen(m.text ?? "", betreff: m.betreff).neu.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return ["titel": m.von.anzeige, "unter": m.titel, "adresse": m.von.adresse, "kennung": m.kennung,
                "text": weitere > 0 ? "und \(weitere.formatted()) weitere neue Nachrichten" : text.isEmpty ? "Neue Nachricht" : String(text.prefix(300))]
    }

    static func zeigen(_ name: String, _ w: [String: String], chat: String) async throws {
        let c = UNMutableNotificationContent()
        c.title = w["titel"] ?? ""; c.subtitle = w["unter"] ?? ""; c.body = w["text"] ?? ""
        c.sound = .default; c.threadIdentifier = chat; c.categoryIdentifier = art
        c.userInfo = ["name": name, "kennung": w["kennung"] ?? "", "adresse": w["adresse"] ?? ""]
        // Gleicher Name ersetzt: Doppelt gemeldet wird nichts.
        try await zentrum.add(UNNotificationRequest(identifier: name, content: c, trigger: nil))
    }

    static func offene() async -> [Angaben] { await zentrum.deliveredNotifications().compactMap { Angaben($0.request) } }
    static func entfernen(_ l: [Angaben]) { if !l.isEmpty { zentrum.removeDeliveredNotifications(withIdentifiers: l.map(\.id)) } }

    /// Die App ist vorn: nur melden, wenn nicht gerade dieser Verlauf offen ist.
    func userNotificationCenter(_ z: UNUserNotificationCenter, willPresent n: UNNotification) async -> UNNotificationPresentationOptions {
        guard let a = Angaben(n.request) else { return [] }
        if zentrale?.zeigtGerade(a.adresse) == true { zentrale?.meldungenGelesen([a.name]); return [] }
        if a.push, await Self.offene().contains(where: { $0.name == a.name && $0.id != a.id }) { return [] }
        return [.banner, .list, .sound]
    }

    func userNotificationCenter(_ z: UNUserNotificationCenter, didReceive r: UNNotificationResponse) async {
        guard let a = Angaben(r.notification.request) else { return }
        zentrale?.meldungenGelesen([a.name])
        if r.actionIdentifier == UNNotificationDefaultActionIdentifier { zentrale?.meldungOeffnen(a.kennung, a.adresse) }
    }
}

#if os(iOS)
enum Hintergrund {
    static let kennung = "de.familie.schriftwechsel.abruf"
    /// Wann iOS die App wirklich weckt, entscheidet es selbst.
    static func anmelden() {
        let a = BGAppRefreshTaskRequest(identifier: kennung)
        a.earliestBeginDate = Date(timeIntervalSinceNow: 10 * 60)
        try? BGTaskScheduler.shared.submit(a)
    }
}

final class AppStart: NSObject, UIApplicationDelegate {
    func application(_ a: UIApplication, didFinishLaunchingWithOptions o: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        if !Prueflauf.an { a.registerForRemoteNotifications() }
        return true
    }
    func application(_ a: UIApplication, didReceiveRemoteNotification i: [AnyHashable: Any]) async -> UIBackgroundFetchResult {
        guard let z = Zentrale.aktuelle else { return .noData }
        await z.pushGekommen(neueMail: (CKNotification(fromRemoteNotificationDictionary: i) as? CKQueryNotification)?.queryNotificationReason == .recordCreated)
        return .newData
    }
}
#else
final class MacStart: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ n: Notification) { if !Prueflauf.an { NSApp.registerForRemoteNotifications() } }
    /// Solange es etwas zu melden gibt, läuft die App ohne Fenster weiter.
    func applicationShouldTerminateAfterLastWindowClosed(_ a: NSApplication) -> Bool { Zentrale.aktuelle?.meldungen.isEmpty ?? true }
    func applicationDidBecomeActive(_ n: Notification) { Task { await Zentrale.aktuelle?.meldungenAbgleichen() } }
    func application(_ a: NSApplication, didReceiveRemoteNotification i: [String: Any]) { Task { await Zentrale.aktuelle?.pushGekommen(neueMail: false) } }
}
#endif
