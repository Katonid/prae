import Foundation

/// Gleicht die Einstellungen über iCloud ab — Bildstandard, Papier,
/// Farbdruck, Textgestaltung und den Textentwurf. Am iPhone eingefügt, am
/// iPad gedruckt.
///
/// Eine kleine Datei im UNSICHTBAREN Teil des Behälters
/// (`Daten/einstellungen.plist`), keine Schlüssel-Wert-Ablage von iCloud:
/// Die bräuchte ein eigenes Recht in der Entitlements-Datei, und ein Recht,
/// das die App-Id nicht trägt, macht das Projekt unsignierbar (Lehre aus
/// dem Reisebuch 1.0.45). So reicht „iCloud Documents".
///
/// Es gilt der jüngere Stand (`_geaendert`). Gelesen wird beim Start und
/// immer dann, wenn iCloud eine neue Fassung meldet; geschrieben wird
/// 1,5 s nach der letzten Änderung hier.
@MainActor
final class Einstellungsabgleich {
    /// Was abgeglichen wird. Gerätesachen (Drucker, Fenster) gehören nicht
    /// dazu.
    static let schluessel = ["farbig", "bogen", "nachDruckFragen", "datumVoran",
                             "standardBild", "textGestaltung", "textEntwurf"]
    private static let standKey = "abgleichStand"

    private var datei: URL?
    private var abfrage: NSMetadataQuery?
    private var beobachter: [NSObjectProtocol] = []
    private var schreiben: Task<Void, Never>?
    /// Der zuletzt geschriebene oder übernommene Stand — ändert sich nichts
    /// daran, wird nicht geschrieben (sonst schaukelten sich zwei Geräte auf).
    private var zuletzt: NSDictionary = [:]

    func starten(datei: URL) {
        guard self.datei == nil else { return }
        self.datei = datei
        zuletzt = schnappschuss() as NSDictionary

        let z = NotificationCenter.default
        beobachter.append(z.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.spaeterSchreiben() }
        })

        let a = NSMetadataQuery()
        a.searchScopes = [NSMetadataQueryUbiquitousDataScope]
        a.predicate = NSPredicate(format: "%K == 'einstellungen.plist'", NSMetadataItemFSNameKey)
        let melden: @Sendable (Notification) -> Void = { [weak self] _ in
            Task { @MainActor in self?.lesen() }
        }
        beobachter.append(z.addObserver(forName: .NSMetadataQueryDidFinishGathering, object: a, queue: .main, using: melden))
        beobachter.append(z.addObserver(forName: .NSMetadataQueryDidUpdate, object: a, queue: .main, using: melden))
        abfrage = a
        a.start()

        lesen()
        // Noch keine Datei in der Wolke: den Stand dieses Geräts hinlegen.
        if !FileManager.default.fileExists(atPath: datei.path) { schreibenJetzt() }
    }

    private func schnappschuss() -> [String: Any] {
        var d: [String: Any] = [:]
        for k in Self.schluessel {
            if let v = UserDefaults.standard.object(forKey: k) { d[k] = v }
        }
        return d
    }

    private func spaeterSchreiben() {
        schreiben?.cancel()
        schreiben = Task {
            try? await Task.sleep(for: .milliseconds(1500))
            guard !Task.isCancelled else { return }
            schreibenJetzt()
        }
    }

    private func schreibenJetzt() {
        guard let datei else { return }
        let jetzt = schnappschuss()
        guard !(jetzt as NSDictionary).isEqual(zuletzt) else { return }
        var inhalt = jetzt
        let stand = Date().timeIntervalSince1970
        inhalt["_geaendert"] = stand
        guard let daten = try? PropertyListSerialization.data(fromPropertyList: inhalt, format: .binary, options: 0)
        else { return }
        zuletzt = jetzt as NSDictionary
        UserDefaults.standard.set(stand, forKey: Self.standKey)
        Task.detached(priority: .utility) {
            NSFileCoordinator().coordinate(writingItemAt: datei, options: .forReplacing, error: nil) { ort in
                try? daten.write(to: ort, options: .atomic)
            }
        }
    }

    private func lesen() {
        guard let datei else { return }
        try? FileManager.default.startDownloadingUbiquitousItem(at: datei)
        var daten: Data?
        NSFileCoordinator().coordinate(readingItemAt: datei, options: [], error: nil) { ort in
            daten = try? Data(contentsOf: ort)
        }
        guard let daten,
              let inhalt = try? PropertyListSerialization.propertyList(from: daten, format: nil) as? [String: Any],
              let stand = inhalt["_geaendert"] as? Double else { return }
        let hier = UserDefaults.standard.double(forKey: Self.standKey)
        guard stand > hier + 0.001 else { return }
        var uebernommen: [String: Any] = [:]
        for k in Self.schluessel {
            if let v = inhalt[k] { uebernommen[k] = v }
        }
        // Erst merken, dann setzen — die Änderungsmeldung soll nicht
        // gleich wieder zurückschreiben.
        zuletzt = uebernommen as NSDictionary
        UserDefaults.standard.set(stand, forKey: Self.standKey)
        for (k, v) in uebernommen { UserDefaults.standard.set(v, forKey: k) }
    }
}
