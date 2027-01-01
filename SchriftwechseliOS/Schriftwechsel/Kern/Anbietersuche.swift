import dnssd
import Foundation

/// Findet den Anbieter einer eigenen Domain (STRATO, IONOS …) über deren
/// Maileintrag im Namensdienst. Gefragt wird nur der Namensdienst, den das
/// Gerät ohnehin benutzt; die Adresse selbst geht nirgendwohin.
enum Anbietersuche {
    static func suchen(adresse: String) async -> (Anbieter, posteingang: String)? {
        guard let i = adresse.lastIndex(of: "@") else { return nil }
        let domaene = adresse[adresse.index(after: i)...].trimmingCharacters(in: .whitespaces).lowercased()
        guard domaene.contains("."), !domaene.hasSuffix("."), !domaene.hasSuffix(".local") else { return nil }
        for server in await maileintraege(domaene) { if let a = Anbieter.fuer(posteingang: server) { return (a, server) } }
        return nil
    }

    /// Nur auf der eigenen Warteschlange benutzt.
    private final class Sammler: @unchecked Sendable {
        var gefunden: [(Int, String)] = [], fertig: (() -> Void)?, anfrage: DNSServiceRef?, offen = true
    }

    /// Die zuständigen Mailserver, der bevorzugte zuerst.
    static func maileintraege(_ domaene: String) async -> [String] {
        await withCheckedContinuation { weiter in
            let schlange = DispatchQueue(label: "namensdienst"), s = Sammler()
            @Sendable func ende() {
                guard s.offen else { return }
                s.offen = false
                if let a = s.anfrage { DNSServiceRefDeallocate(a) }
                s.fertig = nil
                weiter.resume(returning: s.gefunden.sorted { $0.0 < $1.0 }.map(\.1))
            }
            schlange.async {
                s.fertig = ende
                let antwort: DNSServiceQueryRecordReply = { _, art, _, fehler, _, _, _, laenge, daten, _, kontext in
                    let s = Unmanaged<Sammler>.fromOpaque(kontext!).takeUnretainedValue()
                    if fehler == kDNSServiceErr_NoError, let daten, art & kDNSServiceFlagsAdd != 0,
                       let m = Anbietersuche.lesen([UInt8](UnsafeRawBufferPointer(start: daten, count: Int(laenge)))) { s.gefunden.append(m) }
                    if art & kDNSServiceFlagsMoreComing == 0 { s.fertig?() }
                }
                let f = DNSServiceQueryRecord(&s.anfrage, DNSServiceFlags(kDNSServiceFlagsReturnIntermediates | kDNSServiceFlagsTimeout), 0, domaene,
                                              UInt16(kDNSServiceType_MX), UInt16(kDNSServiceClass_IN), antwort, Unmanaged.passUnretained(s).toOpaque())
                guard f == kDNSServiceErr_NoError, let a = s.anfrage else { s.anfrage = nil; ende(); return }
                DNSServiceSetDispatchQueue(a, schlange)
                schlange.asyncAfter(deadline: .now() + 6) { ende() }
            }
        }
    }

    /// Rang (2 Bytes), dann der Name als Folge von Länge + Zeichen.
    static func lesen(_ b: [UInt8]) -> (Int, String)? {
        guard b.count > 3 else { return nil }
        var teile: [String] = [], i = 2
        while i < b.count, b[i] > 0 {
            let n = Int(b[i])
            guard n < 64, i + n < b.count else { return nil }
            teile.append(String(decoding: b[(i + 1)...(i + n)], as: UTF8.self)); i += n + 1
        }
        return teile.isEmpty ? nil : (Int(b[0]) << 8 | Int(b[1]), teile.joined(separator: ".").lowercased())
    }
}
