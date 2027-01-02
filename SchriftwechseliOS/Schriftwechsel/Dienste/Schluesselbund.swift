import Foundation
import Security

/// Passwörter liegen nur im Schlüsselbund: je Konto ein Eintrag für dieses
/// Gerät und, wenn gewünscht, einer im iCloud-Schlüsselbund mit Konto und
/// Passwort. iPhone und Mac sehen denselben, weil beide dieselbe
/// Zugriffsgruppe haben (Team + Bundle-Id; Mac: siehe Rechte-Datei).
enum Schluesselbund {
    private static let hier = "de.familie.schriftwechsel.konto", geteilt = "de.familie.schriftwechsel.geteilt", thread = "de.familie.schriftwechsel.thread", meldung = "de.familie.schriftwechsel.meldung"

    private static func grund(_ dienst: String, _ konto: String?) -> [CFString: Any] {
        var g: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: dienst,
                                  kSecAttrSynchronizable: dienst != hier, kSecUseDataProtectionKeychain: true]
        if let konto { g[kSecAttrAccount] = konto }
        return g
    }
    private static func ablegen(_ dienst: String, _ konto: String, _ daten: Data) throws {
        var neu: [CFString: Any] = [kSecValueData: daten]
        neu[kSecAttrAccessible] = dienst != hier ? kSecAttrAccessibleAfterFirstUnlock : kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        var s = SecItemUpdate(grund(dienst, konto) as CFDictionary, neu as CFDictionary)
        if s == errSecItemNotFound {
            neu[kSecAttrLabel] = "Schriftwechsel"
            s = SecItemAdd(grund(dienst, konto).merging(neu) { $1 } as CFDictionary, nil)
        }
        guard s == errSecSuccess else { throw Mailfehler.abgelehnt("Der Schlüsselbund nimmt den Eintrag nicht an (\(s)).") }
    }

    static func lesen(_ konto: String) -> String? {
        if Prueflauf.an { return Prueflauf.passwort }
        var g = grund(hier, konto)
        g[kSecReturnData] = true
        var ergebnis: CFTypeRef?
        guard SecItemCopyMatching(g as CFDictionary, &ergebnis) == errSecSuccess, let d = ergebnis as? Data else { return nil }
        return String(decoding: d, as: UTF8.self)
    }
    static func schreiben(_ konto: String, _ passwort: String) throws {
        if Prueflauf.an { return }
        try ablegen(hier, konto, Data(passwort.utf8))
    }
    static func loeschen(_ konto: String) { SecItemDelete(grund(hier, konto) as CFDictionary) }

    // MARK: iCloud-Schlüsselbund

    /// `nil`, wenn er gerade nicht zu lesen ist. Das ist etwas anderes als leer.
    static func geteilteLesen() -> [GeteiltesKonto]? { alleLesen(geteilt) }
    static func meldungenLesen() -> [Meldung]? { alleLesen(meldung) }
    static func teilen(_ m: Meldung) throws { try ablegen(meldung, m.id, JSONEncoder().encode(m)) }
    static func threadsLesen() -> [Thema]? { alleLesen(thread) }
    static func teilen(_ t: Thema) throws { try ablegen(thread, t.id, JSONEncoder().encode(t)) }

    private static func alleLesen<T: Decodable>(_ dienst: String) -> [T]? {
        var g = grund(dienst, nil)
        g[kSecReturnData] = true; g[kSecMatchLimit] = kSecMatchLimitAll
        var ergebnis: CFTypeRef?
        switch SecItemCopyMatching(g as CFDictionary, &ergebnis) {
        case errSecSuccess:
            // Ein unlesbarer Eintrag (neuere Fassung) soll nicht als fehlend gelten.
            let alle = (ergebnis as? [Data] ?? []).map { try? JSONDecoder().decode(T.self, from: $0) }
            return alle.contains { $0 == nil } ? nil : alle.compactMap { $0 }
        case errSecItemNotFound: return []
        default: return nil
        }
    }
    static func teilen(_ g: GeteiltesKonto) throws { try ablegen(geteilt, g.konto.id, JSONEncoder().encode(g)) }

    #if DEBUG
    /// Start mit `-pruefschluesselbund`: Nimmt der Schlüsselbund dieses Baus
    /// Einträge an? Schreibt nur örtlich, nichts nach iCloud.
    static func pruefen() -> String {
        do { try ablegen(hier, "pruefung", Data("äöü".utf8)) } catch { return "FEHLER: \(error.localizedDescription)" }
        let ok = lesen("pruefung") == "äöü"
        loeschen("pruefung")
        return "örtlich \(ok ? "ok" : "FEHLER"), gelöscht \(lesen("pruefung") == nil ? "ok" : "FEHLER"), iCloud lesbar \(geteilteLesen() != nil ? "ok" : "FEHLER")"
    }
    #endif
}
