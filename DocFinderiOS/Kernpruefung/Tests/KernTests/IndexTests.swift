import XCTest
@testable import Kern

final class IndexTests: Pruefling {
    func testWortNurImInhalt() async throws {
        try schreibe("Ablage/scan0001.txt", "Der Beitrag zur Krankenversicherung steigt.")
        try schreibe("Notiz Miete.txt", "nichts")
        let f = try await lauf()
        XCTAssertEqual(f.phase, .fertig)
        var t = try await namen("Krankenversicherung"); XCTAssertEqual(t, ["scan0001.txt"])
        t = try await namen("versicher"); XCTAssertEqual(t, ["scan0001.txt"], "Teilwort in der Mitte")
        t = try await namen("versicher", { $0.vergleich = .wortanfang }); XCTAssertEqual(t, [])
        t = try await namen("krankenv", { $0.vergleich = .wortanfang }); XCTAssertEqual(t, ["scan0001.txt"])
        t = try await namen("krankenv", { $0.vergleich = .ganzesWort }); XCTAssertEqual(t, [])
        t = try await namen("miete"); XCTAssertEqual(t, ["Notiz Miete.txt"])
        t = try await namen("miete", { $0.filter.bereich = .inhalt }); XCTAssertEqual(t, [])
        t = try await namen("beitrag", { $0.filter.bereich = .name }); XCTAssertEqual(t, [])
        t = try await namen("Krankenversicherrung", { $0.unscharf = true }); XCTAssertEqual(t, ["scan0001.txt"])
        t = try await namen("krankenversicherung", { $0.grossKlein = true }); XCTAssertEqual(t, [])
        t = try await namen("Krankenversicherung", { $0.grossKlein = true }); XCTAssertEqual(t, ["scan0001.txt"])
    }
    func testVerknuepfungen() async throws {
        try schreibe("a.txt", "Rechnung der Stadtwerke für Strom")
        try schreibe("b.txt", "Rechnung der Telekom")
        try schreibe("c.txt", "Vertrag mit der Telekom über Strom. Große Straße 5, Az. 2024/123")
        try await lauf()
        let faelle: [(String, [String])] = [
            ("Rechnung Strom", ["a.txt"]), ("Rechnung -Telekom", ["a.txt"]), ("Rechnung ODER Vertrag", ["a.txt", "b.txt", "c.txt"]),
            ("Strom UND NICHT Rechnung", ["c.txt"]), ("\"der Telekom\"", ["b.txt", "c.txt"]), ("\"Telekom der\"", []),
            ("(Stadtwerke | Vertrag) Strom", ["a.txt", "c.txt"]), ("strasse", ["c.txt"]), ("Grosse", ["c.txt"]), ("2024/123", ["c.txt"]),
            ("-Rechnung", ["c.txt"]), ("gibtsnicht", []), ("fuer", ["a.txt"]),
        ]
        for (frage, soll) in faelle { let t = try await namen(frage); XCTAssertEqual(t, soll, frage) }
    }
    func testFilterUndSortierung() async throws {
        try schreibe("Steuer/2023/x.txt", "Wort"); try schreibe("Steuerberater/y.md", "Wort Wort"); try schreibe("z.csv", "Wort;1")
        try await lauf()
        var t = try await namen("wort", { $0.filter.ordner = "Steuer" }); XCTAssertEqual(t, ["x.txt"])
        t = try await namen("wort", { $0.filter.gruppen = [.tabelle] }); XCTAssertEqual(t, ["z.csv"])
        t = try await namen("wort", { $0.filter.geaendertVon = Date().addingTimeInterval(3600) }); XCTAssertEqual(t, [])
        t = try await namen("wort", { $0.filter.hoechstensBytes = 5 }); XCTAssertEqual(t, ["x.txt"])
        t = try await namen("wort", { $0.filter.nurOCR = true }); XCTAssertEqual(t, [])
        t = try await namen("wort", { $0.filter.quellen = ["andere"] }); XCTAssertEqual(t, [])
        var a = Suchanfrage(text: "wort"); a.sortierung = .ort
        let e = try await Suche.suchen(a, in: [index])
        XCTAssertEqual(try Suche.ausarbeiten(e.treffer[...], a, in: [index]).map(\.dokument.name), ["x.txt", "y.md", "z.csv"])
    }
    func testNurGeaendertesWirdNeuGelesen() async throws {
        for i in 0..<6 { try schreibe("d\(i).txt", "Inhalt Nummer \(i) apfel") }
        var f = try await lauf(); XCTAssertEqual(f.gesamt, 6)
        f = try await lauf(); XCTAssertEqual(f.gesamt, 0)
        try schreibe("d3.txt", "jetzt steht hier birne statt des alten")
        f = try await lauf(); XCTAssertEqual(f.gesamt, 1)
        var t = try await namen("birne"); XCTAssertEqual(t, ["d3.txt"])
        t = try await namen("apfel"); XCTAssertEqual(t.count, 5)
    }
    func testUmbenanntVerschobenGeloescht() async throws {
        try schreibe("alt.txt", "Kastanie im Hof"); try schreibe("weg.txt", "Holunder")
        try await lauf()
        try FileManager.default.createDirectory(at: dateien.appendingPathComponent("Neu"), withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: dateien.appendingPathComponent("alt.txt"), to: dateien.appendingPathComponent("Neu/umbenannt.txt"))
        try FileManager.default.removeItem(at: dateien.appendingPathComponent("weg.txt"))
        let f = try await lauf()
        XCTAssertEqual(f.gesamt, 0, "Umbenennen darf kein neues Lesen auslösen")
        var t = try await namen("Kastanie"); XCTAssertEqual(t, ["umbenannt.txt"])
        t = try await namen("alt"); XCTAssertEqual(t, [])
        t = try await namen("umbenannt"); XCTAssertEqual(t, ["umbenannt.txt"])
        t = try await namen("Holunder"); XCTAssertEqual(t, [])
    }
    func testNASNichtErreichbar() async throws {
        try schreibe("a.txt", "Pflaume"); try await lauf()
        let weg = ort.appendingPathComponent("weg")
        try FileManager.default.moveItem(at: dateien, to: weg)
        var f = try await lauf(); XCTAssertEqual(f.phase, .fehler)
        // Leerer Einhängepunkt statt fehlendem Ordner
        try FileManager.default.createDirectory(at: dateien, withIntermediateDirectories: true)
        f = try await lauf(); XCTAssertEqual(f.phase, .fehler)
        let t = try await namen("Pflaume"); XCTAssertEqual(t, ["a.txt"], "Der Index muss erhalten bleiben")
    }
    func testGesperrterUnterordnerGiltNichtAlsGeloescht() async throws {
        try schreibe("frei/a.txt", "Mirabelle"); try schreibe("zu/b.txt", "Quitte"); try await lauf()
        let funde = try Ordnerquelle(wurzel: dateien).auflisten().funde.filter { $0.pfad.hasPrefix("frei") }
        try index.bestandUebernehmen(funde, gesperrt: ["zu"])
        let t = try await namen("Quitte"); XCTAssertEqual(t, ["b.txt"])
    }
    func testFehlerWerdenBenannt() async throws {
        try schreibe("kaputt.docx", "kein zip"); try schreibe("film.mp4", "x"); try schreibe("leer.txt", "  \n")
        try FileManager.default.copyItem(at: Self.probe("vertrag.docx"), to: dateien.appendingPathComponent("gut.docx"))
        let f = try await lauf()
        XCTAssertEqual(f.fehler, 1)
        let s = try index.statistik()
        XCTAssertEqual([s.gefunden, s.fertig, s.fehlerhaft, s.nichtUnterstuetzt, s.ohneText, s.ausstehend], [4, 2, 1, 1, 1, 0])
        XCTAssertEqual(try index.problemfaelle([.fehler]).map(\.name), ["kaputt.docx"])
        let t = try await namen("film"); XCTAssertEqual(t, ["film.mp4"], "Der Name bleibt durchsuchbar")
        try index.nochmalVersuchen(try index.problemfaelle([.fehler]).map(\.id))
        XCTAssertEqual(try index.statistik().ausstehend, 1)
    }
    func testAnhaltenUndFortsetzen() async throws {
        for i in 0..<30 { try schreibe("d\(i).txt", "Text \(i) gemeinsam") }
        let bremse = Bremse(quelle: Ordnerquelle(wurzel: dateien))
        let i = try index
        let t = Task { await Indexierer.lauf(i, bremse) }
        while try i.statistik().fertig < 5 { try await Task.sleep(nanoseconds: 5_000_000) }
        t.cancel()
        let f = await t.value
        XCTAssertEqual(f.phase, .angehalten)
        let mitte = try i.statistik()
        XCTAssertGreaterThanOrEqual(mitte.fertig, 5); XCTAssertGreaterThan(mitte.ausstehend, 0)
        // Neustart der App: Datenbank zu und neu geöffnet.
        i.schliessen()
        register = Indexregister(ordner: ort.appendingPathComponent("index"))
        let g = try await lauf()
        XCTAssertEqual(g.gesamt, mitte.ausstehend, "Fertiges wird nicht noch einmal gelesen")
        let n = try await namen("gemeinsam"); XCTAssertEqual(n.count, 30)
    }
    func testWiederholterAbsturzSperrtDieDatei() async throws {
        try schreibe("boese.txt", "x")
        try index.bestandUebernehmen(try Ordnerquelle(wurzel: dateien).auflisten().funde)
        for _ in 0..<3 { try index.begonnen(1) }
        try await lauf()
        XCTAssertEqual(try index.problemfaelle([.fehler]).count, 1)
    }
    func testVerbindungsabbruchLaesstRestAusstehend() async throws {
        for i in 0..<20 { try schreibe("d\(i).txt", "Text \(i)") }
        let f = try await lauf(Abbruch(quelle: Ordnerquelle(wurzel: dateien)))
        XCTAssertEqual(f.phase, .fehler)
        XCTAssertGreaterThan(try index.statistik().ausstehend, 10)
        let g = try await lauf(); XCTAssertEqual(g.phase, .fertig)
        XCTAssertEqual(try index.statistik().fertig, 20, "Auch die gescheiterten kommen beim nächsten Lauf dran")
    }
    func testAufraeumenVeraendertDasErgebnisNicht() async throws {
        try schreibe("a.txt", "Zwetschge"); try schreibe("b.txt", "Nektarine"); try await lauf()
        try FileManager.default.removeItem(at: dateien.appendingPathComponent("b.txt")); try await lauf()
        try index.optimieren()
        XCTAssertNil(try index.db.text("SELECT wort FROM woerter WHERE wort='nektarine'"))
        let t = try await namen("wetsch"); XCTAssertEqual(t, ["a.txt"])
    }
    /// Findet FTS wirklich genau das, was im Text steht? Gegenprobe ohne FTS.
    func testGegenprobe() async throws {
        var z = Zufall(saat: 3)
        let silben = ["ver", "sich", "er", "ung", "kran", "ken", "bei", "trag", "miet", "haus"]
        var inhalte: [String: [String]] = [:]
        for i in 0..<120 {
            let w = (0..<12).map { _ in (0..<Int.random(in: 1...4, using: &z)).map { _ in silben.randomElement(using: &z)! }.joined() }
            inhalte["n\(i).txt"] = w
            try schreibe("n\(i).txt", w.joined(separator: " "))
        }
        try await lauf()
        for frage in ["sicher", "ungbei", "kranken", "haus", "trag", "erver"] {
            let ist = Set(try await namen(frage)), soll = Set(inhalte.filter { $0.value.contains { $0.contains(frage) } }.keys)
            XCTAssertEqual(ist, soll, frage)
        }
    }
}

struct Bremse: Quellenanbieter {
    var quelle: Ordnerquelle
    func abgleichen(mit i: Indexdatenbank, meldung: @escaping @Sendable (Int) -> Void) async throws { try await quelle.abgleichen(mit: i, meldung: meldung) }
    func bereitstellen(_ d: Dokument) async throws -> Bereitgestellt { try await Task.sleep(nanoseconds: 20_000_000); return try await quelle.bereitstellen(d) }
}
struct Abbruch: Quellenanbieter {
    var quelle: Ordnerquelle
    func abgleichen(mit i: Indexdatenbank, meldung: @escaping @Sendable (Int) -> Void) async throws { try await quelle.abgleichen(mit: i, meldung: meldung) }
    func bereitstellen(_ d: Dokument) async throws -> Bereitgestellt { throw Quellenfehler.nichtErreichbar("weg") }
}
