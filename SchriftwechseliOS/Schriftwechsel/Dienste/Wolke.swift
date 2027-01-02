import CloudKit
import CryptoKit

/// Meldungen über die private iCloud-Datenbank. Wer eine Mail zuerst bemerkt
/// (meist der Mac), legt einen Eintrag an; Apple schickt daraufhin den anderen
/// Geräten eine Push-Meldung. Der Eintrag ist zugleich die Sperre gegen
/// doppelte Meldungen und merkt sich, ob sie irgendwo gelesen wurde.
@MainActor final class Wolke {
    static let behaelter = "iCloud.de.familie.schriftwechsel"
    private static let art = "Mail"
    enum Ausgang { case neu, schonGemeldet, ohneWolke }

    private lazy var db = CKContainer(identifier: Self.behaelter).privateCloudDatabase
    private var bereit = false
    private(set) var abofehler: Error?

    /// Name des Eintrags: auf jedem Gerät derselbe, ohne die Mail zu verraten.
    static func name(_ kennung: String) -> String { SHA256.hash(data: Data(kennung.utf8)).map { String(format: "%02x", $0) }.joined() }

    private static func eintrag(_ name: String, _ werte: [String: String], gelesen: Bool) -> CKRecord {
        let r = CKRecord(recordType: art, recordID: CKRecord.ID(recordName: name))
        for (k, w) in werte { r[k] = w }
        r["gelesen"] = gelesen ? 1 : 0
        return r
    }

    /// Die Abos gelten für alle Geräte; mehrfaches Anlegen schadet nicht.
    func einrichten() async {
        guard !bereit, (try? await CKContainer(identifier: Self.behaelter).accountStatus()) == .available else { return }
        let neu = CKQuerySubscription(recordType: Self.art, predicate: NSPredicate(value: true), subscriptionID: "neue-mail", options: .firesOnRecordCreation)
        let m = CKSubscription.NotificationInfo()
        m.titleLocalizationKey = "MELDUNG_WERT"; m.titleLocalizationArgs = ["titel"]
        m.subtitleLocalizationKey = "MELDUNG_WERT"; m.subtitleLocalizationArgs = ["unter"]
        m.alertLocalizationKey = "MELDUNG_WERT"; m.alertLocalizationArgs = ["text"]
        m.soundName = "default"; m.category = Melder.art
        m.desiredKeys = ["adresse", "kennung"]
        // Weckt die App, damit die Mail beim Antippen schon da ist.
        m.shouldSendContentAvailable = true
        neu.notificationInfo = m
        let gelesen = CKQuerySubscription(recordType: Self.art, predicate: NSPredicate(value: true), subscriptionID: "gelesen", options: .firesOnRecordUpdate)
        let g = CKSubscription.NotificationInfo()
        g.shouldSendContentAvailable = true
        gelesen.notificationInfo = g
        do {
            // Zuerst die Eintragsart: Ohne sie lehnt iCloud die Abos ab. Gibt es
            // den Eintrag schon, ändert sich nichts.
            let leer = ["titel": "-", "unter": "-", "text": "-", "adresse": "-", "kennung": "-"]
            do { _ = try await db.save(Self.eintrag("einrichtung", leer, gelesen: true)) } catch let e as CKError where e.code == .serverRecordChanged {}
            // Einzeln, damit ein Fehler dem richtigen Abo zuzuordnen ist.
            for abo in [neu, gelesen] { _ = try await db.save(abo) }
        } catch { abofehler = error; return }
        abofehler = nil
        bereit = true
    }

    func melden(_ name: String, _ werte: [String: String]) async -> Ausgang {
        await einrichten()
        do {
            _ = try await db.save(Self.eintrag(name, werte, gelesen: false))
            merken(name)
            return .neu
        } catch let e as CKError where e.code == .serverRecordChanged { return .schonGemeldet }
        catch { return .ohneWolke }
    }

    /// `false`, wenn iCloud gerade nicht erreichbar ist.
    func gelesen(_ namen: Set<String>) async -> Bool {
        guard !namen.isEmpty else { return true }
        do {
            // Erst holen: Ein neu angelegter Eintrag löste eine Meldung aus.
            var aendern: [CKRecord] = []
            for (_, r) in try await db.records(for: namen.map { CKRecord.ID(recordName: $0) }) {
                switch r {
                case .success(let e): if e["gelesen"] as? Int != 1 { e["gelesen"] = 1; aendern.append(e) }
                case .failure(let f as CKError) where f.code == .unknownItem: continue
                case .failure(let f): throw f
                }
            }
            if !aendern.isEmpty { _ = try await db.modifyRecords(saving: aendern, deleting: [], savePolicy: .changedKeys) }
            return true
        } catch { return false }
    }

    /// Welche davon schon irgendwo gelesen sind.
    func schonGelesen(_ namen: Set<String>) async -> Set<String> {
        guard !namen.isEmpty, let alle = try? await db.records(for: namen.map { CKRecord.ID(recordName: $0) }, desiredKeys: ["gelesen"]) else { return [] }
        return Set(alle.compactMap { id, r in (try? r.get())?["gelesen"] as? Int == 1 ? id.recordName : nil })
    }

    // MARK: Aufräumen

    /// Selbst angelegte Einträge nach zwei Wochen löschen. So alte Mails
    /// meldet kein Gerät mehr (`Meldung.hoechstalter`).
    private func merken(_ name: String) {
        var alle = UserDefaults.standard.dictionary(forKey: "wolkeneintraege") as? [String: Date] ?? [:]
        alle[name] = Date()
        let weg = alle.filter { $0.value < Date(timeIntervalSinceNow: -14 * 86_400) }.map(\.key)
        UserDefaults.standard.set(alle, forKey: "wolkeneintraege")
        if weg.isEmpty { return }
        Task {
            guard (try? await db.modifyRecords(saving: [], deleting: weg.map { CKRecord.ID(recordName: $0) })) != nil else { return }
            var rest = UserDefaults.standard.dictionary(forKey: "wolkeneintraege") as? [String: Date] ?? [:]
            for n in weg { rest[n] = nil }
            UserDefaults.standard.set(rest, forKey: "wolkeneintraege")
        }
    }

    #if DEBUG
    /// Start mit `-pruefwolke` (signierter Bau): einmal durch die echte iCloud.
    /// Auf den anderen Geräten erscheint dabei kurz eine Probemeldung.
    func pruefen() async {
        func sag(_ t: String) { print("WOLKE", t); fflush(stdout) }
        do {
            let c = CKContainer(identifier: Self.behaelter)
            sag("Konto verfügbar: \(try await c.accountStatus() == .available)")
            await einrichten()
            if let f = abofehler { sag("Abofehler: \(f)") }
            sag("Abos: \(bereit ? "ok" : "FEHLER") \(try await db.allSubscriptions().map(\.subscriptionID).sorted())")
            let n = "probe-" + UUID().uuidString
            let w = ["titel": "Schriftwechsel-Probe", "unter": "Push über iCloud", "text": "Diese Meldung verschwindet gleich wieder.", "adresse": "-", "kennung": "-"]
            sag("melden: \(await melden(n, w))"); sag("zweites Mal: \(await melden(n, w))")
            sag("vorher gelesen: \(await schonGelesen([n]).count)")
            try await Task.sleep(for: .seconds(15))
            sag("als gelesen vermerkt: \(await gelesen([n, "gibt-es-nicht"]))"); sag("nachher gelesen: \(await schonGelesen([n]).count)")
            try await Task.sleep(for: .seconds(10))
            _ = try await db.deleteRecord(withID: CKRecord.ID(recordName: n)); sag("gelöscht")
        } catch { sag("FEHLER \(error)") }
    }
    #endif
}
