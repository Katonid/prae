import Foundation

/// Wo die Rechnungen liegen — in iCloud Drive oder, ohne iCloud, auf dem Gerät.
///
/// Der Abgleich läuft über **iCloud Drive** und nicht über CloudKit (dieselbe
/// Wahl wie beim Reisebuch): Eine Rechnung ist eine kleine JSON-Datei und
/// ein PDF, und genau dafür ist ein Dateiabgleich gebaut. Den Abgleich
/// macht iOS. Und es fällt der Ordner ab, den der Nutzer haben wollte:
///
///     iCloud Drive/Belegmappe/                 ← sichtbar in „Dateien"
///         Thomas/2026/2026-12-03 – Dr. med. Andreas Huber – Innere Medizin – 77,93 €.pdf
///     (Behälter)/Daten/Rechnungen/<id>.json    ← unsichtbar: die Angaben
///     (Behälter)/Daten/Scans/<id>.pdf          ← unsichtbar: das Original
///     (Behälter)/Daten/personen.json
///
/// **Der sichtbare Ordner ist eine KOPIE.** Wer dort eine Datei umbenennt,
/// verschiebt oder löscht, verliert nichts: Das Original liegt unter
/// `Daten/Scans`, und „Ordner neu aufbauen" in den Einstellungen legt alle
/// Kopien wieder an.
///
/// **Je Rechnung eine Datei.** Ändern zwei Geräte dieselbe Rechnung ohne Netz
/// dazwischen, legt iCloud zwei Fassungen ab; dann gilt die mit dem jüngeren
/// `geaendert`. Ändern sie VERSCHIEDENE Rechnungen, gibt es gar keinen
/// Konflikt — bei einer gemeinsamen Datei für alles gäbe es ihn ständig.
final class Ablage: @unchecked Sendable {
    static let behaelter = "iCloud.de.familie.belegmappe"

    let inWolke: Bool
    let datenOrdner: URL
    let belegOrdner: URL

    var rechnungenOrdner: URL { datenOrdner.appendingPathComponent("Rechnungen", isDirectory: true) }
    var scanOrdner: URL { datenOrdner.appendingPathComponent("Scans", isDirectory: true) }
    var personenDatei: URL { datenOrdner.appendingPathComponent("personen.json") }
    /// Was nicht mehr vorgeschlagen werden soll (`Namensbuch`, 1.0.18).
    var namensbuchDatei: URL { datenOrdner.appendingPathComponent("namensbuch.json") }

    private init(inWolke: Bool, daten: URL, belege: URL) {
        self.inWolke = inWolke
        self.datenOrdner = daten
        self.belegOrdner = belege
        let fm = FileManager.default
        for ordner in [daten, rechnungenOrdner, scanOrdner, belege] {
            try? fm.createDirectory(at: ordner, withIntermediateDirectories: true)
        }
    }

    static var oertlich: Ablage {
        let fm = FileManager.default
        let unterstuetzung = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Belegmappe", isDirectory: true)
            .appendingPathComponent("Daten", isDirectory: true)
        let dokumente = fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return Ablage(inWolke: false, daten: unterstuetzung, belege: dokumente)
    }

    /// Sucht den iCloud-Behälter. `url(forUbiquityContainerIdentifier:)`
    /// BLOCKIERT beim ersten Aufruf spürbar lange — Apple sagt das
    /// ausdrücklich. Deshalb abseits des Hauptfadens.
    ///
    /// Gibt es keinen Behälter (nicht bei iCloud angemeldet, iCloud Drive
    /// aus, oder die App-Id trägt das Recht nicht), bleibt alles auf dem
    /// Gerät — und die Einstellungen sagen das.
    static func finden() async -> Ablage {
        await Task.detached(priority: .userInitiated) { () -> Ablage in
            guard FileManager.default.ubiquityIdentityToken != nil,
                  let wurzel = FileManager.default.url(forUbiquityContainerIdentifier: behaelter)
            else {
                let ort = oertlich
                ort.liesmichAnlegen()
                return ort
            }
            let wolke = Ablage(inWolke: true,
                               daten: wurzel.appendingPathComponent("Daten", isDirectory: true),
                               belege: wurzel.appendingPathComponent("Documents", isDirectory: true))
            wolke.oertlichesUmziehen()
            wolke.liesmichAnlegen()
            return wolke
        }.value
    }

    /// Was entstanden ist, solange iCloud fehlte, zieht in die Wolke um.
    /// Was es dort schon gibt, wird nicht überschrieben.
    private func oertlichesUmziehen() {
        let alt = Ablage.oertlich
        let fm = FileManager.default
        let paare = [(alt.rechnungenOrdner, rechnungenOrdner), (alt.scanOrdner, scanOrdner)]
        for (von, nach) in paare {
            guard let dateien = try? fm.contentsOfDirectory(at: von, includingPropertiesForKeys: nil) else { continue }
            for datei in dateien {
                let ziel = nach.appendingPathComponent(datei.lastPathComponent)
                if fm.fileExists(atPath: ziel.path) { continue }
                try? fm.setUbiquitous(true, itemAt: datei, destinationURL: ziel)
            }
        }
        if fm.fileExists(atPath: alt.personenDatei.path), !fm.fileExists(atPath: personenDatei.path) {
            try? fm.setUbiquitous(true, itemAt: alt.personenDatei, destinationURL: personenDatei)
        }
    }

    // MARK: - Lesen

    struct Bestand {
        var personen: [Person] = []
        var rechnungen: [Rechnung] = []
        var unlesbar = 0
        var ausstehend = 0
        var vergessen: [Vergessen] = []
    }

    func laden() -> Bestand {
        var b = Bestand()
        let fm = FileManager.default
        if let daten = lesen(personenDatei), let p = try? JSONDecoder().decode([Person].self, from: daten) {
            b.personen = p
        }
        if let daten = lesen(namensbuchDatei), let v = try? JSONDecoder().decode([Vergessen].self, from: daten) {
            b.vergessen = v
        }
        let dateien = (try? fm.contentsOfDirectory(at: rechnungenOrdner, includingPropertiesForKeys: nil)) ?? []
        for datei in dateien {
            let name = datei.lastPathComponent
            // Noch nicht heruntergeladen: „.<id>.json.icloud"
            if name.hasPrefix("."), name.hasSuffix(".icloud") {
                let echt = datei.deletingLastPathComponent()
                    .appendingPathComponent(String(name.dropFirst().dropLast(7)))
                try? fm.startDownloadingUbiquitousItem(at: echt)
                b.ausstehend += 1
                continue
            }
            guard datei.pathExtension == "json" else { continue }
            konflikteLoesen(datei)
            if let daten = lesen(datei), let r = try? JSONDecoder().decode(Rechnung.self, from: daten) {
                b.rechnungen.append(r)
            } else {
                b.unlesbar += 1
            }
        }
        return b
    }

    private func lesen(_ url: URL) -> Data? {
        var fehler: NSError?
        var daten: Data?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &fehler) { ort in
            daten = try? Data(contentsOf: ort)
        }
        return daten
    }

    /// Zwei Geräte, dieselbe Rechnung, kein Netz dazwischen: Die Fassung mit
    /// dem jüngeren `geaendert` gilt.
    private func konflikteLoesen(_ url: URL) {
        guard inWolke,
              let andere = NSFileVersion.unresolvedConflictVersionsOfItem(at: url),
              !andere.isEmpty else { return }
        func stand(_ u: URL) -> Date {
            guard let d = try? Data(contentsOf: u),
                  let r = try? JSONDecoder().decode(Rechnung.self, from: d) else { return .distantPast }
            return r.geaendert
        }
        var bester: NSFileVersion?
        var bestesDatum = stand(url)
        for fassung in andere where stand(fassung.url) > bestesDatum {
            bestesDatum = stand(fassung.url)
            bester = fassung
        }
        if let bester { _ = try? bester.replaceItem(at: url, options: []) }
        for fassung in andere { fassung.isResolved = true }
        try? NSFileVersion.removeOtherVersionsOfItem(at: url)
    }

    // MARK: - Schreiben

    private func schreiben(_ daten: Data, nach url: URL) throws {
        var fehler: NSError?
        var innen: Error?
        NSFileCoordinator().coordinate(writingItemAt: url, options: .forReplacing, error: &fehler) { ziel in
            do {
                try FileManager.default.createDirectory(at: ziel.deletingLastPathComponent(),
                                                        withIntermediateDirectories: true)
                try daten.write(to: ziel, options: .atomic)
            } catch {
                innen = error
            }
        }
        if let e = fehler ?? innen { throw e }
    }

    private func entfernen(_ url: URL) {
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        var fehler: NSError?
        NSFileCoordinator().coordinate(writingItemAt: url, options: .forDeleting, error: &fehler) { ort in
            try? FileManager.default.removeItem(at: ort)
        }
    }

    private static let kodierer: JSONEncoder = {
        let k = JSONEncoder()
        k.outputFormatting = [.prettyPrinted, .sortedKeys]
        return k
    }()

    func sichern(_ r: Rechnung) throws {
        try schreiben(try Ablage.kodierer.encode(r), nach: rechnungenOrdner.appendingPathComponent("\(r.id.uuidString).json"))
    }

    func sichern(vergessen: [Vergessen]) throws {
        try schreiben(try Ablage.kodierer.encode(vergessen), nach: namensbuchDatei)
    }

    func sichern(_ personen: [Person]) throws {
        try schreiben(try Ablage.kodierer.encode(personen), nach: personenDatei)
    }

    // MARK: - Damit der Ordner sichtbar wird

    /// iCloud Drive zeigt den Ordner einer App erst, wenn darin wenigstens
    /// eine DATEI liegt — ein leerer `Documents`-Ordner bleibt unsichtbar.
    /// Bis 1.0.1 entstand die erste Datei erst mit dem ersten Scan; der
    /// Nutzer suchte den Ordner nach dem Anlegen der Personen vergeblich
    /// (12/2026). Deshalb liegt von Anfang an diese Datei darin.
    func liesmichAnlegen() {
        let ziel = belegOrdner.appendingPathComponent("Liesmich.txt")
        // Auch die Platzhalter-Datei zählt: Ein anderes Gerät hat sie schon angelegt.
        let platzhalter = belegOrdner.appendingPathComponent(".Liesmich.txt.icloud")
        guard !FileManager.default.fileExists(atPath: ziel.path),
              !FileManager.default.fileExists(atPath: platzhalter.path) else { return }
        let text = """
        Arztrechnungen

        Hier legt die App „Arztrechnungen“ (Belegmappe) jede Rechnung als PDF ab,
        gut benannt nach Person und Jahr:

            Person/2026/2026-12-03 – Dr. med. Muster – Innere Medizin – 77,93 €.pdf

        Von hier lassen sich die PDFs in andere Apps laden, etwa in der
        Beihilfe NRW App über „PDF-Belege hochladen“.

        Die Dateien in diesem Ordner sind KOPIEN. Verschieben, umbenennen oder
        löschen schadet nichts – das Original bleibt in der App, und
        „Einstellungen → Ordner neu aufbauen“ legt alle Kopien wieder an.
        """
        try? schreiben(Data(text.utf8), nach: ziel)
    }

    /// Je Person ein Unterordner, schon bevor die erste Rechnung kommt.
    func personenOrdnerAnlegen(_ personen: [Person]) {
        for p in personen {
            let name = Ablage.ordnername(p)
            let ordner = belegOrdner.appendingPathComponent(name, isDirectory: true)
            guard !FileManager.default.fileExists(atPath: ordner.path) else { continue }
            var fehler: NSError?
            NSFileCoordinator().coordinate(writingItemAt: ordner, options: [], error: &fehler) { ort in
                try? FileManager.default.createDirectory(at: ort, withIntermediateDirectories: true)
            }
        }
    }

    func scanURL(_ id: UUID) -> URL { scanOrdner.appendingPathComponent("\(id.uuidString).pdf") }

    func scanSichern(_ pdf: Data, fuer id: UUID) throws {
        try schreiben(pdf, nach: scanURL(id))
    }

    /// Liefert das Original-PDF, auf einem zweiten Gerät nach dem Herunterladen.
    /// Das koordinierte Lesen wartet, bis iCloud die Datei geholt hat.
    func scanBereitstellen(_ id: UUID) async -> URL? {
        let url = scanURL(id)
        return await Task.detached(priority: .userInitiated) { () -> URL? in
            let fm = FileManager.default
            if self.inWolke { try? fm.startDownloadingUbiquitousItem(at: url) }
            var fehler: NSError?
            var da = false
            NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &fehler) { ort in
                da = fm.fileExists(atPath: ort.path)
            }
            return da ? url : nil
        }.value
    }

    func loeschen(_ r: Rechnung) {
        entfernen(rechnungenOrdner.appendingPathComponent("\(r.id.uuidString).json"))
        entfernen(scanURL(r.id))
        if let pfad = r.ordnerpfad { entfernen(belegOrdner.appendingPathComponent(pfad)) }
        for m in r.mahnungen { mahnungEntfernen(m) }
    }

    func mahnungEntfernen(_ m: Mahnung) {
        entfernen(scanURL(m.id))
        if let pfad = m.ordnerpfad { entfernen(belegOrdner.appendingPathComponent(pfad)) }
    }

    /// Legt die gescannten Mahnungen neben die Rechnung in den Ordner
    /// („… – 2. Mahnung vom 2027-01-10.pdf") und gibt sie mit Pfad zurück.
    func mahnungenAblegen(_ r: Rechnung, person: Person?) -> [Mahnung] {
        r.mahnungen.map { m in
            guard m.hatScan else { return m }
            var neu = m
            let pfad = Ablage.mahnungspfad(m, zu: r, person: person)
            let quelle = scanURL(m.id)
            guard FileManager.default.fileExists(atPath: quelle.path), let daten = lesen(quelle) else { return m }
            if let alt = m.ordnerpfad, alt != pfad { entfernen(belegOrdner.appendingPathComponent(alt)) }
            if !FileManager.default.fileExists(atPath: belegOrdner.appendingPathComponent(pfad).path) {
                try? schreiben(daten, nach: belegOrdner.appendingPathComponent(pfad))
            }
            neu.ordnerpfad = pfad
            return neu
        }
    }

    static func mahnungspfad(_ m: Mahnung, zu r: Rechnung, person: Person?) -> String {
        let beleg = belegpfad(r, person: person) as NSString
        let ordner = beleg.deletingLastPathComponent
        let tag = r.rechnungsdatum ?? Kalendertag(r.erfasstAm)
        var name = sauber("\(tag.iso) – \(r.titel) – \(m.titel) vom \(m.datum.iso)")
        if name.count > 140 { name = String(name.prefix(140)) }
        return ordner + "/" + name + ".pdf"
    }

    // MARK: - Der sichtbare Ordner

    /// Legt die gut benannte Kopie ab und gibt ihren Pfad zurück. Hat sich
    /// der Name geändert, wird die alte Kopie entfernt.
    func belegAblegen(_ r: Rechnung, person: Person?) -> String? {
        let pfad = Ablage.belegpfad(r, person: person)
        let ziel = belegOrdner.appendingPathComponent(pfad)
        let quelle = scanURL(r.id)
        guard FileManager.default.fileExists(atPath: quelle.path),
              let daten = lesen(quelle) else { return r.ordnerpfad }
        if let alt = r.ordnerpfad, alt != pfad {
            entfernen(belegOrdner.appendingPathComponent(alt))
        }
        // Gleicher Name, gleicher Inhalt: nicht neu schreiben — sonst lädt
        // jedes Gerät die Kopie bei jeder Statusänderung neu hoch.
        if FileManager.default.fileExists(atPath: ziel.path),
           let vorhanden = try? FileManager.default.attributesOfItem(atPath: ziel.path)[.size] as? Int,
           vorhanden == daten.count {
            return pfad
        }
        try? schreiben(daten, nach: ziel)
        return pfad
    }

    // MARK: - Ordner „Zum Einreichen"

    var einreichOrdner: URL { belegOrdner.appendingPathComponent(Einreichordner.name, isDirectory: true) }

    /// Bringt „Zum Einreichen" auf den Stand von `plan` (relativer Pfad →
    /// Rechnung): Überzähliges weg, Fehlendes als Kopie des Scans dazu,
    /// leere Unterordner weg. Gibt die Zahl der Dateien zurück, die danach
    /// dort liegen. Ohne `plan` (ausgeschaltet) verschwindet der Ordner.
    @discardableResult
    func einreichOrdnerAbgleichen(_ plan: [String: UUID]?) -> Int {
        let fm = FileManager.default
        guard let plan else {
            entfernen(einreichOrdner)
            return 0
        }
        // Was liegt schon da? (Nur PDFs; die Liesmich bleibt.)
        var vorhanden: [String: Int] = [:]
        let basis = einreichOrdner.standardizedFileURL.path
        if let aufzaehler = fm.enumerator(at: einreichOrdner, includingPropertiesForKeys: [.fileSizeKey]) {
            for case let url as URL in aufzaehler where url.pathExtension.lowercased() == "pdf" {
                let voll = url.standardizedFileURL.path
                guard voll.hasPrefix(basis + "/") else { continue }
                let rel = String(voll.dropFirst(basis.count + 1))
                vorhanden[rel] = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? -1
            }
        }
        for rel in vorhanden.keys where plan[rel] == nil {
            entfernen(einreichOrdner.appendingPathComponent(rel))
        }
        var anzahl = 0
        for (rel, id) in plan {
            let quelle = scanURL(id)
            guard fm.fileExists(atPath: quelle.path) else { continue }
            let groesse = (try? fm.attributesOfItem(atPath: quelle.path)[.size] as? Int) ?? -2
            if vorhanden[rel] == groesse { anzahl += 1; continue }
            guard let daten = lesen(quelle) else { continue }
            if (try? schreiben(daten, nach: einreichOrdner.appendingPathComponent(rel))) != nil { anzahl += 1 }
        }
        // Leere Unterordner aufräumen.
        if let inhalt = try? fm.contentsOfDirectory(at: einreichOrdner, includingPropertiesForKeys: nil) {
            for ordner in inhalt where ordner.hasDirectoryPath {
                let rest = (try? fm.contentsOfDirectory(atPath: ordner.path)) ?? []
                if rest.filter({ !$0.hasPrefix(".") }).isEmpty { entfernen(ordner) }
            }
        }
        let liesmich = einreichOrdner.appendingPathComponent("Liesmich.txt")
        if !fm.fileExists(atPath: liesmich.path) {
            let text = """
            Hier legt die App „Arztrechnungen" alle Belege ab, die noch einzureichen sind –
            je Empfänger und Person ein Ordner (z. B. „Beihilfe – Karin", „Krankenkasse – Karin").

            In der Beihilfe- oder Kassen-App: „PDF hochladen" → Dateien → iCloud Drive →
            Arztrechnungen → Zum Einreichen → Ordner wählen.

            Sobald ein Beleg in der App als eingereicht markiert ist, verschwindet er hier.
            Die Dateien sind Kopien – Änderungen hier kommen nicht in der App an.
            """
            try? schreiben(Data(text.utf8), nach: liesmich)
        }
        return anzahl
    }

    /// Link für die Dateien-App, direkt in einen Unterordner von „Zum Einreichen".
    func einreichLink(_ unterordner: String?) -> URL? {
        var ziel = einreichOrdner
        if let unterordner { ziel = ziel.appendingPathComponent(unterordner, isDirectory: true) }
        let pfad = ziel.path.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? ziel.path
        return URL(string: "shareddocuments://" + pfad)
    }

    /// Legt eine exportierte Tabelle in den sichtbaren Ordner („Tabellen").
    /// Gleichnamiges wird ersetzt — derselbe Export am selben Tag ist
    /// dieselbe Datei.
    func tabelleAblegen(_ daten: Data, name: String) throws -> URL {
        let ziel = belegOrdner.appendingPathComponent("Tabellen", isDirectory: true).appendingPathComponent(name)
        try schreiben(daten, nach: ziel)
        return ziel
    }

    /// Legt eine Datei in einen Unterordner des sichtbaren Ordners
    /// („Bescheide", „Steuer"). Gleichnamiges wird ersetzt.
    func ablegen(_ daten: Data, ordner: String, name: String) throws -> URL {
        let ziel = belegOrdner.appendingPathComponent(ordner, isDirectory: true)
            .appendingPathComponent(Ablage.sauber(name))
        try schreiben(daten, nach: ziel)
        return ziel
    }

    /// „Thomas/2026/2026-12-03 – Dr. med. Andreas Huber – Innere Medizin – 77,93 €.pdf"
    static func belegpfad(_ r: Rechnung, person: Person?) -> String {
        let tag = r.rechnungsdatum ?? Kalendertag(r.erfasstAm)
        return "\(ordnername(person))/\(tag.jahr)/\(dateiname(r)).pdf"
    }

    /// „2026-12-03 – Dr. med. Andreas Huber – Innere Medizin – 77,93 €" (ohne Endung)
    static func dateiname(_ r: Rechnung) -> String {
        let tag = r.rechnungsdatum ?? Kalendertag(r.erfasstAm)
        var teile = [tag.iso, r.titel]
        if r.istApotheke, !r.titel.lowercased().contains("apotheke") { teile.append("Apotheke") }
        let leistung = r.leistung.trimmingCharacters(in: .whitespaces)
        if !leistung.isEmpty { teile.append(String(leistung.prefix(40))) }
        if let b = r.betragCent { teile.append(Geld.text(b)) }
        var name = sauber(teile.joined(separator: " – "))
        if name.count > 140 { name = String(name.prefix(140)) }
        return name
    }

    static func ordnername(_ person: Person?) -> String {
        let wer = sauber(person?.name ?? "Ohne Person")
        return wer.isEmpty ? "Ohne Person" : wer
    }

    private static func sauber(_ s: String) -> String {
        let verboten = CharacterSet(charactersIn: "/\\:*?\"<>|\n\r\t")
        return s.components(separatedBy: verboten).joined(separator: " ")
            .replacingOccurrences(of: #"\s{2,}"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: " ."))
    }

    /// Ordner für „In Dateien zeigen" — `shareddocuments://` öffnet die
    /// Dateien-App an dieser Stelle.
    var dateienLink: URL? {
        // Der Pfad in iCloud enthält „Mobile Documents" — mit Leerzeichen,
        // und daran scheitert `URL(string:)` ohne Kodierung.
        let pfad = belegOrdner.path.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? belegOrdner.path
        return URL(string: "shareddocuments://" + pfad)
    }
}
