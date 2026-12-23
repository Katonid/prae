import Foundation

/// Formatgruppen für den Filter.
enum Formatgruppe: String, Codable, CaseIterable, Sendable {
    case pdf, text, tabelle, praesentation, ebuch, bild, mail, web

    var endungen: [String] {
        switch self {
        case .pdf: return ["pdf"]
        case .text: return ["docx", "docm", "dotx", "doc", "odt", "ott", "rtf", "txt", "md", "markdown", "pages", "log", "tex"]
        case .tabelle: return ["xlsx", "xlsm", "xltx", "xls", "ods", "csv", "tsv", "numbers"]
        case .praesentation: return ["pptx", "pptm", "ppsx", "ppt", "pps", "odp", "key"]
        case .ebuch: return ["epub", "mobi", "azw", "azw3", "prc", "fb2"]
        case .bild: return ["jpg", "jpeg", "png", "heic", "heif", "tif", "tiff"]
        case .mail: return ["eml"]
        case .web: return ["html", "htm", "xhtml", "xml", "json"]
        }
    }
}

/// Wählt zu jeder Endung den passenden Leser. Ein neues Format braucht nur
/// einen Eintrag in `leser` (und in `Formatgruppe`).
enum Formate {
    typealias Leser = @Sendable (URL) throws -> Auszug

    static let bilder = Set(Formatgruppe.bild.endungen)
    static let alle = Set(Formatgruppe.allCases.flatMap(\.endungen))
    /// Größere Dateien werden nicht gelesen (Schutz vor Speichermangel).
    static let hoechstgroesse: Int64 = 500 << 20

    private static let leser: [String: Leser] = {
        var t: [String: Leser] = [:]
        func dazu(_ endungen: [String], _ l: @escaping Leser) { for e in endungen { t[e] = l } }
        dazu(["txt", "log", "md", "markdown", "csv", "tsv", "json", "tex"]) { try Klartext.lesen($0) }
        dazu(["html", "htm", "xhtml", "xml"]) { url in
            let text = Klartext.dekodieren(try Klartext.daten(url), html: true)
            return Klartext.abschnitte(Auszeichnung.text(text))
        }
        dazu(["docx", "docm", "dotx"]) { try OfficeXML.docx($0) }
        dazu(["xlsx", "xlsm", "xltx"]) { try OfficeXML.xlsx($0) }
        dazu(["pptx", "pptm", "ppsx"]) { try OfficeXML.pptx($0) }
        dazu(["odt", "ott", "ods", "odp"]) { try OpenDocument.lesen($0) }
        dazu(["doc", "xls", "ppt", "pps"]) { try AltesOffice.lesen($0) }
        dazu(["pages", "numbers", "key"]) { try IWork.lesen($0) }
        dazu(["epub"]) { try EBuch.epub($0) }
        dazu(["mobi", "azw", "azw3", "prc"]) { try EBuch.kindle($0) }
        dazu(["fb2"]) { try EBuch.fb2($0) }
        dazu(["eml"]) { try Mail.lesen($0) }
        dazu(["rtf"]) { try RTF.lesen($0) }
        return t
    }()

    static func lesbar(_ endung: String) -> Bool { alle.contains(endung) }

    static func lesen(_ url: URL, endung: String) throws -> Auszug {
        let groesse = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.int64Value ?? 0
        if groesse > hoechstgroesse { throw Auszugsfehler.zuGross }
        #if canImport(PDFKit)
        if endung == "pdf" { return try PDFAuszug.lesen(url) }
        #endif
        #if canImport(Vision)
        if bilder.contains(endung) { return try Bildtext.lesen(url) }
        #endif
        guard let l = leser[endung] else { throw Auszugsfehler.nichtUnterstuetzt("Format „\(endung)“ wird nicht gelesen") }
        return try l(url)
    }
}
