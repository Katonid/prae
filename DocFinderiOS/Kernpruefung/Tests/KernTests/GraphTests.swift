import XCTest
@testable import Kern
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Spielt Microsoft Graph nach — kein Netz, keine echten Konten.
final class Attrappe: Netz, Tokenquelle, @unchecked Sendable {
    /// Der Indexierer fragt mehrgleisig; ohne Schloss stürzt der Test ab und zu ab.
    private let schloss = NSLock()
    var antworten: [(Int, String, [String: String])] = []
    var anfragen: [URLRequest] = []
    var erneuert = 0
    var tokenFehler: Quellenfehler?
    var dateien: [String: String] = [:]

    func dazu(_ text: String) { dazu(200, text) }
    func dazu(_ code: Int, _ text: String, _ kopf: [String: String] = [:]) { antworten.append((code, text, kopf)) }
    func senden(_ a: URLRequest) async throws -> (Data, HTTPURLResponse) {
        schloss.withLock { anfragen.append(a) }
        let s = a.url!.absoluteString
        if let id = s.components(separatedBy: "/items/").dropFirst().first, dateien[id] != nil {
            return (Data("{\"@microsoft.graph.downloadUrl\":\"https://ablage.example/\(id)\"}".utf8), antwort(a, 200, [:]))
        }
        guard let (c, t, k) = schloss.withLock({ antworten.isEmpty ? nil : antworten.removeFirst() }) else {
            throw URLError(.notConnectedToInternet)
        }
        return (Data(t.utf8), antwort(a, c, k))
    }
    func laden(_ a: URLRequest) async throws -> (URL, HTTPURLResponse) {
        XCTAssertNil(a.value(forHTTPHeaderField: "Authorization"), "Das Token gehört nicht an den Ladelink")
        let u = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try Data((dateien[a.url!.lastPathComponent] ?? "").utf8).write(to: u)
        return (u, antwort(a, 200, [:]))
    }
    private func antwort(_ a: URLRequest, _ c: Int, _ k: [String: String]) -> HTTPURLResponse {
        HTTPURLResponse(url: a.url!, statusCode: c, httpVersion: nil, headerFields: k)!
    }
    func token(erneuern: Bool) async throws -> String {
        if let tokenFehler { throw tokenFehler }
        return schloss.withLock { if erneuern { erneuert += 1 }; return "t\(erneuert)" }
    }
}

final class GraphTests: Pruefling {
    private let netz = Attrappe()
    private func quelle(_ unter: String = "") -> GraphQuelle { GraphQuelle(netz: netz, tokens: netz, unterordner: unter, pause: { _ in }) }
    private func datei(_ id: String, _ name: String, _ ordner: String, c: String = "1") -> String {
        "{\"id\":\"\(id)\",\"name\":\"\(name)\",\"size\":9,\"file\":{},\"cTag\":\"\(c)\",\"webUrl\":\"https://x/\(id)\",\"parentReference\":{\"id\":\"\(ordner)\"},\"fileSystemInfo\":{\"lastModifiedDateTime\":\"2024-03-12T10:00:00Z\",\"createdDateTime\":\"2024-03-12T10:00:00.5Z\"}}"
    }
    private func ordner(_ id: String, _ name: String, _ eltern: String) -> String {
        "{\"id\":\"\(id)\",\"name\":\"\(name)\",\"folder\":{},\"parentReference\":{\"id\":\"\(eltern)\"}}"
    }
    private func seite(_ e: [String], weiter: Bool = false) -> String {
        "{\"value\":[\(e.joined(separator: ","))],\"@odata.\(weiter ? "nextLink" : "deltaLink")\":\"https://graph.microsoft.com/v1.0/\(weiter ? "seite2" : "delta?token=A")\"}"
    }
    private var pfade: [String] { get throws { var p: [String] = []; try index.leser.jede("SELECT pfad FROM dokumente ORDER BY pfad") { p.append($0.text(0)) }; return p } }

    private func grundbestand() async throws {
        netz.dateien = ["f1": "Fagott im Orchester", "f2": "Oboe solo", "f3": "Harfe"]
        // Der Ordner kommt absichtlich NACH der Datei.
        netz.dazu(seite(["{\"id\":\"r\",\"name\":\"root\",\"root\":{},\"folder\":{}}", datei("f1", "a.txt", "o1")], weiter: true))
        netz.dazu(seite([ordner("o1", "Musik", "r"), datei("f2", "b.txt", "r"), "{\"id\":\"n\",\"name\":\"Notizbuch\",\"package\":{},\"parentReference\":{\"id\":\"r\"}}"]))
    }

    func testVollUndDelta() async throws {
        try await grundbestand()
        let f = try await lauf(quelle()); XCTAssertEqual(f.phase, .fertig, f.meldung ?? "")
        XCTAssertEqual(try pfade, ["Musik/a.txt", "b.txt"])
        var t = try await namen("fagott"); XCTAssertEqual(t, ["a.txt"])
        // Ordner umbenannt, b gelöscht, c neu, a unverändert
        netz.dazu(seite([ordner("o1", "Klassik", "r"), "{\"id\":\"f2\",\"deleted\":{}}", datei("f3", "c.txt", "o1")]))
        let g = try await lauf(quelle()); XCTAssertEqual(g.gesamt, 1, "Nur die neue Datei wird geladen")
        XCTAssertEqual(try pfade, ["Klassik/a.txt", "Klassik/c.txt"])
        XCTAssertTrue(netz.anfragen.contains { $0.url!.absoluteString.hasSuffix("delta?token=A") })
        // Inhalt geändert (cTag)
        netz.dateien["f1"] = "Posaune"
        netz.dazu(seite([datei("f1", "a.txt", "o1", c: "2")])); try await lauf(quelle())
        t = try await namen("fagott"); XCTAssertEqual(t, [])
        t = try await namen("posaune"); XCTAssertEqual(t, ["a.txt"])
    }
    func testNeubeginnNach410() async throws {
        try await grundbestand(); try await lauf(quelle())
        netz.dazu(410, "{}"); try await grundbestand()
        let f = try await lauf(quelle()); XCTAssertEqual(f.phase, .fertig); XCTAssertEqual(f.gesamt, 0)
        XCTAssertEqual(try pfade.count, 2)
    }
    func testDrosselungUndAblauf() async throws {
        netz.dazu(429, "", ["Retry-After": "3"]); netz.dazu(503, ""); netz.dazu(401, "")
        try await grundbestand()
        let f = try await lauf(quelle()); XCTAssertEqual(f.phase, .fertig, f.meldung ?? ""); XCTAssertEqual(netz.erneuert, 1)
        // Anmeldung endgültig abgelaufen: klare Meldung, Index bleibt.
        netz.tokenFehler = .anmeldungNoetig
        let g = try await lauf(quelle()); XCTAssertEqual(g.phase, .fehler); XCTAssertTrue(g.meldung!.contains("neu anmelden"))
        let t = try await namen("oboe"); XCTAssertEqual(t, ["b.txt"])
    }
    func testNurTeilordner() async throws {
        try await grundbestand(); try await lauf(quelle("Musik"))
        XCTAssertEqual(try pfade, ["Musik/a.txt"])
        // Ordner wird umbenannt → Vollabfrage, danach liegt nichts mehr darin
        netz.dazu(seite([ordner("o1", "Archiv", "r")]))
        netz.dazu(seite(["{\"id\":\"r\",\"root\":{},\"folder\":{}}", ordner("o1", "Archiv", "r"), datei("f1", "a.txt", "o1")]))
        try await lauf(quelle("Musik")); XCTAssertEqual(try pfade, [])
    }
    func testTokenGehtNurAnMicrosoft() async throws {
        netz.dazu("{\"value\":[],\"@odata.nextLink\":\"https://boese.example/x\"}")
        let f = try await lauf(quelle()); XCTAssertEqual(f.phase, .fehler)
        XCTAssertTrue(netz.anfragen.allSatisfy { $0.url!.host == "graph.microsoft.com" })
    }
    func testAnmeldung() async throws {
        let s = MicrosoftOAuth.anmeldeseite(app: "id", pruefwort: "p", zustand: "z", art: .privat).absoluteString
        XCTAssertTrue(s.contains("code_challenge_method=S256") && s.contains("Files.Read%20") && !s.contains("ReadWrite"))
        XCTAssertEqual(try MicrosoftOAuth.code(aus: URL(string: "docfinder://anmeldung?code=c1&state=z")!, zustand: "z"), "c1")
        XCTAssertThrowsError(try MicrosoftOAuth.code(aus: URL(string: "docfinder://anmeldung?code=c1&state=fremd")!, zustand: "z"))
        XCTAssertThrowsError(try MicrosoftOAuth.code(aus: URL(string: "docfinder://anmeldung?error=access_denied&error_description=AADSTS90094")!, zustand: "z")) {
            XCTAssertEqual($0 as? Quellenfehler, .adminFreigabe)
        }
        netz.dazu(400, "{\"error\":\"invalid_grant\",\"error_description\":\"AADSTS70008 abgelaufen\"}")
        XCTAssertTrue(s.hasPrefix("https://login.microsoftonline.com/consumers/"))
        // Anmeldung aus 1.0.0 ohne Kontoart bleibt lesbar.
        XCTAssertNil(try JSONDecoder().decode(MicrosoftOAuth.Token.self, from: Data("{\"zugriff\":\"a\",\"erneuerung\":\"b\",\"ablauf\":0}".utf8)).art)
        let alt = MicrosoftOAuth.Token(zugriff: "a", erneuerung: "b", ablauf: 0, art: .privat)
        do { _ = try await MicrosoftOAuth.erneuern(alt, app: "id", netz: netz); XCTFail() } catch { XCTAssertEqual(error as? Quellenfehler, .anmeldungNoetig) }
        netz.dazu("{\"access_token\":\"neu\",\"expires_in\":3600}")
        let t = try await MicrosoftOAuth.erneuern(alt, app: "id", netz: netz)
        XCTAssertEqual(t.erneuerung, "b"); XCTAssertTrue(t.gueltig)
    }
}
