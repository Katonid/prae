import XCTest
@testable import Kern

final class FormatTests: Pruefling {
    private func lies(_ n: String) throws -> Auszug {
        try Formate.lesen(Self.probe(n), endung: (n as NSString).pathExtension)
    }
    private func voll(_ a: Auszug) -> String { a.stellen.map(\.text).joined(separator: "\n") }

    func testTextdokumente() throws {
        for n in ["vertrag.docx", "vertrag.doc", "vertrag.odt", "vertrag.rtf"] {
            let t = voll(try lies(n))
            for wort in ["Mietvertrag Ahornweg", "Großen Bleiche beträgt 842,50 Euro", "Müller", "Zählerstand", "Quittenbaum"] {
                XCTAssertTrue(t.contains(wort), "\(n): „\(wort)“ fehlt")
            }
        }
        XCTAssertTrue(voll(try lies("vertrag.docx")).contains("Kopfzeilenwort"))
        XCTAssertTrue(voll(try lies("vertrag.doc")).contains("Kopfzeilenwort"))
    }
    func testTabellen() throws {
        for n in ["tabelle.xlsx", "tabelle.xls", "tabelle.ods"] {
            let a = try lies(n)
            let umsatz = a.stellen.first { $0.titel == "Umsatz 2024" }, lager = a.stellen.filter { $0.titel == "Lager" }
            XCTAssertEqual(umsatz?.bezeichnung, "Blatt „Umsatz 2024“", n)
            XCTAssertTrue(umsatz?.text.contains("Zimtsterne") == true, n)
            let t = lager.map(\.text).joined()
            // Die letzte Zeile belegt, dass lange Textlisten ganz ankommen.
            for w in ["Kaffeemühle", "Regalplatz Nummer 0 mit Übergröße äöü – €", "Regalplatz Nummer 1199 mit Übergröße äöü – €"] {
                XCTAssertTrue(t.contains(w), "\(n): \(w)")
            }
        }
        XCTAssertTrue(voll(try lies("tabelle.xlsx")).contains("12.03.2024"))
    }
    func testFolien() throws {
        for n in ["folien.pptx", "folien.ppt", "folien.odp"] {
            let a = try lies(n)
            let folien = a.stellen.filter { $0.art == .folie }
            XCTAssertEqual(folien.map(\.nummer), [1, 2], n)
            XCTAssertTrue(voll(a).contains("Mitochondrien"), n)
            XCTAssertTrue(folien[0].text.contains("Fotosynthese"), n)
            XCTAssertTrue(folien[1].text.contains("Zellatmung"), n)
        }
        XCTAssertTrue(try lies("folien.pptx").stellen[1].text.contains("Kreislauf"))
    }
    func testHTMLUndZeichensaetze() throws {
        let html = "<html><head><title>Titel</title><style>x{}</style><script>var geheim=1</script></head><body><p>Gr&uuml;&#223;e &amp; <b>Fett</b>es</p><!-- weg --><td>A</td><td>B</td></body>"
        let t = Auszeichnung.text(html)
        XCTAssertTrue(t.contains("Grüße & Fettes"))
        XCTAssertFalse(t.contains("geheim") || t.contains("weg") || t.contains("AB"))
        XCTAssertEqual(Klartext.dekodieren(Data([0x47, 0x72, 0xFC, 0xDF, 0x65])), "Grüße")
        XCTAssertEqual(Klartext.dekodieren("Grüße".data(using: .utf16)!), "Grüße")
        XCTAssertEqual(Klartext.dekodieren("Grüße an alle".data(using: .utf16LittleEndian)!), "Grüße an alle")
    }
    func testMail() throws {
        let mail = """
            From: =?utf-8?Q?J=C3=B6rg_M=C3=BCller?= <j@example.org>\r
            Subject: =?UTF-8?B?RWlubGFkdW5nIHp1bSBHcmlsbGVu?=\r
             am Samstag\r
            Content-Type: multipart/mixed; boundary="xx"\r
            \r
            --xx\r
            Content-Type: multipart/alternative; boundary=yy\r
            \r
            --yy\r
            Content-Type: text/plain; charset=iso-8859-1\r
            Content-Transfer-Encoding: quoted-printable\r
            \r
            Wir gr=FC=DFen euch und bringen Kartoffel=\r
            salat mit.\r
            --yy\r
            Content-Type: text/html\r
            \r
            <p>HTML-Fassung</p>\r
            --yy--\r
            --xx\r
            Content-Type: application/pdf; name="Anfahrt.pdf"\r
            Content-Transfer-Encoding: base64\r
            \r
            AAAA\r
            --xx--\r
            """
        let u = ort.appendingPathComponent("a.eml")
        try Data(mail.utf8).write(to: u)
        let t = voll(try Mail.lesen(u))
        for w in ["Jörg Müller", "Einladung zum Grillen am Samstag", "grüßen", "Kartoffelsalat", "Anhang: Anfahrt.pdf"] {
            XCTAssertTrue(t.contains(w), w)
        }
        XCTAssertFalse(t.contains("HTML-Fassung"))
    }
    /// Nachgebaut nach dem bekannten Aufbau — KEINE echte Pages-Datei.
    func testIWorkNachgebaut() throws {
        func feld(_ n: Int, _ b: [UInt8]) -> [UInt8] { [UInt8(n << 3 | 2)] + zahl(b.count) + b }
        func zahl(_ v: Int) -> [UInt8] { v < 128 ? [UInt8(v)] : [UInt8(v & 127 | 128)] + zahl(v >> 7) }
        let inhalt = feld(3, Array("Pagestext Wacholder\u{2029}Zweiter Absatz".utf8))
        let info = [0x08, 0x01] + feld(2, [0x08] + zahl(2001) + [0x18] + zahl(inhalt.count))
        let roh = zahl(info.count) + info + inhalt
        // Snappy: ein Literal und eine Rückverweis-Kopie über die letzten 4 Bytes.
        let snappy = zahl(roh.count + 4) + [UInt8(60 << 2), UInt8(roh.count - 1)] + roh + [UInt8(3 << 2 | 2), 4, 0]
        let entpackt = try IWork.auspacken([0, UInt8(snappy.count), 0, 0] + snappy)
        XCTAssertEqual(entpackt, roh + roh.suffix(4))
        XCTAssertEqual(IWork.nachrichten(roh), ["Pagestext Wacholder\nZweiter Absatz"])
    }
    func testKaputtesFaelltNichtUm() throws {
        // Abgeschnittene und verfälschte Dateien: Fehler ja, Absturz nein.
        for n in ["vertrag.docx", "tabelle.xlsx", "folien.pptx", "vertrag.odt", "vertrag.doc", "tabelle.xls", "folien.ppt", "vertrag.rtf"] {
            let d = [UInt8](try Data(contentsOf: Self.probe(n))), endung = (n as NSString).pathExtension
            var zufall = Zufall(saat: 7)
            for runde in 0..<12 {
                var k = runde % 3 == 0 ? Array(d.prefix(d.count * (runde + 1) / 14)) : d
                if runde % 3 != 0 { for _ in 0..<40 { k[Int.random(in: 0..<min(k.count, runde % 3 == 1 ? 4000 : k.count), using: &zufall)] = .random(in: 0...255, using: &zufall) } }
                let u = ort.appendingPathComponent("k\(runde).\(endung)")
                try Data(k).write(to: u)
                _ = try? Formate.lesen(u, endung: endung)
            }
        }
    }
    func testAbschnitteVerlierenNichts() {
        let t = (0..<9000).map { "Zeile \($0)" }.joined(separator: "\n")
        let a = Klartext.abschnitte(t)
        XCTAssertGreaterThan(a.stellen.count, 2)
        XCTAssertEqual(a.stellen.map(\.text).joined(), t)
    }
}

struct Zufall: RandomNumberGenerator {
    var saat: UInt64
    mutating func next() -> UInt64 { saat = saat &* 6364136223846793005 &+ 1442695040888963407; return saat ^ saat >> 33 }
}
