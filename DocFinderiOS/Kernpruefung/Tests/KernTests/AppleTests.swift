#if canImport(PDFKit) && canImport(Vision)
import XCTest
@testable import Kern

/// Läuft nur auf dem Mac: PDFKit und Vision gibt es unter Linux nicht.
final class AppleTests: Pruefling {
    func testPDFMitGescannterSeite() throws {
        let a = try PDFAuszug.lesen(Self.probe("gemischt.pdf"))
        XCTAssertEqual(a.stellen.map(\.nummer), [1, 2, 3])
        XCTAssertEqual(a.stellen.map(\.ocr), [false, true, false], "Nur die gescannte Seite braucht Texterkennung")
        XCTAssertEqual(a.ocrSeiten, 1)
        XCTAssertTrue(Textfaltung.indextext(a.stellen[0].text).contains("krankenversicherung"), a.stellen[0].text)
        let scan = Textfaltung.indextext(a.stellen[1].text)
        XCTAssertTrue(scan.contains("abfallgebuehren") && scan.contains("papiertonne"), scan)
        XCTAssertTrue(a.stellen[2].text.contains("Leuchtturm"))
    }
    func testGesperrtesPDF() {
        XCTAssertThrowsError(try PDFAuszug.lesen(Self.probe("gesperrt.pdf"))) { XCTAssertEqual($0 as? Auszugsfehler, .verschluesselt) }
    }
    func testBild() throws {
        let t = Textfaltung.indextext(try Bildtext.lesen(Self.probe("bescheid.png")).stellen.map(\.text).joined())
        XCTAssertTrue(t.contains("stadtwerke") && t.contains("abfallgebuehren") && t.contains("38 20"), t)
    }
    func testGanzerWegMitOCRFilter() async throws {
        for n in ["gemischt.pdf", "bescheid.png", "gesperrt.pdf", "vertrag.docx"] {
            try FileManager.default.copyItem(at: Self.probe(n), to: dateien.appendingPathComponent(n))
        }
        try await lauf()
        var t = try await namen("Papiertonne"); XCTAssertEqual(t, ["bescheid.png", "gemischt.pdf"])
        t = try await namen("Leuchtturm", { $0.filter.nurOCR = true }); XCTAssertEqual(t, ["gemischt.pdf"])
        XCTAssertEqual(try index.problemfaelle([.verschluesselt]).map(\.name), ["gesperrt.pdf"])
        let a = Suchanfrage(text: "Leuchtturm"), e = try await Suche.suchen(a, in: [index])
        XCTAssertEqual(try Suche.ausarbeiten(e.treffer[...], a, in: [index]).first?.fundstelle?.bezeichnung, "Seite 3")
    }
    func testAppleSQLiteKannFTS5() throws { XCTAssertNoThrow(try index.volltextNeuAufbauen()) }
}
#endif
