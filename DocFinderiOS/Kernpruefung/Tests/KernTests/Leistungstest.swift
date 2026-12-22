import XCTest
@testable import Kern

/// Großer Bestand — läuft nur auf Wunsch:  DOCFINDER_GROSS=20000 swift test -c release …
final class Leistungstest: Pruefling {
    func testGrosserBestand() async throws {
        guard let n = ProcessInfo.processInfo.environment["DOCFINDER_GROSS"].flatMap(Int.init) else { throw XCTSkip("nur auf Wunsch") }
        var z = Zufall(saat: 1)
        // Deutsch anmutender Wortschatz mit schiefer Verteilung: 200 000 Wörter.
        let silben = "ver be ge er ent zer un auf ab an ein aus vor nach haus amt geld miete steuer recht schule klasse arbeit zeit stadt werk brief antrag bescheid ung keit heit lich isch bar los voll en er es te ten".split(separator: " ").map(String.init)
        let woerter = (0..<200_000).map { _ in (0..<Int.random(in: 2...4, using: &z)).map { _ in silben.randomElement(using: &z)! }.joined() }
        func wort() -> String { let r = Double.random(in: 0..<1, using: &z); return woerter[Int(pow(r, 5) * 199_999)] }
        let seitenzahl = ProcessInfo.processInfo.environment["DOCFINDER_SEITEN"].flatMap(Int.init) ?? 5
        let i = try index
        var t0 = Date()
        try i.bestandUebernehmen((0..<n).map { Fund(pfad: "Ordner \($0 % 300)/Dokument \($0) \(wort()).pdf", groesse: Int64($0 + 1), geaendert: Double($0)) })
        print("Bestand \(n): \(Date().timeIntervalSince(t0)) s"); t0 = Date()
        while true {
            let stapel = try i.naechste(500)
            if stapel.isEmpty { break }
            for d in stapel {
                let seiten = (1...seitenzahl).map { s in Textstelle(art: .seite, nummer: s, text: (0..<250).map { _ in wort() }.joined(separator: " ")) }
                try i.speichern(d, Auszug(stellen: seiten))
            }
        }
        print("Schreiben: \(Date().timeIntervalSince(t0)) s, \(Indexdatenbank.groesse(i.datei) >> 20) MB, Wörter \(try i.db.zahl("SELECT count(*) FROM woerter")!)")
        var fragen = ["steuerbescheid", "ung", "schulzeit OR amtsgeld", "miete recht klasse"].map { Suchanfrage(text: $0) }
        fragen.append(Suchanfrage(text: "bescheidt", unscharf: true))
        fragen.append(Suchanfrage(text: woerter[0] + " -" + woerter[3], sortierung: .datum))
        fragen.append(Suchanfrage(text: "dokument 77", filter: Suchfilter(bereich: .name)))
        for a in fragen {
            t0 = Date()
            let e = try await Suche.suchen(a, in: [i])
            let suche = Date().timeIntervalSince(t0)
            _ = try Suche.ausarbeiten(e.treffer.prefix(50), a, in: [i])
            print(String(format: "%6.0f ms + %4.0f ms  %7d Treffer%@  ", suche * 1000, (Date().timeIntervalSince(t0) - suche) * 1000, e.treffer.count, e.unvollstaendig ? " (gekürzt)" : ""), a.text)
        }
        t0 = Date()
        let r = try await Indexaustausch(ordner: EinfacherOrdner(wurzel: ort.appendingPathComponent("w")), geraet: "m", geraetename: "M", ablage: ort)
            .bereitstellen(i, Quelle(id: "q", name: "", art: .ordner, abgleichErlaubt: true))
        print("Bereitstellen: \(Date().timeIntervalSince(t0)) s, \(r)")
    }
}
