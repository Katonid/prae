import Foundation
import Observation
import PDFKit

/// Ein abgelegtes Dokument.
struct Ablagedokument: Identifiable, Hashable {
    var url: URL
    var datum: Date
    var bytes: Int

    var id: URL { url }
    var name: String { url.deletingPathExtension().lastPathComponent }
}

/// Die Ablage: PDF-Dateien im Dokumentordner der App. Der Ordner ist in
/// der Dateien-App sichtbar („Auf meinem iPhone › Kopie & Ablage") —
/// `UIFileSharingEnabled` und `LSSupportsOpeningDocumentsInPlace` in der
/// Info.plist. Was dort hineinkopiert wird, erscheint auch hier.
@MainActor
@Observable
final class Ablage {
    private(set) var dokumente: [Ablagedokument] = []
    /// Erkannter Text je Datei, für die Suche. Wird nach und nach gelesen.
    private(set) var texte: [URL: String] = [:]

    let ordner: URL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]

    init() {
        neuLaden()
    }

    func neuLaden() {
        let fm = FileManager.default
        let schluessel: [URLResourceKey] = [.contentModificationDateKey, .creationDateKey, .fileSizeKey]
        let dateien = (try? fm.contentsOfDirectory(at: ordner, includingPropertiesForKeys: schluessel,
                                                   options: [.skipsHiddenFiles])) ?? []
        dokumente = dateien
            .filter { $0.pathExtension.lowercased() == "pdf" }
            .map { url in
                let w = try? url.resourceValues(forKeys: Set(schluessel))
                return Ablagedokument(url: url,
                                      datum: w?.creationDate ?? w?.contentModificationDate ?? .distantPast,
                                      bytes: w?.fileSize ?? 0)
            }
            .sorted { $0.datum > $1.datum }
        texteLesen()
    }

    private func texteLesen() {
        let offen = dokumente.map(\.url).filter { texte[$0] == nil }
        guard !offen.isEmpty else { return }
        Task {
            for url in offen {
                let text = await Task.detached(priority: .utility) { PDFDocument(url: url)?.string ?? "" }.value
                texte[url] = text
            }
        }
    }

    /// Belegte Namen (klein geschrieben), für `Textwerkzeuge.frei`.
    var namen: Set<String> { Set(dokumente.map { $0.name.lowercased() }) }

    /// Legt ein PDF unter einem freien Namen ab.
    @discardableResult
    func sichern(_ daten: Data, name: String) throws -> URL {
        let frei = Textwerkzeuge.frei(name, vorhanden: namen)
        let ziel = ordner.appendingPathComponent(frei).appendingPathExtension("pdf")
        try daten.write(to: ziel, options: .atomic)
        neuLaden()
        return ziel
    }

    func loeschen(_ d: Ablagedokument) {
        try? FileManager.default.removeItem(at: d.url)
        texte[d.url] = nil
        neuLaden()
    }

    /// Benennt um; liefert die neue Adresse.
    @discardableResult
    func umbenennen(_ d: Ablagedokument, in name: String) throws -> URL {
        let sauber = Textwerkzeuge.bereinigt(name)
        guard !sauber.isEmpty, sauber.lowercased() != d.name.lowercased() else { return d.url }
        let frei = Textwerkzeuge.frei(sauber, vorhanden: namen)
        let ziel = ordner.appendingPathComponent(frei).appendingPathExtension("pdf")
        try FileManager.default.moveItem(at: d.url, to: ziel)
        texte[ziel] = texte[d.url]
        texte[d.url] = nil
        neuLaden()
        return ziel
    }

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
