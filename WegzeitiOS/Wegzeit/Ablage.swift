import Foundation
import Observation

/// Die eingelesenen Dateien: in iCloud Drive im Ordner „Wegzeit“ und damit
/// auf allen Geräten – oder, ohne iCloud, im Dokumente-Ordner der App.
/// Abgeglichen wird über Dateien, nicht über CloudKit (Bauweise aus
/// „Kopie & Ablage“); das Übertragen macht das System.
@MainActor @Observable
final class Ablage {
    nonisolated static let behaelter = "iCloud.de.familie.wegzeit"
    nonisolated static let lokal = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]

    enum Ort: Equatable {
        case suche, wolke
        case geraet(grund: String)
    }

    struct Eintrag: Identifiable, Equatable {
        var name: String
        var datum: Date
        /// In iCloud kann eine Datei erst angekündigt sein.
        var geladen = true
        var id: String { name }
    }

    private(set) var ort = Ort.suche
    private(set) var ordner = Ablage.lokal
    /// Neueste zuerst.
    private(set) var eintraege: [Eintrag] = []

    @ObservationIgnored private var verbindet = false
    @ObservationIgnored private var abfrage: NSMetadataQuery?
    @ObservationIgnored private var beobachter: [NSObjectProtocol] = []
    @ObservationIgnored private var verzoegerung: Task<Void, Never>?

    func adresse(_ name: String) -> URL { ordner.appendingPathComponent(name) }

    // MARK: iCloud

    /// Sucht den iCloud-Ordner und zieht Vorhandenes dorthin um. Gibt
    /// zurück, was dabei einen anderen Namen bekommen hat (alt → neu).
    func verbinden() async -> [String: String] {
        guard ort != .wolke, !verbindet else { return [:] }
        verbindet = true
        defer { verbindet = false }
        neuLaden()
        let angemeldet = FileManager.default.ubiquityIdentityToken != nil
        // Blockiert beim ersten Aufruf spürbar – nie auf dem Hauptfaden.
        let ziel = await Task.detached(priority: .userInitiated) { () -> URL? in
            guard angemeldet, let wurzel = FileManager.default
                .url(forUbiquityContainerIdentifier: Ablage.behaelter) else { return nil }
            let ordner = wurzel.appendingPathComponent("Documents", isDirectory: true)
            try? FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
            return ordner
        }.value
        guard let ziel else {
            ort = .geraet(grund: angemeldet
                ? "Der iCloud-Ordner der App ist nicht erreichbar."
                : "Auf diesem Gerät ist iCloud Drive nicht eingeschaltet.")
            return [:]
        }
        // Erst umschalten, dann umziehen: Was ab jetzt eingelesen wird,
        // landet schon am neuen Ort.
        ordner = ziel
        ort = .wolke
        beobachten()
        return await nachziehen()
    }

    /// Bringt alles, was noch auf dem Gerät liegt, nach iCloud.
    func nachziehen() async -> [String: String] {
        guard ort == .wolke else { return [:] }
        let ziel = ordner
        let umbenannt = await Task.detached(priority: .userInitiated) { Ablage.umziehen(nach: ziel) }.value
        neuLaden()
        return umbenannt
    }

    nonisolated private static func umziehen(nach ziel: URL) -> [String: String] {
        let fm = FileManager.default
        var umbenannt: [String: String] = [:]
        let dateien = (try? fm.contentsOfDirectory(at: lokal, includingPropertiesForKeys: nil,
                                                   options: .skipsHiddenFiles)) ?? []
        for datei in dateien where datei.pathExtension.lowercased() == "gpx" {
            guard let daten = try? Data(contentsOf: datei) else { continue }
            let platz = suchen(datei, daten, in: ziel)
            do {
                switch platz {
                case .schonDa: try fm.removeItem(at: datei)
                case .frei(let name):
                    try fm.setUbiquitous(true, itemAt: datei, destinationURL: ziel.appendingPathComponent(name))
                }
            } catch { continue }  // bleibt liegen, nächster Versuch beim nächsten Start
            if platz.name != datei.lastPathComponent { umbenannt[datei.lastPathComponent] = platz.name }
        }
        return umbenannt
    }

    /// Meldet, was auf anderen Geräten dazukommt oder verschwindet.
    private func beobachten() {
        guard abfrage == nil else { return }
        let a = NSMetadataQuery()
        a.searchScopes = [NSMetadataQueryUbiquitousDocumentsScope]
        a.predicate = NSPredicate(format: "%K LIKE[c] '*.gpx'", NSMetadataItemFSNameKey)
        for n in [Notification.Name.NSMetadataQueryDidFinishGathering, .NSMetadataQueryDidUpdate] {
            beobachter.append(NotificationCenter.default.addObserver(forName: n, object: a, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.spaeterNeuLaden() }
            })
        }
        abfrage = a
        a.start()
    }

    private func spaeterNeuLaden() {
        verzoegerung?.cancel()
        verzoegerung = Task {
            try? await Task.sleep(for: .milliseconds(500))
            if !Task.isCancelled { neuLaden() }
        }
    }

    // MARK: Liste

    func neuLaden() {
        var gefunden: [String: Eintrag] = [:]
        let dateien = (try? FileManager.default.contentsOfDirectory(
            at: ordner, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        for datei in dateien {
            var name = datei.lastPathComponent
            // Platzhalter einer noch nicht geladenen Datei: „.Name.gpx.icloud“
            let platzhalter = name.hasPrefix(".") && name.hasSuffix(".icloud")
            if platzhalter { name = String(name.dropFirst().dropLast(7)) }
            guard !name.hasPrefix("."), name.lowercased().hasSuffix(".gpx") else { continue }
            let datum = (try? datei.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
            gefunden[name] = Eintrag(name: name, datum: datum ?? .distantPast, geladen: !platzhalter)
        }
        if let abfrage {
            abfrage.disableUpdates()
            let hier = ordner.resolvingSymlinksInPath().path
            for fall in abfrage.results {
                guard let e = fall as? NSMetadataItem,
                      let url = e.value(forAttribute: NSMetadataItemURLKey) as? URL,
                      url.deletingLastPathComponent().resolvingSymlinksInPath().path == hier else { continue }
                let status = e.value(forAttribute: NSMetadataUbiquitousItemDownloadingStatusKey) as? String
                // „Downloaded“ heißt: da, aber es gibt schon eine neuere Fassung.
                let da = status == nil || status == NSMetadataUbiquitousItemDownloadingStatusCurrent
                    || status == NSMetadataUbiquitousItemDownloadingStatusDownloaded
                let name = url.lastPathComponent
                // Eben gelöscht, die Abfrage weiß es nur noch nicht.
                if da, gefunden[name] == nil { continue }
                let datum = e.value(forAttribute: NSMetadataItemFSContentChangeDateKey) as? Date
                gefunden[name] = Eintrag(name: name, datum: datum ?? gefunden[name]?.datum ?? .distantPast,
                                         geladen: da)
                // GPX-Dateien sind klein: alle holen, damit sie auch
                // unterwegs ohne Netz da sind.
                if status != nil, status != NSMetadataUbiquitousItemDownloadingStatusCurrent {
                    Task.detached(priority: .utility) {
                        try? FileManager.default.startDownloadingUbiquitousItem(at: url)
                    }
                }
            }
            abfrage.enableUpdates()
        }
        let neu = gefunden.values.sorted { ($0.datum, $1.name) > ($1.datum, $0.name) }
        if neu != eintraege { eintraege = neu }
    }

    // MARK: Dateien (alles abseits des Hauptfadens aufrufen)

    /// Koordiniert, damit iCloud eine ausgelagerte Datei erst herunterlädt.
    nonisolated static func lesen(_ url: URL) throws -> Data {
        var ergebnis: Result<Data, Error>?
        var koordination: NSError?
        NSFileCoordinator().coordinate(readingItemAt: url, error: &koordination) { ort in
            ergebnis = Result { try Data(contentsOf: ort) }
        }
        if let koordination { throw koordination }
        guard let ergebnis else { throw GPXFehler.unlesbar }
        return try ergebnis.get()
    }

    nonisolated static func loeschen(_ url: URL) throws {
        var fehler: Error?
        var koordination: NSError?
        NSFileCoordinator().coordinate(writingItemAt: url, options: .forDeleting, error: &koordination) { ort in
            do { try FileManager.default.removeItem(at: ort) } catch { fehler = error }
        }
        if let f = koordination ?? fehler { throw f }
    }

    nonisolated private static func suchen(_ quelle: URL, _ daten: Data, in ordner: URL) -> Ablageplatz {
        Ablageplatz.suchen(
            stamm: quelle.deletingPathExtension().lastPathComponent, daten: daten,
            belegt: { name in
                [name, ".\(name).icloud"].contains {
                    FileManager.default.fileExists(atPath: ordner.appendingPathComponent($0).path)
                }
            },
            inhalt: { try? lesen(ordner.appendingPathComponent($0)) })
    }

    /// Liest, prüft und kopiert. Gibt den Namen in der Ablage zurück.
    nonisolated static func uebernehmen(_ quelle: URL, in ordner: URL) throws -> String {
        // Dateien aus fremden Ordnern sind ohne diese Freigabe nicht lesbar.
        let frei = quelle.startAccessingSecurityScopedResource()
        defer { if frei { quelle.stopAccessingSecurityScopedResource() } }

        // Schon unsere eigene (in der Dateien-App in unserem Ordner angetippt).
        let eltern = quelle.deletingLastPathComponent().resolvingSymlinksInPath().path
        if eltern == ordner.resolvingSymlinksInPath().path,
           quelle.pathExtension.lowercased() == "gpx" {
            return quelle.lastPathComponent
        }

        let gelesen = Result { try lesen(quelle) }
        // Was iOS uns in den Posteingang gelegt hat, ist nur eine Kopie.
        if eltern == lokal.appendingPathComponent("Inbox").resolvingSymlinksInPath().path {
            try? FileManager.default.removeItem(at: quelle)
        }
        let daten = try gelesen.get()
        _ = try GPXLeser.lesen(daten)  // nichts Unlesbares ablegen

        let platz = suchen(quelle, daten, in: ordner)
        guard case .frei(let name) = platz else { return platz.name }
        var fehler: Error?
        var koordination: NSError?
        NSFileCoordinator().coordinate(writingItemAt: ordner.appendingPathComponent(name),
                                       options: .forReplacing, error: &koordination) { ort in
            do { try daten.write(to: ort, options: .atomic) } catch { fehler = error }
        }
        if let f = koordination ?? fehler { throw f }
        return name
    }
}
