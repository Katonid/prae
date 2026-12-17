import Foundation
import UserNotifications

/// Erinnerungen an das Zahlungsziel — als örtliche Benachrichtigungen,
/// ohne Server.
///
/// Jede unbezahlte Rechnung mit Zahlungsziel bekommt zwei: `vorlauf` Tage
/// vorher und am Tag selbst, jeweils zur eingestellten Uhrzeit. Geplant
/// wird bei JEDER Änderung neu (alle alten weg, alle gültigen neu) — das
/// ist einfacher und sicherer als einzelne nachzuführen, und iOS hält
/// ohnehin höchstens 64 vor; genommen werden die nächsten 60.
///
/// Auf jedem Gerät eigens: Wer iPhone und iPad hat, kann sie in den
/// Einstellungen auf einem davon abschalten.
enum Erinnerungen {
    static let praefix = "beleg-"

    static func erlaubnisHolen() async -> Bool {
        let zentrale = UNUserNotificationCenter.current()
        let stand = await zentrale.notificationSettings()
        switch stand.authorizationStatus {
        case .authorized, .provisional, .ephemeral: return true
        case .denied: return false
        default:
            return (try? await zentrale.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        }
    }

    struct Plan: Sendable {
        var id: String
        var wann: DateComponents
        var titel: String
        var text: String
        var rechnungID: String
    }

    static func planen(_ rechnungen: [Rechnung], personen: [Person], vorlauf: Int, stunde: Int, an: Bool) async {
        let zentrale = UNUserNotificationCenter.current()
        let alt = await zentrale.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(praefix) }
        zentrale.removePendingNotificationRequests(withIdentifiers: alt)
        guard an else {
            try? await zentrale.setBadgeCount(0)
            return
        }

        let heute = Kalendertag.heute
        let jetzt = Date()
        var plaene: [(Date, Plan)] = []
        var ueberfaellig = 0
        for r in rechnungen where !r.bezahlt {
            // Nach einer Mahnung zählt deren Frist.
            guard let faellig = r.zahlenBis else { continue }
            let gemahnt = r.letzteMahnung.map { " (\($0.titel))" } ?? ""
            if faellig < heute { ueberfaellig += 1 }
            let person = personen.first { $0.id == r.personID }
            let wer = person.map { " · \($0.vorname)" } ?? ""
            let betrag = r.betragCent.map { Geld.text($0) } ?? "Betrag offen"
            let stufen: [(Int, String)] = vorlauf > 0
                ? [(vorlauf, r.mahnstufe != nil ? "Mahnfrist läuft bald ab" : "Rechnung bald fällig"),
                   (0, r.mahnstufe != nil ? "Mahnfrist läuft heute ab" : "Rechnung heute fällig")]
                : [(0, r.mahnstufe != nil ? "Mahnfrist läuft heute ab" : "Rechnung heute fällig")]
            for (tageVorher, titel) in stufen {
                let tag = faellig.plus(tage: -tageVorher)
                var wann = DateComponents()
                wann.year = tag.jahr
                wann.month = tag.monat
                wann.day = tag.tag
                wann.hour = stunde
                guard let zeitpunkt = Calendar.current.date(from: wann), zeitpunkt > jetzt else { continue }
                let text = tageVorher > 0
                    ? "\(r.titel)\(wer)\(gemahnt) – \(betrag), zu zahlen bis \(faellig.lang)."
                    : "\(r.titel)\(wer)\(gemahnt) – \(betrag). Heute ist der letzte Tag."
                plaene.append((zeitpunkt, Plan(id: "\(praefix)\(r.id.uuidString)-\(tageVorher)",
                                               wann: wann, titel: titel, text: text,
                                               rechnungID: r.id.uuidString)))
            }
        }
        for (_, p) in plaene.sorted(by: { $0.0 < $1.0 }).prefix(60) {
            let inhalt = UNMutableNotificationContent()
            inhalt.title = p.titel
            inhalt.body = p.text
            inhalt.sound = .default
            inhalt.userInfo = ["rechnung": p.rechnungID]
            inhalt.threadIdentifier = "faelligkeit"
            let ausloeser = UNCalendarNotificationTrigger(dateMatching: p.wann, repeats: false)
            try? await zentrale.add(UNNotificationRequest(identifier: p.id, content: inhalt, trigger: ausloeser))
        }
        try? await zentrale.setBadgeCount(ueberfaellig)
    }
}
