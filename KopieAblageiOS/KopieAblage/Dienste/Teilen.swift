import Foundation
import UIKit

/// Teilen eines abgelegten PDFs — als KOPIE, über Apples klassisches
/// Teilen-Blatt (`UIActivityViewController`).
///
/// Lehre aus 1.0.3: `ShareLink(item: url)` mit der URL einer Datei in
/// iCloud Drive zeigte nur die Kopfzeile „Kopie senden / Zusammenarbeiten",
/// keine Apps. Lehre aus 1.0.6 (Bildschirmfoto des Nutzers, iPad): Auch
/// `ShareLink` mit einer `Transferable`-Kopie (`FileRepresentation`, 1.0.4)
/// zeigte nur die Kopfzeile mit Symbol und Namen, wieder ohne Apps —
/// SwiftUI legt die Datei erst an, wenn das Blatt schon offen ist, und auf
/// dem iPad bleibt die Auswahl dann leer. Deshalb: Kopie ZUERST anlegen,
/// dann das Teilen-Blatt mit einer gewöhnlichen Datei-URL öffnen.
/// **Kein `ShareLink` mehr für Dateien.**
@MainActor
enum Teilen {
    /// Wo das Blatt auf dem iPad andockt.
    enum Anker {
        /// Am Teilen-Knopf oben rechts in der Leiste.
        case obenRechts
        /// Mitten im Bild (Kontextmenü, Formular).
        case mitte
    }

    /// Ein PDF der Ablage teilen: koordiniert kopiert, dann das Blatt.
    static func pdf(_ url: URL, name: String, anker: Anker = .mitte) async {
        let kopie = await Task.detached(priority: .userInitiated) { () -> URL? in
            try? kopieren(url, name: name)
        }.value
        guard let kopie else { return }
        datei(kopie, anker: anker)
    }

    /// Eine gewöhnliche Datei (schon außerhalb von iCloud) teilen.
    static func datei(_ url: URL, anker: Anker = .mitte) {
        guard let fenster = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .flatMap(\.windows)
            .first(where: \.isKeyWindow),
              var oben = fenster.rootViewController else { return }
        while let weiter = oben.presentedViewController, !weiter.isBeingDismissed { oben = weiter }

        let blatt = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        if let p = blatt.popoverPresentationController {
            p.sourceView = fenster
            let b = fenster.bounds
            switch anker {
            case .obenRechts:
                p.sourceRect = CGRect(x: b.maxX - 150, y: fenster.safeAreaInsets.top + 30, width: 1, height: 1)
                p.permittedArrowDirections = .up
            case .mitte:
                p.sourceRect = CGRect(x: b.midX, y: b.midY, width: 1, height: 1)
                p.permittedArrowDirections = []
            }
        }
        oben.present(blatt, animated: true)
    }

    /// Koordiniert gelesen (iCloud), in einen eigenen Unterordner von
    /// `tmp` — so trägt die Kopie den richtigen Namen.
    nonisolated static func kopieren(_ url: URL, name: String) throws -> URL {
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
