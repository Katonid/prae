import XCTest
@testable import Kern

/// Eigener Ordner je Test, räumt sich selbst weg.
class Pruefling: XCTestCase {
    var ort: URL!
    var register: Indexregister!

    override func setUpWithError() throws {
        ort = FileManager.default.temporaryDirectory.appendingPathComponent("docfinder-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dateien, withIntermediateDirectories: true)
        register = Indexregister(ordner: ort.appendingPathComponent("index"))
    }
    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: ort) }

    var dateien: URL { ort.appendingPathComponent("dateien") }
    var index: Indexdatenbank { get throws { try register.index("q") } }

    func schreibe(_ pfad: String, _ text: String) throws {
        let u = dateien.appendingPathComponent(pfad)
        try FileManager.default.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: u)
    }
    @discardableResult
    func lauf(_ quelle: (any Quellenanbieter)? = nil) async throws -> Fortschritt {
        await Indexierer.lauf(try index, quelle ?? Ordnerquelle(wurzel: dateien))
    }
    func namen(_ text: String, _ aendern: (inout Suchanfrage) -> Void = { _ in }, in i: Indexdatenbank? = nil) async throws -> [String] {
        var a = Suchanfrage(text: text)
        aendern(&a)
        let ziel = try i ?? index
        let e = try await Suche.suchen(a, in: [ziel])
        return try Suche.ausarbeiten(e.treffer[...], a, in: [ziel]).map(\.dokument.name).sorted()
    }
    static func probe(_ name: String) -> URL { Bundle.module.resourceURL!.appendingPathComponent("Proben/\(name)") }
}
