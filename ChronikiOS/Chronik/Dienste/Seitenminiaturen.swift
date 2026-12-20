import UIKit

// MINIATUREN DER SEITEN für die Seitenleiste (ab 1.0.87).
//
// Ansage des Nutzers 12/2026: „Ich merke, dass ich bei nur einem Kapitel
// natürlich keinerlei Sprungmarkierungen in dem Dokument habe … Irgendeine
// Vorschau in klein, bei der die Seiten am linken Rand ohne zu ruckeln
// scrollbar sind … Man muss schnell im Dokument navigieren können, ohne
// dass man immer komplett alle Seiten verwischen muss."
//
// Warum ein BILD je Seite und keine verkleinerte Seitenansicht: Eine
// `SeitenflaecheView` in klein wäre derselbe Aufwand wie eine große — jeder
// Textkasten ein voller CoreText-Satz, jedes Foto ein Vorschaubild, alles
// auf dem Hauptfaden, bei jeder Änderung am Buch neu. Genau das ruckelt.
// Hier wird jede Seite EINMAL abseits des Hauptfadens gezeichnet, mit
// demselben Setzer wie das PDF (`Buchausgabe.zeichneSeite`, Lehre „Seite
// und PDF aus einem Setzer"), und als fertiges Bild gemerkt. Die Leiste
// rollt danach nur noch Bilder.
//
// Neu gezeichnet wird eine Seite nur, wenn sich ihr SCHLÜSSEL ändert
// (`Seitenleiste.schluessel`: Inhalt der Seite, Nummer, Gestaltung,
// Typografie, Kapitelname). Fotos kommen aus den Vorschaudateien
// (`Auftrag.vorschau`), nie aus dem Original.
final class Seitenminiaturen {
    static let shared = Seitenminiaturen()

    /// Breite einer Miniatur in Punkten. Die Höhe folgt dem Seitenformat.
    static let breite: CGFloat = 116

    private let vorrat: NSCache<NSString, UIImage> = {
        let vorrat = NSCache<NSString, UIImage>()
        // 116 × ~164 pt bei Maßstab 2 ≈ 300 KB je Bild; 600 Bilder sind
        // gut 170 MB im schlimmsten Fall — NSCache räumt bei Speicherdruck
        // von selbst, und eine verlorene Miniatur wird einfach neu gezeichnet.
        vorrat.countLimit = 600
        return vorrat
    }()

    // EINE Reihe, der Reihe nach: Wer schnell durch die Leiste wischt, soll
    // nicht hundert Seiten gleichzeitig setzen lassen. Abgebrochene
    // Wünsche (die Zeile ist schon wieder aus dem Bild) werden übersprungen.
    private let reihe = DispatchQueue(label: "Seitenminiaturen", qos: .userInitiated)

    func ausVorrat(_ schluessel: Int) -> UIImage? {
        vorrat.object(forKey: String(schluessel) as NSString)
    }

    /// Zeichnet die Seite (oder holt sie aus dem Vorrat). Kehrt mit `nil`
    /// zurück, wenn die Aufgabe abgebrochen wurde, bevor sie dran war.
    func bild(_ buchseite: Buchseite, reise: Reise, schluessel: Int) async -> UIImage? {
        if let da = ausVorrat(schluessel) { return da }
        let abbruch = Abbruchmarke()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { (fertig: CheckedContinuation<UIImage?, Never>) in
                reihe.async { [weak self] in
                    guard let self, !abbruch.gesetzt else { fertig.resume(returning: nil); return }
                    if let da = self.ausVorrat(schluessel) { fertig.resume(returning: da); return }
                    let bild = autoreleasepool { Self.zeichnen(buchseite, reise: reise) }
                    if let bild {
                        self.vorrat.setObject(bild, forKey: String(schluessel) as NSString)
                    }
                    fertig.resume(returning: bild)
                }
            }
        } onCancel: {
            abbruch.setzen()
        }
    }

    private static func zeichnen(_ buchseite: Buchseite, reise: Reise) -> UIImage? {
        let endformat = reise.flaeche(buchseite).groesse
        guard endformat.width > 1, endformat.height > 1 else { return nil }
        let faktor = breite / endformat.width
        let groesse = CGSize(width: breite, height: (endformat.height * faktor).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        format.opaque = true

        var auftrag = Buchausgabe.Auftrag()
        auftrag.vorschau = true
        // Keine JPEG-Einbettung (die ist nur fürs PDF) — 0 schaltet sie ab.
        auftrag.jpegGuete = 0
        // So fein, wie die Miniatur Bildpunkte hat, mit etwas Reserve für
        // einen Ausschnitt: Seitenpunkt × Faktor × Maßstab 2 × 1,5.
        auftrag.zieldpi = Double(72 * faktor * 2 * 1.5)
        auftrag.bildkante = 600

        return UIGraphicsImageRenderer(size: groesse, format: format).image { kontext in
            UIColor.white.setFill()
            kontext.fill(CGRect(origin: .zero, size: groesse))
            let zusammenhang = kontext.cgContext
            zusammenhang.scaleBy(x: faktor, y: faktor)
            // Das Endformat und nicht mehr: Der Anschnitt läuft beim
            // Zeichnen bis in negative Lagen und würde sonst am Rand fehlen
            // bzw. überstehen.
            zusammenhang.clip(to: CGRect(origin: .zero, size: endformat))
            Buchausgabe.zeichneSeite(buchseite, reise: reise, karten: [:],
                                     auftrag: auftrag, in: zusammenhang)
        }
    }
}

/// Ein Merker, den der Abbruch einer Aufgabe setzt und die Reihe liest.
private final class Abbruchmarke: @unchecked Sendable {
    private let schloss = NSLock()
    private var wert = false
    var gesetzt: Bool { schloss.lock(); defer { schloss.unlock() }; return wert }
    func setzen() { schloss.lock(); wert = true; schloss.unlock() }
}
