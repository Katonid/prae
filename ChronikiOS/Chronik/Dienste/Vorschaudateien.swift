import Foundation
import ImageIO
import UIKit
import UniformTypeIdentifiers

// VORSCHAUDATEIEN: JEDES FOTO EINMAL KLEIN AUF DIE PLATTE (ab 1.0.57).
//
// Gemessen vom Nutzer 11/2026, Einstellungen → Tempo:
//   „Bild von Platte: 112× · zusammen 11.5 s" — also rund 100 ms je Bild.
//   „Buch sichern: 31 ms · 1742 KB JSON", „Buch öffnen: 141 ms".
// Dazu: „Die App ist wieder sehr viel träger geworden … 7 Jahre … 4,8 GB."
//
// Sichern und Öffnen sind schnell; die Zeit geht beim BILD hin. Bis 1.0.56
// wurde jedes Vorschaubild aus dem ORIGINAL gerechnet — im Schnitt fast
// 4 MB, oft HEIC mit 12 oder 48 Megapixeln, das ganz entpackt werden muss,
// bevor es verkleinert ist. Der Vorrat im Speicher hält davon 120 Stück und
// räumt bei Speicherdruck auf; jedes Blättern, jeder Zoom (andere Kante)
// holte das Original also wieder und wieder.
//
// Jetzt liegt neben jedem Foto EINMAL eine verkleinerte Fassung
// (`kante` Punkte an der langen Seite, JPEG; PNG, wenn das Bild durchsichtig
// ist) im Zwischenspeicher des Geräts (`Caches`, nicht in iCloud und nicht
// in der Datensicherung — iOS darf sie löschen, dann entstehen sie neu).
// Alles, was auf dem Bildschirm höchstens so groß gezeigt wird, kommt aus
// ihr; eine 1600er-JPEG ist in wenigen Millisekunden entpackt. Größer —
// stark hineingezoomt, Hintergrund über die Doppelseite — und fürs PDF
// bleibt es beim Original.
//
// Der Name hängt am Dateinamen des Originals, und der ist je Bild eindeutig
// (`UUID` beim Ablegen). Ersetzt ein bearbeitetes Foto sein Original
// (1.0.50), bekommt es einen NEUEN Dateinamen — also auch eine neue
// Vorschau; eine alte kann nie für ein neues Bild gehalten werden.
enum Vorschaudateien {
    /// Bis zu dieser Kante (Bildpunkte) kommt das Bild aus der Vorschau.
    static let kante = 1600
    // DIE ZWEITE, GRÖSSERE STUFE (ab 1.0.64, auf Wunsch des Nutzers 12/2026
    // nach dem Befund „Bild von Platte: 171× · zusammen 12.6 s" — beim
    // starken Hineinzoomen reichten 1600 Bildpunkte nicht, und das Original
    // wurde jedes Mal entpackt, ~74 ms je Bild). Sie wird NICHT im Voraus
    // für alle Fotos angelegt, sondern erst, wenn ein Bild wirklich so groß
    // gebraucht wird — nur gezoomte Bilder kosten den Platz (~1 MB je Bild).
    static let grosseKante = 2400

    private static let dateien = FileManager.default

    static func ordner(_ reise: UUID) -> URL {
        let basis = dateien.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Vorschauen", isDirectory: true)
            .appendingPathComponent(reise.uuidString, isDirectory: true)
        try? dateien.createDirectory(at: basis, withIntermediateDirectories: true)
        return basis
    }

    private static func pfade(_ reise: UUID, datei: String, gross: Bool = false) -> (jpg: URL, png: URL) {
        let ort = ordner(reise)
        let art = gross ? ".gross" : ".vorschau"
        return (ort.appendingPathComponent(datei + art + ".jpg"),
                ort.appendingPathComponent(datei + art + ".png"))
    }

    /// Woraus ein Bild der Kante `kante` gelesen wird: aus der Vorschau,
    /// wenn sie reicht (und angelegt werden kann), sonst aus dem Original.
    static func quelle(reise: UUID, datei: String, kante wunsch: Int) -> URL {
        let original = Bildarchiv.shared.pfad(reise, datei: datei)
        if wunsch <= kante {
            if let da = vorhanden(reise, datei: datei) { return da }
            return anlegen(reise: reise, datei: datei) ?? original
        }
        guard wunsch <= grosseKante else { return original }
        if let da = vorhanden(reise, datei: datei, gross: true) { return da }
        return anlegen(reise: reise, datei: datei, gross: true) ?? original
    }

    private static func vorhanden(_ reise: UUID, datei: String, gross: Bool = false) -> URL? {
        let p = pfade(reise, datei: datei, gross: gross)
        if dateien.fileExists(atPath: p.jpg.path) { return p.jpg }
        if dateien.fileExists(atPath: p.png.path) { return p.png }
        return nil
    }

    /// Legt die Vorschau aus dem Original an. `nil`, wenn das Original
    /// nicht lesbar ist (etwa noch in iCloud) — dann bleibt es beim alten Weg.
    @discardableResult
    static func anlegen(reise: UUID, datei: String, gross: Bool = false) -> URL? {
        let original = Bildarchiv.shared.pfad(reise, datei: datei)
        guard let quelle = CGImageSourceCreateWithURL(original as CFURL, nil) else { return nil }
        let wunsch: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: gross ? grosseKante : kante,
        ]
        guard let bild = CGImageSourceCreateThumbnailAtIndex(quelle, 0, wunsch as CFDictionary)
        else { return nil }
        let durchsichtig: Bool
        switch bild.alphaInfo {
        case .none, .noneSkipFirst, .noneSkipLast: durchsichtig = false
        default: durchsichtig = true
        }
        let p = pfade(reise, datei: datei, gross: gross)
        let ziel = durchsichtig ? p.png : p.jpg
        let zwischen = ziel.appendingPathExtension("neu")
        let art = (durchsichtig ? UTType.png : UTType.jpeg).identifier as CFString
        guard let schreiber = CGImageDestinationCreateWithURL(zwischen as CFURL, art, 1, nil)
        else { return nil }
        let guete: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: 0.85]
        CGImageDestinationAddImage(schreiber, bild, durchsichtig ? nil : guete as CFDictionary)
        guard CGImageDestinationFinalize(schreiber) else {
            try? dateien.removeItem(at: zwischen)
            return nil
        }
        // Erst fertig geschrieben, dann an seinen Platz: Eine halbe Datei
        // unter dem richtigen Namen hielte jeder spätere Blick für die
        // Vorschau.
        try? dateien.removeItem(at: ziel)
        do {
            try dateien.moveItem(at: zwischen, to: ziel)
        } catch {
            try? dateien.removeItem(at: zwischen)
            return dateien.fileExists(atPath: ziel.path) ? ziel : nil
        }
        return ziel
    }

    // EINMAL JE BUCH, IM HINTERGRUND: Was noch keine Vorschau hat, bekommt
    // eine — eines nach dem anderen, mit niedrigem Vorrang, damit das
    // Arbeiten am Buch Vorrang behält. Bei 1272 Fotos zu je ~100 ms sind
    // das gut zwei Minuten, und nur beim ersten Öffnen.
    private static let schloss = NSLock()
    nonisolated(unsafe) private static var laufend: Set<UUID> = []

    static func vorbereiten(_ reise: Reise) {
        let kennung = reise.id
        let namen = reise.fotos.map(\.datei)
        schloss.lock()
        let schonDabei = laufend.contains(kennung)
        if !schonDabei { laufend.insert(kennung) }
        schloss.unlock()
        guard !schonDabei else { return }
        Task.detached(priority: .background) {
            let anfang = Date()
            var neu = 0
            for name in namen {
                if vorhanden(kennung, datei: name) == nil, anlegen(reise: kennung, datei: name) != nil {
                    neu += 1
                }
            }
            if neu > 0 {
                Tempomesser.melde("Vorschauen anlegen", dauer: Date().timeIntervalSince(anfang),
                                  zusatz: "\(neu) neu, \(namen.count) Fotos")
            }
            schloss.lock()
            laufend.remove(kennung)
            schloss.unlock()
        }
    }
}
