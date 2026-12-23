import Foundation

/// Woher Dokumente kommen. Neue Anbieter (Dropbox, WebDAV …) bekommen hier
/// einen Fall und eine eigene Umsetzung von `Quellenanbieter`.
enum Quellenart: String, Codable, CaseIterable, Sendable {
    case icloud, ordner, netzwerk, onedriveOrdner, onedriveKonto
}

/// Eine eingebundene Datenquelle. Jede hat ihre EIGENE Datenbankdatei —
/// so lässt sie sich einzeln entfernen, neu aufbauen und abgleichen.
struct Quelle: Codable, Identifiable, Hashable, Sendable {
    /// Wer den Index dieser Quelle schreibt: dieses Gerät oder ein anderes.
    enum Rolle: String, Codable, Sendable { case hauptgeraet, uebernommen }

    var id: String = UUID().uuidString
    var name: String
    var art: Quellenart
    /// Menschlich lesbarer Speicherort (Anzeige, kein Zugriffsweg).
    var ort: String = ""
    var aktiv = true
    var rolle: Rolle = .hauptgeraet
    /// Darf der Index in die private iCloud? Vorgabe NEIN — nur auf Ansage.
    var abgleichErlaubt = false
    /// Nur Microsoft: Kennung des Kontos (Schlüsselbund) und Teilordner.
    var konto: String?
    var unterordner: String = ""
}

/// Zustand eines Dokuments im Index. Nichts gilt stillschweigend als gelesen.
enum Dokumentstatus: Int, Codable, CaseIterable, Sendable {
    case ausstehend = 0
    case fertig = 1
    case fehler = 2
    case nichtUnterstuetzt = 3
    case verschluesselt = 4
    /// Gelesen, aber es steht kein Text darin.
    case ohneText = 5
}

/// Eine Datei, wie sie ein Quellenanbieter meldet.
struct Fund: Hashable, Sendable {
    /// Pfad relativ zur Quelle, mit „/“ getrennt, NFC.
    var pfad: String
    var groesse: Int64
    var geaendert: Double
    var erstellt: Double = 0
    /// Stabile Kennung (Inode bzw. Graph-Id). Leer = unbekannt.
    var kennung: String = ""
    /// Fassung des Inhalts (cTag bei OneDrive). Leer = Größe + Datum gelten.
    var fassung: String = ""
    /// Weblink, falls der Anbieter einen kennt.
    var link: String = ""

    var name: String { (pfad as NSString).lastPathComponent }
    var endung: String { (pfad as NSString).pathExtension.lowercased() }
}

/// Ein Stück Text mit seiner Fundstelle im Dokument.
struct Textstelle: Equatable, Sendable {
    enum Art: Int, Sendable { case name = 0, seite = 1, blatt = 2, folie = 3, abschnitt = 4 }
    var art: Art
    var nummer: Int
    var titel: String = ""
    var text: String
    var ocr = false

    /// „Seite 3“, „Blatt „Umsatz““ … — leer, wenn es nichts zu sagen gibt.
    var bezeichnung: String { Self.bezeichnung(art: art, nummer: nummer, titel: titel) }

    static func bezeichnung(art: Art, nummer: Int, titel: String) -> String {
        switch art {
        case .name: return "Dateiname"
        case .seite: return "Seite \(nummer)"
        case .blatt: return titel.isEmpty ? "Blatt \(nummer)" : "Blatt „\(titel)“"
        case .folie: return "Folie \(nummer)"
        case .abschnitt: return titel
        }
    }
}

/// Ergebnis einer Textentnahme.
struct Auszug: Sendable {
    var stellen: [Textstelle]
    var ocrSeiten = 0
    /// Etwas ging nur teilweise (z. B. einzelne Seiten unlesbar).
    var hinweis: String?
    var hatText: Bool { stellen.contains { !$0.text.allSatisfy(\.isWhitespace) } }
}

enum Auszugsfehler: Error, Equatable {
    case nichtUnterstuetzt(String)
    case verschluesselt
    /// Gekauftes E-Book mit Kopierschutz (DRM).
    case kopierschutz
    case beschaedigt(String)
    case zuGross
}

enum Quellenfehler: Error, Equatable, LocalizedError {
    case nichtErreichbar(String)
    case anmeldungNoetig
    case adminFreigabe
    case abgelehnt(String)

    var errorDescription: String? {
        switch self {
        case .nichtErreichbar(let grund): return "Nicht erreichbar: \(grund)"
        case .anmeldungNoetig: return "Die Microsoft-Anmeldung ist abgelaufen. Bitte neu anmelden."
        case .adminFreigabe:
            return "Die Organisation verlangt eine Freigabe durch die Administration, bevor DocFinder lesen darf."
        case .abgelehnt(let grund): return grund
        }
    }
}

/// Eine bereitgestellte Datei; `freigeben` räumt Temporäres wieder weg.
struct Bereitgestellt: Sendable {
    var url: URL
    var freigeben: @Sendable () -> Void = {}
}

/// Die gemeinsame Schnittstelle aller Datenquellen. Nur LESEND.
protocol Quellenanbieter: Sendable {
    /// Gleicht den Bestand mit dem Index ab (neu, geändert, bewegt, weg).
    func abgleichen(mit index: Indexdatenbank, meldung: @escaping @Sendable (Int) -> Void) async throws
    /// Stellt eine Datei zum Lesen bereit, lädt sie bei Bedarf.
    func bereitstellen(_ dokument: Dokument) async throws -> Bereitgestellt
}
