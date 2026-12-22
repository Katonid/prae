import XCTest
@testable import Kern

final class TextTests: XCTestCase {
    private func f(_ s: String) -> String { Textfaltung.indextext(s) }

    func testUmlauteUndSz() {
        XCTAssertEqual(f("Müller MUELLER Straße STRASSE"), "mueller mueller strasse strasse")
        XCTAssertEqual(f("Mu\u{308}ller café ﬁnden"), "mueller cafe finden")
        XCTAssertEqual(f("neue Steuer"), "neue steuer")
    }
    func testSilbentrennung() {
        XCTAssertEqual(f("Kranken-\nversicherung"), "krankenversicherung")
        XCTAssertEqual(f("Kranken-  \r\n  versicherung"), "krankenversicherung")
        XCTAssertEqual(f("Kran\u{AD}ken"), "kranken")
        XCTAssertEqual(f("Vor-\nund Nachteile"), "vor und nachteile")
        XCTAssertEqual(f("Baden-\nWürttemberg"), "baden wuerttemberg")
        XCTAssertEqual(f("Preis -\n\nneu"), "preis neu")
        XCTAssertEqual(f("E-Mail 2024/12"), "e mail 2024 12")
    }
    func testBereiche() {
        let t = "Die Kranken-\nversicherung zahlt"
        let w = Textfaltung.woerter(t)[1]
        XCTAssertEqual(String(t[w.bereich]), "Kranken-\nversicherung")
    }
    func testAusdruck() {
        func m(_ s: String, _ exakt: Bool = false) -> Suchausdruck {
            .muster(Suchmuster(woerter: Textfaltung.woerter(s).map(\.text), exakt: exakt, original: s))
        }
        XCTAssertEqual(Suchausdruck.lesen("Miete Strom"), .und([m("Miete"), m("Strom")]))
        XCTAssertEqual(Suchausdruck.lesen("Miete ODER Strom Gas"), .oder([m("Miete"), .und([m("Strom"), m("Gas")])]))
        XCTAssertEqual(Suchausdruck.lesen("„große Bleiche“ -Hamburg"), .und([m("große Bleiche", true), .nicht(m("Hamburg"))]))
        XCTAssertEqual(Suchausdruck.lesen("(a1 | b1) AND NOT c1"), .und([.oder([m("a1"), m("b1")]), .nicht(m("c1"))]))
        XCTAssertEqual(Suchausdruck.lesen("Kosten - Miete"), .und([m("Kosten"), m("Miete")]))
        // Halbfertige Eingaben beim Tippen dürfen nichts verschlucken.
        for s in ["", "   ", "(", ")", "ODER", "NICHT", "-", "\"", "a1 ODER", "((a1)", "a1)", "!", "|| &&"] { _ = Suchausdruck.lesen(s) }
        XCTAssertEqual(Suchausdruck.lesen("a1) b1"), .und([m("a1"), m("b1")]))
    }
    func testAehnlichkeit() {
        func a(_ x: String, _ y: String, _ g: Int) -> Bool { Aehnlichkeit.aehnlich(Array(x.utf8), Array(y.utf8), grenze: g) }
        XCTAssertTrue(a("rechnung", "rechnnug", 1))
        XCTAssertTrue(a("rechnung", "rechung", 1))
        XCTAssertFalse(a("rechnung", "rechung", 0))
        XCTAssertFalse(a("miete", "mitte", 0))
        XCTAssertFalse(a("vertrag", "betrag", 1))
    }
    func testAusschnitt() {
        let m = Markierer(Suchanfrage(text: "bleiche"))
        let (s, n) = m.ausschnitt(String(repeating: "Füllwort ", count: 50) + "in der\nGroßen   Bleiche 4 " + String(repeating: "Ende ", count: 60) + "Bleiche")!
        XCTAssertEqual(n, 2)
        XCTAssertEqual(s.first?.text, "… ")
        XCTAssertTrue(s.map(\.text).joined().contains("in der Großen Bleiche 4 Ende"))
        XCTAssertEqual(s.filter(\.treffer).map(\.text), ["Bleiche"])
    }
    func testPruefsumme() {
        let h = { (s: String) in Pruefsumme.von(Data(s.utf8)).map { String(format: "%02x", $0) }.joined() }
        XCTAssertEqual(h("abc"), "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        XCTAssertEqual(h(""), "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
        // Beispiel aus RFC 7636
        XCTAssertEqual(MicrosoftOAuth.nachweis("dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk"), "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")
    }
}
