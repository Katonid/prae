import Foundation
import Network

enum Mailfehler: Error, LocalizedError, Equatable {
    case nichtErreichbar(String), anmeldung(String), abgelehnt(String), unverstanden(String), zeit
    /// Nach dem Abschicken riss die Verbindung: Es ist offen, ob die Mail ankam.
    case versandUnklar

    var errorDescription: String? {
        switch self {
        case .nichtErreichbar(let s): "Keine Verbindung zu \(s)."
        case .anmeldung(let s): "Der Server nimmt die Anmeldung nicht an. Bitte Benutzername und (App-)Passwort prüfen.\(s.isEmpty ? "" : "\nAntwort: \(s)")"
        case .abgelehnt(let s): "Der Server lehnt ab: \(s)"
        case .unverstanden(let s): "Unerwartete Antwort des Servers: \(s)"
        case .zeit: "Der Server antwortet nicht."
        case .versandUnklar: "Die Verbindung riss beim Abschicken ab. Die Mail kann trotzdem angekommen sein – bitte erst im Ordner „Gesendet“ nachsehen, bevor du sie erneut schickst."
        }
    }
}

enum Absicherung: Sendable {
    /// Sofort verschlüsselt (993, 465).
    case tls
    /// SMTP auf 587: erst Klartext-Begrüßung, dann verschlüsselt.
    case starttls
    /// Nur für den Prüfserver auf diesem Gerät, siehe `Absicherung.fuer`.
    case keine

    static func fuer(server: String, port: Int) -> Absicherung {
        #if DEBUG
        if server == "localhost" { return .keine }
        #endif
        return port == 587 || port == 25 ? .starttls : .tls
    }
}

/// Eine zeilenweise gelesene Verbindung. Zertifikate prüft das System; eine
/// unverschlüsselte Verbindung nach draußen gibt es nicht.
/// Immer nur EIN Aufrufer zugleich — dafür sorgen die Besitzer.
final class Leitung: @unchecked Sendable {
    private let verbindung: NWConnection
    private let schlange = DispatchQueue(label: "leitung")
    private var puffer: [UInt8] = []
    private var stelle = 0
    private let wirt: String
    private static let frist: TimeInterval = 60
    /// Beim Horchen auf neue Mails schweigt der Server lange.
    var geduld: TimeInterval = Leitung.frist

    init(server: String, port: Int, absicherung: Absicherung) throws {
        guard let p = NWEndpoint.Port(rawValue: UInt16(clamping: port)), port > 0, !server.isEmpty else { throw Mailfehler.nichtErreichbar(server) }
        wirt = server
        let tcp = NWProtocolTCP.Options()
        tcp.connectionTimeout = 20
        tcp.enableKeepalive = true
        let parameter: NWParameters
        switch absicherung {
        case .keine: parameter = NWParameters(tls: nil, tcp: tcp)
        case .tls: parameter = NWParameters(tls: NWProtocolTLS.Options(), tcp: tcp)
        case .starttls:
            parameter = NWParameters(tls: NWProtocolTLS.Options(), tcp: tcp)
            // Ans Ende = UNTER die Verschlüsselung.
            parameter.defaultProtocolStack.applicationProtocols.append(NWProtocolFramer.Options(definition: StartTLS.definition))
        }
        verbindung = NWConnection(host: NWEndpoint.Host(server), port: p, using: parameter)
    }

    func oeffnen() async throws {
        let wirt = wirt
        try await mitFrist(30) { [self] in
            try await withCheckedThrowingContinuation { (w: CheckedContinuation<Void, Error>) in
                let erledigt = Merker()
                verbindung.stateUpdateHandler = { [verbindung] stand in
                    guard !erledigt.an else { return }
                    switch stand {
                    case .ready: erledigt.an = true; w.resume()
                    case .failed, .waiting:
                        erledigt.an = true; verbindung.cancel()
                        w.resume(throwing: Mailfehler.nichtErreichbar(wirt))
                    case .cancelled: erledigt.an = true; w.resume(throwing: Mailfehler.nichtErreichbar(wirt))
                    default: break
                    }
                }
                verbindung.start(queue: schlange)
            }
        }
    }

    func schliessen() { verbindung.cancel() }

    func senden(_ daten: Data) async throws {
        let wirt = wirt
        // Große Anhänge brauchen auf langsamen Leitungen ihre Zeit.
        try await mitFrist(Self.frist + Double(daten.count) / 20_000) { [verbindung] in
            try await withCheckedThrowingContinuation { (w: CheckedContinuation<Void, Error>) in
                verbindung.send(content: daten, completion: .contentProcessed { f in
                    if f != nil { w.resume(throwing: Mailfehler.nichtErreichbar(wirt)) } else { w.resume() }
                })
            }
        }
    }
    func senden(_ zeile: String) async throws { try await senden(Data((zeile + "\r\n").utf8)) }

    private func nachladen() async throws {
        if stelle > 1 << 20 || stelle == puffer.count { puffer.removeFirst(stelle); stelle = 0 }
        let wirt = wirt
        let neu: Data = try await mitFrist(geduld) { [verbindung] in
            try await withCheckedThrowingContinuation { (w: CheckedContinuation<Data, Error>) in
                verbindung.receive(minimumIncompleteLength: 1, maximumLength: 1 << 18) { d, _, _, _ in
                    if let d, !d.isEmpty { w.resume(returning: d) } else { w.resume(throwing: Mailfehler.nichtErreichbar(wirt)) }
                }
            }
        }
        puffer.append(contentsOf: neu)
    }

    /// Eine Zeile ohne Zeilenende.
    func zeile() async throws -> [UInt8] {
        var ab = stelle
        while true {
            if let ende = puffer[ab...].firstIndex(of: 10) {
                var z = puffer[stelle..<ende]
                stelle = ende + 1
                if z.last == 13 { z = z.dropLast() }
                return Array(z)
            }
            let gelesen = puffer.count - stelle
            if gelesen > 64 << 20 { throw Mailfehler.unverstanden("endlose Zeile") }
            try await nachladen()
            ab = stelle + gelesen
        }
    }

    func bytes(_ n: Int) async throws -> [UInt8] {
        while puffer.count - stelle < n { try await nachladen() }
        defer { stelle += n }
        return Array(puffer[stelle..<(stelle + n)])
    }

    /// Nach Ablauf wird die Verbindung gekappt — damit endet auch der Aufruf,
    /// der auf sie wartet. Ebenso bei Abbruch der Aufgabe.
    private func mitFrist<T: Sendable>(_ sekunden: TimeInterval, _ arbeit: @escaping @Sendable () async throws -> T) async throws -> T {
        try Task.checkCancellation()
        let abgelaufen = Merker()
        let verbindung = verbindung
        let wecker = DispatchWorkItem { abgelaufen.an = true; verbindung.cancel() }
        schlange.asyncAfter(deadline: .now() + sekunden, execute: wecker)
        defer { wecker.cancel() }
        do {
            return try await withTaskCancellationHandler { try await arbeit() } onCancel: { verbindung.cancel() }
        } catch {
            try Task.checkCancellation()
            throw abgelaufen.an ? Mailfehler.zeit : error
        }
    }
    private final class Merker: @unchecked Sendable { var an = false }
}

/// STARTTLS: liegt unter der Verschlüsselung, erledigt das kurze
/// Klartext-Gespräch und reicht danach alles unverändert durch. Zugangsdaten
/// gehen nie durch den Klartextteil.
private final class StartTLS: NWProtocolFramerImplementation {
    static let label = "STARTTLS"
    static let definition = NWProtocolFramer.Definition(implementation: StartTLS.self)
    private var schritt = 0
    private var puffer: [UInt8] = []

    required init(framer: NWProtocolFramer.Instance) {}
    func start(framer: NWProtocolFramer.Instance) -> NWProtocolFramer.StartResult { .willMarkReady }

    func handleInput(framer: NWProtocolFramer.Instance) -> Int {
        while schritt < 3 {
            var neu = 0
            let da = framer.parseInput(minimumIncompleteLength: 1, maximumLength: 1 << 14) { p, _ in
                neu = p?.count ?? 0
                if let p { puffer.append(contentsOf: p) }
                return neu
            }
            guard da, neu > 0 else { return 1 }
            while schritt < 3, let ende = puffer.firstIndex(of: 10) {
                let zeile = String(decoding: puffer[..<ende], as: UTF8.self)
                puffer.removeFirst(ende + 1)
                // „250-…“ heißt: Es folgen weitere Zeilen.
                if zeile.dropFirst(3).first == "-" { continue }
                switch (schritt, zeile.prefix(3)) {
                case (0, "220"): schritt = 1; framer.writeOutput(data: Data("EHLO localhost\r\n".utf8))
                case (1, "250"): schritt = 2; framer.writeOutput(data: Data("STARTTLS\r\n".utf8))
                case (2, "220"):
                    // Was jetzt noch im Klartext dahinter steht, hat jemand
                    // eingeschleust — nie an die verschlüsselte Seite geben.
                    guard puffer.isEmpty else { framer.markFailed(error: .posix(.EPROTO)); return 0 }
                    schritt = 3
                    framer.passThroughInput()
                    framer.passThroughOutput()
                    framer.markReady()
                    return 0
                default: framer.markFailed(error: .posix(.EPROTO)); return 0
                }
            }
        }
        return 0
    }
    func handleOutput(framer: NWProtocolFramer.Instance, message: NWProtocolFramer.Message, messageLength: Int, isComplete: Bool) {}
    func wakeup(framer: NWProtocolFramer.Instance) {}
    func stop(framer: NWProtocolFramer.Instance) -> Bool { true }
    func cleanup(framer: NWProtocolFramer.Instance) {}
}
