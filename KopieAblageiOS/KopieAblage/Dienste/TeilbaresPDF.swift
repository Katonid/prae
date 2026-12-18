import CoreTransferable
import Foundation
import UniformTypeIdentifiers

/// Ein abgelegtes PDF zum Teilen — als KOPIE.
///
/// Lehre aus 1.0.3 (Bildschirmfoto des Nutzers, iPad): `ShareLink(item:)`
/// mit der URL einer Datei in iCloud Drive zeigt nur die Kopfzeile
/// „Kopie senden / Zusammenarbeiten", aber keine Apps zur Auswahl — iOS
/// behandelt iCloud-Dateien als gemeinsam bearbeitbar. Eine frische Kopie
/// im Zwischenordner ist eine gewöhnliche Datei; dann erscheint das
/// gewohnte Teilen-Blatt (Mail, Nachrichten, Drucken, Dateien …).
struct TeilbaresPDF: Transferable, Sendable {
    let url: URL
    let name: String

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .pdf) { pdf in
            SentTransferredFile(try pdf.kopie())
        }
        .suggestedFileName { $0.name + ".pdf" }
    }

    /// Koordiniert gelesen (iCloud), in einen eigenen Unterordner von
    /// `tmp` — so trägt die Kopie den richtigen Namen.
    func kopie() throws -> URL {
        let fm = FileManager.default
        let ordner = fm.temporaryDirectory
            .appendingPathComponent("Teilen", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: ordner, withIntermediateDirectories: true)
        let ziel = ordner.appendingPathComponent(name).appendingPathExtension("pdf")
        var fehler: NSError?
        var innen: Error?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &fehler) { ort in
            do { try fm.copyItem(at: ort, to: ziel) } catch { innen = error }
        }
        if let e = fehler ?? innen { throw e }
        return ziel
    }
}
