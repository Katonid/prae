import Foundation

/// Grundstil der Bildverbesserung.
enum Bildstil: String, CaseIterable, Identifiable, Codable, Sendable {
    case automatisch, farbe, grau, schwarzweiss, original

    var id: String { rawValue }

    var titel: String {
        switch self {
        case .automatisch: return "Automatisch"
        case .farbe: return "Farbe"
        case .grau: return "Graustufen"
        case .schwarzweiss: return "Schwarzweiß"
        case .original: return "Original"
        }
    }

    var symbol: String {
        switch self {
        case .automatisch: return "wand.and.stars"
        case .farbe: return "paintpalette"
        case .grau: return "circle.lefthalf.filled"
        case .schwarzweiss: return "doc.plaintext"
        case .original: return "photo"
        }
    }

    var erklaerung: String {
        switch self {
        case .automatisch: return "Papier aufhellen, Schatten glätten, Farben behalten."
        case .farbe: return "Kräftigere Farben und etwas mehr Kontrast."
        case .grau: return "Ohne Farbe, Papier hell, Schrift dunkel."
        case .schwarzweiss: return "Wie ein Fotokopierer: weißes Papier, schwarze Schrift."
        case .original: return "So, wie die Kamera es aufgenommen hat."
        }
    }
}

/// Wie eine Seite verbessert wird. Je Seite einstellbar; der Standard
/// gilt für neue Scans (Einstellungen).
struct Bildeinstellung: Equatable, Codable, Sendable {
    var stil: Bildstil = .automatisch
    /// −0,3 … +0,3 (0 = unverändert)
    var helligkeit: Double = 0
    /// 0,6 … 1,8 (1 = unverändert)
    var kontrast: Double = 1
    /// 0 … 1,2
    var schaerfe: Double = 0.4

    static let standard = Bildeinstellung()

    static let helligkeitBereich: ClosedRange<Double> = -0.3...0.3
    static let kontrastBereich: ClosedRange<Double> = 0.6...1.8
    static let schaerfeBereich: ClosedRange<Double> = 0...1.2

    /// Sind Helligkeit, Kontrast oder Schärfe vom Standard verstellt?
    var feinVerstellt: Bool {
        abs(helligkeit) > 0.005 || abs(kontrast - 1) > 0.005 || abs(schaerfe - Bildeinstellung.standard.schaerfe) > 0.005
    }

    /// Nichts zu tun — das Bild bleibt, wie es ist.
    var unveraendert: Bool {
        stil == .original && abs(helligkeit) < 0.005 && abs(kontrast - 1) < 0.005 && schaerfe < 0.01
    }

    /// Nachsichtig lesen: Ein neues Feld darf einen gemerkten Standard
    /// nicht unlesbar machen.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        stil = (try? c.decode(Bildstil.self, forKey: .stil)) ?? .automatisch
        helligkeit = (try? c.decode(Double.self, forKey: .helligkeit)) ?? 0
        kontrast = (try? c.decode(Double.self, forKey: .kontrast)) ?? 1
        schaerfe = (try? c.decode(Double.self, forKey: .schaerfe)) ?? 0.4
    }

    init(stil: Bildstil = .automatisch, helligkeit: Double = 0, kontrast: Double = 1, schaerfe: Double = 0.4) {
        self.stil = stil
        self.helligkeit = helligkeit
        self.kontrast = kontrast
        self.schaerfe = schaerfe
    }
}
