import Foundation

/// Pages, Numbers, Keynote (ab 2013).
///
/// Apple dokumentiert das Format nicht. Der Text liegt in „.iwa“-Teilen:
/// Snappy-gepackte Protobuf-Nachrichten. Gelesen werden nur zwei bekannte
/// Nachrichtenarten: Fließtext und Zeichenketten in Tabellen.
enum IWork {
    static func lesen(_ url: URL) throws -> Auszug {
        var ordner: ObjCBool = false
        _ = FileManager.default.fileExists(atPath: url.path, isDirectory: &ordner)
        // Große Dokumente sind ein Ordner, darin steckt das Archiv.
        let archiv = try ZIP(ordner.boolValue ? url.appendingPathComponent("Index.zip") : url)
        let teile = archiv.reihenfolge.filter { $0.hasSuffix(".iwa") }
        guard !teile.isEmpty else {
            if archiv.eintraege["index.apxl"] != nil || archiv.eintraege["index.xml"] != nil {
                throw Auszugsfehler.nichtUnterstuetzt("iWork-Fassung vor 2013")
            }
            // Mit Kennwort geschützte Dokumente tragen einen Prüfer bei sich.
            if archiv.reihenfolge.contains(where: { $0.hasSuffix(".iwph") }) { throw Auszugsfehler.verschluesselt }
            throw Auszugsfehler.beschaedigt("Kein Dokumenttext gefunden")
        }
        if archiv.reihenfolge.contains(where: { $0.hasSuffix(".iwph") }) { throw Auszugsfehler.verschluesselt }
        var texte: [String] = []
        var kaputt = 0
        for name in teile {
            // Vorlagen und Formatlisten enthalten nur Platzhalter.
            if name.contains("MasterSlide") || name.contains("TemplateSlide") || name.contains("Stylesheet") { continue }
            do {
                guard let d = try archiv.inhalt(name) else { continue }
                texte += nachrichten(try auspacken([UInt8](d)))
            } catch { kaputt += 1 }
        }
        if kaputt == teile.count { throw Auszugsfehler.beschaedigt("Dokumentinhalt ist beschädigt") }
        var auszug = Klartext.abschnitte(texte.joined(separator: "\n"))
        if kaputt > 0 { auszug.hinweis = "\(kaputt) Teile des Dokuments waren nicht lesbar" }
        return auszug
    }

    /// Blöcke: Null-Byte, drei Bytes Länge, dann Snappy ohne Prüfsumme.
    static func auspacken(_ b: [UInt8]) throws -> [UInt8] {
        var ergebnis: [UInt8] = []
        var p = 0
        while p + 4 <= b.count {
            let laenge = Int(b[p + 1]) | Int(b[p + 2]) << 8 | Int(b[p + 3]) << 16
            guard b[p] == 0, p + 4 + laenge <= b.count else { throw Auszugsfehler.beschaedigt("") }
            ergebnis += try snappy(b[(p + 4)..<(p + 4 + laenge)])
            p += 4 + laenge
        }
        return ergebnis
    }

    static func snappy(_ s: ArraySlice<UInt8>) throws -> [UInt8] {
        let kaputt = Auszugsfehler.beschaedigt("")
        var p = s.startIndex
        guard let soll = varint(s, &p), soll < 1 << 28 else { throw kaputt }
        var aus: [UInt8] = []
        aus.reserveCapacity(soll)
        while p < s.endIndex {
            let kenn = Int(s[p])
            p += 1
            if kenn & 3 == 0 {
                var n = kenn >> 2
                if n >= 60 {
                    let bytes = n - 59
                    guard p + bytes <= s.endIndex else { throw kaputt }
                    n = (0..<bytes).reduce(0) { $0 | Int(s[p + $1]) << (8 * $1) }
                    p += bytes
                }
                n += 1
                guard p + n <= s.endIndex else { throw kaputt }
                aus += s[p..<(p + n)]
                p += n
            } else {
                var n = 0, zurueck = 0
                let breite = [0, 1, 2, 4][kenn & 3]
                guard p + breite <= s.endIndex else { throw kaputt }
                if kenn & 3 == 1 { n = (kenn >> 2 & 7) + 4; zurueck = (kenn >> 5) << 8 | Int(s[p]) }
                else { n = (kenn >> 2) + 1; zurueck = (0..<breite).reduce(0) { $0 | Int(s[p + $1]) << (8 * $1) } }
                p += breite
                guard zurueck > 0, zurueck <= aus.count else { throw kaputt }
                for _ in 0..<n { aus.append(aus[aus.count - zurueck]) }
            }
        }
        guard aus.count == soll else { throw kaputt }
        return aus
    }

    static func varint(_ s: ArraySlice<UInt8>, _ p: inout Int) -> Int? {
        var wert = 0, schub = 0
        while p < s.endIndex, schub < 63 {
            let b = Int(s[p])
            p += 1
            wert |= (b & 0x7F) << schub
            if b & 0x80 == 0 { return wert }
            schub += 7
        }
        return nil
    }

    /// Felder einer Protobuf-Nachricht: Nummer, Zahl oder Bytes.
    private static func felder(_ s: ArraySlice<UInt8>) -> [(nummer: Int, zahl: Int, bytes: ArraySlice<UInt8>)] {
        var ergebnis: [(Int, Int, ArraySlice<UInt8>)] = []
        var p = s.startIndex
        while p < s.endIndex, let kopf = varint(s, &p) {
            switch kopf & 7 {
            case 0:
                guard let z = varint(s, &p) else { return ergebnis }
                ergebnis.append((kopf >> 3, z, []))
            case 1: p += 8
            case 2:
                guard let n = varint(s, &p), n >= 0, n <= s.endIndex - p else { return ergebnis }
                ergebnis.append((kopf >> 3, 0, s[p..<(p + n)]))
                p += n
            case 5: p += 4
            default: return ergebnis
            }
        }
        return ergebnis
    }

    static func nachrichten(_ b: [UInt8]) -> [String] {
        var texte: [String] = []
        let s = b[...]
        var p = 0
        while p < b.count, let n = varint(s, &p), n > 0, p + n <= b.count {
            let info = felder(s[p..<(p + n)])
            p += n
            for m in info where m.nummer == 2 {
                let f = felder(m.bytes)
                let art = f.first { $0.nummer == 1 }?.zahl ?? 0
                let laenge = f.first { $0.nummer == 3 }?.zahl ?? 0
                guard laenge >= 0, p + laenge <= b.count else { return texte }
                let inhalt = s[p..<(p + laenge)]
                p += laenge
                if art == 2001 {                         // Fließtext
                    for t in felder(inhalt) where t.nummer == 3 { texte.append(sauber(t.bytes)) }
                } else if art == 6005 {                  // Zeichenketten einer Tabelle
                    for e in felder(inhalt) where e.nummer == 3 {
                        for t in felder(e.bytes) where t.nummer == 3 { texte.append(sauber(t.bytes)) }
                    }
                }
            }
        }
        return texte.filter { !$0.allSatisfy(\.isWhitespace) }
    }

    /// U+FFFC steht für eingebettete Objekte, U+2028/2029 für Umbrüche.
    private static func sauber(_ b: ArraySlice<UInt8>) -> String {
        String(String.UnicodeScalarView(String(decoding: b, as: UTF8.self).unicodeScalars.map {
            $0.value == 0xFFFC ? " " : ($0.value == 0x2028 || $0.value == 0x2029 || $0.value < 9) ? "\n" : $0
        }))
    }
}
