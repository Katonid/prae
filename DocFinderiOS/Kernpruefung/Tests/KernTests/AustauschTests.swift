import XCTest
@testable import Kern

final class AustauschTests: Pruefling {
    private var quelle = Quelle(id: "q", name: "Test", art: .ordner, abgleichErlaubt: true)
    private var wolke: EinfacherOrdner { EinfacherOrdner(wurzel: ort.appendingPathComponent("wolke")) }
    private var mac: Indexaustausch { Indexaustausch(ordner: wolke, geraet: "mac", geraetename: "Mac", ablage: ort) }
    private var ipad: Indexaustausch { Indexaustausch(ordner: wolke, geraet: "ipad", geraetename: "iPad", ablage: ort) }
    private lazy var ipadRegister = Indexregister(ordner: ort.appendingPathComponent("ipad"))
    private var teile: [String] { get throws { try FileManager.default.contentsOfDirectory(atPath: wolke.wurzel.path + "/q").sorted() } }

    func testIPadErhaeltFertigenIndex() async throws {
        try schreibe("a.txt", "Sanddorn am Deich"); try schreibe("b.txt", "Schlehe"); try await lauf()
        let b = try await mac.bereitstellen(index, quelle)
        guard case .basis = b else { return XCTFail("\(b)") }
        // „Mac aus“: Dateien und Mac-Index sind für das iPad unerreichbar.
        let versteckt = ort.appendingPathComponent("aus")
        try FileManager.default.moveItem(at: dateien, to: versteckt)
        let (e, m) = try await ipad.uebernehmen("q", in: ipadRegister)
        XCTAssertEqual(e, .neu); XCTAssertEqual(m?.geraetename, "Mac")
        var t = try await namen("ddorn", in: ipadRegister.index("q")); XCTAssertEqual(t, ["a.txt"])
        try FileManager.default.moveItem(at: versteckt, to: dateien)

        // Änderung, Umbenennung, Löschung reisen als kleines Paket.
        try schreibe("a.txt", "Jetzt Weißdorn statt des anderen"); try schreibe("c.txt", "Berberitze")
        try FileManager.default.removeItem(at: dateien.appendingPathComponent("b.txt"))
        try await lauf()
        let p = try await mac.bereitstellen(index, quelle)
        guard case .paket = p else { return XCTFail("\(p)") }
        let u = try await mac.bereitstellen(index, quelle); XCTAssertEqual(u, .unveraendert)
        let (e2, _) = try await ipad.uebernehmen("q", in: ipadRegister); XCTAssertEqual(e2, .aktualisiert)
        let i = try ipadRegister.index("q")
        t = try await namen("sanddorn", in: i); XCTAssertEqual(t, [])
        t = try await namen("eissdorn", in: i); XCTAssertEqual(t, ["a.txt"])
        t = try await namen("schlehe", in: i); XCTAssertEqual(t, [])
        t = try await namen("berberitze", in: i); XCTAssertEqual(t, ["c.txt"])
        let (e3, _) = try await ipad.uebernehmen("q", in: ipadRegister); XCTAssertEqual(e3, .aktuell)
        // Ein drittes, ganz neues Gerät: Basis und Paket in einem Zug.
        let neu = Indexregister(ordner: ort.appendingPathComponent("iphone"))
        _ = try await ipad.uebernehmen("q", in: neu)
        t = try await namen("berberitze", in: neu.index("q")); XCTAssertEqual(t, ["c.txt"])
    }
    func testNochNieGeleseneQuelleErscheintUndFuelltSich() async throws {
        let frisch = Indexregister(ordner: ort.appendingPathComponent("frisch"))
        try await mac.ankuendigen(quelle, in: frisch)
        let (e, m) = try await ipad.uebernehmen("q", in: ipadRegister)
        XCTAssertEqual(e, .neu); XCTAssertEqual(m?.quelle.name, "Test"); XCTAssertNil(m?.durchgesehen)
        var s = try ipadRegister.index("q").statistik()
        XCTAssertEqual(s.gefunden, 0); XCTAssertEqual(s.letzterAbgleich, 0)
        // Danach wird gelesen: derselbe Index füllt sich.
        try schreibe("a.txt", "Holunder")
        _ = await Indexierer.lauf(try frisch.index("q"), Ordnerquelle(wurzel: dateien), gleichzeitig: 1) { _ in }
        try await mac.bereitstellen(frisch.index("q"), quelle)
        _ = try await ipad.uebernehmen("q", in: ipadRegister)
        let t = try await namen("holunder", in: ipadRegister.index("q")); XCTAssertEqual(t, ["a.txt"])
        s = try ipadRegister.index("q").statistik()
        XCTAssertEqual(s.ausstehend, 0); XCTAssertGreaterThan(s.letzterAbgleich, 0)
    }
    func testAnkuendigungUeberschreibtKeinenVollenIndex() async throws {
        try schreibe("a.txt", "Holunder"); try await lauf(); try await mac.bereitstellen(index, quelle)
        register.loeschen("q")          // Neuaufbau, wartet noch
        try await mac.ankuendigen(quelle, in: register)
        XCTAssertFalse(register.vorhanden("q"))
        _ = try await ipad.uebernehmen("q", in: ipadRegister)
        let t = try await namen("holunder", in: ipadRegister.index("q")); XCTAssertEqual(t, ["a.txt"])
    }
    func testFehlendeBytes() async throws {
        try schreibe("a.txt", "Holunder"); try await lauf(); try await mac.bereitstellen(index, quelle)
        var m = try await mac.manifest("q")!
        XCTAssertEqual(ipad.fehlend(m, ipadRegister), m.bytes, "Noch nichts da: alles")
        _ = try await ipad.uebernehmen("q", in: ipadRegister)
        XCTAssertEqual(ipad.fehlend(m, ipadRegister), 0)
        try schreibe("b.txt", "Schlehe"); try await lauf(); try await mac.bereitstellen(index, quelle)
        m = try await mac.manifest("q")!
        XCTAssertEqual(ipad.fehlend(m, ipadRegister), m.pakete.last!.teil.bytes, "Nur das neue Paket")
    }
    func testLaufstandReistFuerSichUndVerschwindetMitDerFreigabe() async throws {
        try schreibe("a.txt", "Holunder"); try await lauf()
        let s = Laufstand(phase: .lesen, gefunden: 10, ausstehend: 4, zeit: 1000)
        try await mac.melden(s, quelle)
        try await mac.bereitstellen(index, quelle)      // räumt Fremdes auf, den Stand nicht
        let da = try await ipad.laufstand("q"); XCTAssertEqual(da, s)
        XCTAssertTrue(s.frisch(jetzt: Date(timeIntervalSince1970: 1100)))
        XCTAssertFalse(s.frisch(jetzt: Date(timeIntervalSince1970: 2000)))
        try await mac.zurueckziehen(quelle)
        let weg = try await ipad.laufstand("q"); XCTAssertNil(weg)
        XCTAssertEqual(try teile, ["manifest.json"])
    }
    func testDurchgangOhneAenderungWirdGemeldet() async throws {
        try schreibe("a.txt", "Holunder"); try await lauf(); try await mac.bereitstellen(index, quelle)
        _ = try await ipad.uebernehmen("q", in: ipadRegister)
        try await lauf()
        let b = try await mac.bereitstellen(index, quelle); XCTAssertEqual(b, .unveraendert)
        let (e, _) = try await ipad.uebernehmen("q", in: ipadRegister); XCTAssertEqual(e, .aktuell)
        XCTAssertEqual(try ipadRegister.index("q").durchgesehen, try index.durchgesehen)
    }
    func testUnterbrocheneUndBeschaedigteUebertragung() async throws {
        try schreibe("a.txt", "Hagebutte"); try await lauf(); try await mac.bereitstellen(index, quelle)
        _ = try await ipad.uebernehmen("q", in: ipadRegister)
        try schreibe("b.txt", "Mispel"); try await lauf(); try await mac.bereitstellen(index, quelle)
        let paket = wolke.wurzel.appendingPathComponent("q/" + (try teile.first { $0.hasPrefix("paket") })!)
        let ganz = try Data(contentsOf: paket)
        // halb angekommen
        try ganz.prefix(ganz.count / 2).write(to: paket)
        do { _ = try await ipad.uebernehmen("q", in: ipadRegister); XCTFail() } catch { XCTAssertEqual(error as? Austauschfehler, .unvollstaendig) }
        // gleiche Länge, falscher Inhalt
        var falsch = ganz; falsch[ganz.count / 2] ^= 0xFF; try falsch.write(to: paket)
        do { _ = try await ipad.uebernehmen("q", in: ipadRegister); XCTFail() } catch { XCTAssertEqual(error as? Austauschfehler, .beschaedigt) }
        // gar nicht da
        try FileManager.default.removeItem(at: paket)
        do { _ = try await ipad.uebernehmen("q", in: ipadRegister); XCTFail() } catch { XCTAssertEqual(error as? Austauschfehler, .unvollstaendig) }
        var t = try await namen("Hagebutte", in: ipadRegister.index("q")); XCTAssertEqual(t, ["a.txt"], "Der alte Stand bleibt nutzbar")
        try ganz.write(to: paket)
        _ = try await ipad.uebernehmen("q", in: ipadRegister)
        t = try await namen("Mispel", in: ipadRegister.index("q")); XCTAssertEqual(t, ["b.txt"])
    }
    func testNeuaufbauAufDemMacErreichtDasIPad() async throws {
        try schreibe("a.txt", "Vogelbeere"); try await lauf(); try await mac.bereitstellen(index, quelle)
        _ = try await ipad.uebernehmen("q", in: ipadRegister)
        // Index beschädigt → gelöscht und neu gebaut
        register.loeschen("q"); try schreibe("b.txt", "Kornelkirsche"); try await lauf()
        let b = try await mac.bereitstellen(index, quelle)
        guard case .basis = b else { return XCTFail("\(b)") }
        XCTAssertEqual(try teile.filter { $0.hasPrefix("basis") }.count, 1, "Die alte Basis wird aufgeräumt")
        let (e, _) = try await ipad.uebernehmen("q", in: ipadRegister); XCTAssertEqual(e, .neu)
        let t = try await namen("Kornelkirsche", in: ipadRegister.index("q")); XCTAssertEqual(t, ["b.txt"])
    }
    func testBeschaedigterIndexWirdErkannt() async throws {
        try schreibe("a.txt", "x1"); try await lauf()
        let datei = register.datei("q"); register = Indexregister(ordner: ort.appendingPathComponent("index"))
        try Data(repeating: 7, count: 9000).write(to: datei)
        XCTAssertThrowsError(try register.index("q")) { XCTAssertTrue(($0 as? Datenbankfehler)?.beschaedigt == true, "\($0)") }
        // Auf dem iPad: Die kaputte Kopie wird durch die Basis ersetzt.
        register.loeschen("q"); try await lauf(); try await mac.bereitstellen(index, quelle)
        _ = try await ipad.uebernehmen("q", in: ipadRegister)
        let d = ipadRegister.datei("q"); ipadRegister = Indexregister(ordner: ort.appendingPathComponent("ipad"))
        try Data(repeating: 7, count: 9000).write(to: d)
        let (e, _) = try await ipad.uebernehmen("q", in: ipadRegister); XCTAssertEqual(e, .neu)
    }
    func testZurueckziehen() async throws {
        try schreibe("a.txt", "Geheimwort"); try await lauf(); try await mac.bereitstellen(index, quelle)
        try await mac.zurueckziehen(quelle)
        XCTAssertEqual(try teile, ["manifest.json"], "Keine Inhalte dürfen liegen bleiben")
        XCTAssertFalse(try String(contentsOf: wolke.wurzel.appendingPathComponent("q/manifest.json"), encoding: .utf8).contains("Test"))
        let (e, _) = try await ipad.uebernehmen("q", in: ipadRegister); XCTAssertEqual(e, .entfernt)
        // Danach wieder erlauben
        let b = try await mac.bereitstellen(index, quelle)
        guard case .basis = b else { return XCTFail("\(b)") }
    }
    func testNurEinGeraetSchreibt() async throws {
        try schreibe("a.txt", "Traubenkirsche"); try await lauf(); try await mac.bereitstellen(index, quelle)
        _ = try await ipad.uebernehmen("q", in: ipadRegister)
        do { try await ipad.bereitstellen(ipadRegister.index("q"), quelle); XCTFail() }
        catch { XCTAssertEqual(error as? Austauschfehler, .fremdesHauptgeraet("Mac")) }
        // Wechsel: iPad wird Hauptgerät, der Mac darf nicht mehr schreiben …
        try await ipad.hauptgeraetWerden(ipadRegister.index("q"), quelle)
        try schreibe("b.txt", "Nur auf dem Mac gelesen"); try await lauf()
        do { try await mac.bereitstellen(index, quelle); XCTFail() }
        catch { XCTAssertEqual(error as? Austauschfehler, .fremdesHauptgeraet("iPad")) }
        // … und übernimmt den Stand des iPads.
        let (e, _) = try await mac.uebernehmen("q", in: register); XCTAssertEqual(e, .neu)
        let t = try await namen("gelesen"); XCTAssertEqual(t, [])
    }
    func testVielePaketeWerdenZurBasis() async throws {
        try schreibe("a.txt", "Start"); try await lauf(); try await mac.bereitstellen(index, quelle)
        var basen = 0
        for i in 0..<42 {
            try schreibe("n\(i).txt", "Runde \(i)"); try await lauf()
            if case .basis = try await mac.bereitstellen(index, quelle) { basen += 1 }
            if i % 9 == 0 { _ = try await ipad.uebernehmen("q", in: ipadRegister) }
        }
        XCTAssertEqual(basen, 1)
        _ = try await ipad.uebernehmen("q", in: ipadRegister)
        let t = try await namen("Runde", in: ipadRegister.index("q")); XCTAssertEqual(t.count, 42)
    }
}
