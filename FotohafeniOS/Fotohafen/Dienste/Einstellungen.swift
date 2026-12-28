import Foundation
import Security
import UIKit

/// Alles, was der Nutzer einstellt (ohne Kennwort).
struct Einstellungen: Codable, Equatable {
    var adresseHeim = ""
    var adresseUnterwegs = ""
    var benutzer = ""
    var ziel = ""
    var struktur = Struktur.jahrMonat

    var automatisch = false
    var nurWLAN = true
    var fotos = true
    var videos = true
    /// Das kurze Video eines Live Photos als eigene .MOV-Datei mitsichern.
    var liveVideo = true
    var bearbeitete = Bearbeitete.beides
    /// Leer = ganze Mediathek, sonst die Kennungen der gewählten Alben.
    var alben: [String] = []
    /// Nur Aufnahmen aus diesem Zeitraum. Beide Tage zählen mit; nil = offen.
    /// Vorgabe ist „ab heute“: Alte Bilder wandern nur, wenn man es so will.
    var abDatum: Date? = Calendar.current.startOfDay(for: .now)
    var bisDatum: Date?
    /// In diesen Ordnern der DiskStation wird (samt Unterordnern)
    /// nachgesehen, ob ein Bild schon da ist — gleich, von welcher App.
    var vergleichsordner: [String] = []

    enum Bearbeitete: String, Codable, CaseIterable, Identifiable {
        case beides, original, bearbeitet
        var id: String { rawValue }
    }

    var eingerichtet: Bool { !benutzer.isEmpty && !ziel.isEmpty }

    private static let schluessel = "einstellungen"
    static func laden() -> Einstellungen {
        // Über die Vorgaben gelegt: Kommt in einer späteren Fassung ein Feld
        // dazu, gingen sonst alle bisherigen Einstellungen verloren.
        func woerterbuch(_ daten: Data?) -> [String: Any] {
            daten.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
        }
        let gespeichert = woerterbuch(UserDefaults.standard.data(forKey: schluessel))
        var vorgabe = woerterbuch(try? JSONEncoder().encode(Einstellungen()))
        // Ein leeres Datum wird beim Speichern weggelassen und heißt „offen“,
        // nicht „ab heute“.
        if !gespeichert.isEmpty { vorgabe["abDatum"] = nil }
        let alles = vorgabe.merging(gespeichert) { _, neu in neu }
        guard let daten = try? JSONSerialization.data(withJSONObject: alles),
              let gelesen = try? JSONDecoder().decode(Einstellungen.self, from: daten) else { return Einstellungen() }
        return gelesen
    }
    func sichern() {
        UserDefaults.standard.set(try? JSONEncoder().encode(self), forKey: Self.schluessel)
    }
}

/// Für die Oberfläche; die Dienste lesen `Einstellungen.laden()`.
@MainActor
final class Einstellungsablage: ObservableObject {
    static let geteilt = Einstellungsablage()
    @Published var werte: Einstellungen {
        didSet {
            guard werte != oldValue else { return }
            werte.sichern()
            geaendert(von: oldValue)
        }
    }
    private init() { werte = .laden() }

    private func geaendert(von alt: Einstellungen) {
        let neu = werte
        Task {
            // Was jetzt zusätzlich mitsoll, fehlt auch bei schon
            // gesicherten Bildern — die noch einmal ansehen.
            if neu.liveVideo != alt.liveVideo || neu.bearbeitete != alt.bearbeitete {
                Buch.geteilt.allesNochmalAnsehen()
            }
            // Der laufende Durchgang kennt noch die alten Werte. Vor allem darf
            // nach einem engeren Zeitraum nichts Älteres mehr hinausgehen.
            let andereAuswahl = neu.abDatum != alt.abDatum || neu.bisDatum != alt.bisDatum || neu.alben != alt.alben
                || neu.fotos != alt.fotos || neu.videos != alt.videos || neu.ziel != alt.ziel || neu.struktur != alt.struktur
                || neu.vergleichsordner != alt.vergleichsordner
            await Sicherung.geteilt.neuAnsetzen(verwerfen: andereAuswahl)
            Hintergrund.planen()
        }
    }
}

/// Kennwort und Gerätemarke im Schlüsselbund. „AfterFirstUnlock“, damit auch
/// ein Lauf im Hintergrund bei gesperrtem Gerät sich anmelden kann.
enum Schluesselbund {
    struct Fehler: Error { let status: OSStatus }

    private static func suche(_ name: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "de.familie.fotohafen",
         kSecAttrAccount as String: name]
    }

    static func lesen(_ name: String) -> String? {
        var frage = suche(name)
        frage[kSecReturnData as String] = true
        var fund: CFTypeRef?
        guard SecItemCopyMatching(frage as CFDictionary, &fund) == errSecSuccess, let daten = fund as? Data else { return nil }
        return String(decoding: daten, as: UTF8.self)
    }

    static func schreiben(_ name: String, _ wert: String?) throws {
        SecItemDelete(suche(name) as CFDictionary)
        guard let wert else { return }
        var neu = suche(name)
        neu[kSecValueData as String] = Data(wert.utf8)
        neu[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let status = SecItemAdd(neu as CFDictionary, nil)
        guard status == errSecSuccess else { throw Fehler(status: status) }
    }
}
