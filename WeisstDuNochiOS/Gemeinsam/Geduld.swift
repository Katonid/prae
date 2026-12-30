import CloudKit

/// iCloud lehnt vieles nur für den Augenblick ab, vor allem wenn zwei Geräte gleichzeitig in
/// denselben Bereich schreiben („Sync zone CAS Op-Lock failed"). Das ist kein Fehler für den
/// Nutzer, sondern die Bitte, es gleich noch einmal zu versuchen.
enum Geduld {
    /// Der aussagekräftige Fehler: In einem Bündel tragen die übrigen nur `batchRequestFailed`.
    static func kern(_ fehler: Error) -> Error {
        guard let ck = fehler as? CKError, ck.code == .partialFailure, let teile = ck.partialErrorsByItemID?.values else { return fehler }
        return teile.first { ($0 as? CKError)?.code != .batchRequestFailed } ?? teile.first ?? fehler
    }

    static func voruebergehend(_ fehler: Error) -> Bool {
        guard let ck = kern(fehler) as? CKError else { return false }
        switch ck.code {
        case .zoneBusy, .serviceUnavailable, .requestRateLimited, .networkFailure, .networkUnavailable,
             .serverResponseLost, .batchRequestFailed: return true
        default: return ck.retryAfterSeconds != nil
        }
    }

    /// Nennt iCloud eine Wartezeit, gilt die. Sonst länger werdende Pausen mit Zufall,
    /// damit zwei Geräte nicht im Gleichschritt wieder aneinandergeraten.
    static func pause(_ fehler: Error, versuch: Int) -> Double {
        if let s = (kern(fehler) as? CKError)?.retryAfterSeconds ?? (fehler as? CKError)?.retryAfterSeconds { return min(s, 120) + .random(in: 0.5...2) }
        return min(pow(2, Double(versuch)), 30) * .random(in: 0.5...1)
    }

    static func mit<T>(versuche: Int = 8, warte: (Double) async throws -> Void = { try await Task.sleep(for: .seconds($0)) },
                       _ tun: () async throws -> T) async throws -> T {
        var versuch = 1
        while true {
            do { return try await tun() } catch {
                guard versuch < versuche, voruebergehend(error) else { throw kern(error) }
                try await warte(pause(error, versuch: versuch))
                versuch += 1
            }
        }
    }

    /// Ergebnisse je Datensatz auspacken; ein Fehler darin zählt wie ein Fehler des Ganzen.
    static func pruefe<K, V>(_ ergebnisse: [K: Result<V, Error>]) throws {
        let fehler = ergebnisse.values.compactMap { e -> Error? in if case .failure(let f) = e { return f } else { return nil } }
        if let f = fehler.first(where: { ($0 as? CKError)?.code != .batchRequestFailed }) ?? fehler.first { throw f }
    }
}
