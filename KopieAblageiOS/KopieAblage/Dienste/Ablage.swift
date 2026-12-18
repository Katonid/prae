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

    var id: URL { url }
    var name: String { url.deletingPathExtension().lastPathComponent }
}

/// Die Ablage: PDF-Dateien in **iCloud Drive** — oder, ohne iCloud, auf dem
/// Gerät.
///
/// Abgleich über iCloud DRIVE (Dateien), nicht über CloudKit — dieselbe
/// Bauweise wie Belegmappe und Reisebuch. Jedes Dokument ist eine Datei;
/// den Abgleich macht iOS, und der Ordner ist sichtbar:
///
///     iCloud Drive/Kopie & Ablage/2026-12-18 Quittung.pdf   ← die Ablage selbst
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
    /// Erkannter Text je Datei, für die Suche. Wird nach und nach gelesen.
    private(set) var texte: [URL: String] = [:]
    /// Gerade aus iCloud geladen werden …
    private(set) var ausstehend = 0

    var inWolke: Bool { ort == .wolke }
    private(set) var datenOrdner: URL?

    @ObservationIgnored private var abfrage: NSMetadataQuery?
    @ObservationIgnored private var beobachter: [NSObjectProtocol] = []
    @ObservationIgnored private var verzoegerung: Task<Void, Never>?
    @ObservationIgnored private var lesend: Set<URL> = []
    @ObservationIgnored let einstellungen = Einstellungsabgleich()

    nonisolated static var lokalerOrdner: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    init() {
        neuLaden()
        Task { await verbinden() }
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
        for datei in dateien where datei.pathExtension.lowercased() == "pdf" {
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
        a.searchScopes = [NSMetadataQueryUbiquitousDocumentsScope]
        a.predicate = NSPredicate(format: "%K LIKE[c] '*.pdf'", NSMetadataItemFSNameKey)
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
        let fm = FileManager.default
        let schluessel: [URLResourceKey] = [.contentModificationDateKey, .creationDateKey, .fileSizeKey]
        var gefunden: [URL: Ablagedokument] = [:]

        let dateien = (try? fm.contentsOfDirectory(at: ordner, includingPropertiesForKeys: schluessel, options: [])) ?? []
        for url in dateien {
            let name = url.lastPathComponent
            // Noch nicht geladen: „.Name.pdf.icloud"
            if name.hasPrefix("."), name.lowercased().hasSuffix(".pdf.icloud") {
                let echt = url.deletingLastPathComponent().appendingPathComponent(String(name.dropFirst().dropLast(7)))
                if gefunden[echt] == nil {
                    gefunden[echt] = Ablagedokument(url: echt, datum: .distantPast, bytes: 0, geladen: false)
                }
                continue
            }
            guard !name.hasPrefix("."), url.pathExtension.lowercased() == "pdf" else { continue }
            let w = try? url.resourceValues(forKeys: Set(schluessel))
            gefunden[url] = Ablagedokument(url: url,
                                           datum: w?.creationDate ?? w?.contentModificationDate ?? .distantPast,
                                           bytes: w?.fileSize ?? 0)
        }

        // Was iCloud ankündigt, aber noch nicht als Datei da ist.
        if let a = abfrage {
            a.disableUpdates()
            for i in 0..<a.resultCount {
                guard let eintrag = a.result(at: i) as? NSMetadataItem,
                      let url = eintrag.value(forAttribute: NSMetadataItemURLKey) as? URL else { continue }
                let status = eintrag.value(forAttribute: NSMetadataUbiquitousItemDownloadingStatusKey) as? String
                let da = status == NSMetadataUbiquitousItemDownloadingStatusCurrent
                let datum = eintrag.value(forAttribute: NSMetadataItemFSCreationDateKey) as? Date
                let groesse = (eintrag.value(forAttribute: NSMetadataItemFSSizeKey) as? NSNumber)?.intValue
                let normiert = url.standardizedFileURL
                if var d = gefunden[normiert] ?? gefunden[url] {
                    if d.datum == .distantPast, let datum { d.datum = datum }
                    if !da { d.geladen = false }
                    gefunden[d.url] = d
                } else {
                    gefunden[url] = Ablagedokument(url: url, datum: datum ?? .distantPast,
                                                   bytes: groesse ?? 0, geladen: da)
                }
            }
            a.enableUpdates()
        }

        dokumente = gefunden.values.sorted { $0.datum > $1.datum }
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

    /// Belegte Namen (klein geschrieben), für `Textwerkzeuge.frei`.
    var namen: Set<String> { Set(dokumente.map { $0.name.lowercased() }) }

    // MARK: Schreiben

    /// Legt ein PDF unter einem freien Namen ab.
    @discardableResult
    func sichern(_ daten: Data, name: String) throws -> URL {
        let frei = Textwerkzeuge.frei(name, vorhanden: namen)
        let ziel = ordner.appendingPathComponent(frei).appendingPathExtension("pdf")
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

    /// Benennt um; liefert die neue Adresse.
    @discardableResult
    /// Ein nachbearbeitetes Dokument an die Stelle des alten — gleiche
    /// Datei (in iCloud bleibt es dasselbe Dokument), bei neuem Namen
    /// danach umbenannt. Der alte Text gilt nicht mehr.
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

    func umbenennen(_ d: Ablagedokument, in name: String) throws -> URL {
        let sauber = Textwerkzeuge.bereinigt(name)
        guard !sauber.isEmpty, sauber.lowercased() != d.name.lowercased() else { return d.url }
        let frei = Textwerkzeuge.frei(sauber, vorhanden: namen)
        let ziel = ordner.appendingPathComponent(frei).appendingPathExtension("pdf")
        var fehler: NSError?
        var innen: Error?
        NSFileCoordinator().coordinate(writingItemAt: d.url, options: .forMoving,
                                       writingItemAt: ziel, options: .forReplacing, error: &fehler) { von, nach in
            do { try FileManager.default.moveItem(at: von, to: nach) } catch { innen = error }
        }
        if let e = fehler ?? innen { throw e }
        texte[ziel] = texte[d.url]
        texte[d.url] = nil
        neuLaden()
        return ziel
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
