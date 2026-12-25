import XCTest
@testable import Kern

final class SuchfelderTests: Pruefling {
    func testFelderWerdenSuchtext() {
        XCTAssertEqual(Suchfelder(alle: "Miete Strom", folge: "große Bleiche", eines: "2023, 2024", ohne: "Telekom Post").text,
                       "Miete Strom \"große Bleiche\" (2023 ODER 2024) -Telekom -Post")
        XCTAssertEqual(Suchfelder(eines: "Miete").text, "Miete")
        XCTAssertEqual(Suchfelder(folge: "„große Bleiche“").text, "\"große Bleiche\"")
        XCTAssertEqual(Suchfelder(ohne: "-Telekom „Alte Post“").text, "-Telekom -\"Alte Post\"")
        for f in [" ", "-", "UND", "\"\"", "( )"] { XCTAssertEqual(Suchfelder(alle: f, folge: " ", eines: f, ohne: f).text, "", f) }
    }
    func testHinUndZurueck() {
        let voll = Suchfelder(alle: "Miete Strom", folge: "große Bleiche", eines: "2023 2024", ohne: "Telekom \"alte Post\"")
        XCTAssertEqual(Suchfelder(voll.text), voll)
        let zwei = Suchfelder(folge: "\"a1 b1\" \"c1 d1\"")
        XCTAssertEqual(Suchfelder(zwei.text), zwei)
        XCTAssertEqual(Suchfelder("Miete ODER Pacht"), Suchfelder(eines: "Miete Pacht"))
        XCTAssertNil(Suchfelder("(a1 ODER b1) (c1 ODER d1)"))
        XCTAssertNil(Suchfelder("a1 ODER (b1 c1)"))
        XCTAssertEqual(Suchfelder(""), Suchfelder(alle: ""))
    }
    func testMaskeFindetDasRichtige() async throws {
        try schreibe("1.txt", "Miete und Strom in der großen Bleiche 2024")
        try schreibe("2.txt", "Strom und Miete 2023, Rechnung der Telekom")
        try schreibe("3.txt", "Miete 2024 ohne das andere")
        try schreibe("4.txt", "Strom Miete 2022")
        try await lauf()
        func treffer(_ f: Suchfelder) async throws -> [String] { try await namen(f.text, in: index).sorted() }
        var t = try await treffer(Suchfelder(alle: "strom miete")); XCTAssertEqual(t, ["1.txt", "2.txt", "4.txt"])
        t = try await treffer(Suchfelder(folge: "Miete und Strom")); XCTAssertEqual(t, ["1.txt"])
        t = try await treffer(Suchfelder(alle: "miete", ohne: "telekom 2022")); XCTAssertEqual(t, ["1.txt", "3.txt"])
        t = try await treffer(Suchfelder(alle: "strom", eines: "2023 2024")); XCTAssertEqual(t, ["1.txt", "2.txt"])
    }
}
