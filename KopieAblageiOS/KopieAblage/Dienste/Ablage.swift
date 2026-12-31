import Foundation
import Observation
import PDFKit

/// Ein abgelegtes Dokument.
struct Ablagedokument: Identifiable, Hashable {
    var url: URL
    var datum: Date
    var bytes: Int
    /// Liegt die Datei schon auf diesem Gerät? (In iCloud kann sie erst
    /// angekündigt sein und noch geladen werden.)
    var geladen = true
    /// Ordner relativ zur Ablage ("" = oberste Ebene, "Steuer/2026").
    var ordner = ""

    var id: URL { url }
    var name: String { url.deletingPathExtension().lastPathComponent }
}

/// Ein verbundener geteilter Ordner (seit 1.0.10), gemerkt JE GERÄT —
/// Lesezeichen gelten nur auf dem Gerät, das sie angelegt hat.
struct GeteilteVerbindung: Codable, Identifiable, Equatable {
    var id = UUID()
    /// Lesezeichen des in der Dateiauswahl GEWÄHLTEN Ordners …
    var lesezeichen: Data
    /// … und der Weg darunter ("" = der gewählte selbst). Beim Anlegen
    /// wählt man den Ort, und die App legt den neuen Ordner hinein — für
    /// den Unterordner gäbe iOS kein eigenes Zugriffsrecht heraus.
    var unterpfad: String
    var name: String
}

/// Die Ablage: PDF-Dateien in **iCloud Drive** — oder, ohne iCloud, auf dem
/// Gerät.
///
/// Abgleich über iCloud DRIVE (Dateien), nicht über CloudKit — dieselbe
/// Bauweise wie Belegmappe und Reisebuch. Jedes Dokument ist eine Datei;
/// den Abgleich macht iOS, und der Ordner ist sichtbar:
///
///     iCloud Drive/Kopie & Ablage/2026-12-18 Quittung.pdf   ← die Ablage selbst
///     iCloud Drive/Kopie & Ablage/Steuer/2026/….pdf         ← Ordner (seit 1.0.6)
///     (Behälter)/Daten/einstellungen.plist                  ← unsichtbar: Einstellungen
///
/// Ohne iCloud (nicht angemeldet, iCloud Drive aus, oder die App-Id trägt
/// das Recht nicht) liegt alles unter „Auf meinem iPhone › Kopie & Ablage";
/// sobald iCloud da ist, zieht es um, ohne etwas zu überschreiben.
@MainActor
@Observable
final class Ablage {
    nonisolated static let behaelter = "iCloud.de.familie.kopieablage"

    enum Ort: Equatable {
        case suche
        case wolke
        case geraet(grund: String)
    }

    private(set) var ort: Ort = .suche
    private(set) var ordner: URL = Ablage.lokalerOrdner
    private(set) var dokumente: [Ablagedokument] = []
    /// Alle Ordner der Ablage (relative Pfade, ohne die Wurzel), auch leere.
    private(set) var ordnerListe: [String] = []
    /// Erkannter Text je Datei, für die Suche. Wird nach und nach gelesen.
    private(set) var texte: [URL: String] = [:]
    /// Gerade aus iCloud geladen werden …
    private(set) var ausstehend = 0

    var inWolke: Bool { ort == .wolke }
    private(set) var datenOrdner: URL?

    /// Geteilte Ordner (1.0.10): liegen irgendwo in iCloud Drive, nicht in
    /// der Ablage, und erscheinen als Mappe ":Name" (siehe `Ordnerpfad`).
    private(set) var verbindungen: [GeteilteVerbindung] = []
    /// Pfad (":Familie") → Adresse; nur, was gerade erreichbar ist.
    private(set) var geteilteOrte: [String: URL] = [:]
    private(set) var geteiltePfade: [UUID: String] = [:]
    private(set) var unerreichbar: Set<UUID> = []
    /// „von dir geteilt", „geteilt von Anna", „noch nicht geteilt".
    private(set) var freigabe: [String: String] = [:]
    @ObservationIgnored private var zugriffe: [URL] = []
    nonisolated static let verbindungsSchluessel = "geteilteOrdner"
    #if targetEnvironment(macCatalyst)
    nonisolated static let lesezeichenOptionen: URL.BookmarkCreationOptions = [.withSecurityScope]
    nonisolated static let aufloesOptionen: URL.BookmarkResolutionOptions = [.withSecurityScope]
    #else
    nonisolated static let lesezeichenOptionen: URL.BookmarkCreationOptions = [.minimalBookmark]
    nonisolated static let aufloesOptionen: URL.BookmarkResolutionOptions = []
    #endif

    @ObservationIgnored private var abfrage: NSMetadataQuery?
    @ObservationIgnored private var beobachter: [NSObjectProtocol] = []
    @ObservationIgnored private var verzoegerung: Task<Void, Never>?
    @ObservationIgnored private var lesend: Set<URL> = []
    @ObservationIgnored let einstellungen = Einstellungsabgleich()

    nonisolated static var lokalerOrdner: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    init() {
        verbindungenOeffnen()
        neuLaden()
        Task { await verbinden() }
        // Was andere in geteilte Ordner legen, meldet die iCloud-Abfrage
        // nicht sicher (die Ordner liegen außerhalb des Behälters) — deshalb
        // zusätzlich alle 30 Sekunden nachsehen, solange welche verbunden sind.
        Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(30))
                guard let self else { return }
                if !self.geteilteOrte.isEmpty { self.neuLaden() }
            }
        }
    }

    // MARK: Verbinden

    /// Sucht den iCloud-Behälter. `url(forUbiquityContainerIdentifier:)`
    /// BLOCKIERT beim ersten Aufruf spürbar — deshalb abseits des
    /// Hauptfadens (Apple sagt das ausdrücklich).
    func verbinden() async {
        let angemeldet = FileManager.default.ubiquityIdentityToken != nil
        let wurzel: URL? = await Task.detached(priority: .userInitiated) { () -> URL? in
            guard angemeldet else { return nil }
            return FileManager.default.url(forUbiquityContainerIdentifier: Ablage.behaelter)
        }.value
        guard let wurzel else {
            ort = .geraet(grund: angemeldet
                ? "Der iCloud-Ordner der App ist nicht erreichbar. In Xcode muss bei „Signing & Capabilities“ unter iCloud der Container iCloud.de.familie.kopieablage angehakt sein."
                : "Auf diesem Gerät ist niemand bei iCloud angemeldet, oder iCloud Drive ist aus.")
            neuLaden()
            return
        }
        let dokumenteOrdner = wurzel.appendingPathComponent("Documents", isDirectory: true)
        let daten = wurzel.appendingPathComponent("Daten", isDirectory: true)
        await Task.detached(priority: .userInitiated) {
            let fm = FileManager.default
            try? fm.createDirectory(at: dokumenteOrdner, withIntermediateDirectories: true)
            try? fm.createDirectory(at: daten, withIntermediateDirectories: true)
            Ablage.umziehen(von: Ablage.lokalerOrdner, nach: dokumenteOrdner)
            Ablage.liesmichAnlegen(in: dokumenteOrdner)
        }.value
        ordner = dokumenteOrdner
        datenOrdner = daten
        ort = .wolke
        beobachten()
        einstellungen.starten(datei: daten.appendingPathComponent("einstellungen.plist"))
        neuLaden()
    }

    /// Was entstanden ist, solange iCloud fehlte, zieht in die Wolke um.
    /// Gleiche Namen werden nicht überschrieben, sondern „(2)".
    /// `setUbiquitous` darf nicht auf dem Hauptfaden laufen.
    nonisolated private static func umziehen(von: URL, nach: URL) {
        let fm = FileManager.default
        guard let dateien = try? fm.contentsOfDirectory(at: von, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
        else { return }
        let vorhanden = Set(((try? fm.contentsOfDirectory(atPath: nach.path)) ?? [])
            .map { ($0 as NSString).deletingPathExtension.lowercased() })
        var belegt = vorhanden
        for datei in dateien {
            let istOrdner = (try? datei.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true
            if istOrdner {
                // Ordner, die ohne iCloud entstanden sind, ziehen ganz mit.
                let name = Textwerkzeuge.frei(datei.lastPathComponent, vorhanden: belegt)
                belegt.insert(name.lowercased())
                try? fm.setUbiquitous(true, itemAt: datei, destinationURL: nach.appendingPathComponent(name, isDirectory: true))
                continue
            }
            guard datei.pathExtension.lowercased() == "pdf" else { continue }
            let name = Textwerkzeuge.frei(datei.deletingPathExtension().lastPathComponent, vorhanden: belegt)
            belegt.insert(name.lowercased())
            let ziel = nach.appendingPathComponent(name).appendingPathExtension("pdf")
            try? fm.setUbiquitous(true, itemAt: datei, destinationURL: ziel)
        }
    }

    /// iCloud Drive zeigt den Ordner einer App erst, wenn eine DATEI darin
    /// liegt — Lehre aus der Belegmappe 1.0.2.
    nonisolated private static func liesmichAnlegen(in ordner: URL) {
        let datei = ordner.appendingPathComponent("Liesmich.txt")
        guard !FileManager.default.fileExists(atPath: datei.path) else { return }
        let text = """
        Kopie & Ablage

        Hier liegen die abgelegten Scans und Texte als PDF – mit erkanntem Text,
        also durchsuchbar und markierbar. Jede Seite hat ihre Originalgröße.

        Was du hier hineinlegst, erscheint auch in der App; was du hier löschst,
        ist auch dort weg. Der Ordner gleicht sich über iCloud mit deinen
        anderen Geräten ab.
        """
        try? text.data(using: .utf8)?.write(to: datei, options: .atomic)
    }

    /// Meldet Änderungen anderer Geräte: neue, geänderte, gelöschte Dateien
    /// und den Fortschritt des Herunterladens.
    private func beobachten() {
        guard abfrage == nil else { return }
        let a = NSMetadataQuery()
        // Dazu die verbundenen geteilten Ordner (außerhalb des Behälters).
        a.searchScopes = [NSMetadataQueryUbiquitousDocumentsScope, NSMetadataQueryAccessibleUbiquitousExternalDocumentsScope]
        // PDFs und Ordner — auch ein leerer Ordner vom anderen Gerät soll
        // erscheinen.
        a.predicate = NSPredicate(format: "%K LIKE[c] '*.pdf' OR %K == 'public.folder'",
                                  NSMetadataItemFSNameKey, NSMetadataItemContentTypeKey)
        let melden: @Sendable (Notification) -> Void = { [weak self] _ in
            Task { @MainActor in self?.spaeterNeuLaden() }
        }
        let z = NotificationCenter.default
        beobachter.append(z.addObserver(forName: .NSMetadataQueryDidFinishGathering, object: a, queue: .main, using: melden))
        beobachter.append(z.addObserver(forName: .NSMetadataQueryDidUpdate, object: a, queue: .main, using: melden))
        abfrage = a
        a.start()
    }

    private func spaeterNeuLaden() {
        verzoegerung?.cancel()
        verzoegerung = Task {
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            neuLaden()
        }
    }

    // MARK: Lesen

    func neuLaden() {
        var gefunden: [URL: Ablagedokument] = [:]
        var ordnerGefunden = Set<String>()
        Ablage.durchsuchen(ordner, pfad: "", tiefe: 0, dokumente: &gefunden, ordner: &ordnerGefunden)
        for (pfad, ort) in geteilteOrte {
            ordnerGefunden.insert(pfad)
            Ablage.durchsuchen(ort, pfad: pfad, tiefe: 0, dokumente: &gefunden, ordner: &ordnerGefunden)
        }

        // Was iCloud ankündigt, aber noch nicht als Datei da ist.
        if let a = abfrage {
            a.disableUpdates()
            for i in 0..<a.resultCount {
                guard let eintrag = a.result(at: i) as? NSMetadataItem,
                      let url = eintrag.value(forAttribute: NSMetadataItemURLKey) as? URL else { continue }
                if url.pathExtension.lowercased() != "pdf" {
                    // Ein Ordner.
                    if let eltern = relativerOrdner(von: url), !url.lastPathComponent.hasPrefix(".") {
                        ordnerGefunden.insert(Ordnerpfad.verbinden(eltern, url.lastPathComponent))
                    }
                    continue
                }
                let status = eintrag.value(forAttribute: NSMetadataUbiquitousItemDownloadingStatusKey) as? String
                let da = status == NSMetadataUbiquitousItemDownloadingStatusCurrent
                let datum = eintrag.value(forAttribute: NSMetadataItemFSCreationDateKey) as? Date
                let groesse = (eintrag.value(forAttribute: NSMetadataItemFSSizeKey) as? NSNumber)?.intValue
                let normiert = url.standardizedFileURL
                if var d = gefunden[normiert] ?? gefunden[url] {
                    if d.datum == .distantPast, let datum { d.datum = datum }
                    if !da { d.geladen = false }
                    gefunden[d.url] = d
                } else if let pfad = relativerOrdner(von: url) {
                    gefunden[url] = Ablagedokument(url: url, datum: datum ?? .distantPast,
                                                   bytes: groesse ?? 0, geladen: da, ordner: pfad)
                    if !pfad.isEmpty { ordnerGefunden.insert(pfad) }
                }
            }
            a.enableUpdates()
        }

        // Steht ein Datum vorn im Namen („2026-11-26 Bescheid"), gilt es —
        // dann ordnet sich das Dokument beim Monat des Schreibens ein.
        dokumente = gefunden.values.map { d -> Ablagedokument in
            var d = d
            if let n = Textwerkzeuge.datumImNamen(d.name) { d.datum = n }
            return d
        }
        .sorted { $0.datum > $1.datum }
        // Auch die Elternordner tiefer Pfade, falls iCloud sie noch nicht
        // als Ordner geliefert hat.
        for p in ordnerGefunden {
            var e = Ordnerpfad.eltern(p)
            while !e.isEmpty { ordnerGefunden.insert(e); e = Ordnerpfad.eltern(e) }
        }
        ordnerListe = ordnerGefunden.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        // Texte getrennter Ordner fallen weg (sonst stimmt die Zählung in
        // der Fragesuche nicht).
        let da = Set(dokumente.map(\.url))
        if texte.keys.contains(where: { !da.contains($0) }) { texte = texte.filter { da.contains($0.key) } }
        freigabeLesen()
        let fehlend = dokumente.filter { !$0.geladen }.map(\.url)
        ausstehend = fehlend.count
        if !fehlend.isEmpty {
            // PDFs sind klein — alle holen, damit die Ablage auch ohne Netz
            // vollständig ist.
            Task.detached(priority: .utility) {
                for url in fehlend { try? FileManager.default.startDownloadingUbiquitousItem(at: url) }
            }
        }
        texteLesen()
    }

    /// Geht die Ablage samt Unterordnern durch. Versteckte Ordner zählen
    /// nicht; versteckte Platzhalter „.Name.pdf.icloud" schon (die Datei ist
    /// angekündigt, aber noch nicht geladen).
    private static func durchsuchen(_ url: URL, pfad: String, tiefe: Int,
                                    dokumente: inout [URL: Ablagedokument], ordner: inout Set<String>) {
        guard tiefe < 12 else { return }
        let fm = FileManager.default
        let schluessel: [URLResourceKey] = [.contentModificationDateKey, .creationDateKey, .fileSizeKey, .isDirectoryKey]
        let eintraege = (try? fm.contentsOfDirectory(at: url, includingPropertiesForKeys: schluessel, options: [])) ?? []
        for e in eintraege {
            let name = e.lastPathComponent
            let w = try? e.resourceValues(forKeys: Set(schluessel))
            if w?.isDirectory == true {
                // „:" am Anfang ist den verbundenen geteilten Ordnern vorbehalten.
                guard !name.hasPrefix("."), !(pfad.isEmpty && name.first == Ordnerpfad.geteiltZeichen) else { continue }
                let unter = Ordnerpfad.verbinden(pfad, name)
                ordner.insert(unter)
                durchsuchen(e, pfad: unter, tiefe: tiefe + 1, dokumente: &dokumente, ordner: &ordner)
                continue
            }
            // Noch nicht geladen: „.Name.pdf.icloud"
            if name.hasPrefix("."), name.lowercased().hasSuffix(".pdf.icloud") {
                let echt = url.appendingPathComponent(String(name.dropFirst().dropLast(7)))
                if dokumente[echt] == nil {
                    dokumente[echt] = Ablagedokument(url: echt, datum: .distantPast, bytes: 0, geladen: false, ordner: pfad)
                }
                continue
            }
            guard !name.hasPrefix("."), e.pathExtension.lowercased() == "pdf" else { continue }
            dokumente[e] = Ablagedokument(url: e,
                                          datum: w?.creationDate ?? w?.contentModificationDate ?? .distantPast,
                                          bytes: w?.fileSize ?? 0, ordner: pfad)
        }
    }

    /// Der Ordnerpfad einer Datei, die iCloud meldet (nil = außerhalb der
    /// Ablage). Pfade vergleichen ohne „/private"-Umweg.
    private func relativerOrdner(von url: URL) -> String? {
        let teile = url.deletingLastPathComponent().resolvingSymlinksInPath().standardizedFileURL.pathComponents
        let orte = [(Ordnerpfad.wurzel, ordner)] + geteilteOrte.map { ($0.key, $0.value) }
        for (praefix, basis) in orte {
            let wurzel = basis.resolvingSymlinksInPath().standardizedFileURL.pathComponents
            guard teile.count >= wurzel.count, Array(teile.prefix(wurzel.count)) == wurzel else { continue }
            let rest = teile.dropFirst(wurzel.count)
            guard !rest.contains(where: { $0.hasPrefix(".") }) else { return nil }
            if praefix.isEmpty, rest.first?.first == Ordnerpfad.geteiltZeichen { return nil }
            return rest.isEmpty ? praefix : Ordnerpfad.verbinden(praefix, rest.joined(separator: "/"))
        }
        return nil
    }

    /// Die Adresse eines Ordners. Ein geteilter Ordner, der gerade nicht
    /// verbunden ist, zeigt auf einen versteckten Ort, der nie gelesen
    /// wird — geschrieben wird dorthin nicht (`erreichbar`).
    func url(fuer pfad: String) -> URL {
        if Ordnerpfad.istGeteilt(pfad) {
            let w = Ordnerpfad.geteilteWurzel(pfad)
            guard let basis = geteilteOrte[w] else {
                return ordner.appendingPathComponent(".nicht-verbunden", isDirectory: true)
            }
            let rest = String(pfad.dropFirst(w.count + 1))
            return rest.isEmpty ? basis : basis.appendingPathComponent(rest, isDirectory: true)
        }
        return pfad.isEmpty ? ordner : ordner.appendingPathComponent(pfad, isDirectory: true)
    }

    private func erreichbar(_ pfad: String) throws {
        if Ordnerpfad.istGeteilt(pfad), geteilteOrte[Ordnerpfad.geteilteWurzel(pfad)] == nil {
            throw Ordnerfehler.nichtVerbunden
        }
    }

    /// Dokumente direkt in diesem Ordner.
    func inhalt(in pfad: String) -> [Ablagedokument] {
        dokumente.filter { $0.ordner == pfad }
    }

    /// Wie viele Dokumente liegen in diesem Ordner, Unterordner mitgezählt?
    func anzahl(in pfad: String) -> Int {
        dokumente.filter { Ordnerpfad.liegt($0.ordner, in: pfad) }.count
    }

    private func texteLesen() {
        let offen = dokumente.filter { $0.geladen && texte[$0.url] == nil && !lesend.contains($0.url) }.map(\.url)
        guard !offen.isEmpty else { return }
        lesend.formUnion(offen)
        Task {
            for url in offen {
                let text = await Task.detached(priority: .utility) { () -> String in
                    var ergebnis = ""
                    NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: nil) { ort in
                        ergebnis = PDFDocument(url: ort)?.string ?? ""
                    }
                    return ergebnis
                }.value
                texte[url] = text
                lesend.remove(url)
            }
        }
    }

    /// Belegte Namen in einem Ordner (klein geschrieben), für
    /// `Textwerkzeuge.frei` — Dokumente UND Unterordner, denn im
    /// Dateisystem teilen sie sich die Namen.
    func namen(in pfad: String = "") -> Set<String> {
        var n = Set(inhalt(in: pfad).map { $0.name.lowercased() })
        for k in Ordnerpfad.kinder(von: pfad, in: ordnerListe) { n.insert(Ordnerpfad.name(k).lowercased()) }
        return n
    }

    // MARK: Schreiben

    /// Legt ein PDF unter einem freien Namen ab.
    @discardableResult
    func sichern(_ daten: Data, name: String, in pfad: String = "") throws -> URL {
        try erreichbar(pfad)
        let frei = Textwerkzeuge.frei(name, vorhanden: namen(in: pfad))
        let ordnerURL = url(fuer: pfad)
        try? FileManager.default.createDirectory(at: ordnerURL, withIntermediateDirectories: true)
        let ziel = ordnerURL.appendingPathComponent(frei).appendingPathExtension("pdf")
        var fehler: NSError?
        var innen: Error?
        NSFileCoordinator().coordinate(writingItemAt: ziel, options: .forReplacing, error: &fehler) { ort in
            do { try daten.write(to: ort, options: .atomic) } catch { innen = error }
        }
        if let e = fehler ?? innen { throw e }
        neuLaden()
        return ziel
    }

    /// Wo die Originalfotos der abgelegten Dokumente liegen.
    var originaleOrdner: URL { Originale.basis(daten: datenOrdner) }

    func loeschen(_ d: Ablagedokument) {
        // Die Originalfotos gehen mit (die Kennung steht im PDF).
        if d.geladen, let k = Originale.kennung(von: d.url) {
            Originale.loeschen(kennung: k, basis: originaleOrdner)
        }
        var fehler: NSError?
        NSFileCoordinator().coordinate(writingItemAt: d.url, options: .forDeleting, error: &fehler) { ort in
            try? FileManager.default.removeItem(at: ort)
        }
        texte[d.url] = nil
        neuLaden()
    }

    /// Ein nachbearbeitetes Dokument an die Stelle des alten — gleiche
    /// Datei (in iCloud bleibt es dasselbe Dokument), bei neuem Namen
    /// danach umbenannt. Der alte Text gilt nicht mehr.
    @discardableResult
    func ersetzen(_ d: Ablagedokument, mit daten: Data, name: String) throws -> URL {
        var fehler: NSError?
        var innen: Error?
        NSFileCoordinator().coordinate(writingItemAt: d.url, options: .forReplacing, error: &fehler) { ort in
            do { try daten.write(to: ort, options: .atomic) } catch { innen = error }
        }
        if let e = fehler ?? innen { throw e }
        texte[d.url] = nil
        neuLaden()
        return try umbenennen(d, in: name)
    }

    /// Benennt um — im selben Ordner; liefert die neue Adresse.
    @discardableResult
    func umbenennen(_ d: Ablagedokument, in name: String) throws -> URL {
        let sauber = Textwerkzeuge.bereinigt(name)
        guard !sauber.isEmpty, sauber.lowercased() != d.name.lowercased() else { return d.url }
        let frei = Textwerkzeuge.frei(sauber, vorhanden: namen(in: d.ordner))
        let ziel = d.url.deletingLastPathComponent().appendingPathComponent(frei).appendingPathExtension("pdf")
        try bewegen(d.url, nach: ziel)
        neuLaden()
        return ziel
    }

    /// Legt ein Dokument in einen anderen Ordner; liefert die neue Adresse.
    /// Gleicher Name dort → „(2)".
    @discardableResult
    func verschieben(_ d: Ablagedokument, nach pfad: String) throws -> URL {
        guard pfad != d.ordner else { return d.url }
        try erreichbar(pfad)
        let frei = Textwerkzeuge.frei(d.name, vorhanden: namen(in: pfad))
        let zielordner = url(fuer: pfad)
        try? FileManager.default.createDirectory(at: zielordner, withIntermediateDirectories: true)
        let ziel = zielordner.appendingPathComponent(frei).appendingPathExtension("pdf")
        try bewegen(d.url, nach: ziel)
        neuLaden()
        return ziel
    }

    /// Koordiniert verschieben (Datei oder Ordner); der gelesene Text zieht mit.
    private func bewegen(_ von: URL, nach: URL) throws {
        var fehler: NSError?
        var innen: Error?
        NSFileCoordinator().coordinate(writingItemAt: von, options: .forMoving,
                                       writingItemAt: nach, options: .forReplacing, error: &fehler) { a, b in
            do { try FileManager.default.moveItem(at: a, to: b) } catch { innen = error }
        }
        if let e = fehler ?? innen { throw e }
        // Texte unter der alten Adresse (bei Ordnern: alles darunter) umhängen.
        let alt = von.standardizedFileURL.path
        for (u, t) in texte {
            let p = u.standardizedFileURL.path
            if p == alt {
                texte[u] = nil
                texte[nach] = t
            } else if p.hasPrefix(alt + "/") {
                texte[u] = nil
                texte[URL(fileURLWithPath: nach.standardizedFileURL.path + String(p.dropFirst(alt.count)))] = t
            }
        }
    }

    // MARK: Ordner

    /// Legt einen Ordner an; liefert seinen Pfad (bei gleichem Namen „(2)").
    @discardableResult
    func ordnerAnlegen(_ name: String, in eltern: String) throws -> String {
        let sauber = Ordnerpfad.bereinigt(name)
        guard !sauber.isEmpty else { throw Ordnerfehler.keinName }
        try erreichbar(eltern)
        let frei = Textwerkzeuge.frei(sauber, vorhanden: namen(in: eltern))
        let pfad = Ordnerpfad.verbinden(eltern, frei)
        let ziel = url(fuer: pfad)
        var fehler: NSError?
        var innen: Error?
        NSFileCoordinator().coordinate(writingItemAt: ziel, options: [], error: &fehler) { ort in
            do { try FileManager.default.createDirectory(at: ort, withIntermediateDirectories: true) } catch { innen = error }
        }
        if let e = fehler ?? innen { throw e }
        neuLaden()
        return pfad
    }

    /// Benennt einen Ordner um; liefert den neuen Pfad.
    @discardableResult
    func ordnerUmbenennen(_ pfad: String, in name: String) throws -> String {
        let sauber = Ordnerpfad.bereinigt(name)
        guard !pfad.isEmpty, !sauber.isEmpty else { throw Ordnerfehler.keinName }
        guard !Ordnerpfad.istGeteilteWurzel(pfad) else { throw Ordnerfehler.geteilt }
        guard sauber != Ordnerpfad.name(pfad) else { return pfad }
        let eltern = Ordnerpfad.eltern(pfad)
        var belegt = namen(in: eltern)
        // Nur Groß/klein geändert: der eigene Name zählt nicht als belegt.
        belegt.remove(Ordnerpfad.name(pfad).lowercased())
        let neu = Ordnerpfad.verbinden(eltern, Textwerkzeuge.frei(sauber, vorhanden: belegt))
        try bewegen(url(fuer: pfad), nach: url(fuer: neu))
        neuLaden()
        return neu
    }

    /// Verschiebt einen Ordner samt Inhalt in einen anderen; liefert den neuen Pfad.
    @discardableResult
    func ordnerVerschieben(_ pfad: String, nach ziel: String) throws -> String {
        guard !pfad.isEmpty, !Ordnerpfad.liegt(ziel, in: pfad) else { throw Ordnerfehler.inSichSelbst }
        guard !Ordnerpfad.istGeteilteWurzel(pfad) else { throw Ordnerfehler.geteilt }
        try erreichbar(ziel)
        guard Ordnerpfad.eltern(pfad) != ziel else { return pfad }
        let frei = Textwerkzeuge.frei(Ordnerpfad.name(pfad), vorhanden: namen(in: ziel))
        let neu = Ordnerpfad.verbinden(ziel, frei)
        try bewegen(url(fuer: pfad), nach: url(fuer: neu))
        neuLaden()
        return neu
    }

    /// Löst einen Ordner auf: Was darin liegt (Dokumente und Unterordner),
    /// kommt eine Ebene höher — gelöscht wird dabei kein einziges Dokument.
    /// Noch nicht geladene Dokumente werden erst aus iCloud geholt.
    func ordnerAufloesen(_ pfad: String) async throws {
        guard !pfad.isEmpty else { return }
        guard !Ordnerpfad.istGeteilteWurzel(pfad) else { throw Ordnerfehler.geteilt }
        let eltern = Ordnerpfad.eltern(pfad)
        for d in inhalt(in: pfad) where !d.geladen {
            guard await bereitstellen(d) else { throw Ordnerfehler.nichtGeladen }
        }
        for d in inhalt(in: pfad) { try verschieben(d, nach: eltern) }
        for k in Ordnerpfad.kinder(von: pfad, in: ordnerListe) { try ordnerVerschieben(k, nach: eltern) }
        let fm = FileManager.default
        let ort = url(fuer: pfad)
        // Was sonst noch darin liegt (keine PDFs, z. B. aus der Dateien-App)
        // wandert ebenfalls hinauf.
        let rest = ((try? fm.contentsOfDirectory(at: ort, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? [])
        for r in rest {
            var belegt = namen(in: eltern)
            belegt.formUnion(((try? fm.contentsOfDirectory(atPath: url(fuer: eltern).path)) ?? [])
                .map { ($0 as NSString).deletingPathExtension.lowercased() })
            let basis = r.deletingPathExtension().lastPathComponent
            let frei = Textwerkzeuge.frei(basis, vorhanden: belegt)
            let ziel = url(fuer: eltern).appendingPathComponent(frei).appendingPathExtension(r.pathExtension)
            try bewegen(r, nach: ziel)
        }
        var fehler: NSError?
        NSFileCoordinator().coordinate(writingItemAt: ort, options: .forDeleting, error: &fehler) { o in
            try? fm.removeItem(at: o)
        }
        neuLaden()
    }

    enum Ordnerfehler: LocalizedError {
        case keinName, inSichSelbst, nichtGeladen, geteilt, nichtVerbunden, inDerAblage, nichtInICloud
        var errorDescription: String? {
            switch self {
            case .nichtInICloud: "Dieser Ort liegt auf dem Gerät, nicht in iCloud Drive. Von dort lässt sich ein Ordner nur als Kopie verschicken, nicht teilen. Wähle als Ort „iCloud Drive“."
            case .geteilt: "Ein geteilter Ordner liegt nicht in der Ablage, sondern in iCloud Drive. Umbenennen oder verschieben lässt er sich in der Dateien-App; hier kannst du nur die Verbindung trennen."
            case .nichtVerbunden: "Der geteilte Ordner ist gerade nicht erreichbar. Vielleicht wurde er nicht mehr geteilt oder umbenannt – verbinde ihn neu."
            case .inDerAblage: "Dieser Ordner gehört schon zur Ablage. Geteilt werden Ordner, die außerhalb von „Kopie & Ablage“ in iCloud Drive liegen."
            case .keinName: "Der Ordner braucht einen Namen."
            case .inSichSelbst: "Ein Ordner kann nicht in sich selbst liegen."
            case .nichtGeladen: "Nicht alle Dokumente ließen sich aus iCloud laden. Versuch es gleich noch einmal."
            }
        }
    }

    // MARK: Geteilte Ordner (1.0.10)

    /// Löst die gemerkten Lesezeichen auf und öffnet den Zugriff (bleibt
    /// offen, solange die App läuft).
    private func verbindungenOeffnen() {
        for z in zugriffe { z.stopAccessingSecurityScopedResource() }
        zugriffe = []
        geteilteOrte = [:]
        geteiltePfade = [:]
        unerreichbar = []
        if let d = UserDefaults.standard.data(forKey: Ablage.verbindungsSchluessel),
           let v = try? JSONDecoder().decode([GeteilteVerbindung].self, from: d) {
            verbindungen = v
        }
        var belegt = Set<String>()
        var erneuert = false
        for (i, v) in verbindungen.enumerated() {
            var veraltet = false
            guard let basis = try? URL(resolvingBookmarkData: v.lesezeichen, options: Ablage.aufloesOptionen,
                                       relativeTo: nil, bookmarkDataIsStale: &veraltet) else {
                unerreichbar.insert(v.id)
                continue
            }
            if basis.startAccessingSecurityScopedResource() { zugriffe.append(basis) }
            if veraltet, let neu = try? basis.bookmarkData(options: Ablage.lesezeichenOptionen,
                                                            includingResourceValuesForKeys: nil, relativeTo: nil) {
                verbindungen[i].lesezeichen = neu
                erneuert = true
            }
            let ort = v.unterpfad.isEmpty ? basis : basis.appendingPathComponent(v.unterpfad, isDirectory: true)
            var istOrdner: ObjCBool = false
            guard FileManager.default.fileExists(atPath: ort.path, isDirectory: &istOrdner), istOrdner.boolValue else {
                unerreichbar.insert(v.id)
                continue
            }
            let name = Textwerkzeuge.frei(Ordnerpfad.bereinigt(v.name).isEmpty ? "Geteilt" : Ordnerpfad.bereinigt(v.name),
                                          vorhanden: belegt)
            belegt.insert(name.lowercased())
            let pfad = String(Ordnerpfad.geteiltZeichen) + name
            geteilteOrte[pfad] = ort
            geteiltePfade[v.id] = pfad
        }
        if erneuert { verbindungenMerken() }
    }

    private func verbindungenMerken() {
        if let d = try? JSONEncoder().encode(verbindungen) {
            UserDefaults.standard.set(d, forKey: Ablage.verbindungsSchluessel)
        }
    }

    /// Wer teilt? Aus den iCloud-Angaben des Ordners.
    private func freigabeLesen() {
        var info: [String: String] = [:]
        for (p, u) in geteilteOrte {
            var u = u
            u.removeAllCachedResourceValues()
            let w = try? u.resourceValues(forKeys: [.ubiquitousItemIsSharedKey, .ubiquitousSharedItemCurrentUserRoleKey,
                                                    .ubiquitousSharedItemOwnerNameComponentsKey])
            if !FileManager.default.isUbiquitousItem(at: u) {
                info[p] = "nicht in iCloud – nicht teilbar"
            } else if w?.ubiquitousItemIsShared != true {
                info[p] = "noch nicht geteilt"
            } else if w?.ubiquitousSharedItemCurrentUserRole == .owner {
                info[p] = "von dir geteilt"
            } else if let n = w?.ubiquitousSharedItemOwnerNameComponents {
                info[p] = "geteilt von " + PersonNameComponentsFormatter.localizedString(from: n, style: .short)
            } else {
                info[p] = "mit dir geteilt"
            }
        }
        if info != freigabe { freigabe = info }
    }

    /// Verbindet einen Ordner aus der Dateiauswahl. Mit `neuerName` legt
    /// die App darin erst einen neuen Ordner an und verbindet DEN.
    /// Liefert den Pfad (":Name").
    @discardableResult
    func geteiltenOrdnerVerbinden(_ gewaehlt: URL, neuerName: String? = nil) throws -> String {
        let offen = gewaehlt.startAccessingSecurityScopedResource()
        defer { if offen { gewaehlt.stopAccessingSecurityScopedResource() } }
        let fm = FileManager.default
        var unterpfad = ""
        var name = gewaehlt.lastPathComponent
        if let neuerName {
            let sauber = Ordnerpfad.bereinigt(neuerName)
            guard !sauber.isEmpty else { throw Ordnerfehler.keinName }
            // „Auf meinem iPhone" lässt sich nicht teilen — nur verschicken
            // (dann kommt beim anderen eine ZIP-Kopie an; Lehre aus 1.0.10).
            guard fm.isUbiquitousItem(at: gewaehlt) else { throw Ordnerfehler.nichtInICloud }
            let vorhanden = Set(((try? fm.contentsOfDirectory(atPath: gewaehlt.path)) ?? []).map { $0.lowercased() })
            unterpfad = Textwerkzeuge.frei(sauber, vorhanden: vorhanden)
            name = unterpfad
        }
        // Nicht die eigene Ablage, nichts darin und nichts, das sie enthält.
        let eigen = ordner.resolvingSymlinksInPath().standardizedFileURL.path
        let basis = gewaehlt.resolvingSymlinksInPath().standardizedFileURL.path
        let ziel = unterpfad.isEmpty ? basis : basis + "/" + unterpfad
        if ziel == eigen || ziel.hasPrefix(eigen + "/") || eigen.hasPrefix(ziel + "/") { throw Ordnerfehler.inDerAblage }
        // Schon verbunden?
        for (_, p) in geteiltePfade where geteilteOrte[p]?.resolvingSymlinksInPath().standardizedFileURL.path == ziel {
            return p
        }
        if !unterpfad.isEmpty {
            let neu = gewaehlt.appendingPathComponent(unterpfad, isDirectory: true)
            var fehler: NSError?
            var innen: Error?
            NSFileCoordinator().coordinate(writingItemAt: neu, options: [], error: &fehler) { o in
                do { try fm.createDirectory(at: o, withIntermediateDirectories: true) } catch { innen = error }
            }
            if let e = fehler ?? innen { throw e }
        }
        let zeichen = try gewaehlt.bookmarkData(options: Ablage.lesezeichenOptionen,
                                                includingResourceValuesForKeys: nil, relativeTo: nil)
        let v = GeteilteVerbindung(lesezeichen: zeichen, unterpfad: unterpfad, name: name)
        verbindungen.append(v)
        verbindungenMerken()
        verbindungenOeffnen()
        neuLaden()
        guard let p = geteiltePfade[v.id] else { throw Ordnerfehler.nichtVerbunden }
        return p
    }

    /// Die App zeigt den Ordner nicht mehr — in iCloud Drive bleibt alles.
    func geteiltenOrdnerTrennen(_ id: UUID) {
        verbindungen.removeAll { $0.id == id }
        verbindungenMerken()
        verbindungenOeffnen()
        neuLaden()
    }

    /// Liegt der geteilte Ordner wirklich in iCloud Drive (nur dann gibt es
    /// eine Einladung statt einer Kopie)?
    func inICloud(_ pfad: String) -> Bool {
        geteilteOrte[Ordnerpfad.geteilteWurzel(pfad)].map { FileManager.default.isUbiquitousItem(at: $0) } ?? false
    }

    func verbindung(zu pfad: String) -> GeteilteVerbindung? {
        let w = Ordnerpfad.geteilteWurzel(pfad)
        return verbindungen.first { geteiltePfade[$0.id] == w }
    }

    // MARK: Ordnervorschlag

    /// Schlägt für neue Seiten einen Ordner vor — aus dem, was schon
    /// einsortiert ist (gleicher Absender → gleicher Ordner).
    func ordnervorschlag(fuer text: String) -> Ordnervorschlag.Vorschlag? {
        let bekannte = dokumente.compactMap { d -> Ordnervorschlag.Bekannt? in
            guard let t = texte[d.url] else { return nil }
            return Ordnervorschlag.Bekannt(ordner: d.ordner, text: d.name + " " + t)
        }
        guard let v = Ordnervorschlag.vorschlagen(text: text, bekannte: bekannte),
              ordnerListe.contains(v.ordner) else { return nil }
        return v
    }

    /// Holt ein Dokument aus iCloud und wartet (höchstens eine Minute).
    func bereitstellen(_ d: Ablagedokument) async -> Bool {
        if FileManager.default.fileExists(atPath: d.url.path), d.geladen { return true }
        try? FileManager.default.startDownloadingUbiquitousItem(at: d.url)
        for _ in 0..<120 {
            try? await Task.sleep(for: .milliseconds(500))
            let w = try? d.url.resourceValues(forKeys: [.ubiquitousItemDownloadingStatusKey])
            if w?.ubiquitousItemDownloadingStatus == .current { neuLaden(); return true }
            if !inWolke, FileManager.default.fileExists(atPath: d.url.path) { return true }
        }
        return false
    }

    // MARK: Suche

    /// Passt das Dokument zur Suche? Name oder erkannter Text.
    func passt(_ d: Ablagedokument, zu suche: String) -> Bool {
        let s = suche.trimmingCharacters(in: .whitespaces)
        guard !s.isEmpty else { return true }
        if d.name.localizedCaseInsensitiveContains(s) { return true }
        return texte[d.url]?.localizedCaseInsensitiveContains(s) ?? false
    }

    /// Fundstelle im Text, für die Liste: ein paar Wörter um den Treffer.
    func fundstelle(_ d: Ablagedokument, suche: String) -> String? {
        let s = suche.trimmingCharacters(in: .whitespaces)
        guard !s.isEmpty, !d.name.localizedCaseInsensitiveContains(s),
              let text = texte[d.url],
              let r = text.range(of: s, options: [.caseInsensitive, .diacriticInsensitive]) else { return nil }
        let vorn = text.index(r.lowerBound, offsetBy: -30, limitedBy: text.startIndex) ?? text.startIndex
        let hinten = text.index(r.upperBound, offsetBy: 40, limitedBy: text.endIndex) ?? text.endIndex
        let stueck = text[vorn..<hinten].replacingOccurrences(of: "\n", with: " ")
        return (vorn > text.startIndex ? "…" : "") + stueck + (hinten < text.endIndex ? "…" : "")
    }
}
