import XCTest
@testable import Kern

@MainActor
final class LaufplanTests: XCTestCase {
    private var folge = ["a", "b", "c"]
    private var verlauf: [String] = []
    private var rest: [String: Int] = [:]

    private func plan(_ schritte: [String: Int]) -> Laufplan {
        rest = schritte
        let p = Laufplan()
        p.reihenfolge = { [unowned self] in self.folge }
        // Wie der Indexierer: schrittweise, bei Abbruch bleibt der Rest stehen.
        p.arbeit = { [unowned self] id in
            self.verlauf.append(id)
            while (self.rest[id] ?? 0) > 0, !Task.isCancelled { self.rest[id]! -= 1; await Task.yield() }
        }
        return p
    }
    private func fertig(_ p: Laufplan) async throws {
        for _ in 0..<2000 where p.laufend != nil || !p.wartend.isEmpty { try await Task.sleep(nanoseconds: 1_000_000) }
        XCTAssertNil(p.laufend)
        XCTAssertEqual(p.wartend, [])
    }
    private func bis(_ p: Laufplan, _ id: String) async throws {
        for _ in 0..<2000 where p.laufend != id { await Task.yield() }
        XCTAssertEqual(p.laufend, id)
    }

    func testReihenfolgeDesBenutzersGilt() async throws {
        let p = plan(["a": 3, "b": 3, "c": 3])
        folge = ["c", "a", "b"]
        for id in ["b", "a", "c"] { p.einreihen(id) }
        try await fertig(p)
        XCTAssertEqual(verlauf, ["c", "a", "b"])
    }

    func testVorziehenUnterbrichtUndSetztDanachFort() async throws {
        let p = plan(["a": 1_000_000, "b": 5, "c": 5])
        for id in folge { p.einreihen(id) }
        try await bis(p, "a")
        folge = ["c", "a", "b"]
        p.vorziehen("c")
        XCTAssertTrue(p.wechselt)
        p.vorziehen("c")            // doppelt gedrückt schadet nicht
        try await bis(p, "c")
        XCTAssertFalse(p.wechselt)
        XCTAssertGreaterThan(rest["a"]!, 0)
        rest["a"] = 5
        try await fertig(p)
        XCTAssertEqual(verlauf, ["a", "c", "a", "b"])
        XCTAssertEqual(rest.values.reduce(0, +), 0)
    }

    func testAnhaltenStelltNichtWiederAn() async throws {
        let p = plan(["a": 1_000_000, "b": 5])
        p.einreihen("a"); p.einreihen("b")
        try await bis(p, "a")
        p.anhalten("a")
        await p.auslaufen("a")
        try await fertig(p)
        XCTAssertEqual(verlauf, ["a", "b"])
        p.einreihen("a")
        try await bis(p, "a")
        p.vorziehen("b")
        p.allesAnhalten()
        try await fertig(p)
        XCTAssertEqual(verlauf, ["a", "b", "a"])
    }
}
