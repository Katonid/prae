import CryptoKit
import Foundation
import Security

/// Prüft das Zertifikat der DiskStation.
///
/// Ist es allgemein gültig, gilt es ohne Nachfrage. Ein selbst ausgestelltes
/// bestätigt der Nutzer einmal; danach gilt genau dieses eine. Damit kann
/// sich in einem fremden WLAN kein anderes Gerät als die DiskStation
/// ausgeben und das Kennwort abgreifen.
final class Vertrauen: @unchecked Sendable {
    static let geteilt = Vertrauen()

    struct Zertifikat: Codable, Equatable, Identifiable {
        var host: String
        var fingerabdruck: String
        var name: String
        var id: String { host + fingerabdruck }
        var lesbar: String {
            stride(from: 0, to: fingerabdruck.count, by: 4).map { stelle -> String in
                let start = fingerabdruck.index(fingerabdruck.startIndex, offsetBy: stelle)
                return String(fingerabdruck[start...].prefix(4))
            }.joined(separator: " ")
        }
    }

    private let schloss = NSLock()
    private let schluessel = "zertifikate"
    private var bekannt: [String: Zertifikat]
    private var abgelehnt: [String: Zertifikat] = [:]

    private init() {
        bekannt = UserDefaults.standard.data(forKey: schluessel)
            .flatMap { try? JSONDecoder().decode([String: Zertifikat].self, from: $0) } ?? [:]
    }

    func vertrauen(_ zertifikat: Zertifikat) {
        schloss.withLock {
            bekannt[zertifikat.host] = zertifikat
            abgelehnt[zertifikat.host] = nil
            UserDefaults.standard.set(try? JSONEncoder().encode(bekannt), forKey: schluessel)
        }
    }

    /// Das zuletzt abgelehnte Zertifikat dieses Rechners, zum Nachfragen.
    func abgelehntes(fuer host: String) -> Zertifikat? { schloss.withLock { abgelehnt[host] } }

    func pruefen(_ anfrage: URLAuthenticationChallenge) -> (URLSession.AuthChallengeDisposition, URLCredential?) {
        let raum = anfrage.protectionSpace
        guard raum.authenticationMethod == NSURLAuthenticationMethodServerTrust,
              let trust = raum.serverTrust else { return (.performDefaultHandling, nil) }
        if SecTrustEvaluateWithError(trust, nil) { return (.useCredential, URLCredential(trust: trust)) }

        guard let kette = SecTrustCopyCertificateChain(trust) as? [SecCertificate], let blatt = kette.first else {
            return (.cancelAuthenticationChallenge, nil)
        }
        let daten = SecCertificateCopyData(blatt) as Data
        let gefunden = Zertifikat(
            host: raum.host,
            fingerabdruck: SHA256.hash(data: daten).map { String(format: "%02X", $0) }.joined(),
            name: SecCertificateCopySubjectSummary(blatt) as String? ?? "?")

        if let alt = schloss.withLock({ bekannt[raum.host] }) {
            if alt.fingerabdruck == gefunden.fingerabdruck { return (.useCredential, URLCredential(trust: trust)) }
            // Ein Let's-Encrypt-Zertifikat wird alle paar Wochen erneuert.
            // Über die IP-Adresse passt der Name nie — wohl aber lässt sich
            // prüfen, ob es ein gültiges für DENSELBEN Namen ist.
            SecTrustSetPolicies(trust, SecPolicyCreateSSL(true, alt.name as CFString))
            if SecTrustEvaluateWithError(trust, nil) { return (.useCredential, URLCredential(trust: trust)) }
        }
        schloss.withLock { abgelehnt[raum.host] = gefunden }
        return (.cancelAuthenticationChallenge, nil)
    }
}

/// Zertifikatsprüfung für die Sitzung im Vordergrund.
final class Pruefer: NSObject, URLSessionDelegate {
    func urlSession(_ session: URLSession, didReceive challenge: URLAuthenticationChallenge,
                    completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        let (urteil, ausweis) = Vertrauen.geteilt.pruefen(challenge)
        completionHandler(urteil, ausweis)
    }
}
