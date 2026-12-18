import PDFKit
import UIKit

/// Was zu einer abgelegten Seite gehört, um sie später VOLLSTÄNDIG neu zu
/// bearbeiten: Ecken auf dem ganzen Foto, Bildeinstellung, Größe.
struct Originalangaben: Codable {
    var ecken: Viereck
    var einstellung: Bildeinstellung
    var breiteMM: Double
    var hoeheMM: Double
}

/// Die ungeschnittenen, ungefilterten Fotos abgelegter Dokumente — nicht
/// in der Mediathek, sondern unsichtbar neben den PDFs:
///
///     (Behälter)/Daten/Originale/<Kennung>/seite-01.jpg …
///     (Behälter)/Daten/Originale/<Kennung>/angaben.json
///
/// Ohne iCloud im Ordner „Application Support". Die Kennung steht als
/// Stichwort `kopieablage:<Kennung>` im PDF — so findet ein umbenanntes
/// oder auf ein anderes Gerät gewandertes Dokument seine Fotos wieder.
/// Fehlen sie (älteres Dokument, Apples Scanner nicht beteiligt — oder
/// noch nicht aus iCloud geladen), wird aus dem PDF nachbearbeitet.
enum Originale {
    static let praefix = "kopieablage:"

    static func stichwort(_ kennung: String) -> String { praefix + kennung }

    /// Die Kennung aus den PDF-Stichwörtern.
    static func kennung(von url: URL) -> String? {
        guard let d = PDFDocument(url: url) else { return nil }
        return kennung(in: d)
    }

    static func kennung(in d: PDFDocument) -> String? {
        let roh = d.documentAttributes?[PDFDocumentAttribute.keywordsAttribute]
        let woerter: [String]
        if let liste = roh as? [String] {
            woerter = liste
        } else if let text = roh as? String {
            woerter = text.components(separatedBy: CharacterSet(charactersIn: ", "))
        } else {
            return nil
        }
        return woerter.first { $0.hasPrefix(praefix) }.map { String($0.dropFirst(praefix.count)) }
    }

    /// Ordner aller Originale (iCloud-Daten oder lokal).
    static func basis(daten: URL?) -> URL {
        let wurzel = daten ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Daten", isDirectory: true)
        return wurzel.appendingPathComponent("Originale", isDirectory: true)
    }

    // MARK: Sichern

    /// Schreibt die Fotos und Angaben (ersetzt einen alten Stand gleicher
    /// Kennung). Läuft abseits des Hauptfadens.
    static func sichern(_ seiten: [(foto: UIImage, angaben: Originalangaben)], kennung: String, basis: URL) async throws {
        let ziel = basis.appendingPathComponent(kennung, isDirectory: true)
        let paket = Paket(seiten: seiten)
        try await Task.detached(priority: .utility) {
            let fm = FileManager.default
            try fm.createDirectory(at: basis, withIntermediateDirectories: true)
            var fehler: NSError?
            var innen: Error?
            NSFileCoordinator().coordinate(writingItemAt: ziel, options: .forReplacing, error: &fehler) { ort in
                do {
                    try? fm.removeItem(at: ort)
                    try fm.createDirectory(at: ort, withIntermediateDirectories: true)
                    for (i, s) in paket.seiten.enumerated() {
                        guard let jpeg = s.foto.jpegData(compressionQuality: 0.85) else { continue }
                        try jpeg.write(to: ort.appendingPathComponent(dateiname(i)), options: .atomic)
                    }
                    let json = try JSONEncoder().encode(paket.seiten.map(\.angaben))
                    try json.write(to: ort.appendingPathComponent("angaben.json"), options: .atomic)
                } catch {
                    innen = error
                }
            }
            if let e = fehler ?? innen { throw e }
        }.value
    }

    static func loeschen(kennung: String, basis: URL) {
        let ziel = basis.appendingPathComponent(kennung, isDirectory: true)
        guard FileManager.default.fileExists(atPath: ziel.path) else { return }
        var fehler: NSError?
        NSFileCoordinator().coordinate(writingItemAt: ziel, options: .forDeleting, error: &fehler) { ort in
            try? FileManager.default.removeItem(at: ort)
        }
    }

    // MARK: Laden

    /// Die Seiten zum Nachbearbeiten — oder `nil`, wenn es keine Originale
    /// gibt. Holt sie aus iCloud, wenn sie noch nicht auf dem Gerät sind
    /// (höchstens `warten` Sekunden).
    static func laden(kennung: String, basis: URL, warten: Double = 30) async -> [Eingangsbild]? {
        let ordner = basis.appendingPathComponent(kennung, isDirectory: true)
        let angabenURL = ordner.appendingPathComponent("angaben.json")
        guard await bereit(angabenURL, warten: warten),
              let daten = lesen(angabenURL),
              let angaben = try? JSONDecoder().decode([Originalangaben].self, from: daten),
              !angaben.isEmpty else { return nil }
        var seiten: [Eingangsbild] = []
        for (i, a) in angaben.enumerated() {
            let url = ordner.appendingPathComponent(dateiname(i))
            guard await bereit(url, warten: warten), let d = lesen(url), let foto = UIImage(data: d) else { return nil }
            let gerade = await Bildwerk.geradeGezogen(foto, ecken: a.ecken)
            seiten.append(Eingangsbild(bild: gerade, quelle: foto, ecken: a.ecken,
                                       groesseMM: CGSize(width: a.breiteMM, height: a.hoeheMM),
                                       herkunft: .abgelegt, einstellung: a.einstellung))
        }
        return seiten
    }

    private static func dateiname(_ i: Int) -> String { String(format: "seite-%02d.jpg", i + 1) }

    /// Liegt die Datei auf dem Gerät? Wenn nicht: aus iCloud holen und
    /// warten. Eine Datei, von der es nicht einmal einen Platzhalter gibt,
    /// fehlt wirklich.
    private static func bereit(_ url: URL, warten: Double) async -> Bool {
        let fm = FileManager.default
        if fm.fileExists(atPath: url.path) { return true }
        let platzhalter = url.deletingLastPathComponent().appendingPathComponent("." + url.lastPathComponent + ".icloud")
        guard fm.fileExists(atPath: platzhalter.path) else { return false }
        try? fm.startDownloadingUbiquitousItem(at: url)
        let ende = Date().addingTimeInterval(warten)
        while Date() < ende {
            try? await Task.sleep(for: .milliseconds(400))
            if fm.fileExists(atPath: url.path) { return true }
        }
        return false
    }

    private static func lesen(_ url: URL) -> Data? {
        var fehler: NSError?
        var daten: Data?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &fehler) { ort in
            daten = try? Data(contentsOf: ort)
        }
        return daten
    }

    /// Reicht die Seiten an den Hintergrundfaden (UIImage wird dort nur
    /// gelesen).
    private struct Paket: @unchecked Sendable {
        let seiten: [(foto: UIImage, angaben: Originalangaben)]
    }
}
