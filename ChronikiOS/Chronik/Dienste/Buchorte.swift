import Foundation

// WO EIN EINZELNES BUCH LIEGT (ab 1.0.88).
//
// Ansage des Nutzers 12/2026: Bücher mit einer zweiten Person (eigene
// Apple-ID, eigenes Gerät) über iCloud teilen — „dann möchte ich das so,
// dass man für jedes Buch den Speicherordner auswählen kann. Damit nicht
// jedes in der App angelegte Buch automatisch geteilt wird."
//
// Der Weg: ein gewöhnlicher Ordner in iCloud Drive, den die Menschen in
// „Dateien" miteinander teilen („Teilen" → „Personen hinzufügen"). Die App
// legt ein Buch dort GENAUSO ab wie in ihrer eigenen Ablage — `<Kennung>.json`
// und daneben der Ordner `<Kennung>/Bilder/`. Abgleich, Herunterladen und
// Konflikte macht iCloud Drive wie bisher (`Wolke`).
//
// Ein eingebundener Ordner ist ein LESEZEICHEN (security-scoped bookmark):
// Die App darf nur in Ordner schreiben, die der Mensch einmal im Wähler
// ausgesucht hat, und behält das Recht über Neustarts hinweg nur über das
// Lesezeichen. Gemerkt in `UserDefaults` (je Gerät — die zweite Person
// bindet denselben geteilten Ordner auf IHREM Gerät selbst ein).
//
// Welches Buch in welchem Ordner liegt, wird NICHT gespeichert, sondern
// beim Durchsuchen der Ordner gefunden (Dateiname = Kennung). So sieht die
// zweite Person ein Buch, das die erste in den Ordner gelegt hat, ohne
// dass irgendwo eine Liste abgeglichen werden muss.
//
// EINE STELLE: `wurzel(fuer:)`. Ablage (JSON) und Bildarchiv (Bilder)
// fragen nur hier — sonst läge ein Buch im geteilten Ordner und seine
// Bilder in der eigenen Ablage.
enum Buchorte {
    private static let schluessel = "buchordner-lesezeichen"
    private static let schloss = NSLock()
    nonisolated(unsafe) private static var geladen = false
    nonisolated(unsafe) private static var ordnerliste: [URL] = []
    nonisolated(unsafe) private static var zuordnung: [UUID: URL] = [:]
    // Bücher, die eben in einen Ordner gelegt wurden und deren Datei das
    // Durchsuchen vielleicht noch nicht sieht (neu angelegt, Umzug).
    nonisolated(unsafe) private static var vorgemerkt: [UUID: URL] = [:]
    /// Wie viele Bücher in eingebundenen Ordnern beim letzten Durchsuchen
    /// noch aus iCloud geladen wurden (und deshalb fehlen).
    nonisolated(unsafe) private(set) static var ausstehend = 0

    #if targetEnvironment(macCatalyst)
    private static let erstellen: URL.BookmarkCreationOptions = [.withSecurityScope]
    private static let aufloesen: URL.BookmarkResolutionOptions = [.withSecurityScope]
    #else
    private static let erstellen: URL.BookmarkCreationOptions = []
    private static let aufloesen: URL.BookmarkResolutionOptions = []
    #endif

    // MARK: - Fragen

    /// Der Ordner, in dem das Buch liegt: ein eingebundener Ordner oder die
    /// eigene Ablage (`Wolke.wurzel`, auf dem Gerät oder im eigenen iCloud).
    static func wurzel(fuer id: UUID) -> URL {
        ordner(fuer: id) ?? Wolke.wurzel
    }

    /// Der eingebundene Ordner des Buches — `nil` = eigene Ablage.
    static func ordner(fuer id: UUID) -> URL? {
        vorbereiten()
        schloss.lock(); defer { schloss.unlock() }
        return zuordnung[id]
    }

    static var alleOrdner: [URL] {
        vorbereiten()
        schloss.lock(); defer { schloss.unlock() }
        return ordnerliste
    }

    /// Ist der Ordner in iCloud Drive mit anderen geteilt?
    static func istGeteilt(_ ordner: URL) -> Bool {
        (try? ordner.resourceValues(forKeys: [.ubiquitousItemIsSharedKey]))?
            .ubiquitousItemIsShared == true
    }

    // MARK: - Einbinden

    /// Lesezeichen auflösen und Zugriff öffnen — einmal je Start.
    static func vorbereiten() {
        schloss.lock(); defer { schloss.unlock() }
        guard !geladen else { return }
        geladen = true
        let daten = UserDefaults.standard.array(forKey: schluessel) as? [Data] ?? []
        var bleibt: [Data] = []
        for zeichen in daten {
            var veraltet = false
            guard let ort = try? URL(resolvingBookmarkData: zeichen, options: aufloesen,
                                     relativeTo: nil, bookmarkDataIsStale: &veraltet)
            else {
                // Nicht wegwerfen: Ein Ordner, der gerade nicht erreichbar
                // ist (iCloud abgemeldet), kommt vielleicht wieder.
                bleibt.append(zeichen)
                continue
            }
            _ = ort.startAccessingSecurityScopedResource()
            if veraltet, let frisch = try? ort.bookmarkData(options: erstellen,
                                                             includingResourceValuesForKeys: nil,
                                                             relativeTo: nil) {
                bleibt.append(frisch)
            } else {
                bleibt.append(zeichen)
            }
            if !ordnerliste.contains(where: { gleich($0, ort) }) { ordnerliste.append(ort) }
        }
        UserDefaults.standard.set(bleibt, forKey: schluessel)
        durchsuchenImSchloss()
    }

    /// Einen im Wähler ausgesuchten Ordner einbinden. Gibt zurück, wie
    /// viele Bücher darin liegen.
    @discardableResult
    static func einbinden(_ ort: URL) throws -> Int {
        vorbereiten()
        let offen = ort.startAccessingSecurityScopedResource()
        let zeichen: Data
        do {
            zeichen = try ort.bookmarkData(options: erstellen,
                                           includingResourceValuesForKeys: nil, relativeTo: nil)
        } catch {
            if offen { ort.stopAccessingSecurityScopedResource() }
            throw error
        }
        schloss.lock(); defer { schloss.unlock() }
        if !ordnerliste.contains(where: { gleich($0, ort) }) {
            ordnerliste.append(ort)
            var daten = UserDefaults.standard.array(forKey: schluessel) as? [Data] ?? []
            daten.append(zeichen)
            UserDefaults.standard.set(daten, forKey: schluessel)
        }
        durchsuchenImSchloss()
        return zuordnung.values.filter { gleich($0, ort) }.count
    }

    /// Den Ordner nicht mehr zeigen. Die Dateien darin bleiben, wo sie sind.
    static func entfernen(_ ort: URL) {
        vorbereiten()
        schloss.lock(); defer { schloss.unlock() }
        var daten = UserDefaults.standard.array(forKey: schluessel) as? [Data] ?? []
        daten.removeAll { zeichen in
            var veraltet = false
            guard let aufgeloest = try? URL(resolvingBookmarkData: zeichen, options: aufloesen,
                                            relativeTo: nil, bookmarkDataIsStale: &veraltet)
            else { return false }
            return gleich(aufgeloest, ort)
        }
        UserDefaults.standard.set(daten, forKey: schluessel)
        ordnerliste.removeAll { gleich($0, ort) }
        vorgemerkt = vorgemerkt.filter { !gleich($0.value, ort) }
        ort.stopAccessingSecurityScopedResource()
        durchsuchenImSchloss()
    }

    /// Ein NEUES Buch soll in diesem Ordner entstehen (vor dem ersten Sichern).
    static func zuordnen(_ id: UUID, _ ordner: URL?) {
        vorbereiten()
        schloss.lock(); defer { schloss.unlock() }
        if let ordner {
            zuordnung[id] = ordner
            vorgemerkt[id] = ordner
        } else {
            zuordnung.removeValue(forKey: id)
            vorgemerkt.removeValue(forKey: id)
        }
    }

    // MARK: - Durchsuchen

    /// Liest neu, welche Bücher in den eingebundenen Ordnern liegen, und
    /// stößt das Herunterladen an, was noch nicht auf dem Gerät ist.
    static func durchsuchen() {
        vorbereiten()
        schloss.lock(); defer { schloss.unlock() }
        durchsuchenImSchloss()
    }

    /// Die Buchdateien eines eingebundenen Ordners, die schon da sind.
    static func buchdateien(in ordner: URL) -> [URL] {
        let verwalter = FileManager.default
        guard let inhalt = try? verwalter.contentsOfDirectory(at: ordner,
                                                             includingPropertiesForKeys: nil)
        else { return [] }
        return inhalt.filter { kennung($0.lastPathComponent) != nil
            && verwalter.fileExists(atPath: $0.path)
            && heruntergeladen($0) }
    }

    private static func durchsuchenImSchloss() {
        let verwalter = FileManager.default
        var neu: [UUID: URL] = [:]
        var fehlt = 0
        for ordner in ordnerliste {
            guard let inhalt = try? verwalter.contentsOfDirectory(
                at: ordner, includingPropertiesForKeys: [.ubiquitousItemDownloadingStatusKey],
                options: [])
            else { continue }
            for ort in inhalt {
                let name = ort.lastPathComponent
                if let id = kennung(name) {
                    neu[id] = ordner
                    if !heruntergeladen(ort) {
                        fehlt += 1
                        try? verwalter.startDownloadingUbiquitousItem(at: ort)
                    }
                } else if name.hasPrefix("."), name.hasSuffix(".icloud") {
                    // Die ältere Gestalt einer nicht geladenen Datei:
                    // `.<Name>.icloud` neben dem Namen (siehe `Wolkenbilder`).
                    let echt = String(name.dropFirst().dropLast(".icloud".count))
                    if let id = kennung(echt) {
                        neu[id] = ordner
                        fehlt += 1
                        try? verwalter.startDownloadingUbiquitousItem(
                            at: ordner.appendingPathComponent(echt))
                    }
                }
            }
        }
        for (id, ordner) in vorgemerkt {
            if let gefunden = neu[id], gleich(gefunden, ordner) {
                vorgemerkt.removeValue(forKey: id)
            } else if neu[id] == nil {
                neu[id] = ordner
            }
        }
        zuordnung = neu
        ausstehend = fehlt
    }

    static func kennung(_ name: String) -> UUID? {
        guard name.hasSuffix(".json"), !name.hasPrefix("."),
              !name.contains(Wolke.konfliktmarke)
        else { return nil }
        return UUID(uuidString: String(name.dropLast(5)))
    }

    private static func heruntergeladen(_ ort: URL) -> Bool {
        guard let werte = try? ort.resourceValues(forKeys: [.isUbiquitousItemKey,
                                                            .ubiquitousItemDownloadingStatusKey]),
              werte.isUbiquitousItem == true
        else { return true }
        return werte.ubiquitousItemDownloadingStatus == .current
    }

    static func gleich(_ a: URL, _ b: URL) -> Bool {
        a.resolvingSymlinksInPath().standardizedFileURL.path
            == b.resolvingSymlinksInPath().standardizedFileURL.path
    }

    // MARK: - Umziehen

    enum Umzugsfehler: LocalizedError {
        case zielBelegt
        case unvollstaendig(kopiert: Int, erwartet: Int)

        var errorDescription: String? {
            switch self {
            case .zielBelegt:
                return "Im Zielordner liegt schon ein Buch mit derselben Kennung. Nichts wurde verschoben."
            case let .unvollstaendig(kopiert, erwartet):
                return "Nur \(kopiert) von \(erwartet) Dateien sind am Ziel angekommen. Das Buch bleibt, wo es war."
            }
        }
    }

    /// Legt ein Buch samt allen Bildern in einen anderen Ordner (`nil` =
    /// eigene Ablage). KOPIEREN, PRÜFEN, ERST DANN LÖSCHEN: Scheitert
    /// etwas, liegt das Buch noch vollständig am alten Ort.
    ///
    /// Gelesen und geschrieben wird über `NSFileCoordinator` — ein Bild,
    /// das in iCloud liegt und nicht auf dem Gerät, wird dabei erst
    /// heruntergeladen. Läuft abseits des Hauptfadens.
    static func umziehen(_ id: UUID, nach ziel: URL?,
                         melde: (_ getan: Int, _ gesamt: Int) -> Void) throws
    {
        let quelle = wurzel(fuer: id)
        let zielwurzel = ziel ?? Wolke.wurzel
        guard !gleich(quelle, zielwurzel) else { return }
        let verwalter = FileManager.default
        let jsonQuelle = quelle.appendingPathComponent("\(id.uuidString).json")
        let jsonZiel = zielwurzel.appendingPathComponent("\(id.uuidString).json")
        guard !verwalter.fileExists(atPath: jsonZiel.path) else { throw Umzugsfehler.zielBelegt }
        let ordnerQuelle = quelle.appendingPathComponent(id.uuidString, isDirectory: true)
        let ordnerZiel = zielwurzel.appendingPathComponent(id.uuidString, isDirectory: true)

        let dateien = dateiliste(ordnerQuelle)
        let gesamt = dateien.count + 1
        melde(0, gesamt)
        for (n, teil) in dateien.enumerated() {
            try autoreleasepool {
                let q = ordnerQuelle.appendingPathComponent(teil)
                let z = ordnerZiel.appendingPathComponent(teil)
                try verwalter.createDirectory(at: z.deletingLastPathComponent(),
                                              withIntermediateDirectories: true)
                // Reste eines früheren, abgebrochenen Versuchs.
                if verwalter.fileExists(atPath: z.path) { try? verwalter.removeItem(at: z) }
                try koordiniertKopieren(q, z)
            }
            melde(n + 1, gesamt)
        }
        // Die Buchdatei ZULETZT: Erst wenn sie da ist, sieht die andere
        // Seite ein Buch — und dann sind seine Bilder schon unterwegs.
        try koordiniertKopieren(jsonQuelle, jsonZiel)
        melde(gesamt, gesamt)

        let angekommen = dateiliste(ordnerZiel).count
        guard angekommen >= dateien.count, verwalter.fileExists(atPath: jsonZiel.path) else {
            throw Umzugsfehler.unvollstaendig(kopiert: angekommen, erwartet: dateien.count)
        }
        zuordnen(id, ziel)
        koordiniertLoeschen(jsonQuelle)
        koordiniertLoeschen(ordnerQuelle)
    }

    /// Alle Dateien unter einem Ordner als Wege relativ zu ihm — mit dem
    /// ECHTEN Namen auch dort, wo nur der iCloud-Platzhalter liegt.
    private static func dateiliste(_ ordner: URL) -> [String] {
        let basis = ordner.resolvingSymlinksInPath().standardizedFileURL.pathComponents
        guard let gang = FileManager.default.enumerator(
            at: ordner, includingPropertiesForKeys: [.isDirectoryKey], options: [])
        else { return [] }
        var liste: Set<String> = []
        for case let ort as URL in gang {
            if (try? ort.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true { continue }
            var teile = Array(ort.resolvingSymlinksInPath().standardizedFileURL.pathComponents
                .dropFirst(basis.count))
            guard var name = teile.popLast() else { continue }
            if name.hasPrefix(".") {
                guard name.hasSuffix(".icloud") else { continue }
                name = String(name.dropFirst().dropLast(".icloud".count))
            }
            teile.append(name)
            liste.insert(teile.joined(separator: "/"))
        }
        return liste.sorted()
    }

    private static func koordiniertKopieren(_ quelle: URL, _ ziel: URL) throws {
        var fehler: NSError?
        var innen: Error?
        NSFileCoordinator().coordinate(readingItemAt: quelle, options: [],
                                       writingItemAt: ziel, options: .forReplacing,
                                       error: &fehler) { lesen, schreiben in
            do {
                try FileManager.default.copyItem(at: lesen, to: schreiben)
            } catch {
                innen = error
            }
        }
        if let fehler { throw fehler }
        if let innen { throw innen }
    }

    private static func koordiniertLoeschen(_ ort: URL) {
        guard FileManager.default.fileExists(atPath: ort.path) else { return }
        var fehler: NSError?
        NSFileCoordinator().coordinate(writingItemAt: ort, options: .forDeleting,
                                       error: &fehler) { weg in
            try? FileManager.default.removeItem(at: weg)
        }
    }
}
