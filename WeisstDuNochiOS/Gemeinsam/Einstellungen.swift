import Foundation

enum Rolle: String { case verteilen, empfangen }

/// Liegt in der App-Gruppe, damit das Widget dasselbe sieht.
enum Einstellungen {
    static let gruppe = "group.de.familie.weisstdunoch"
    static let ablage = UserDefaults(suiteName: gruppe) ?? .standard

    static var rolle: Rolle? {
        get { ablage.string(forKey: "rolle").flatMap(Rolle.init) }
        set { ablage.set(newValue?.rawValue, forKey: "rolle") }
    }

    /// Kennung dieses Geräts, um eigene von fremden Beiträgen zu unterscheiden.
    static var geraet: String {
        if let g = ablage.string(forKey: "geraet") { return g }
        let neu = UUID().uuidString
        ablage.set(neu, forKey: "geraet")
        return neu
    }

    /// Beim Verteiler: für wen das Widget etwas zeigen kann (Bereich → Name).
    static var personen: [String: String] {
        get { ablage.dictionary(forKey: "personen") as? [String: String] ?? [:] }
        set { ablage.set(newValue, forKey: "personen") }
    }

    static var ordner: URL {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: gruppe)
            ?? URL.applicationSupportDirectory
    }
}
