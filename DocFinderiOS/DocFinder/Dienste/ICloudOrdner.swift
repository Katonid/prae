import Foundation

/// Der Austauschordner im iCloud-Behälter der App: `<Behälter>/Index/<Quelle>/`.
/// Er liegt bewusst AUSSERHALB von `Documents` — sonst stünde er sichtbar in
/// iCloud Drive und ließe sich versehentlich teilen oder löschen.
struct ICloudOrdner: Austauschordner {
    static let behaelter = "iCloud.de.familie.docfinder"
    let wurzel: URL

    /// Sucht den Behälter (blockiert, deshalb abseits des Hauptfadens).
    static func finden() async -> ICloudOrdner? {
        await Task.detached(priority: .utility) {
            guard let u = FileManager.default.url(forUbiquityContainerIdentifier: behaelter) else { return nil }
            let w = u.appendingPathComponent("Index", isDirectory: true)
            try? FileManager.default.createDirectory(at: w, withIntermediateDirectories: true)
            return ICloudOrdner(wurzel: w)
        }.value
    }

    /// Verzeichnis einschließlich noch nicht geladener Einträge.
    private func namen(_ ordner: URL) -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: ordner.path)) ?? []).compactMap {
            if $0.hasPrefix(".") { return $0.hasSuffix(".icloud") ? String($0.dropFirst().dropLast(7)) : nil }
            return $0
        }
    }

    func quellen() async throws -> [String] { namen(wurzel).filter { UUID(uuidString: $0) != nil } }
    func dateien(_ quelle: String) async throws -> [String] { namen(wurzel.appendingPathComponent(quelle)) }

    func holen(_ pfad: String) async throws -> URL? {
        let u = wurzel.appendingPathComponent(pfad)
        guard namen(u.deletingLastPathComponent()).contains(u.lastPathComponent) else { return nil }
        try? FileManager.default.startDownloadingUbiquitousItem(at: u)
        // Ein ganzer Index kann Hunderte MB groß sein, Manifest und Stand nie.
        try await Ordnerquelle.koordiniertLaden(u, wartezeit: pfad.hasSuffix(".json") ? 60 : 3600)
        return u
    }

    func ablegen(_ datei: URL, als pfad: String) async throws {
        let ziel = wurzel.appendingPathComponent(pfad)
        try FileManager.default.createDirectory(at: ziel.deletingLastPathComponent(), withIntermediateDirectories: true)
        try koordiniert(ziel, .forReplacing) { u in
            // Erst außerhalb kopieren, dann tauschen: nie eine halbe Datei zeigen.
            let neben = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            defer { try? FileManager.default.removeItem(at: neben) }
            try FileManager.default.copyItem(at: datei, to: neben)
            if FileManager.default.fileExists(atPath: u.path) { _ = try FileManager.default.replaceItemAt(u, withItemAt: neben) }
            else { try FileManager.default.moveItem(at: neben, to: u) }
        }
    }

    func loeschen(_ pfad: String) async throws {
        try koordiniert(wurzel.appendingPathComponent(pfad), .forDeleting) { try FileManager.default.removeItem(at: $0) }
    }

    private func koordiniert(_ url: URL, _ art: NSFileCoordinator.WritingOptions, _ arbeit: (URL) throws -> Void) throws {
        var aussen: NSError?
        var innen: Error?
        NSFileCoordinator().coordinate(writingItemAt: url, options: art, error: &aussen) { u in
            do { try arbeit(u) } catch { innen = error }
        }
        if let f = innen ?? aussen { throw f }
    }
}

/// Meldet, wenn sich in der iCloud eine Datei dieses Namens ändert.
@MainActor
final class ICloudBeobachter {
    private let abfrage = NSMetadataQuery()
    private var marken: [NSObjectProtocol] = []

    init(_ datei: String, geaendert: @escaping @MainActor () -> Void) {
        abfrage.searchScopes = [NSMetadataQueryUbiquitousDataScope]
        abfrage.predicate = NSPredicate(format: "%K == %@", NSMetadataItemFSNameKey, datei)
        for name in [Notification.Name.NSMetadataQueryDidFinishGathering, .NSMetadataQueryDidUpdate] {
            marken.append(NotificationCenter.default.addObserver(forName: name, object: abfrage, queue: .main) { _ in
                MainActor.assumeIsolated { geaendert() }
            })
        }
        abfrage.start()
    }
}
