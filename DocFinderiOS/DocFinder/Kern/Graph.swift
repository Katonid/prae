import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Netzzugang — im Prüfstand durch eine Attrappe ersetzt.
protocol Netz: Sendable {
    func senden(_ anfrage: URLRequest) async throws -> (Data, HTTPURLResponse)
    /// Lädt in eine Datei, die danach dem Aufrufer gehört.
    func laden(_ anfrage: URLRequest) async throws -> (URL, HTTPURLResponse)
}

protocol Tokenquelle: Sendable {
    /// Gültiges Zugriffstoken; `erneuern` erzwingt ein frisches.
    func token(erneuern: Bool) async throws -> String
}

/// Anmeldung bei Microsoft: Authorization Code Flow mit PKCE, ohne Geheimnis
/// in der App. Das Kennwort sieht nur Microsofts eigene Anmeldeseite.
enum MicrosoftOAuth {
    static let umleitung = "docfinder://anmeldung"
    /// Nur Lesen der EIGENEN Dateien; offline_access für das stille Erneuern.
    static let rechte = "https://graph.microsoft.com/Files.Read https://graph.microsoft.com/User.Read offline_access"
    /// Welche Konten Microsofts Anmeldeseite annimmt. Getrennt statt „common“:
    /// Nur so landet man mit einer privaten Adresse sicher beim privaten
    /// Konto, und Registrierungen „nur persönliche Konten“ funktionieren.
    enum Kontoart: String, Codable, Sendable { case privat = "consumers", arbeit = "organizations" }
    private static func stamm(_ art: Kontoart?) -> String { "https://login.microsoftonline.com/\(art?.rawValue ?? "common")/oauth2/v2.0/" }

    struct Token: Codable, Equatable, Sendable {
        var zugriff: String
        var erneuerung: String
        var ablauf: Double
        /// Fehlt bei Anmeldungen aus 1.0.0.
        var art: Kontoart?
        var gueltig: Bool { ablauf - 120 > Date().timeIntervalSince1970 }
    }

    static func base64url(_ b: [UInt8]) -> String {
        Data(b).base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    static func zufall() -> String {
        var g = SystemRandomNumberGenerator()
        return base64url((0..<32).map { _ in UInt8.random(in: 0...255, using: &g) })
    }

    static func nachweis(_ pruefwort: String) -> String { base64url(Pruefsumme.von(Data(pruefwort.utf8))) }

    static func anmeldeseite(app: String, pruefwort: String, zustand: String, art: Kontoart) -> URL {
        var u = URLComponents(string: stamm(art) + "authorize")!
        u.queryItems = [
            .init(name: "client_id", value: app), .init(name: "response_type", value: "code"),
            .init(name: "redirect_uri", value: umleitung), .init(name: "response_mode", value: "query"),
            .init(name: "scope", value: rechte), .init(name: "state", value: zustand),
            .init(name: "code_challenge", value: nachweis(pruefwort)), .init(name: "code_challenge_method", value: "S256"),
            .init(name: "prompt", value: "select_account"),
        ]
        return u.url!
    }

    /// Liest den Rückruf; prüft, dass er zu DIESER Anmeldung gehört.
    static func code(aus rueckruf: URL, zustand: String) throws -> String {
        let felder = Dictionary((URLComponents(url: rueckruf, resolvingAgainstBaseURL: false)?.queryItems ?? [])
            .map { ($0.name, $0.value ?? "") }) { a, _ in a }
        if let f = felder["error"] { throw fehler(f, felder["error_description"] ?? "") }
        guard felder["state"] == zustand, let code = felder["code"], !code.isEmpty else {
            throw Quellenfehler.abgelehnt("Die Antwort der Anmeldung war ungültig.")
        }
        return code
    }

    private static func tokenanfrage(_ felder: [String: String], _ art: Kontoart?) -> URLRequest {
        var a = URLRequest(url: URL(string: stamm(art) + "token")!)
        a.httpMethod = "POST"
        a.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        var erlaubt = CharacterSet.alphanumerics
        erlaubt.insert(charactersIn: "-._~")
        a.httpBody = Data(felder.map { "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters: erlaubt) ?? "")" }
            .joined(separator: "&").utf8)
        return a
    }

    static func einloesen(_ code: String, app: String, pruefwort: String, art: Kontoart, netz: any Netz) async throws -> Token {
        try await token(tokenanfrage(["client_id": app, "grant_type": "authorization_code", "code": code,
                                      "redirect_uri": umleitung, "code_verifier": pruefwort, "scope": rechte], art), alt: nil, art, netz)
    }

    static func erneuern(_ alt: Token, app: String, netz: any Netz) async throws -> Token {
        try await token(tokenanfrage(["client_id": app, "grant_type": "refresh_token", "refresh_token": alt.erneuerung,
                                      "scope": rechte], alt.art), alt: alt, alt.art, netz)
    }

    private static func token(_ a: URLRequest, alt: Token?, _ art: Kontoart?, _ netz: any Netz) async throws -> Token {
        struct Antwort: Decodable {
            var access_token: String?, refresh_token: String?, expires_in: Double?, error: String?, error_description: String?
        }
        let (d, antwort) = try await netz.senden(a)
        guard let j = try? JSONDecoder().decode(Antwort.self, from: d) else {
            throw Quellenfehler.nichtErreichbar("Die Anmeldung antwortet nicht (\(antwort.statusCode))")
        }
        if let f = j.error { throw fehler(f, j.error_description ?? "") }
        guard let z = j.access_token, let e = j.refresh_token ?? alt?.erneuerung else { throw Quellenfehler.anmeldungNoetig }
        return Token(zugriff: z, erneuerung: e, ablauf: Date().timeIntervalSince1970 + (j.expires_in ?? 3000), art: art)
    }

    /// Microsofts Fehlernummern in Sätze, mit denen man etwas anfangen kann.
    static func fehler(_ art: String, _ text: String) -> Quellenfehler {
        if ["AADSTS90094", "AADSTS65001", "AADSTS90093", "AADSTS900941"].contains(where: text.contains) { return .adminFreigabe }
        if art == "access_denied" { return .abgelehnt("Die Anmeldung wurde abgebrochen.") }
        if art == "invalid_grant" || art == "interaction_required" || art == "login_required" { return .anmeldungNoetig }
        if art == "unauthorized_client" || art == "invalid_client" || text.contains("AADSTS700016") {
            return .abgelehnt("Microsoft kennt die eingetragene Anwendungs-ID nicht. Bitte in den Einstellungen prüfen.")
        }
        return .abgelehnt("Microsoft lehnt die Anmeldung ab (\(art)).")
    }
}

/// Ein OneDrive-Konto, direkt über Microsoft Graph gelesen — ohne dass die
/// Dateien dauerhaft auf dem Gerät liegen.
struct GraphQuelle: Quellenanbieter {
    var netz: any Netz
    var tokens: any Tokenquelle
    /// Nur Dateien unterhalb dieses Ordners („Schule/Klasse 7“); leer = alles.
    var unterordner = ""
    var pause: @Sendable (Double) async throws -> Void = { try await Task.sleep(nanoseconds: UInt64($0 * 1e9)) }

    static let stamm = "https://graph.microsoft.com/v1.0"
    private static let felder = "id,name,size,file,folder,root,package,deleted,parentReference,cTag,fileSystemInfo,webUrl"

    struct Eintrag: Decodable {
        struct Leer: Decodable {}
        struct Eltern: Decodable { var id: String? }
        struct Zeiten: Decodable { var createdDateTime: String?; var lastModifiedDateTime: String? }
        var id: String
        var name: String?
        var size: Int64?
        var file: Leer?, folder: Leer?, root: Leer?, package: Leer?, deleted: Leer?
        var parentReference: Eltern?
        var cTag: String?
        var fileSystemInfo: Zeiten?
        var webUrl: String?
    }
    private struct Seite: Decodable {
        var value: [Eintrag]
        var nextLink: String?, deltaLink: String?
        enum CodingKeys: String, CodingKey { case value, nextLink = "@odata.nextLink", deltaLink = "@odata.deltaLink" }
    }
    private struct Neubeginn: Error {}

    // MARK: Anfragen

    private func anfrage(_ url: String) throws -> URLRequest {
        // Das Token geht nur an Microsoft, auch wenn ein Folgelink anderes sagt.
        guard let u = URL(string: url), u.scheme == "https", u.host == "graph.microsoft.com" else {
            throw Quellenfehler.abgelehnt("Unerwartete Antwort von OneDrive")
        }
        return URLRequest(url: u)
    }

    private func abrufen(_ url: String) async throws -> Data {
        var erneuert = false, versuch = 0
        while true {
            try Task.checkCancellation()
            var a = try anfrage(url)
            a.setValue("Bearer \(try await tokens.token(erneuern: false))", forHTTPHeaderField: "Authorization")
            let (d, antwort): (Data, HTTPURLResponse)
            do { (d, antwort) = try await netz.senden(a) }
            catch let e as URLError { throw Quellenfehler.nichtErreichbar(e.code == .notConnectedToInternet ? "Keine Internetverbindung" : "OneDrive antwortet nicht") }
            switch antwort.statusCode {
            case 200..<300: return d
            case 401:
                if erneuert { throw Quellenfehler.anmeldungNoetig }
                erneuert = true
                _ = try await tokens.token(erneuern: true)
            case 403: throw Quellenfehler.abgelehnt("OneDrive verweigert den Zugriff")
            case 404: throw Quellenfehler.abgelehnt("In OneDrive nicht mehr vorhanden")
            case 410: throw Neubeginn()
            case 429, 500...599:
                versuch += 1
                guard versuch <= 6 else { throw Quellenfehler.nichtErreichbar("OneDrive ist überlastet (\(antwort.statusCode))") }
                let warten = antwort.value(forHTTPHeaderField: "Retry-After").flatMap(Double.init) ?? pow(2, Double(versuch))
                try await pause(min(120, max(1, warten)))
            default: throw Quellenfehler.abgelehnt("OneDrive meldet Fehler \(antwort.statusCode)")
            }
        }
    }

    // MARK: Abgleich (Delta)

    func abgleichen(mit index: Indexdatenbank, meldung: @escaping @Sendable (Int) -> Void) async throws {
        let filter = unterordner.trimmingCharacters(in: CharacterSet(charactersIn: "/ ")).precomposedStringWithCanonicalMapping
        let alterLink = index.gemerkt("deltaFilter") == filter ? index.gemerkt("deltaLink") ?? "" : ""
        if !alterLink.isEmpty {
            do {
                let (eintraege, link) = try await runde(alterLink, meldung)
                if try anwenden(eintraege, link, filter, vollstaendig: false, index) { return }
            } catch is Neubeginn {}      // 410: Microsoft verlangt eine neue Vollabfrage
        }
        do {
            let (eintraege, link) = try await runde("\(Self.stamm)/me/drive/root/delta?$select=\(Self.felder)&$top=500", meldung)
            _ = try anwenden(eintraege, link, filter, vollstaendig: true, index)
        } catch is Neubeginn { throw Quellenfehler.nichtErreichbar("OneDrive hat die Abfrage abgebrochen. Bitte später erneut versuchen.") }
    }

    private func runde(_ start: String, _ meldung: @Sendable (Int) -> Void) async throws -> ([Eintrag], String) {
        var alle: [Eintrag] = [], url = start
        while true {
            let seite: Seite
            let d = try await abrufen(url)
            do { seite = try JSONDecoder().decode(Seite.self, from: d) }
            catch { throw Quellenfehler.abgelehnt("Unerwartete Antwort von OneDrive") }
            alle += seite.value
            meldung(alle.count)
            if let w = seite.nextLink { url = w; continue }
            guard let link = seite.deltaLink else { throw Quellenfehler.abgelehnt("Unvollständige Antwort von OneDrive") }
            return (alle, link)
        }
    }

    /// `false`: Es wurde ein Ordner bewegt, während nur ein Teilordner
    /// indiziert wird — dann ist eine Vollabfrage nötig.
    private func anwenden(_ eintraege: [Eintrag], _ link: String, _ filter: String, vollstaendig: Bool,
                          _ index: Indexdatenbank) throws -> Bool {
        try index.db.vorgang {
            // Derselbe Eintrag kann mehrfach kommen; der letzte gilt.
            var letzte: [String: Eintrag] = [:]
            var folge: [String] = []
            for e in eintraege { if letzte.updateValue(e, forKey: e.id) == nil { folge.append(e.id) } }

            var ordner: [String: (eltern: String, name: String)] = [:]
            if vollstaendig { try index.db.tu("DELETE FROM ordner") }
            else { try index.db.jede("SELECT id, eltern, name FROM ordner") { ordner[$0.text(0)] = ($0.text(1), $0.text(2)) } }

            var ordnerBewegt = false
            var geloescht: [String] = []
            for id in folge {
                let e = letzte[id]!
                if e.deleted != nil {
                    if ordner.removeValue(forKey: id) != nil { try index.db.tu("DELETE FROM ordner WHERE id=?", id) }
                    geloescht.append(id)
                } else if e.root != nil || e.folder != nil {
                    let neu = e.root != nil ? ("", "") : (e.parentReference?.id ?? "", (e.name ?? "").precomposedStringWithCanonicalMapping)
                    if let alt = ordner[id], alt != neu { ordnerBewegt = true }
                    ordner[id] = neu
                    try index.db.tu("INSERT OR REPLACE INTO ordner VALUES(?,?,?)", id, neu.0, neu.1)
                }
            }
            if ordnerBewegt, !filter.isEmpty { return false }

            var fertig: [String: String] = [:]
            func pfad(_ id: String, _ tiefe: Int = 0) -> String? {
                if let p = fertig[id] { return p }
                guard tiefe < 100, let o = ordner[id] else { return nil }
                if o.name.isEmpty { fertig[id] = ""; return "" }
                guard let oben = pfad(o.eltern, tiefe + 1) else { return nil }
                let p = oben.isEmpty ? o.name : oben + "/" + o.name
                fertig[id] = p
                return p
            }

            var funde: [Fund] = [], eltern: [String: String] = [:]
            for id in folge {
                let e = letzte[id]!
                guard e.deleted == nil, e.file != nil, e.package == nil, let name = e.name else { continue }
                let e0 = e.parentReference?.id ?? ""
                let ort = pfad(e0) ?? ""
                let voll = (ort.isEmpty ? name : ort + "/" + name).precomposedStringWithCanonicalMapping
                guard Pfad.liegt(voll, in: filter) else { geloescht.append(id); continue }
                eltern[id] = e0
                funde.append(Fund(pfad: voll, groesse: e.size ?? 0, geaendert: Self.zeit(e.fileSystemInfo?.lastModifiedDateTime),
                                  erstellt: Self.zeit(e.fileSystemInfo?.createdDateTime), kennung: id, fassung: e.cTag ?? "",
                                  link: e.webUrl ?? ""))
            }
            if vollstaendig { try index.bestandUebernehmen(funde, eltern: eltern) }
            else {
                try index.aenderungenUebernehmen(funde, geloescht: geloescht, eltern: eltern)
                if ordnerBewegt { try index.pfadeNeuBilden { pfad($0) } }
            }
            try index.merken("deltaLink", link)
            try index.merken("deltaFilter", filter)
            return true
        }
    }

    static func zeit(_ s: String?) -> Double {
        guard let s else { return 0 }
        let f = ISO8601DateFormatter()
        if let d = f.date(from: s) { return d.timeIntervalSince1970 }
        f.formatOptions.insert(.withFractionalSeconds)
        return f.date(from: s)?.timeIntervalSince1970 ?? 0
    }

    // MARK: Einzelne Datei

    func bereitstellen(_ d: Dokument) async throws -> Bereitgestellt {
        struct Ort: Decodable {
            var url: String?
            enum CodingKeys: String, CodingKey { case url = "@microsoft.graph.downloadUrl" }
        }
        let id = d.kennung.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
        let antwort: Data
        do { antwort = try await abrufen("\(Self.stamm)/me/drive/items/\(id)") }
        catch is Neubeginn { throw Quellenfehler.abgelehnt("In OneDrive nicht mehr vorhanden") }
        // Der Ladelink ist vorab freigegeben und braucht KEIN Token.
        guard let ort = try? JSONDecoder().decode(Ort.self, from: antwort), let s = ort.url, let u = URL(string: s), u.scheme == "https" else {
            throw Quellenfehler.abgelehnt("OneDrive stellt die Datei nicht bereit")
        }
        let datei: URL, kopf: HTTPURLResponse
        do { (datei, kopf) = try await netz.laden(URLRequest(url: u)) }
        catch let e as URLError where e.code == .cancelled { throw CancellationError() }
        catch is URLError { throw Quellenfehler.nichtErreichbar("Die Übertragung aus OneDrive ist abgebrochen") }
        guard (200..<300).contains(kopf.statusCode) else {
            try? FileManager.default.removeItem(at: datei)
            throw Quellenfehler.nichtErreichbar("OneDrive meldet Fehler \(kopf.statusCode)")
        }
        return Bereitgestellt(url: datei) { try? FileManager.default.removeItem(at: datei) }
    }

    /// Anzeigename des angemeldeten Kontos.
    static func kontoname(_ netz: any Netz, token: String) async throws -> (id: String, name: String) {
        struct Ich: Decodable { var id: String; var displayName: String?; var userPrincipalName: String?; var mail: String? }
        var a = URLRequest(url: URL(string: stamm + "/me")!)
        a.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (d, _) = try await netz.senden(a)
        guard let i = try? JSONDecoder().decode(Ich.self, from: d) else { throw Quellenfehler.abgelehnt("Das Konto ließ sich nicht lesen") }
        return (i.id, i.mail ?? i.userPrincipalName ?? i.displayName ?? "OneDrive")
    }
}
