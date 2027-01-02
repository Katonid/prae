import Foundation
import UserNotifications
#if os(iOS)
import BackgroundTasks
#else
import AppKit
#endif

/// Verbindung zur Mitteilungszentrale des Systems. Auf dem Hauptfaden: Sonst
/// stürzt die App beim Antippen einer Meldung ab („must be made on main thread“).
@MainActor final class Melder: NSObject, UNUserNotificationCenterDelegate {
    weak var zentrale: Zentrale?

    static func erlaubnis() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    static func melden(_ m: Mailzeile, chat: String) async throws {
        let text = Zitat.trennen(m.text ?? "", betreff: m.betreff).neu.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        try await ablegen(m.kennung, titel: m.von.anzeige, unter: m.titel, text: String(text.prefix(300)), m, chat)
    }
    static func melden(anzahl: Int, letzte m: Mailzeile, chat: String) async throws {
        try await ablegen("viele:" + m.kennung, titel: m.von.anzeige, unter: "", text: "\(anzahl.formatted()) neue Nachrichten, zuletzt „\(m.titel)“", m, chat)
    }
    private static func ablegen(_ id: String, titel: String, unter: String, text: String, _ m: Mailzeile, _ chat: String) async throws {
        let c = UNMutableNotificationContent()
        c.title = titel; c.subtitle = unter; c.body = text; c.sound = .default; c.threadIdentifier = chat
        c.userInfo = ["kennung": m.kennung, "adresse": m.von.adresse]
        // Gleiche Kennung ersetzt: Doppelt gemeldet wird nichts.
        try await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: c, trigger: nil))
    }

    /// Die App ist vorn: nur melden, wenn nicht gerade dieser Verlauf offen ist.
    func userNotificationCenter(_ z: UNUserNotificationCenter, willPresent n: UNNotification) async -> UNNotificationPresentationOptions {
        let adresse = n.request.content.userInfo["adresse"] as? String ?? ""
        return zentrale?.zeigtGerade(adresse) == true ? [] : [.banner, .list, .sound]
    }

    func userNotificationCenter(_ z: UNUserNotificationCenter, didReceive a: UNNotificationResponse) async {
        let i = a.notification.request.content.userInfo
        if let k = i["kennung"] as? String, let adresse = i["adresse"] as? String { zentrale?.meldungOeffnen(k, adresse) }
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
#else
/// Solange es etwas zu melden gibt, läuft die App ohne Fenster weiter.
final class MacStart: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ a: NSApplication) -> Bool { Zentrale.aktuelle?.meldungen.isEmpty ?? true }
}
#endif
