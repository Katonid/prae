import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif

/// XML ereignisweise lesen; Namen ohne Vorsilbe („w:t“ → „t“).
final class XMLLeser: NSObject, XMLParserDelegate {
    private let anfang: (String, [String: String]) -> Void
    private let ende: (String) -> Void
    private let zeichen: (String) -> Void

    private init(_ a: @escaping (String, [String: String]) -> Void, _ e: @escaping (String) -> Void, _ z: @escaping (String) -> Void) {
        anfang = a; ende = e; zeichen = z
    }

    static func lesen(_ daten: Data, anfang: @escaping (String, [String: String]) -> Void,
                      ende: @escaping (String) -> Void = { _ in }, zeichen: @escaping (String) -> Void = { _ in }) throws {
        let leser = XMLLeser(anfang, ende, zeichen)
        let p = XMLParser(data: daten)
        p.shouldResolveExternalEntities = false
        p.delegate = leser
        guard p.parse() else { throw Auszugsfehler.beschaedigt("Dokumentinhalt ist beschädigt") }
    }

    private static func kurz(_ n: String) -> String { n.lastIndex(of: ":").map { String(n[n.index(after: $0)...]) } ?? n }

    func parser(_ parser: XMLParser, didStartElement n: String, namespaceURI: String?, qualifiedName q: String?,
                attributes a: [String: String] = [:]) {
        anfang(Self.kurz(n), Dictionary(a.map { (Self.kurz($0.key), $0.value) }) { alt, _ in alt })
    }
    func parser(_ parser: XMLParser, didEndElement n: String, namespaceURI: String?, qualifiedName q: String?) { ende(Self.kurz(n)) }
    func parser(_ parser: XMLParser, foundCharacters s: String) { zeichen(s) }
}

/// Word, Excel und PowerPoint ab 2007.
enum OfficeXML {
    /// Kennwortgeschützte Office-Dateien sind gar kein ZIP, sondern ein
    /// OLE-Behälter mit dem Strom „EncryptedPackage“.
    static func archiv(_ url: URL) throws -> ZIP {
        let d = try Klartext.daten(url)
        if OLE.istOLE(d) {
            if let ole = try? OLE(d), ole.strom("EncryptedPackage") != nil { throw Auszugsfehler.verschluesselt }
            throw Auszugsfehler.beschaedigt("Unerwarteter Dateiaufbau")
        }
        return try ZIP(daten: d)
    }

    static func nummer(_ name: String) -> Int { Int(String(name.reversed().drop { !$0.isNumber }.prefix { $0.isNumber }.reversed())) ?? 0 }

    private static func teile(_ z: ZIP, _ vorn: String) -> [String] {
        z.reihenfolge.filter { $0.hasPrefix(vorn) && $0.hasSuffix(".xml") && !$0.contains("/_rels/") }
            .sorted { nummer($0) < nummer($1) }
    }

    // MARK: Word

    static func docx(_ url: URL) throws -> Auszug {
        let z = try archiv(url)
        guard let haupt = try z.inhalt("word/document.xml") else { throw Auszugsfehler.beschaedigt("Dokumenttext fehlt") }
        var auszug = Klartext.abschnitte(try wordtext(haupt))
        var hinweis: String?
        for (vorn, titel) in [("word/header", "Kopfzeile"), ("word/footer", "Fußzeile"), ("word/footnotes", "Fußnoten"),
                              ("word/endnotes", "Endnoten"), ("word/comments", "Kommentare")] {
            var gesehen = Set<String>()
            for name in teile(z, vorn) {
                do {
                    let t = try z.inhalt(name).map(wordtext) ?? ""
                    if gesehen.insert(t).inserted { auszug.stellen += Klartext.abschnitte(t, titel: titel).stellen }
                } catch { hinweis = "\(titel) nicht lesbar" }
            }
        }
        auszug.hinweis = hinweis
        return auszug
    }

    private static func wordtext(_ d: Data) throws -> String {
        var t = ""
        var imText = false
        var ersatz = 0      // mc:Fallback wiederholt den Inhalt von Textfeldern
        try XMLLeser.lesen(d, anfang: { n, _ in
            switch n {
            case "Fallback": ersatz += 1
            case "t": imText = true
            case "tab": t += "\t"
            case "br", "cr": t += "\n"
            case "noBreakHyphen": t += "-"
            default: break
            }
        }, ende: { n in
            switch n {
            case "Fallback": ersatz -= 1
            case "t": imText = false
            case "p": t += "\n"
            case "tc": t += "\t"
            default: break
            }
        }, zeichen: { if imText, ersatz == 0 { t += $0 } })
        return t
    }

    // MARK: PowerPoint

    static func pptx(_ url: URL) throws -> Auszug {
        let z = try archiv(url)
        let folien = teile(z, "ppt/slides/slide")
        guard !folien.isEmpty || z.eintraege["ppt/presentation.xml"] != nil else {
            throw Auszugsfehler.beschaedigt("Keine Präsentation")
        }
        let folge = try reihenfolge(z, folien)
        var stellen: [Textstelle] = []
        for (i, name) in folge.enumerated() {
            guard let d = try z.inhalt(name) else { continue }
            var t = try zeichnungstext(d)
            // Notizen hängen über die Beziehungsdatei an der Folie.
            for (_, ziel) in try beziehungen(z, name) where ziel.contains("notesSlide") {
                if let n = try z.inhalt(ziel) { t += "\n" + (try zeichnungstext(n)) }
            }
            stellen.append(Textstelle(art: .folie, nummer: i + 1, text: t))
        }
        return Auszug(stellen: stellen)
    }

    /// Folien in Vorführreihenfolge (nicht nach Dateinummer).
    private static func reihenfolge(_ z: ZIP, _ folien: [String]) throws -> [String] {
        guard let d = try z.inhalt("ppt/presentation.xml") else { return folien }
        let ziele = try beziehungen(z, "ppt/presentation.xml")
        var folge: [String] = []
        // „id“ (ohne Vorsilbe) und „r:id“ fallen zusammen — deshalb roh lesen.
        let text = String(decoding: d, as: UTF8.self)
        for teil in text.components(separatedBy: "<p:sldId ").dropFirst() {
            guard let r = teil.range(of: "r:id=\"") else { continue }
            if let ziel = ziele[String(teil[r.upperBound...].prefix { $0 != "\"" })] { folge.append(ziel) }
        }
        return folge.isEmpty ? folien : folge
    }

    /// Beziehungen eines Teils: Kennung → Pfad im Archiv.
    private static func beziehungen(_ z: ZIP, _ teil: String) throws -> [String: String] {
        let ordner = Pfad.ordner(teil)
        guard let d = try z.inhalt("\(ordner)/_rels/\((teil as NSString).lastPathComponent).rels") else { return [:] }
        var ziele: [String: String] = [:]
        try XMLLeser.lesen(d, anfang: { n, a in
            guard n == "Relationship", let id = a["Id"], let ziel = a["Target"], a["TargetMode"] != "External" else { return }
            if ziel.hasPrefix("/") { ziele[id] = String(ziel.dropFirst()); return }
            var teile = ordner.split(separator: "/").map(String.init)
            for s in ziel.split(separator: "/") { if s == ".." { _ = teile.popLast() } else if s != "." { teile.append(String(s)) } }
            ziele[id] = teile.joined(separator: "/")
        })
        return ziele
    }

    private static func zeichnungstext(_ d: Data) throws -> String {
        var t = ""
        var imText = false
        try XMLLeser.lesen(d, anfang: { n, _ in if n == "t" { imText = true } else if n == "br" { t += "\n" } }, ende: { n in
            if n == "t" { imText = false } else if n == "p" { t += "\n" } else if n == "tc" { t += "\t" }
        }, zeichen: { if imText { t += $0 } })
        return t
    }

    // MARK: Excel

    static func xlsx(_ url: URL) throws -> Auszug {
        let z = try archiv(url)
        guard let mappe = try z.inhalt("xl/workbook.xml") else { throw Auszugsfehler.beschaedigt("Arbeitsmappe fehlt") }
        var texte: [String] = []
        if let d = try z.inhalt("xl/sharedStrings.xml") {
            var t = "", imText = false, lautschrift = false
            try XMLLeser.lesen(d, anfang: { n, _ in
                if n == "si" { t = "" } else if n == "t" { imText = true } else if n == "rPh" { lautschrift = true }
            }, ende: { n in
                if n == "si" { texte.append(t) } else if n == "t" { imText = false } else if n == "rPh" { lautschrift = false }
            }, zeichen: { if imText, !lautschrift { t += $0 } })
        }
        let datumsstile = try datumsformate(z)
        let ziele = try beziehungen(z, "xl/workbook.xml")
        var blaetter: [(String, String)] = []
        let quelltext = String(decoding: mappe, as: UTF8.self)
        try XMLLeser.lesen(mappe, anfang: { n, a in if n == "sheet" { blaetter.append((a["name"] ?? "", "")) } })
        let kennungen = quelltext.components(separatedBy: "r:id=\"").dropFirst().map { String($0.prefix { $0 != "\"" }) }
            .filter { ziele[$0]?.contains("sheet") == true }
        for (i, k) in kennungen.enumerated() where i < blaetter.count { blaetter[i].1 = ziele[k] ?? "" }

        var stellen: [Textstelle] = []
        for (i, (name, pfad)) in blaetter.enumerated() {
            guard let d = try z.inhalt(pfad.isEmpty ? "xl/worksheets/sheet\(i + 1).xml" : pfad) else { continue }
            let t = try blatt(d, texte, datumsstile)
            for s in Klartext.abschnitte(t).stellen {
                stellen.append(Textstelle(art: .blatt, nummer: i + 1, titel: name, text: s.text))
            }
        }
        return Auszug(stellen: stellen)
    }

    private static func blatt(_ d: Data, _ texte: [String], _ datumsstile: Set<Int>) throws -> String {
        var t = "", wert = "", art = "", stil = 0, imWert = false
        try XMLLeser.lesen(d, anfang: { n, a in
            switch n {
            case "c": art = a["t"] ?? "n"; stil = Int(a["s"] ?? "") ?? 0; wert = ""
            case "v", "t": imWert = true
            default: break
            }
        }, ende: { n in
            switch n {
            case "v", "t": imWert = false
            case "c":
                if art == "s" { wert = Int(wert).flatMap { $0 >= 0 && $0 < texte.count ? texte[$0] : nil } ?? "" }
                else if art == "n", datumsstile.contains(stil), let zahl = Double(wert) { wert = datum(zahl) }
                if !wert.isEmpty { t += wert + "\t" }
            case "row": if t.last != "\n" { t += "\n" }
            default: break
            }
        }, zeichen: { if imWert { wert += $0 } })
        return t
    }

    /// Excel speichert Tage als Zahl; gesucht wird aber nach „12.03.2024“.
    static func datum(_ zahl: Double) -> String {
        guard zahl >= 60, zahl < 2_958_466 else { return String(zahl) }
        var k = Calendar(identifier: .gregorian)
        k.timeZone = TimeZone(identifier: "UTC")!
        let tag = Date(timeIntervalSince1970: ((zahl.rounded(.down)) - 25_569) * 86_400)
        let c = k.dateComponents([.year, .month, .day], from: tag)
        return String(format: "%02d.%02d.%04d", c.day ?? 0, c.month ?? 0, c.year ?? 0)
    }

    private static func datumsformate(_ z: ZIP) throws -> Set<Int> {
        guard let d = try z.inhalt("xl/styles.xml") else { return [] }
        var datumsIds: Set<Int> = Set(14...17).union([22])
        var ergebnis = Set<Int>()
        var inXfs = false, i = 0
        try XMLLeser.lesen(d, anfang: { n, a in
            if n == "numFmt", let id = Int(a["numFmtId"] ?? ""), let code = a["formatCode"]?.lowercased() {
                let ohneText = code.replacingOccurrences(of: "\\x22[^\\x22]*\\x22|\\[[^\\]]*\\]", with: "", options: .regularExpression)
                if ohneText.contains("y") || (ohneText.contains("d") && ohneText.contains("m")) { datumsIds.insert(id) }
            } else if n == "cellXfs" { inXfs = true }
            else if n == "xf", inXfs {
                if let id = Int(a["numFmtId"] ?? ""), datumsIds.contains(id) { ergebnis.insert(i) }
                i += 1
            }
        }, ende: { if $0 == "cellXfs" { inXfs = false } })
        return ergebnis
    }
}

/// ODT, ODS, ODP.
enum OpenDocument {
    static func lesen(_ url: URL) throws -> Auszug {
        let z = try ZIP(url)
        if let m = try z.inhalt("META-INF/manifest.xml"), String(decoding: m, as: UTF8.self).contains("encryption-data") {
            throw Auszugsfehler.verschluesselt
        }
        guard let d = try z.inhalt("content.xml") else { throw Auszugsfehler.beschaedigt("Dokumenttext fehlt") }
        var stellen: [Textstelle] = []
        var t = "", tiefe = 0, blatt = 0, folie = 0, name = "", art = Textstelle.Art.abschnitt
        var absatz = 0
        func ablegen() {
            for s in Klartext.abschnitte(t).stellen {
                stellen.append(Textstelle(art: art, nummer: art == .blatt ? blatt : art == .folie ? folie : stellen.count + 1,
                                          titel: art == .blatt ? name : "", text: s.text))
            }
            t = ""
        }
        var tabellendokument = false
        try XMLLeser.lesen(d, anfang: { n, a in
            switch n {
            case "spreadsheet": tabellendokument = true
            case "table" where tabellendokument:
                if tiefe == 0 { t = ""; blatt += 1; name = a["name"] ?? ""; art = .blatt }
                tiefe += 1
            case "page": t = ""; folie += 1; art = .folie
            case "p", "h": absatz += 1
            case "tab": t += "\t"
            case "s": t += String(repeating: " ", count: min(20, Int(a["c"] ?? "") ?? 1))
            case "line-break": t += "\n"
            default: break
            }
        }, ende: { n in
            switch n {
            case "table" where tabellendokument: tiefe -= 1; if tiefe == 0 { ablegen() }
            case "page": ablegen()
            case "p", "h": absatz -= 1; t += tabellendokument ? " " : "\n"
            case "table-cell": t += "\t"
            case "table-row": t += "\n"
            default: break
            }
        }, zeichen: { if absatz > 0 { t += $0 } })
        ablegen()
        return Auszug(stellen: stellen)
    }
}
