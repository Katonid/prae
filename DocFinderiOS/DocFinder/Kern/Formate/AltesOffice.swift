import Foundation

/// OLE-Behälter („Compound File“) — die Hülle von DOC, XLS und PPT.
struct OLE {
    private let b: [UInt8]
    private let sektor: Int
    private var fat: [UInt32] = []
    private var minifat: [UInt32] = []
    private var mini: [UInt8] = []
    private var stroeme: [String: (start: UInt32, laenge: Int)] = [:]
    private var grenze = 4096

    static func istOLE(_ d: Data) -> Bool { d.starts(with: [0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1]) }

    init(_ d: Data) throws {
        b = [UInt8](d)
        guard Self.istOLE(d), b.count >= 1536 else { throw Auszugsfehler.beschaedigt("Unbekannter Dateiaufbau") }
        let verschiebung = b.u16(30)
        guard verschiebung == 9 || verschiebung == 12 else { throw Auszugsfehler.beschaedigt("Unbekannter Dateiaufbau") }
        sektor = 1 << verschiebung
        grenze = Int(b.u32(56))
        // Verzeichnis der FAT-Sektoren: 109 im Kopf, weitere verkettet.
        var difat = (0..<109).map { b.u32(76 + $0 * 4) }
        var weiter = b.u32(68)
        var runden = 0
        while weiter < 0xFFFF_FFFA, runden < 10_000 {
            let p = (Int(weiter) + 1) * sektor
            guard p + sektor <= b.count else { break }
            let n = sektor / 4 - 1
            difat += (0..<n).map { b.u32(p + $0 * 4) }
            weiter = b.u32(p + n * 4)
            runden += 1
        }
        for s in difat where s < 0xFFFF_FFFA {
            let p = (Int(s) + 1) * sektor
            guard p + sektor <= b.count else { continue }
            fat += (0..<(sektor / 4)).map { b.u32(p + $0 * 4) }
        }
        let verzeichnis = kette(b.u32(48))
        minifat = { let m = kette(b.u32(60)); return (0..<(m.count / 4)).map { m.u32($0 * 4) } }()
        for i in stride(from: 0, to: verzeichnis.count - 127, by: 128) {
            let nl = Int(verzeichnis.u16(i + 64))
            let art = verzeichnis[i + 66]
            guard nl >= 2, nl <= 64, art == 2 || art == 5 else { continue }
            let name = String(decoding: (0..<(nl / 2 - 1)).map { UInt16(verzeichnis.u16(i + $0 * 2)) }, as: UTF16.self)
            let laenge = Int(verzeichnis.u32(i + 120))
            if art == 5 { mini = Array(kette(verzeichnis.u32(i + 116)).prefix(laenge)) }
            else if stroeme[name] == nil { stroeme[name] = (verzeichnis.u32(i + 116), laenge) }
        }
    }

    private func kette(_ start: UInt32) -> [UInt8] {
        var ergebnis: [UInt8] = []
        var s = start
        var runden = 0
        while s < 0xFFFF_FFFA, Int(s) < fat.count, runden <= fat.count {
            let p = (Int(s) + 1) * sektor
            guard p < b.count else { break }
            ergebnis += b[p..<min(p + sektor, b.count)]
            s = fat[Int(s)]
            runden += 1
        }
        return ergebnis
    }

    func strom(_ name: String) -> [UInt8]? {
        guard let s = stroeme[name] else { return nil }
        if s.laenge >= grenze { return Array(kette(s.start).prefix(s.laenge)) }
        var ergebnis: [UInt8] = []
        var m = s.start
        while m < 0xFFFF_FFFA, Int(m) < minifat.count, ergebnis.count < s.laenge {
            let p = Int(m) * 64
            guard p + 64 <= mini.count + 63, p < mini.count else { break }
            ergebnis += mini[p..<min(p + 64, mini.count)]
            m = minifat[Int(m)]
        }
        return Array(ergebnis.prefix(s.laenge))
    }
}

/// Lesen ohne Absturz: Außerhalb gibt es Nullen.
extension Array where Element == UInt8 {
    func u16(_ i: Int) -> Int { i >= 0 && i + 1 < count ? Int(self[i]) | Int(self[i + 1]) << 8 : 0 }
    func u32(_ i: Int) -> UInt32 { UInt32(u16(i)) | UInt32(u16(i + 2)) << 16 }
    func utf16(_ von: Int, _ zeichen: Int) -> String {
        let n = Swift.max(0, Swift.min(zeichen, (count - von) / 2))
        return String(decoding: (0..<n).map { UInt16(u16(von + $0 * 2)) }, as: UTF16.self)
    }
    func ansi(_ von: Int, _ laenge: Int) -> String {
        guard von >= 0, von < count, laenge > 0 else { return "" }
        return Klartext.windows1252(Data(self[von..<Swift.min(count, von + laenge)]))
    }
}

/// Word/Excel/PowerPoint 97–2003.
enum AltesOffice {
    static func lesen(_ url: URL) throws -> Auszug {
        let d = try Klartext.daten(url)
        guard OLE.istOLE(d) else {
            // Häufig: umbenannte RTF- oder HTML-Dateien.
            if d.starts(with: Array("{\\rtf".utf8)) { return Klartext.abschnitte(RTF.text([UInt8](d))) }
            if d.starts(with: [0x50, 0x4B]) {
                if let a = try? OfficeXML.docx(url) { return a }
                if let a = try? OfficeXML.xlsx(url) { return a }
                return try OfficeXML.pptx(url)
            }
            throw Auszugsfehler.nichtUnterstuetzt("Sehr altes oder unbekanntes Office-Format")
        }
        let ole = try OLE(d)
        if ole.strom("EncryptedPackage") != nil { throw Auszugsfehler.verschluesselt }
        if let s = ole.strom("WordDocument") { return try word(s, ole) }
        if let s = ole.strom("Workbook") ?? ole.strom("Book") { return try excel(s) }
        if let s = ole.strom("PowerPoint Document") { return try powerpoint(s, ole) }
        throw Auszugsfehler.nichtUnterstuetzt("Unbekanntes Office-Format")
    }

    // MARK: Word — Text liegt in Stücken, die Stücktabelle nennt die Orte.

    private static func word(_ w: [UInt8], _ ole: OLE) throws -> Auszug {
        guard w.u16(0) == 0xA5EC, w.u16(2) >= 0x00C1 else {
            throw Auszugsfehler.nichtUnterstuetzt("Word-Fassung vor 97")
        }
        let schalter = w.u16(0x0A)
        if schalter & 0x0100 != 0 { throw Auszugsfehler.verschluesselt }
        guard let tabelle = ole.strom(schalter & 0x0200 != 0 ? "1Table" : "0Table") else {
            throw Auszugsfehler.beschaedigt("Texttabelle fehlt")
        }
        var p = Int(w.u32(0x01A2))
        let ende = min(tabelle.count, p + Int(w.u32(0x01A6)))
        while p < ende, tabelle[p] == 1 { p += 3 + tabelle.u16(p + 1) }
        guard p < ende, tabelle[p] == 2 else { throw Auszugsfehler.beschaedigt("Texttabelle beschädigt") }
        let laenge = Int(tabelle.u32(p + 1))
        p += 5
        let n = max(0, (laenge - 4) / 12)
        guard p + laenge <= tabelle.count else { throw Auszugsfehler.beschaedigt("Texttabelle beschädigt") }
        var roh = ""
        for i in 0..<n {
            let zeichen = Int(tabelle.u32(p + (i + 1) * 4)) - Int(tabelle.u32(p + i * 4))
            guard zeichen > 0 else { continue }
            let fc = tabelle.u32(p + (n + 1) * 4 + i * 8 + 2)
            let stelle = Int(fc & 0x3FFF_FFFF)
            roh += fc & 0x4000_0000 != 0 ? w.ansi(stelle / 2, zeichen) : w.utf16(stelle, zeichen)
        }
        return Klartext.abschnitte(bereinigt(roh))
    }

    /// Steuerzeichen übersetzen; Feldbefehle (HYPERLINK …) auslassen.
    private static func bereinigt(_ s: String) -> String {
        var t = String.UnicodeScalarView()
        var befehl = 0
        for z in s.unicodeScalars {
            switch z.value {
            case 0x13: befehl += 1
            case 0x14, 0x15: if befehl > 0 { befehl -= 1 }
            case _ where befehl > 0: break
            case 0x07: t.append("\t")
            case 0x0B, 0x0C, 0x0D: t.append("\n")
            case 0x1E: t.append("-")
            case 0x1F: t.append("\u{AD}")
            case 0x09, 0x0A: t.append(z)
            case 0..<0x20: break
            default: t.append(z)
            }
        }
        return String(t)
    }

    // MARK: PowerPoint — verschachtelte Sätze.

    private static func powerpoint(_ b: [UInt8], _ ole: OLE) throws -> Auszug {
        if let nutzer = ole.strom("Current User"), nutzer.u32(12) == 0xF3D1_C4DF { throw Auszugsfehler.verschluesselt }

        /// Ruft für jeden Satz eines Bereichs auf; `true` = hineingehen.
        func gehen(_ von: Int, _ bis: Int, _ tiefe: Int = 0, _ satz: (_ art: Int, _ auspraegung: Int, _ innen: Range<Int>) -> Bool) {
            var p = von
            while p + 8 <= bis, tiefe < 24 {
                let kopf = b.u16(p), innen = p + 8
                let ende = min(bis, innen + Int(b.u32(p + 4)))
                if satz(b.u16(p + 2), kopf >> 4, innen..<ende), kopf & 0xF == 0xF { gehen(innen, ende, tiefe + 1, satz) }
                p = ende
            }
        }
        func text(_ art: Int, _ r: Range<Int>) -> String? {
            guard art == 4000 || art == 4008 else { return nil }
            return (art == 4000 ? b.utf16(r.lowerBound, r.count / 2) : b.ansi(r.lowerBound, r.count))
                .replacingOccurrences(of: "\r", with: "\n").replacingOccurrences(of: "\u{0B}", with: "\n")
        }

        // PowerPoint hängt Änderungen hinten an; das Verzeichnis (6002) sagt,
        // welche Fassung einer Folie gilt. Spätere Einträge gewinnen.
        var orte: [Int: Int] = [:]
        var dokument: Range<Int>?
        gehen(0, b.count) { art, _, r in
            if art == 1000 { dokument = r }
            if art == 6002 {
                var p = r.lowerBound
                while p + 4 <= r.upperBound {
                    let kopf = b.u32(p), erste = Int(kopf & 0xF_FFFF), anzahl = Int(kopf >> 20)
                    for i in 0..<anzahl where p + 8 + i * 4 <= r.upperBound { orte[erste + i] = Int(b.u32(p + 4 + i * 4)) }
                    p += 4 + anzahl * 4
                }
            }
            return false
        }
        guard let dokument else { throw Auszugsfehler.beschaedigt("Präsentation beschädigt") }

        // 4080 = Folienliste: Ausprägung 0 sind Folien, 2 sind Notizen.
        var listen: [Int: [(ort: Int, text: String)]] = [:]
        gehen(dokument.lowerBound, dokument.upperBound) { art, auspraegung, r in
            guard art == 4080, auspraegung == 0 || auspraegung == 2 else { return true }
            gehen(r.lowerBound, r.upperBound) { art, _, r in
                if art == 1011 { listen[auspraegung, default: []].append((orte[Int(b.u32(r.lowerBound))] ?? -1, "")) }
                else if let t = text(art, r), let i = listen[auspraegung]?.indices.last { listen[auspraegung]![i].text += t + "\n" }
                return true
            }
            return false
        }
        func voll(_ e: (ort: Int, text: String)) -> String {
            var t = e.text
            if e.ort >= 0, e.ort + 8 <= b.count {
                let ende = min(b.count, e.ort + 8 + Int(b.u32(e.ort + 4)))
                gehen(e.ort, ende) { art, _, r in
                    if let s = text(art, r) { t += s + "\n" }
                    return true
                }
            }
            return t
        }
        var stellen = (listen[0] ?? []).enumerated().map { Textstelle(art: .folie, nummer: $0.offset + 1, text: voll($0.element)) }
        stellen += Klartext.abschnitte((listen[2] ?? []).map(voll).joined(separator: "\n"), titel: "Notizen").stellen
        return Auszug(stellen: stellen)
    }

    // MARK: Excel (BIFF8)

    private static func excel(_ b: [UInt8]) throws -> Auszug {
        var texte: [String] = []
        var blaetter: [(stelle: Int, name: String)] = []
        var inhalt: [Int: String] = [:]
        var jetzt = -1, zeile = -1, tiefe = 0
        func zelle(_ r: Int, _ t: String) {
            guard jetzt >= 0, !t.isEmpty else { return }
            if r != zeile { inhalt[jetzt, default: ""] += "\n"; zeile = r }
            inhalt[jetzt, default: ""] += t + "\t"
        }
        func rk(_ v: UInt32) -> String {
            var z = v & 2 != 0 ? Double(Int32(bitPattern: v) >> 2) : Double(bitPattern: UInt64(v & 0xFFFF_FFFC) << 32)
            if v & 1 != 0 { z /= 100 }
            return zahl(z)
        }
        var p = 0
        while p + 4 <= b.count {
            let art = b.u16(p), laenge = b.u16(p + 2), d = p + 4
            guard d + laenge <= b.count else { break }
            switch art {
            case 0x809:
                if tiefe == 0 {
                    if b.u16(d) != 0x0600 { throw Auszugsfehler.nichtUnterstuetzt("Excel-Fassung vor 97") }
                    jetzt = blaetter.firstIndex { $0.stelle == p } ?? -1
                    zeile = -1
                }
                tiefe += 1
            case 0x0A: tiefe = max(0, tiefe - 1)
            case 0x2F: throw Auszugsfehler.verschluesselt
            case 0x85:
                let n = Int(b[d + 6])
                blaetter.append((Int(b.u32(d)), b[d + 7] & 1 == 0 ? b.ansi(d + 8, n) : b.utf16(d + 8, n)))
            case 0xFC:
                var stuecke = [d..<(d + laenge)]
                var q = d + laenge
                while b.u16(q) == 0x3C, q + 4 <= b.count {
                    stuecke.append((q + 4)..<min(b.count, q + 4 + b.u16(q + 2)))
                    q += 4 + b.u16(q + 2)
                }
                texte = zeichenketten(b, stuecke)
                p = q
                continue
            case 0xFD:
                let i = Int(b.u32(d + 6))
                if i < texte.count { zelle(b.u16(d), texte[i]) }
            case 0x204:
                let n = b.u16(d + 6)
                zelle(b.u16(d), b[min(d + 8, b.count - 1)] & 1 == 0 ? b.ansi(d + 9, n) : b.utf16(d + 9, n))
            case 0x207:
                let n = b.u16(d)
                zelle(zeile, b[min(d + 2, b.count - 1)] & 1 == 0 ? b.ansi(d + 3, n) : b.utf16(d + 3, n))
            case 0x203: zelle(b.u16(d), zahl(b.komma(d + 6)))
            case 0x06: if b.u16(d + 12) != 0xFFFF { zelle(b.u16(d), zahl(b.komma(d + 6))) }
            case 0x27E: zelle(b.u16(d), rk(b.u32(d + 6)))
            case 0xBD:
                for i in 0..<max(0, (laenge - 6) / 6) { zelle(b.u16(d), rk(b.u32(d + 6 + i * 6))) }
            default: break
            }
            p = d + laenge
        }
        var stellen: [Textstelle] = []
        for (i, blatt) in blaetter.enumerated() {
            for s in Klartext.abschnitte(inhalt[i] ?? "").stellen {
                stellen.append(Textstelle(art: .blatt, nummer: i + 1, titel: blatt.name, text: s.text))
            }
        }
        return Auszug(stellen: stellen)
    }

    private static func zahl(_ z: Double) -> String {
        z == z.rounded() && abs(z) < 1e15 ? String(Int64(z)) : String(z)
    }

    /// Gemeinsame Zeichenketten. Fällt eine über das Ende eines Satzes, beginnt
    /// der nächste mit einem neuen Kennbyte (ein oder zwei Bytes je Zeichen).
    private static func zeichenketten(_ b: [UInt8], _ stuecke: [Range<Int>]) -> [String] {
        var k = 0, p = stuecke[0].lowerBound + 8
        let anzahl = Int(b.u32(stuecke[0].lowerBound + 4))
        var ergebnis: [String] = []
        func weiter() -> Bool {
            while p >= stuecke[k].upperBound {
                let ueber = p - stuecke[k].upperBound
                guard k + 1 < stuecke.count else { return false }
                k += 1
                p = stuecke[k].lowerBound + ueber
            }
            return true
        }
        while ergebnis.count < anzahl, weiter() {
            var n = b.u16(p)
            guard p + 2 < b.count else { break }
            let kenn = b[p + 2]
            p += 3
            var breit = kenn & 1 != 0, anhang = 0
            if kenn & 8 != 0 { anhang += b.u16(p) * 4; p += 2 }
            if kenn & 4 != 0 { anhang += Int(b.u32(p)); p += 4 }
            var t = ""
            while n > 0 {
                let platz = (stuecke[k].upperBound - p) / (breit ? 2 : 1)
                let hier = min(n, max(0, platz))
                t += breit ? b.utf16(p, hier) : b.ansi(p, hier)
                p += hier * (breit ? 2 : 1)
                n -= hier
                if n > 0 {
                    guard k + 1 < stuecke.count else { break }
                    k += 1
                    p = stuecke[k].lowerBound
                    breit = p < b.count && b[p] & 1 != 0
                    p += 1
                }
            }
            p += anhang
            ergebnis.append(t)
        }
        return ergebnis
    }
}

private extension Array where Element == UInt8 {
    func komma(_ i: Int) -> Double { Double(bitPattern: UInt64(u32(i)) | UInt64(u32(i + 4)) << 32) }
}
