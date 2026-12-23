import XCTest
@testable import Kern

final class EBuchTests: Pruefling {
    private func woerter(_ t: String) -> [Substring] { t.split { !$0.isLetter } }

    /// Dasselbe Buch in jedem Format: Kein Wort darf fehlen oder zerrissen sein.
    func testJedesWortInJedemFormat() throws {
        let soll = woerter(Auszeichnung.text(try String(contentsOf: Self.probe("buch.html"), encoding: .utf8)))
        XCTAssertGreaterThan(soll.count, 2000)
        for e in ["epub", "mobi", "azw3", "fb2"] {
            let a = try Formate.lesen(Self.probe("buch.\(e)"), endung: e)
            let ist = Set(woerter(a.stellen.map(\.text).joined(separator: "\n")))
            let fehlt = Set(soll).subtracting(ist)
            XCTAssertTrue(fehlt.isEmpty, "\(e): \(fehlt.prefix(5))")
            XCTAssertNil(a.hinweis, e)
            XCTAssertTrue(a.stellen[0].text.contains("Das Inselbuch"), e)
            XCTAssertTrue(a.stellen[0].text.contains("Jörg Müller"), e)
            for (wort, kapitel) in [("Quittenwärter", "Der Leuchtturm"), ("Zimtkisten", "Die Überfahrt"), ("Schlussakkordeon", "Heimkehr")] {
                // Calibre schreibt in FB2 keine Kapiteltitel, siehe unten.
                XCTAssertEqual(a.stellen.filter { $0.text.contains(wort) }.map(\.bezeichnung), [e == "fb2" ? "" : kapitel], "\(e): \(wort)")
            }
        }
    }

    func testFB2Kapitel() throws {
        try schreibe("b.fb2", """
            <FictionBook xmlns="http://www.gribuser.ru/xml/fictionbook/2.0"><description><title-info><author><first-name>Eva</first-name>
            <last-name>Beet</last-name></author><book-title>Gartenbuch</book-title></title-info></description><body><title><p>Gartenbuch</p></title>
            <section><title><p>Erster</p><p>Teil</p></title><section><p>Radieschen</p></section><section><title><p>Kürbis</p></title><p>Ranken</p></section></section>
            </body><binary id="x" content-type="image/png">QUJD</binary></FictionBook>
            """)
        let a = try Formate.lesen(dateien.appendingPathComponent("b.fb2"), endung: "fb2")
        XCTAssertEqual(a.stellen[0].text, "Gartenbuch\nEva Beet")
        XCTAssertEqual(a.stellen.first { $0.text.contains("Radieschen") }?.titel, "Erster Teil")
        XCTAssertEqual(a.stellen.first { $0.text.contains("Ranken") }?.titel, "Kürbis")
        XCTAssertFalse(a.stellen.contains { $0.text.contains("QUJD") })
    }

    private func ordnerbuch(_ name: String, verschluesselt: String) throws {
        try schreibe("\(name)/META-INF/container.xml", """
            <container xmlns="urn:oasis:names:tc:opendocument:xmlns:container"><rootfiles><rootfile full-path="OEBPS/buch.opf"/></rootfiles></container>
            """)
        try schreibe("\(name)/OEBPS/buch.opf", """
            <package xmlns:dc="http://purl.org/dc/elements/1.1/"><metadata><dc:title>Gartenbuch</dc:title><dc:creator>Eva Beet</dc:creator></metadata>
            <manifest><item id="n" href="nav.xhtml" properties="nav"/><item id="a" href="Text/teil%201.xhtml"/><item id="b" href="Text/zwei.xhtml"/></manifest>
            <spine><itemref idref="a"/><itemref idref="b"/></spine></package>
            """)
        try schreibe("\(name)/OEBPS/nav.xhtml", """
            <html xmlns="http://www.w3.org/1999/xhtml"><body><nav><a href="Text/teil%201.xhtml#x">Vom <i>Säen</i></a></nav></body></html>
            """)
        try schreibe("\(name)/OEBPS/Text/teil 1.xhtml", "<html><head><title>Kopfwort</title></head><body><header/><p>Radieschenbeet</p></body></html>")
        try schreibe("\(name)/OEBPS/Text/zwei.xhtml", "<html><body><p>Kompost&shy;haufen</p></body></html>")
        try schreibe("\(name)/META-INF/encryption.xml", """
            <encryption xmlns="urn:oasis:names:tc:opendocument:xmlns:container"><e:EncryptedData xmlns:e="http://www.w3.org/2001/04/xmlenc#"><e:CipherData>
            <e:CipherReference URI="\(verschluesselt)"/></e:CipherData></e:EncryptedData></encryption>
            """)
    }

    func testEPUBAlsOrdnerUndKopierschutz() async throws {
        try ordnerbuch("garten.epub", verschluesselt: "OEBPS/schrift.otf")
        try ordnerbuch("gekauft.epub", verschluesselt: "OEBPS/Text/teil%201.xhtml")
        let a = try Formate.lesen(dateien.appendingPathComponent("garten.epub"), endung: "epub")
        XCTAssertEqual(a.stellen.map(\.titel), ["Buchangaben", "Vom Säen", "Vom Säen"])
        XCTAssertFalse(a.stellen.contains { $0.text.contains("Kopfwort") })

        try await lauf()
        let s = try index.statistik()
        XCTAssertEqual(s.gefunden, 2, "Ein Buch ist EINE Datei")
        let gefunden = try await namen("radieschenbeet")
        XCTAssertEqual(gefunden, ["garten.epub"])
        let getrennt = try await namen("komposthaufen")
        XCTAssertEqual(getrennt, ["garten.epub"])
        XCTAssertEqual(try index.problemfaelle([.verschluesselt]).map(\.name), ["gekauft.epub"])
    }

    func testKindleKopierschutzUndBeschaedigung() throws {
        var d = try Data(contentsOf: Self.probe("buch.mobi"))
        let kopf = d[78..<82].reduce(0) { $0 << 8 | Int($1) }
        d[kopf + 13] = 2
        let u = dateien.appendingPathComponent("x.mobi")
        try d.write(to: u)
        XCTAssertThrowsError(try EBuch.kindle(u)) { XCTAssertEqual($0 as? Auszugsfehler, .kopierschutz) }
        // Abgeschnitten oder verfälscht: Fehler oder Teiltext, nie ein Absturz.
        for e in ["mobi", "azw3"] {
            let ganz = try Data(contentsOf: Self.probe("buch.\(e)"))
            for n in stride(from: 0, to: ganz.count, by: 997) {
                try ganz.prefix(n).write(to: u)
                _ = try? EBuch.kindle(u)
                var f = ganz
                for i in stride(from: n % 97, to: f.count, by: 211) { f[i] = UInt8(truncatingIfNeeded: i &* 31 &+ n) }
                try f.write(to: u)
                _ = try? EBuch.kindle(u)
                if n < 3000 { f = ganz; f[n % f.count] = 0xFF; f[min(f.count - 1, kopf + n % 300)] = 0xFF; try f.write(to: u); _ = try? EBuch.kindle(u) }
            }
        }
    }

    /// Bücher, die eine ältere App als „nicht lesbar“ eingetragen hat.
    func testNeuesFormatWirdNachgelesen() async throws {
        try FileManager.default.copyItem(at: Self.probe("buch.epub"), to: dateien.appendingPathComponent("alt.epub"))
        try schreibe("film.mov", "x")
        try await lauf()
        let i = try index
        try i.db.tu("DELETE FROM stellen WHERE id & 1048575 > 0")
        try i.db.tu("UPDATE dokumente SET status=3, fehler='Format „epub“ wird nicht gelesen – nur der Name ist durchsuchbar' WHERE endung='epub'")
        try await lauf()
        let s = try i.statistik()
        XCTAssertEqual([s.fertig, s.nichtUnterstuetzt], [1, 1])
    }
}
