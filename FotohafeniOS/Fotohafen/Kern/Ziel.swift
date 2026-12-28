import Foundation

/// Ordnerstruktur unterhalb des Zielordners.
enum Struktur: String, Codable, CaseIterable, Identifiable {
    case jahrMonat, jahr, flach
    var id: String { rawValue }
}

/// Wohin eine Datei kommt und wie sie heißt.
enum Ziel {
    /// Zeichen, die auf der DiskStation oder über SMB Ärger machen.
    private static let verboten = Set("/\\:*?\"<>|")

    static func sauber(_ name: String) -> String {
        let ohne = String(name.map { zeichen in
            verboten.contains(zeichen) || zeichen.unicodeScalars.contains { $0.value < 32 } ? "_" : zeichen
        })
        let kurz = ohne.trimmingCharacters(in: CharacterSet(charactersIn: " ."))
        return kurz.isEmpty ? "Bild" : String(kurz.prefix(120))
    }

    /// „/home/Photos/iPhone/2026/12“
    static func ordner(stamm: String, struktur: Struktur, datum: Date?, kalender: Calendar = .current) -> String {
        var basis = stamm
        while basis.count > 1, basis.hasSuffix("/") { basis.removeLast() }
        guard struktur != .flach else { return basis }
        guard let datum else { return basis + "/Ohne Datum" }
        var gregorianisch = Calendar(identifier: .gregorian)
        gregorianisch.timeZone = kalender.timeZone
        let teile = gregorianisch.dateComponents([.year, .month], from: datum)
        let jahr = String(format: "%04d", teile.year ?? 0)
        if struktur == .jahr { return "\(basis)/\(jahr)" }
        return "\(basis)/\(jahr)/" + String(format: "%02d", teile.month ?? 0)
    }

    /// Eine Datei eines Bildes: „.HEIC“, „.MOV“ oder „_bearbeitet.JPG“.
    struct Teil: Equatable {
        var anhang: String
        var groesse: Int64
    }

    /// Sucht einen Namen, unter dem ALLE Dateien eines Bildes Platz haben.
    ///
    /// Standbild und Video eines Live Photos müssen denselben Namen tragen,
    /// sonst gehören sie auf der DiskStation nicht mehr zusammen — deshalb
    /// bekommt immer das ganze Bild den Zusatz „_1“, nie nur eine Datei.
    /// Gleicher Name und gleiche Größe heißt: liegt schon dort.
    ///
    /// - Parameter vorhanden: Name (kleingeschrieben) → Größe.
    /// - Returns: der Name und je Teil, ob er schon da ist.
    static func waehlen(basis: String, teile: [Teil],
                        vorhanden: [String: Int64]) -> (basis: String, da: [Bool]) {
        var nummer = 0
        while true {
            let kandidat = nummer == 0 ? basis : "\(basis)_\(nummer)"
            let gefunden = teile.map { vorhanden[(kandidat + $0.anhang).lowercased()] }
            if zip(teile, gefunden).allSatisfy({ $1 == nil || $1 == $0.groesse }) {
                return (kandidat, gefunden.map { $0 != nil })
            }
            nummer += 1
        }
    }
}
