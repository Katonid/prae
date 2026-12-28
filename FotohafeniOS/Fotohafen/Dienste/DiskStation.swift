import Foundation
import UIKit

enum Verbindungsfehler: Error {
    case nichtEingerichtet
    case nichtErreichbar(String)
    case zertifikat(Vertrauen.Zertifikat)
    case zugangGesperrt
    case unerwarteteAntwort(Int)

    var text: String {
        switch self {
        case .nichtEingerichtet: return "Die DiskStation ist noch nicht eingerichtet."
        case .nichtErreichbar(let grund): return "Die DiskStation ist gerade nicht erreichbar. \(grund)"
        case .zertifikat: return "Das Zertifikat der DiskStation ist unbekannt. Bitte unter „Einstellungen“ neu anmelden und bestätigen."
        case .zugangGesperrt: return "Die DiskStation hat die Anmeldung abgelehnt. Bitte unter „Einstellungen“ neu anmelden."
        case .unerwarteteAntwort(let status): return "Unerwartete Antwort der DiskStation (HTTP \(status))."
        }
    }
}

/// Ein Satz für die Oberfläche, gleich welcher Fehler.
func fehlertext(_ fehler: Error) -> String {
    switch fehler {
    case let f as DSMFehler: return f.text
    case let f as Verbindungsfehler: return f.text
    case is Antwort.Unlesbar: return "Unter dieser Adresse antwortet keine DiskStation."
    case let f as Schluesselbund.Fehler: return "Das Kennwort ließ sich nicht speichern (\(f.status))."
    default: return fehler.localizedDescription
    }
}

/// Spricht mit der DiskStation über die dokumentierte File-Station-
/// Schnittstelle (DSM 6 und 7).
actor DiskStation {
    static let geteilt = DiskStation()

    struct Sitzung: Equatable {
        var basis: URL
        var sid: String
        var marke: String?

        func adresse(_ api: String, _ version: Int, _ methode: String, _ felder: [(String, String)] = []) -> URL {
            let anfrage = Formular.anfrage([("api", api), ("version", "\(version)"), ("method", methode)] + felder + [("_sid", sid)])
            return URL(string: basis.absoluteString + "/webapi/entry.cgi?" + anfrage)!
        }
    }

    private let netz: URLSession = {
        let k = URLSessionConfiguration.ephemeral
        k.timeoutIntervalForRequest = 30
        k.httpMaximumConnectionsPerHost = 6
        return URLSession(configuration: k, delegate: Pruefer(), delegateQueue: nil)
    }()
    private var sitzungJetzt: Sitzung?
    private var anmeldungLaeuft: Task<Sitzung, Error>?

    /// Nach einer Ablehnung wird nicht von selbst weiterprobiert: Die
    /// DiskStation sperrt nach einigen Fehlversuchen die Adresse des Geräts.
    private var gesperrt: Bool {
        get { UserDefaults.standard.bool(forKey: "zugangGesperrt") }
        set { UserDefaults.standard.set(newValue, forKey: "zugangGesperrt") }
    }

    // MARK: Anmeldung

    /// Eine gültige Sitzung. `statt`: diese Sitzung gilt nicht mehr.
    func sitzung(statt alt: String? = nil) async throws -> Sitzung {
        if let jetzt = sitzungJetzt, jetzt.sid != alt { return jetzt }
        if let anmeldungLaeuft { return try await anmeldungLaeuft.value }
        guard !gesperrt else { throw Verbindungsfehler.zugangGesperrt }
        let werte = Einstellungen.laden()
        guard !werte.benutzer.isEmpty, let kennwort = Schluesselbund.lesen("kennwort") else {
            throw Verbindungsfehler.nichtEingerichtet
        }
        let auftrag = Task { try await self.anmelden(werte, kennwort: kennwort, code: nil) }
        anmeldungLaeuft = auftrag
        defer { anmeldungLaeuft = nil }
        do {
            let neu = try await auftrag.value
            sitzungJetzt = neu
            return neu
        } catch {
            if let f = error as? DSMFehler, f.zugangAbgelehnt { gesperrt = true }
            throw error
        }
    }

    /// Anmeldung durch den Nutzer; merkt sich bei Erfolg das Kennwort.
    func neuAnmelden(_ werte: Einstellungen, kennwort: String, code: String?) async throws {
        let neu = try await anmelden(werte, kennwort: kennwort, code: code)
        try Schluesselbund.schreiben("kennwort", kennwort)
        gesperrt = false
        sitzungJetzt = neu
    }

    /// Zu Beginn eines Laufs: Stimmt die Adresse noch (zu Hause/unterwegs)?
    func adressePruefen() async throws -> Sitzung {
        let basis = try await erreichbareAdresse(Einstellungen.laden()).basis
        if let jetzt = sitzungJetzt, jetzt.basis != basis { return try await sitzung(statt: jetzt.sid) }
        return try await sitzung()
    }

    func vergessen() {
        sitzungJetzt = nil
        gesperrt = false
        try? Schluesselbund.schreiben("kennwort", nil)
        try? Schluesselbund.schreiben("geraetemarke", nil)
    }

    private func erreichbareAdresse(_ werte: Einstellungen) async throws -> (basis: URL, pfad: String, version: Int) {
        var letzter: Error = Verbindungsfehler.nichtEingerichtet
        for eingabe in [werte.adresseHeim, werte.adresseUnterwegs] where !eingabe.trimmingCharacters(in: .whitespaces).isEmpty {
            guard case .success(let basis) = Adresse.lesen(eingabe) else { continue }
            var anfrage = URLRequest(url: URL(string: basis.absoluteString + "/webapi/query.cgi?api=SYNO.API.Info&version=1&method=query&query=SYNO.API.Auth")!)
            anfrage.timeoutInterval = 6
            do {
                let (daten, _) = try await holen(anfrage, frist: 8)
                let auth = try Antwort.lesen(daten)["SYNO.API.Auth"] as? [String: Any]
                return (basis, auth?["path"] as? String ?? "auth.cgi", auth?["maxVersion"] as? Int ?? 3)
            } catch {
                // Abgebrochen heißt nicht „nicht erreichbar“.
                try Task.checkCancellation()
                if let zertifikat = basis.host.flatMap(Vertrauen.geteilt.abgelehntes) {
                    letzter = Verbindungsfehler.zertifikat(zertifikat)
                } else if error is Antwort.Unlesbar || error is DSMFehler {
                    letzter = error
                } else if case Verbindungsfehler.zertifikat = letzter {
                    // Der Hinweis auf das Zertifikat hilft weiter als „nicht erreichbar“.
                } else {
                    letzter = Verbindungsfehler.nichtErreichbar(error.localizedDescription)
                }
            }
        }
        throw letzter
    }

    private func anmelden(_ werte: Einstellungen, kennwort: String, code: String?) async throws -> Sitzung {
        let (basis, pfad, version) = try await erreichbareAdresse(werte)
        let geraet = await MainActor.run { "Fotohafen – " + UIDevice.current.name }
        var felder = [("api", "SYNO.API.Auth"), ("version", "\(min(version, 6))"), ("method", "login"),
                      ("account", werte.benutzer), ("passwd", kennwort), ("session", "FileStation"),
                      ("format", "sid"), ("enable_syno_token", "yes")]
        if let code, !code.isEmpty {
            felder += [("otp_code", code), ("enable_device_token", "yes"), ("device_name", geraet)]
        } else if let marke = Schluesselbund.lesen("geraetemarke") {
            // Damit fragt die DiskStation dieses Gerät nicht mehr nach dem Code.
            felder += [("device_id", marke), ("device_name", geraet)]
        }
        var anfrage = URLRequest(url: URL(string: basis.absoluteString + "/webapi/" + pfad)!)
        anfrage.httpMethod = "POST"
        anfrage.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        anfrage.httpBody = Data(Formular.anfrage(felder).utf8)
        let (daten, _) = try await holen(anfrage, frist: 30)
        let antwort = try Antwort.lesen(daten, anmeldung: true)
        guard let sid = antwort["sid"] as? String else { throw Antwort.Unlesbar() }
        if let marke = antwort["did"] as? String ?? antwort["device_id"] as? String, code?.isEmpty == false {
            try Schluesselbund.schreiben("geraetemarke", marke)
        }
        return Sitzung(basis: basis, sid: sid, marke: antwort["synotoken"] as? String)
    }

    // MARK: Aufrufe

    /// Mit harter Frist. `timeoutInterval` allein genügt nicht: Es beginnt mit
    /// jedem Lebenszeichen der Gegenstelle von vorn.
    private func holen(_ anfrage: URLRequest, frist: Int) async throws -> (Data, URLResponse) {
        let netz = netz
        return try await withThrowingTaskGroup(of: (Data, URLResponse).self) { gruppe in
            gruppe.addTask { try await netz.data(for: anfrage) }
            gruppe.addTask {
                try await Task.sleep(for: .seconds(frist))
                throw URLError(.timedOut)
            }
            defer { gruppe.cancelAll() }
            return try await gruppe.next()!
        }
    }

    private func anfrage(_ s: Sitzung, _ api: String, _ methode: String, _ felder: [(String, String)]) -> URLRequest {
        var r = URLRequest(url: s.adresse(api, 2, methode, felder))
        if let marke = s.marke { r.setValue(marke, forHTTPHeaderField: "X-SYNO-TOKEN") }
        return r
    }

    /// Führt `arbeit` aus und meldet sich bei abgelaufener Sitzung einmal neu an.
    private func mitSitzung<T>(_ arbeit: (Sitzung) async throws -> T) async throws -> T {
        let s = try await sitzung()
        do { return try await arbeit(s) } catch let f as DSMFehler where f.sitzungWeg {
            return try await arbeit(try await sitzung(statt: s.sid))
        }
    }

    private func rufen(_ api: String, _ methode: String, _ felder: [(String, String)] = []) async throws -> [String: Any] {
        try await mitSitzung { s in
            let (daten, _) = try await holen(anfrage(s, api, methode, felder), frist: 90)
            return try Antwort.lesen(daten)
        }
    }

    func freigaben() async throws -> [Eintrag] {
        let daten = try await rufen("SYNO.FileStation.List", "list_share")
        return (daten["shares"] as? [[String: Any]] ?? []).compactMap { fund in
            guard let name = fund["name"] as? String, let pfad = fund["path"] as? String else { return nil }
            return Eintrag(name: name, pfad: pfad, ordner: true)
        }
    }

    func inhalt(_ pfad: String, nurOrdner: Bool = false) async throws -> [Eintrag] {
        let daten = try await rufen("SYNO.FileStation.List", "list", [
            ("folder_path", Formular.json(pfad)), ("limit", "0"),
            ("filetype", Formular.json(nurOrdner ? "dir" : "all")),
            ("additional", Formular.json(["size", "time"]))])
        return (daten["files"] as? [[String: Any]] ?? []).compactMap(Eintrag.init(json:))
            // „@eaDir“ legt die DiskStation selbst für Vorschaubilder an.
            .filter { !$0.name.hasPrefix("@") && !$0.name.hasPrefix("#") && !$0.name.hasPrefix(".") }
    }

    func ordnerAnlegen(_ pfad: String) async throws {
        guard let strich = pfad.lastIndex(of: "/"), strich != pfad.startIndex else { return }
        _ = try await rufen("SYNO.FileStation.CreateFolder", "create", [
            ("folder_path", Formular.json([String(pfad[..<strich])])),
            ("name", Formular.json([String(pfad[pfad.index(after: strich)...])])),
            ("force_parent", "true")])
    }

    /// Prüfsumme einer Datei, von der DiskStation selbst berechnet.
    func md5(_ pfad: String) async throws -> String? {
        guard let auftrag = try await rufen("SYNO.FileStation.MD5", "start", [("file_path", Formular.json(pfad))])["taskid"] as? String else { return nil }
        for _ in 0..<240 {
            let stand = try await rufen("SYNO.FileStation.MD5", "status", [("taskid", Formular.json(auftrag))])
            if stand["finished"] as? Bool == true { return (stand["md5"] as? String)?.lowercased() }
            try await Task.sleep(for: .milliseconds(500))
        }
        return nil
    }

    func vorschau(_ pfad: String, gross: Bool) async throws -> Data {
        try await mitSitzung { s in
            let (daten, _) = try await netz.data(for: anfrage(s, "SYNO.FileStation.Thumb", "get", [
                ("path", Formular.json(pfad)), ("size", Formular.json(gross ? "large" : "small"))]))
            // Statt eines Bildes kommt im Fehlerfall JSON.
            if daten.first == UInt8(ascii: "{") { _ = try Antwort.lesen(daten) }
            return daten
        }
    }

    /// Lädt eine Datei in einen eigenen Ordner, damit sie ihren Namen behält.
    func herunterladen(_ eintrag: Eintrag) async throws -> URL {
        try await mitSitzung { s in
            let (ort, antwort) = try await netz.download(for: anfrage(s, "SYNO.FileStation.Download", "download", [
                ("path", Formular.json([eintrag.pfad])), ("mode", Formular.json("download"))]))
            if (antwort as? HTTPURLResponse)?.mimeType == "application/json", let daten = try? Data(contentsOf: ort) {
                _ = try Antwort.lesen(daten)
            }
            if let status = (antwort as? HTTPURLResponse)?.statusCode, status != 200 {
                throw Verbindungsfehler.unerwarteteAntwort(status)
            }
            let ordner = FileManager.default.temporaryDirectory.appendingPathComponent("Ansicht/" + UUID().uuidString)
            try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
            let ziel = ordner.appendingPathComponent(Ziel.sauber(eintrag.name))
            try FileManager.default.moveItem(at: ort, to: ziel)
            return ziel
        }
    }
}
