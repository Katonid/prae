import Foundation

/// E-Books: EPUB, Kindle (MOBI, AZW, AZW3, PRC) und FB2.
///
/// Kopiergeschützte Bücher werden NICHT gelesen, nur als solche genannt.
enum EBuch {
    /// Ein Kapitel nach dem anderen; lange Kapitel werden geteilt.
    private struct Sammler {
        var stellen: [Textstelle] = []
        var kapiteltext = false

        mutating func dazu(_ text: String, titel: String) {
            guard !text.allSatisfy(\.isWhitespace) else { return }
            kapiteltext = true
            anhaengen(text, titel)
        }
        mutating func angaben(_ titel: String, _ autoren: [String]) {
            let zeilen = [titel] + autoren
            anhaengen(zeilen.filter { !$0.isEmpty }.joined(separator: "\n"), "Buchangaben")
        }
        private mutating func anhaengen(_ text: String, _ titel: String) {
            for s in Klartext.abschnitte(text).stellen {
                stellen.append(Textstelle(art: .abschnitt, nummer: stellen.count + 1, titel: titel, text: s.text))
            }
        }
        func auszug(_ hinweis: String? = nil) -> Auszug {
            Auszug(stellen: stellen, hinweis: kapiteltext ? hinweis : "Das Buch enthält keinen lesbaren Text (nur Bilder)")
        }
    }

    // MARK: EPUB

    /// EPUB ist ein ZIP-Archiv; Apple Bücher legt es auch entpackt als Ordner ab.
    private enum Behaelter {
        case archiv(ZIP), ordner(URL)

        init(_ url: URL) throws {
            var istOrdner: ObjCBool = false
            _ = FileManager.default.fileExists(atPath: url.path, isDirectory: &istOrdner)
            self = istOrdner.boolValue ? .ordner(url) : .archiv(try ZIP(url))
        }
        func inhalt(_ pfad: String) throws -> Data? {
            switch self {
            case .archiv(let z): return try z.inhalt(pfad)
            case .ordner(let wurzel):
                // Verweise dürfen nicht aus dem Buch hinausführen.
                let ziel = wurzel.appendingPathComponent(pfad).resolvingSymlinksInPath()
                guard ziel.path.hasPrefix(wurzel.resolvingSymlinksInPath().path + "/"),
                      FileManager.default.fileExists(atPath: ziel.path) else { return nil }
                return try Klartext.daten(ziel)
            }
        }
    }

    /// „../Text/a%20b.xhtml#x“, bezogen auf den Ordner der verweisenden Datei.
    private static func pfad(_ verweis: String, neben datei: String) -> String {
        let roh = String(verweis.prefix { $0 != "#" })
        var teile = roh.hasPrefix("/") ? [] : datei.split(separator: "/").dropLast().map(String.init)
        for t in (roh.removingPercentEncoding ?? roh).split(separator: "/") {
            if t == ".." { _ = teile.popLast() } else if t != "." { teile.append(String(t)) }
        }
        return teile.joined(separator: "/")
    }

    static func epub(_ url: URL) throws -> Auszug {
        let b = try Behaelter(url)
        guard let huelle = try b.inhalt("META-INF/container.xml") else { throw Auszugsfehler.beschaedigt("Kein vollständiges E-Book") }
        var paket = ""
        try XMLLeser.lesen(huelle, anfang: { n, a in if n == "rootfile", paket.isEmpty { paket = a["full-path"] ?? "" } })
        guard let opf = try b.inhalt(paket) else { throw Auszugsfehler.beschaedigt("Das Inhaltsverzeichnis des E-Books fehlt") }

        var dateien: [String: String] = [:], folge: [String] = []
        var titel = "", autoren: [String] = [], feld = "", text = ""
        var ncx = "", nav = ""
        try XMLLeser.lesen(opf, anfang: { n, a in
            switch n {
            case "item":
                guard let id = a["id"], let href = a["href"] else { return }
                dateien[id] = pfad(href, neben: paket)
                if a["media-type"] == "application/x-dtbncx+xml" { ncx = pfad(href, neben: paket) }
                if a["properties"]?.split(separator: " ").contains("nav") == true { nav = pfad(href, neben: paket) }
            case "itemref": if let id = a["idref"] { folge.append(id) }
            case "title", "creator": feld = n; text = ""
            default: break
            }
        }, ende: { n in
            guard n == feld else { return }
            let wert = einzeilig(text)
            if n == "title" { if titel.isEmpty { titel = wert } } else { autoren.append(wert) }
            feld = ""
        }, zeichen: { if !feld.isEmpty { text += $0 } })

        let kapitel = folge.compactMap { dateien[$0] }
        // Nur verschleierte Schriften sind harmlos; ist ein Kapitel
        // verschlüsselt, hat das Buch einen Kopierschutz.
        if let d = try b.inhalt("META-INF/encryption.xml") {
            var gesperrt = Set<String>()
            try XMLLeser.lesen(d, anfang: { n, a in if n == "CipherReference", let u = a["URI"] { gesperrt.insert(pfad(u, neben: "")) } })
            if !gesperrt.isDisjoint(with: kapitel) { throw Auszugsfehler.kopierschutz }
        }

        // Ein kaputtes Inhaltsverzeichnis kostet nur die Kapitelnamen.
        var namen = (try? ncxNamen(b, ncx)) ?? [:]
        if namen.isEmpty { namen = (try? navNamen(b, nav)) ?? [:] }

        var s = Sammler()
        s.angaben(titel, autoren)
        var name = "", fehlend = 0
        for datei in kapitel {
            guard let d = try b.inhalt(datei) else { fehlend += 1; continue }
            let quelle = Klartext.dekodieren(d, html: true)
            name = namen[datei] ?? ueberschrift(quelle) ?? name
            s.dazu(rumpf(quelle), titel: name)
        }
        if fehlend > 0, !s.kapiteltext { throw Auszugsfehler.beschaedigt("Die Kapitel des E-Books fehlen") }
        return s.auszug(fehlend > 0 ? "Unvollständig: \(fehlend) Kapitel fehlen im E-Book" : nil)
    }

    /// EPUB 2: Datei → Kapitelname.
    private static func ncxNamen(_ b: Behaelter, _ datei: String) throws -> [String: String] {
        guard !datei.isEmpty, let d = try b.inhalt(datei) else { return [:] }
        var namen: [String: String] = [:], name = "", imText = false, imPunkt = false
        try XMLLeser.lesen(d, anfang: { n, a in
            switch n {
            case "navPoint": imPunkt = true; name = ""
            case "text" where imPunkt: imText = true; name = ""
            case "content" where imPunkt:
                let ziel = pfad(a["src"] ?? "", neben: datei)
                if namen[ziel] == nil, !einzeilig(name).isEmpty { namen[ziel] = einzeilig(name) }
            default: break
            }
        }, ende: { if $0 == "text" { imText = false } }, zeichen: { if imText { name += $0 } })
        return namen
    }

    /// EPUB 3: Verweise der Navigationsdatei.
    private static func navNamen(_ b: Behaelter, _ datei: String) throws -> [String: String] {
        guard !datei.isEmpty, let d = try b.inhalt(datei) else { return [:] }
        var namen: [String: String] = [:], ziel: String?, name = ""
        try XMLLeser.lesen(d, anfang: { n, a in
            if n == "a", let h = a["href"] { ziel = pfad(h, neben: datei); name = "" }
        }, ende: { n in
            guard n == "a", let z = ziel else { return }
            if namen[z] == nil, !einzeilig(name).isEmpty { namen[z] = einzeilig(name) }
            ziel = nil
        }, zeichen: { if ziel != nil { name += $0 } })
        return namen
    }

    private static func einzeilig(_ s: String) -> String {
        String(s.split(whereSeparator: \.isWhitespace).joined(separator: " ").prefix(120))
    }

    /// Text ohne Dateikopf — dessen Titel stünde sonst in jedem Kapitel.
    private static func rumpf(_ html: String) -> String {
        Auszeichnung.text(html.replacingOccurrences(of: "(?is)<head(\\s[^>]*)?>.*?</head\\s*>", with: "", options: .regularExpression))
    }

    private static func ueberschrift(_ html: String) -> String? {
        guard let r = html.range(of: "(?is)<h[1-3](\\s[^>]*)?>.*?</h[1-3]\\s*>", options: .regularExpression) else { return nil }
        let t = einzeilig(Auszeichnung.text(String(html[r])))
        return t.isEmpty ? nil : t
    }

    /// Alte Kindle-Bücher kennen oft keine Überschriften, nur Fettdruck.
    private static func fetterAnfang(_ html: String) -> String? {
        let koerper = html.replacingOccurrences(of: "(?is)<head(\\s[^>]*)?>.*?</head\\s*>", with: "", options: .regularExpression)
        guard let r = koerper.range(of: "(?is)^\\s*(<[^>]*>\\s*)*<b>[^<]{1,120}</b>", options: .regularExpression) else { return nil }
        let t = einzeilig(Auszeichnung.text(String(koerper[r])))
        return t.isEmpty ? nil : t
    }

    // MARK: Kindle

    static func kindle(_ url: URL) throws -> Auszug {
        let b = Bytes(try Klartext.daten(url))
        let art = String(decoding: b.stueck(60, 8), as: UTF8.self)
        // Gekaufte neuere Kindle-Bücher beginnen so.
        if b.stueck(1, 6) == Array("DRMION".utf8) { throw Auszugsfehler.kopierschutz }
        guard art == "BOOKMOBI" || art == "TEXtREAd" else { throw Auszugsfehler.nichtUnterstuetzt("Unbekannte Kindle-Fassung") }
        let anzahl = b.zahl(76, 2)
        func satz(_ i: Int) -> Range<Int>? {
            guard i >= 0, i < anzahl else { return nil }
            let von = b.zahl(78 + i * 8, 4), bis = i + 1 < anzahl ? b.zahl(86 + i * 8, 4) : b.anzahl
            return von < bis && bis <= b.anzahl ? von..<bis : nil
        }
        guard let kopf = satz(0), kopf.count >= 16 else { throw Auszugsfehler.beschaedigt("Unvollständiges E-Book") }
        let k = kopf.lowerBound
        if b.zahl(k + 12, 2) != 0 { throw Auszugsfehler.kopierschutz }
        let packung = b.zahl(k, 2), textsaetze = b.zahl(k + 8, 2)
        guard packung == 1 || packung == 2 else {
            throw Auszugsfehler.nichtUnterstuetzt("Dieses Packverfahren von Kindle-Büchern wird nicht gelesen")
        }
        let hatKopf = kopf.count >= 40 && b.stueck(k + 16, 4) == Array("MOBI".utf8)
        let kopflaenge = hatKopf ? b.zahl(k + 20, 4) : 0
        let utf8 = hatKopf && b.zahl(k + 28, 4) == 65_001
        let fassung = hatKopf ? b.zahl(k + 36, 4) : 0
        let anhang = kopflaenge >= 228 && kopf.count >= 244 ? b.zahl(k + 242, 2) : 0

        var roh: [UInt8] = []
        var fehlend = 0
        for i in 1..<max(2, textsaetze + 1) {
            guard let r = satz(i) else { fehlend += 1; continue }
            let d = ohneAnhang(b.stueck(r.lowerBound, r.count), anhang)
            roh += packung == 2 ? entpackt(d) : Array(d)
        }
        guard !roh.isEmpty else { throw Auszugsfehler.beschaedigt("Unvollständiges E-Book") }
        // Ab Fassung 8 hängen Formatvorlagen hinter dem Text.
        if fassung == 8, let f = satz(b.zahl(k + 192, 4)), b.stueck(f.lowerBound, 4) == Array("FDST".utf8), b.zahl(f.lowerBound + 8, 4) > 0 {
            roh = Array(roh.prefix(b.zahl(f.lowerBound + 16, 4)))
        }

        var titel = "", autoren: [String] = []
        func wort(_ d: [UInt8]) -> String { utf8 ? String(decoding: d, as: UTF8.self) : Klartext.windows1252(Data(d)) }
        if hatKopf {
            titel = wort(b.stueck(k + b.zahl(k + 84, 4), min(1000, b.zahl(k + 88, 4))))
            var p = k + 16 + kopflaenge
            if b.zahl(k + 128, 4) & 0x40 != 0, b.stueck(p, 4) == Array("EXTH".utf8) {
                let eintraege = min(1000, b.zahl(p + 8, 4))
                p += 12
                for _ in 0..<eintraege {
                    let l = b.zahl(p + 4, 4)
                    guard l >= 8, p + l <= kopf.upperBound else { break }
                    if b.zahl(p, 4) == 100 { autoren.append(einzeilig(wort(b.stueck(p + 8, l - 8)))) }
                    if b.zahl(p, 4) == 503 { titel = wort(b.stueck(p + 8, l - 8)) }
                    p += l
                }
            }
        }

        var s = Sammler()
        s.angaben(einzeilig(titel), autoren)
        var name = ""
        for teil in geteilt(roh) {
            let quelle = wort(Array(teil))
            name = ueberschrift(quelle) ?? fetterAnfang(quelle) ?? name
            s.dazu(rumpf(quelle), titel: name)
        }
        return s.auszug(fehlend > 0 ? "Unvollständig: Teile des E-Books fehlen" : nil)
    }

    /// Lesen mit Grenzprüfung: Außerhalb steht nichts bzw. null.
    private struct Bytes {
        let d: Data
        init(_ d: Data) { self.d = d }
        var anzahl: Int { d.count }
        func stueck(_ von: Int, _ laenge: Int) -> [UInt8] {
            guard von >= 0, von < d.count, laenge > 0 else { return [] }
            return Array(d[(d.startIndex + von)..<(d.startIndex + min(d.count, von + laenge))])
        }
        func zahl(_ von: Int, _ laenge: Int) -> Int {
            let s = stueck(von, laenge)
            return s.count == laenge ? s.reduce(0) { $0 << 8 | Int($1) } : 0
        }
    }

    /// Hinter jedem Textsatz können Zusatzangaben stehen; `schalter` sagt, welche.
    private static func ohneAnhang(_ d: [UInt8], _ schalter: Int) -> ArraySlice<UInt8> {
        var ende = d.count
        for bit in 1..<16 where schalter >> bit & 1 == 1 {
            var laenge = 0, stelle = 0, p = ende
            while p > 0, stelle < 28 {
                p -= 1
                laenge |= Int(d[p] & 0x7F) << stelle
                stelle += 7
                if d[p] & 0x80 != 0 { break }
            }
            ende = max(0, ende - laenge)
        }
        if schalter & 1 == 1, ende > 0 { ende = max(0, ende - Int(d[ende - 1] & 3) - 1) }
        return d[..<ende]
    }

    /// PalmDOC-Packung: Zeichen, Wiederholungen, „Leerzeichen + Zeichen“.
    static func entpackt(_ d: ArraySlice<UInt8>) -> [UInt8] {
        var aus: [UInt8] = []
        aus.reserveCapacity(4096)
        var i = d.startIndex
        while i < d.endIndex {
            let c = d[i]
            i += 1
            switch c {
            case 1...8:
                let bis = min(d.endIndex, i + Int(c))
                aus += d[i..<bis]
                i = bis
            case 0, 9...0x7F: aus.append(c)
            case 0xC0...: aus.append(0x20); aus.append(c ^ 0x80)
            default:
                guard i < d.endIndex else { return aus }
                let paar = Int(c) << 8 | Int(d[i])
                i += 1
                let zurueck = paar >> 3 & 0x7FF
                guard zurueck > 0, zurueck <= aus.count else { continue }
                for _ in 0..<((paar & 7) + 3) { aus.append(aus[aus.count - zurueck]) }
            }
        }
        return aus
    }

    /// Trennt an Seitenumbrüchen (alte Fassung) und Dateianfängen (neue).
    private static func geteilt(_ d: [UInt8]) -> [ArraySlice<UInt8>] {
        let marken = [Array("<mbp:pagebreak".utf8), Array("<html".utf8)]
        var teile: [ArraySlice<UInt8>] = [], von = 0
        for i in d.indices where d[i] == UInt8(ascii: "<") && i > von {
            if marken.contains(where: { d[i...].starts(with: $0) }) { teile.append(d[von..<i]); von = i }
        }
        teile.append(d[von...])
        return teile
    }

    // MARK: FB2

    static func fb2(_ url: URL) throws -> Auszug {
        var s = Sammler()
        var weg: [String] = []
        var titel = "", vorname: [String] = [], autoren: [String] = [], kapitel = "", ueber = "", text = "", feld = ""
        var fertigeAngaben = false
        func ablegen() { s.dazu(text, titel: kapitel); text = "" }
        try XMLLeser.lesen(try Klartext.daten(url), anfang: { n, _ in
            weg.append(n)
            if n == "section" { ablegen() }
            if n == "title", weg.contains("body") { ablegen(); ueber = "" }
            if n == "body", !fertigeAngaben { fertigeAngaben = true; s.angaben(titel, autoren) }
            feld = ""
        }, ende: { n in
            let kopf = weg.contains("title-info")
            if kopf, n == "book-title" { titel = einzeilig(feld) }
            if kopf, weg.contains("author") {
                if ["first-name", "middle-name", "last-name"].contains(n) { vorname.append(einzeilig(feld)) }
                if n == "author" { autoren.append(vorname.joined(separator: " ")); vorname = [] }
            }
            if ["p", "v", "subtitle", "td", "th", "text-author"].contains(n) { text += "\n"; ueber += " " }
            if n == "title", weg.contains("body") { kapitel = einzeilig(ueber) }
            if n == "section" { ablegen() }
            _ = weg.popLast()
        }, zeichen: { z in
            if weg.contains("title-info") { feld += z }
            guard weg.contains("body") else { return }
            text += z
            if weg.contains("title") { ueber += z }
        })
        ablegen()
        guard fertigeAngaben else { throw Auszugsfehler.beschaedigt("Kein vollständiges E-Book") }
        return s.auszug()
    }
}
