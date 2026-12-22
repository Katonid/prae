import Foundation
import Security

/// Zugangsdaten liegen ausschließlich im Schlüsselbund, nur auf DIESEM Gerät.
enum Schluesselbund {
    private static func grund(_ konto: String) -> [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: "de.familie.docfinder.microsoft", kSecAttrAccount: konto,
         kSecUseDataProtectionKeychain: true]
    }
    static func lesen(_ konto: String) -> Data? {
        var g = grund(konto)
        g[kSecReturnData] = true
        var ergebnis: CFTypeRef?
        return SecItemCopyMatching(g as CFDictionary, &ergebnis) == errSecSuccess ? ergebnis as? Data : nil
    }
    static func schreiben(_ konto: String, _ daten: Data) throws {
        let neu: [CFString: Any] = [kSecValueData: daten, kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        var s = SecItemUpdate(grund(konto) as CFDictionary, neu as CFDictionary)
        if s == errSecItemNotFound { s = SecItemAdd(grund(konto).merging(neu) { $1 } as CFDictionary, nil) }
        guard s == errSecSuccess else { throw Quellenfehler.abgelehnt("Der Schlüsselbund nimmt die Anmeldung nicht an (\(s)).") }
    }
    static func loeschen(_ konto: String) { SecItemDelete(grund(konto) as CFDictionary) }
}

/// Netz ohne Zwischenspeicher und Cookies — vertrauliche Dateien sollen keine
/// Spuren auf der Platte lassen.
struct Netzwerk: Netz {
    static let sitzung: URLSession = {
        let k = URLSessionConfiguration.ephemeral
        k.urlCache = nil
        k.timeoutIntervalForRequest = 60
        k.timeoutIntervalForResource = 1800
        k.httpMaximumConnectionsPerHost = 4
        return URLSession(configuration: k)
    }()

    func senden(_ a: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (d, r) = try await Self.sitzung.data(for: a)
        guard let h = r as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        return (d, h)
    }
    func laden(_ a: URLRequest) async throws -> (URL, HTTPURLResponse) {
        let (u, r) = try await Self.sitzung.download(for: a)
        guard let h = r as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        let ziel = FileManager.default.temporaryDirectory.appendingPathComponent("laden-\(UUID().uuidString)")
        try FileManager.default.moveItem(at: u, to: ziel)
        return (ziel, h)
    }
}

/// Hält das Token eines Kontos frisch. Gleichzeitige Anfragen teilen sich
/// EINE Erneuerung — Microsoft tauscht das Erneuerungstoken jedes Mal aus.
actor Kontotoken: Tokenquelle {
    private static let schloss = NSLock()
    nonisolated(unsafe) private static var alle: [String: Kontotoken] = [:]

    static func fuer(_ konto: String) -> Kontotoken {
        schloss.lock(); defer { schloss.unlock() }
        if let k = alle[konto] { return k }
        let k = Kontotoken(konto: konto)
        alle[konto] = k
        return k
    }

    private let konto: String
    private var laufend: Task<MicrosoftOAuth.Token, Error>?
    private init(konto: String) { self.konto = konto }

    static func ablegen(_ t: MicrosoftOAuth.Token, _ konto: String) throws {
        try Schluesselbund.schreiben(konto, JSONEncoder().encode(t))
    }

    func token(erneuern: Bool) async throws -> String {
        if let laufend { return try await laufend.value.zugriff }
        guard let d = Schluesselbund.lesen(konto), let t = try? JSONDecoder().decode(MicrosoftOAuth.Token.self, from: d) else {
            throw Quellenfehler.anmeldungNoetig
        }
        if t.gueltig, !erneuern { return t.zugriff }
        let konto = konto
        let aufgabe = Task {
            do {
                let neu = try await MicrosoftOAuth.erneuern(t, app: MicrosoftEinstellung.app, netz: Netzwerk())
                try Self.ablegen(neu, konto)
                return neu
            } catch is URLError { throw Quellenfehler.nichtErreichbar("Keine Verbindung zu Microsoft") }
        }
        laufend = aufgabe
        defer { laufend = nil }
        return try await aufgabe.value.zugriff
    }
}

/// Die Anwendungs-ID aus der eigenen Registrierung bei Microsoft. Sie ist
/// KEIN Geheimnis — sie sagt nur, welche App fragt.
enum MicrosoftEinstellung {
    static let schluessel = "microsoftAnwendung"
    static var app: String { (UserDefaults.standard.string(forKey: schluessel) ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
    static var eingerichtet: Bool { UUID(uuidString: app) != nil }
}
