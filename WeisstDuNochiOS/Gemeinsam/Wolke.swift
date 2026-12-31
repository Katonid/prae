// Der Weg in die iCloud. Alles liegt in EINEM Datensatztyp („Eintrag"), damit das Schema
// nur einmal in Produktion gebracht werden muss. Gelesen wird nur über Namen, nie über
// Abfragen: So braucht es keinen Index.
import CloudKit

struct Fund: Sendable {
    var daten: Data?
    var bild: URL?
    var film: URL?
}

/// Woher die Tagesblätter und Fotos kommen: aus der iCloud oder, beim eigenen Rückblick, aus der Mediathek.
protocol Quelle: Sendable {
    /// Uhrzeit des Servers. Eine vorgestellte Geräteuhr öffnet damit keinen Tag.
    func uhr() async throws -> Date
    func hole(_ namen: [String], ohneFilm: Bool) async throws -> [String: Fund]
}

protocol Wolke: Quelle {
    /// Alle Einträge des Bereichs, ohne Bilder und Filme.
    func alle() async throws -> [String: Data]
    func gibtEs(_ name: String) async throws -> Bool
    func speichere(_ name: String, daten: Data, bild: URL?, film: URL?) async throws
    /// Viele kleine Einträge ohne Dateien auf einmal.
    func speichere(_ eintraege: [String: Data]) async throws
    func loesche(_ namen: [String]) async throws
}

extension Quelle {
    func hole(_ namen: [String]) async throws -> [String: Fund] { try await hole(namen, ohneFilm: false) }
}

/// Ein Bereich (Zone) je Empfänger, in der privaten Datenbank des Verteilers.
/// Der Empfänger sieht dieselbe Zone in seiner geteilten Datenbank, nur lesend.
struct CKWolke: Wolke {
    static let container = CKContainer(identifier: "iCloud.de.familie.weisstdunoch")
    static let typ = "Eintrag"
    static let vorsilbe = "person-"

    let zone: CKRecordZone.ID
    let geteilt: Bool
    var datenbank: CKDatabase { geteilt ? Self.container.sharedCloudDatabase : Self.container.privateCloudDatabase }

    private func id(_ name: String) -> CKRecord.ID { CKRecord.ID(recordName: name, zoneID: zone) }

    static func bereiche(geteilt: Bool) async throws -> [CKWolke] {
        let db = geteilt ? container.sharedCloudDatabase : container.privateCloudDatabase
        return try await Geduld.mit(versuche: 3) { try await db.allRecordZones() }
            .filter { $0.zoneID.zoneName.hasPrefix(vorsilbe) }
            .map { CKWolke(zone: $0.zoneID, geteilt: geteilt) }
    }

    func uhr() async throws -> Date {
        let r = CKRecord(recordType: Self.typ, recordID: CKRecord.ID(recordName: "uhr"))
        r["daten"] = Data(UUID().uuidString.utf8)
        do {
            let (gesichert, _) = try await Self.container.privateCloudDatabase
                .modifyRecords(saving: [r], deleting: [], savePolicy: .allKeys)
            return try gesichert[r.recordID]?.get().modificationDate ?? .now
        } catch let f as CKError where f.code == .quotaExceeded {
            return .now     // volle iCloud des Empfängers: lieber die Geräteuhr als gar kein Foto
        }
    }

    func hole(_ namen: [String], ohneFilm: Bool) async throws -> [String: Fund] {
        var aus: [String: Fund] = [:]
        let felder = ohneFilm ? ["daten", "bild"] : ["daten", "bild", "film"]
        // Der Empfänger (auch das Widget) wartet nicht lange, er versucht es ohnehin wieder.
        for (id, ergebnis) in try await Geduld.mit(versuche: geteilt ? 2 : 6, { try await datenbank.records(for: namen.map(id), desiredKeys: felder) }) {
            do {
                let r = try ergebnis.get()
                aus[id.recordName] = Fund(daten: r["daten"] as? Data, bild: (r["bild"] as? CKAsset)?.fileURL,
                                          film: (r["film"] as? CKAsset)?.fileURL)
            } catch let f as CKError where f.code == .unknownItem {
                continue
            }
        }
        return aus
    }

    func alle() async throws -> [String: Data] {
        var aus: [String: Data] = [:]
        var marke: CKServerChangeToken?
        while true {
            let ab = marke
            let teil = try await Geduld.mit { try await datenbank.recordZoneChanges(inZoneWith: zone, since: ab, desiredKeys: ["daten"]) }
            for (id, ergebnis) in teil.modificationResultsByID {
                let r = try ergebnis.get().record
                if r.recordType == Self.typ { aus[id.recordName] = r["daten"] as? Data ?? Data() }
            }
            for weg in teil.deletions { aus[weg.recordID.recordName] = nil }
            marke = teil.changeToken
            if !teil.moreComing { return aus }
        }
    }

    func speichere(_ name: String, daten: Data, bild: URL?, film: URL?) async throws {
        let r = CKRecord(recordType: Self.typ, recordID: id(name))
        r["daten"] = daten
        if let bild { r["bild"] = CKAsset(fileURL: bild) }
        if let film { r["film"] = CKAsset(fileURL: film) }
        try await sichere([r])
    }

    func speichere(_ eintraege: [String: Data]) async throws {
        let alle = eintraege.map { name, daten in
            let r = CKRecord(recordType: Self.typ, recordID: id(name))
            r["daten"] = daten
            return r
        }
        for i in stride(from: 0, to: alle.count, by: 100) { try await sichere(Array(alle[i..<min(i + 100, alle.count)])) }
    }

    func gibtEs(_ name: String) async throws -> Bool {
        let r = try await Geduld.mit { try await datenbank.records(for: [id(name)], desiredKeys: []) }
        if case .success? = r[id(name)] { return true }
        return false
    }

    private func sichere(_ r: [CKRecord]) async throws {
        // Überschreibt bewusst: Der Inhalt ist je Name eindeutig bzw. schon zusammengeführt.
        try await Geduld.mit {
            let (gesichert, _) = try await datenbank.modifyRecords(saving: r, deleting: [], savePolicy: .allKeys)
            try Geduld.pruefe(gesichert)
        }
    }

    func loesche(_ namen: [String]) async throws {
        for i in stride(from: 0, to: namen.count, by: 200) {
            let teil = namen[i..<min(i + 200, namen.count)].map { id($0) }
            _ = try await Geduld.mit { try await datenbank.modifyRecords(saving: [], deleting: teil) }
        }
    }
}

enum Fehlertext {
    static func von(_ fehler: Error) -> String {
        guard let ck = Geduld.kern(fehler) as? CKError else { return fehler.localizedDescription }
        switch ck.code {
        case .notAuthenticated: return "Auf diesem Gerät ist keine iCloud angemeldet."
        case .networkUnavailable, .networkFailure: return "Gerade keine Internetverbindung."
        case .quotaExceeded: return "Der iCloud-Speicher ist voll."
        // Am Mac: Ein neuer Bau hat die Programmdatei der laufenden App ersetzt, macOS prüft sie dann nicht mehr.
        case .internalError where ck.localizedDescription.contains("went away"):
            return "Die App wurde inzwischen aktualisiert. Bitte beende sie ganz und öffne sie neu."
        case .zoneBusy, .serviceUnavailable, .requestRateLimited, .batchRequestFailed, .serverResponseLost:
            return "Die iCloud ist gerade beschäftigt. Bitte in ein paar Minuten noch einmal versuchen."
        default: return "iCloud-Fehler \(ck.errorCode): \(ck.localizedDescription)"
        }
    }
}

#if DEBUG
/// Ersatz für die iCloud im Simulator (Startargument `-probe`): ein Ordner auf dem Gerät.
struct Ordnerwolke: Wolke {
    let ordner: URL
    static var an: Bool { Einstellungen.ablage.bool(forKey: "probe") }
    static var probe: Ordnerwolke {
        let o = Einstellungen.ordner.appending(path: "Probewolke")
        try? FileManager.default.createDirectory(at: o, withIntermediateDirectories: true)
        return Ordnerwolke(ordner: o)
    }
    private func datei(_ name: String, _ art: String) -> URL { ordner.appending(path: "\(name).\(art)") }
    private func wenn(_ u: URL) -> URL? { FileManager.default.fileExists(atPath: u.path) ? u : nil }

    func uhr() async throws -> Date { .now }
    func hole(_ namen: [String], ohneFilm: Bool) async throws -> [String: Fund] {
        var aus: [String: Fund] = [:]
        for n in namen {
            // `-langsam 1.5`: So viele Sekunden braucht jedes Foto, wie bei zähem Netz.
            let warte = UserDefaults.standard.double(forKey: "langsam")
            if warte > 0, n.hasPrefix("foto-") { try await Task.sleep(for: .seconds(warte)) }
            guard let d = try? Data(contentsOf: datei(n, "json")) else { continue }
            aus[n] = Fund(daten: d, bild: wenn(datei(n, "jpg")), film: ohneFilm ? nil : wenn(datei(n, "mp4")))
        }
        return aus
    }
    func alle() async throws -> [String: Data] {
        var aus: [String: Data] = [:]
        for u in try FileManager.default.contentsOfDirectory(at: ordner, includingPropertiesForKeys: nil) where u.pathExtension == "json" {
            aus[u.deletingPathExtension().lastPathComponent] = try Data(contentsOf: u)
        }
        return aus
    }
    func speichere(_ name: String, daten: Data, bild: URL?, film: URL?) async throws {
        try daten.write(to: datei(name, "json"))
        for (quelle, art) in [(bild, "jpg"), (film, "mp4")] {
            guard let quelle else { continue }
            try? FileManager.default.removeItem(at: datei(name, art))
            try FileManager.default.copyItem(at: quelle, to: datei(name, art))
        }
    }
    func gibtEs(_ name: String) async throws -> Bool { wenn(datei(name, "json")) != nil }
    func speichere(_ eintraege: [String: Data]) async throws {
        for (n, d) in eintraege { try d.write(to: datei(n, "json")) }
    }
    func loesche(_ namen: [String]) async throws {
        for n in namen { for art in ["json", "jpg", "mp4"] { try? FileManager.default.removeItem(at: datei(n, art)) } }
    }
}
#endif
