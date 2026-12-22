import Foundation

/// Merkt sich freigegebene Ordner über den Neustart hinweg
/// („Security-Scoped Bookmarks“). Auf dem Mac ausdrücklich NUR LESEND.
@MainActor
final class Lesezeichen {
    private var offen: [String: URL] = [:]
    private let speicher = UserDefaults.standard
    private func schluessel(_ quelle: String) -> String { "lesezeichen-\(quelle)" }

    func hat(_ quelle: String) -> Bool { speicher.data(forKey: schluessel(quelle)) != nil }

    func merken(_ url: URL, fuer quelle: String) throws {
        let zugriff = url.startAccessingSecurityScopedResource()
        defer { if zugriff { url.stopAccessingSecurityScopedResource() } }
        #if os(macOS)
        // Manche Anbieter lehnen das ausdrücklich lesende Lesezeichen ab. Das
        // gewöhnliche gibt auch nicht mehr her: Der Sandkasten hat kein Schreibrecht.
        let daten = try (try? url.bookmarkData(options: [.withSecurityScope, .securityScopeAllowOnlyReadAccess]))
            ?? url.bookmarkData(options: .withSecurityScope)
        #else
        let daten = try url.bookmarkData(options: .minimalBookmark)
        #endif
        vergessen(quelle)
        speicher.set(daten, forKey: schluessel(quelle))
    }

    /// Der Ordner, bereit zum Lesen. Der Zugriff bleibt bis zum Beenden offen.
    func url(_ quelle: String) throws -> URL {
        if let u = offen[quelle], FileManager.default.isReadableFile(atPath: u.path) { return u }
        guard let daten = speicher.data(forKey: schluessel(quelle)) else {
            throw Quellenfehler.abgelehnt("Für diese Quelle ist auf diesem Gerät kein Ordner zugeordnet.")
        }
        var veraltet = false
        let u: URL
        do {
            #if os(macOS)
            u = try URL(resolvingBookmarkData: daten, options: [.withSecurityScope, .withoutUI], bookmarkDataIsStale: &veraltet)
            #else
            u = try URL(resolvingBookmarkData: daten, bookmarkDataIsStale: &veraltet)
            #endif
        } catch { throw Quellenfehler.nichtErreichbar("Der Ordner ist nicht verbunden oder wurde entfernt") }
        if offen[quelle] != u {
            offen.removeValue(forKey: quelle)?.stopAccessingSecurityScopedResource()
            guard u.startAccessingSecurityScopedResource() else {
                throw Quellenfehler.nichtErreichbar("Kein Zugriff auf den Ordner. Bitte neu zuordnen.")
            }
            offen[quelle] = u
        }
        if veraltet { try? auffrischen(u, quelle) }
        return u
    }

    private func auffrischen(_ u: URL, _ quelle: String) throws {
        #if os(macOS)
        speicher.set(try u.bookmarkData(options: [.withSecurityScope, .securityScopeAllowOnlyReadAccess]), forKey: schluessel(quelle))
        #else
        speicher.set(try u.bookmarkData(options: .minimalBookmark), forKey: schluessel(quelle))
        #endif
    }

    func vergessen(_ quelle: String) {
        offen.removeValue(forKey: quelle)?.stopAccessingSecurityScopedResource()
        speicher.removeObject(forKey: schluessel(quelle))
    }

    /// Erkennt am Ort, was für ein Ordner es ist.
    static func art(_ url: URL) -> Quellenart {
        let p = url.path
        if p.contains("com~apple~CloudDocs") || p.contains("/Mobile Documents/") { return .icloud }
        if p.localizedCaseInsensitiveContains("onedrive") { return .onedriveOrdner }
        if (try? url.resourceValues(forKeys: [.volumeIsLocalKey]))?.volumeIsLocal == false { return .netzwerk }
        return .ordner
    }

    /// Lesbarer Ort statt „/Users/…/Mobile Documents/com~apple~CloudDocs“.
    static func ortsname(_ url: URL) -> String {
        let p = url.path
        for (kennung, name) in [("com~apple~CloudDocs", "iCloud Drive"), ("/Library/CloudStorage/", "")] {
            if let r = p.range(of: kennung) {
                let rest = p[r.upperBound...].trimmingCharacters(in: CharacterSet(charactersIn: "/"))
                return [name, rest].filter { !$0.isEmpty }.joined(separator: "/").replacingOccurrences(of: "/", with: " › ")
            }
        }
        #if os(macOS)
        return (p as NSString).abbreviatingWithTildeInPath
        #else
        return url.lastPathComponent
        #endif
    }
}
