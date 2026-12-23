import Foundation
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

/// Ein Ordner im Dateisystem: lokal, iCloud Drive, externe Platte, NAS (SMB)
/// oder der vom OneDrive-Programm angelegte Ordner. Es wird nur gelesen.
struct Ordnerquelle: Quellenanbieter {
    var wurzel: URL
    /// Nach dem Lesen wieder auslagern, was eigens geladen wurde (iCloud).
    var auslagern = true
    /// Wie lange auf das Laden EINER Datei aus der Cloud gewartet wird.
    var wartezeit: TimeInterval = 600

    /// Ordner, die wie eine einzige Datei behandelt werden.
    static let dokumentpakete: Set<String> = ["pages", "numbers", "key", "epub"]
    /// Ordner, in die nicht hineingesehen wird.
    static let verschlossen: Set<String> = [
        "app", "photoslibrary", "photolibrary", "bundle", "framework", "xcodeproj", "xcworkspace", "playground", "musiclibrary",
        "tvlibrary", "fcpbundle", "imovielibrary", "logicx", "band", "sparsebundle", "backupbundle", "lrdata", "plugin", "pkg", "rtfd",
    ]
    static let ausgelassen: Set<String> = ["node_modules", "#recycle", "@eaDir", "$RECYCLE.BIN", "System Volume Information"]

    func abgleichen(mit index: Indexdatenbank, meldung: @escaping @Sendable (Int) -> Void) async throws {
        let (funde, gesperrt) = try auflisten(meldung: meldung)
        // Ein abgehängtes Laufwerk zeigt oft einen LEEREN Ordner. Dann wird
        // nichts gelöscht — lieber ein alter Index als gar keiner.
        if funde.isEmpty, try index.statistik().gefunden > 0 {
            throw Quellenfehler.nichtErreichbar("Der Ordner ist leer. Ist das Laufwerk verbunden?")
        }
        try index.bestandUebernehmen(funde, gesperrt: gesperrt)
    }

    /// Alle Dateien unterhalb der Wurzel und die Ordner, die sich nicht
    /// lesen ließen.
    func auflisten(meldung: (Int) -> Void = { _ in }) throws -> (funde: [Fund], gesperrt: [String]) {
        var funde: [Fund] = []
        var gesperrt: [String] = []
        var offen: [String] = [""]
        while let ordner = offen.popLast() {
            try Task.checkCancellation()
            let pfad = ordner.isEmpty ? wurzel.path : wurzel.path + "/" + ordner
            let namen: [String]
            do { namen = try FileManager.default.contentsOfDirectory(atPath: pfad) }
            catch {
                if ordner.isEmpty { throw Quellenfehler.nichtErreichbar("Der Ordner lässt sich nicht öffnen") }
                gesperrt.append(ordner.precomposedStringWithCanonicalMapping)
                continue
            }
            for roh in namen {
                var name = roh
                var platzhalter = false
                if roh.hasPrefix(".") {
                    // „.Name.pdf.icloud“: Platzhalter einer nicht geladenen Datei.
                    guard roh.hasSuffix(".icloud"), roh.count > 8 else { continue }
                    name = String(roh.dropFirst().dropLast(7))
                    platzhalter = true
                }
                if Self.ausgelassen.contains(name) || name.hasPrefix("~$") { continue }
                let rel = ordner.isEmpty ? name : ordner + "/" + name
                let voll = pfad + "/" + roh
                guard let a = Dateiangaben(voll) else {
                    gesperrt.append(rel.precomposedStringWithCanonicalMapping)
                    continue
                }
                var fund = Fund(pfad: rel.precomposedStringWithCanonicalMapping, groesse: a.groesse, geaendert: a.geaendert,
                                erstellt: a.erstellt, kennung: a.kennung)
                if a.istOrdner {
                    let endung = fund.endung
                    if Self.dokumentpakete.contains(endung) {
                        (fund.groesse, fund.geaendert) = Self.paketangaben(voll)
                    } else {
                        if !Self.verschlossen.contains(endung) { offen.append(rel) }
                        continue
                    }
                } else if !a.istDatei { continue }
                if platzhalter {
                    let d = (try? Data(contentsOf: URL(fileURLWithPath: voll)))
                        .flatMap { try? PropertyListSerialization.propertyList(from: $0, format: nil) } as? [String: Any]
                    fund.groesse = (d?["NSURLFileSizeKey"] as? NSNumber)?.int64Value ?? 0
                    fund.kennung = ""
                }
                funde.append(fund)
                if funde.count % 500 == 0 { meldung(funde.count) }
            }
        }
        meldung(funde.count)
        return (funde, gesperrt)
    }

    private static func paketangaben(_ pfad: String) -> (Int64, Double) {
        var groesse: Int64 = 0, neuestes = 0.0
        for teil in FileManager.default.enumerator(atPath: pfad) ?? FileManager.DirectoryEnumerator() {
            if let t = teil as? String, let a = Dateiangaben(pfad + "/" + t), a.istDatei {
                groesse += a.groesse
                neuestes = max(neuestes, a.geaendert)
            }
        }
        return (groesse, neuestes)
    }

    func url(_ pfad: String) -> URL { wurzel.appendingPathComponent(pfad) }

    func bereitstellen(_ d: Dokument) async throws -> Bereitgestellt {
        let ziel = url(d.pfad)
        #if canImport(Darwin)
        let warNurInDerCloud = Dateiangaben(ziel.path)?.nurInDerCloud ?? true
        if warNurInDerCloud {
            try Self.platzPruefen(d.groesse, bei: wurzel)
            try? FileManager.default.startDownloadingUbiquitousItem(at: ziel)
            try await Self.koordiniertLaden(ziel, wartezeit: wartezeit)
        }
        guard FileManager.default.isReadableFile(atPath: ziel.path) else {
            try erreichbar()
            throw Quellenfehler.abgelehnt("Die Datei lässt sich nicht öffnen")
        }
        let wiederWeg = warNurInDerCloud && auslagern
        return Bereitgestellt(url: ziel) {
            // Nimmt nur die örtliche Kopie zurück; in iCloud bleibt alles.
            if wiederWeg { try? FileManager.default.evictUbiquitousItem(at: ziel) }
        }
        #else
        guard FileManager.default.isReadableFile(atPath: ziel.path) else {
            try erreichbar()
            throw Quellenfehler.abgelehnt("Die Datei lässt sich nicht öffnen")
        }
        return Bereitgestellt(url: ziel)
        #endif
    }

    private func erreichbar() throws {
        guard FileManager.default.isReadableFile(atPath: wurzel.path) else {
            throw Quellenfehler.nichtErreichbar("Der Ordner ist nicht mehr verbunden")
        }
    }

    #if canImport(Darwin)
    private static func platzPruefen(_ bytes: Int64, bei ort: URL) throws {
        let frei = (try? ort.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?
            .volumeAvailableCapacityForImportantUsage ?? .max
        if frei > 0, frei < bytes + (1 << 30) { throw Quellenfehler.nichtErreichbar("Zu wenig freier Speicherplatz zum Laden") }
    }

    /// Ein koordinierter Lesezugriff wartet, bis der Anbieter (iCloud,
    /// OneDrive) die Datei geladen hat — mit Frist, damit eine hängende
    /// Verbindung nicht den ganzen Lauf anhält.
    static func koordiniertLaden(_ url: URL, wartezeit: TimeInterval) async throws {
        // `cancel()` darf laut Apple von jedem Faden gerufen werden.
        nonisolated(unsafe) let koordinator = NSFileCoordinator()
        let frist = Task {
            try await Task.sleep(for: .seconds(wartezeit))
            koordinator.cancel()
        }
        defer { frist.cancel() }
        let fehler: NSError? = await withTaskCancellationHandler {
            await withCheckedContinuation { weiter in
                DispatchQueue.global(qos: .utility).async {
                    var fehler: NSError?
                    koordinator.coordinate(readingItemAt: url, options: .withoutChanges, error: &fehler) { _ in }
                    weiter.resume(returning: fehler)
                }
            }
        } onCancel: { koordinator.cancel() }
        try Task.checkCancellation()
        if fehler != nil { throw Quellenfehler.nichtErreichbar("Die Datei konnte nicht aus der Cloud geladen werden") }
    }
    #endif
}

/// Angaben direkt vom Dateisystem — ein Aufruf je Datei, löst kein Laden aus.
struct Dateiangaben {
    var groesse: Int64
    var geaendert: Double
    var erstellt: Double
    var kennung: String
    var istOrdner: Bool
    var istDatei: Bool
    var nurInDerCloud: Bool

    init?(_ pfad: String) {
        var s = stat()
        guard lstat(pfad, &s) == 0 else { return nil }
        groesse = Int64(s.st_size)
        istOrdner = s.st_mode & S_IFMT == S_IFDIR
        istDatei = s.st_mode & S_IFMT == S_IFREG
        kennung = "\(s.st_ino)"
        #if canImport(Darwin)
        geaendert = Double(s.st_mtimespec.tv_sec) + Double(s.st_mtimespec.tv_nsec) / 1e9
        erstellt = Double(s.st_birthtimespec.tv_sec)
        nurInDerCloud = s.st_flags & 0x4000_0000 != 0      // SF_DATALESS
        #else
        geaendert = Double(s.st_mtim.tv_sec) + Double(s.st_mtim.tv_nsec) / 1e9
        erstellt = Double(s.st_ctim.tv_sec)
        nurInDerCloud = false
        #endif
    }
}
