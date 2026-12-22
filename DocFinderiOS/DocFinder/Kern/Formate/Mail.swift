import Foundation

/// E-Mail-Dateien (EML): Betreff, Absender, Empfänger, Text und die Namen
/// der Anhänge.
enum Mail {
    static func lesen(_ url: URL) throws -> Auszug {
        let d = [UInt8](try Klartext.daten(url))
        let (kopf, rumpf) = teilen(d[...])
        guard !kopf.isEmpty else { throw Auszugsfehler.beschaedigt("Keine E-Mail") }
        var t = ""
        for (feld, titel) in [("subject", "Betreff"), ("from", "Von"), ("to", "An"), ("cc", "Kopie"), ("date", "Datum")] {
            if let w = kopf[feld] { t += "\(titel): \(kopfwort(w))\n" }
        }
        t += "\n" + teil(kopf, rumpf, tiefe: 0)
        return Klartext.abschnitte(t)
    }

    private static func teilen(_ d: ArraySlice<UInt8>) -> ([String: String], ArraySlice<UInt8>) {
        var p = d.startIndex, kopf: [String: String] = [:], letztes = ""
        while p < d.endIndex {
            let ende = d[p...].firstIndex(of: 10) ?? d.endIndex
            var zeile = d[p..<ende]
            p = min(ende + 1, d.endIndex)
            if zeile.last == 13 { zeile = zeile.dropLast() }
            if zeile.isEmpty { return (kopf, d[p...]) }
            let s = Klartext.dekodieren(Data(zeile))
            if let c = s.first, c == " " || c == "\t" { kopf[letztes]? += " " + s.trimmingCharacters(in: .whitespaces) }
            else if let doppel = s.firstIndex(of: ":") {
                letztes = s[..<doppel].lowercased()
                if kopf[letztes] == nil { kopf[letztes] = s[s.index(after: doppel)...].trimmingCharacters(in: .whitespaces) }
                else { letztes = "" }
            }
        }
        return (kopf, d[d.endIndex...])
    }

    private static func angabe(_ feld: String, _ name: String) -> String? {
        for teil in feld.split(separator: ";").dropFirst() {
            let s = teil.trimmingCharacters(in: .whitespaces)
            if s.lowercased().hasPrefix(name + "=") {
                return s.dropFirst(name.count + 1).trimmingCharacters(in: CharacterSet(charactersIn: "\""))
            }
        }
        return nil
    }

    private static func teil(_ kopf: [String: String], _ rumpf: ArraySlice<UInt8>, tiefe: Int) -> String {
        guard tiefe < 10 else { return "" }
        let artfeld = kopf["content-type"] ?? "text/plain"
        let art = artfeld.prefix { $0 != ";" }.trimmingCharacters(in: .whitespaces).lowercased()
        let anlage = kopf["content-disposition"] ?? ""
        if let name = angabe(anlage, "filename") ?? angabe(artfeld, "name"), !art.hasPrefix("multipart") {
            return "Anhang: \(kopfwort(name))\n"
        }
        if art.hasPrefix("multipart/"), let grenze = angabe(artfeld, "boundary") {
            let teile = zerlegen(rumpf, Array("--\(grenze)".utf8)).map(teilen)
            func istArt(_ k: [String: String], _ was: String) -> Bool { (k["content-type"] ?? "text/plain").lowercased().hasPrefix(was) }
            // „alternative“ enthält denselben Text zweimal: Klartext genügt.
            if art == "multipart/alternative", let klar = teile.first(where: { istArt($0.0, "text/plain") }) {
                let t = teil(klar.0, klar.1, tiefe: tiefe + 1)
                if !t.allSatisfy(\.isWhitespace) { return t }
            }
            return teile.map { teil($0.0, $0.1, tiefe: tiefe + 1) }.joined(separator: "\n")
        }
        if art == "message/rfc822" { let (k, r) = teilen(rumpf); return "\(kopfwort(k["subject"] ?? ""))\n" + teil(k, r, tiefe: tiefe + 1) }
        guard art.hasPrefix("text/") else { return "" }
        var daten: Data
        switch (kopf["content-transfer-encoding"] ?? "").lowercased() {
        case "base64": daten = Data(base64Encoded: Data(rumpf), options: .ignoreUnknownCharacters) ?? Data()
        case "quoted-printable": daten = Data(druckbar(rumpf))
        default: daten = Data(rumpf)
        }
        let kodierung = angabe(artfeld, "charset").flatMap(Klartext.kodierung)
        let t = kodierung.flatMap { String(data: daten, encoding: $0) } ?? Klartext.dekodieren(daten)
        return art == "text/html" ? Auszeichnung.text(t) : t
    }

    private static func zerlegen(_ d: ArraySlice<UInt8>, _ grenze: [UInt8]) -> [ArraySlice<UInt8>] {
        var teile: [ArraySlice<UInt8>] = [], anfang: Int?, p = d.startIndex
        while p < d.endIndex {
            let ende = d[p...].firstIndex(of: 10) ?? d.endIndex
            if d[p..<ende].starts(with: grenze) {
                if let a = anfang { teile.append(d[a..<p]) }
                anfang = min(ende + 1, d.endIndex)
                if d[p..<ende].dropFirst(grenze.count).starts(with: [45, 45]) { return teile }
            }
            p = min(ende + 1, d.endIndex)
        }
        if let a = anfang, a < d.endIndex { teile.append(d[a...]) }
        return teile
    }

    private static func druckbar(_ d: ArraySlice<UInt8>, unterstrich: Bool = false) -> [UInt8] {
        var aus: [UInt8] = [], p = d.startIndex
        while p < d.endIndex {
            if d[p] == 61 {
                if p + 2 < d.endIndex, let w = UInt8(String(decoding: d[(p + 1)...(p + 2)], as: UTF8.self), radix: 16) { aus.append(w); p += 3; continue }
                // Weicher Umbruch: „=“ am Zeilenende.
                if let ende = d[p...].firstIndex(of: 10), ende - p <= 2 { p = ende + 1; continue }
                if p + 3 == d.endIndex, let w = UInt8(String(decoding: d[(p + 1)...], as: UTF8.self), radix: 16) { aus.append(w); break }
            }
            aus.append(unterstrich && d[p] == 95 ? 32 : d[p])
            p += 1
        }
        return aus
    }

    /// =?utf-8?Q?M=C3=BCller?= → Müller
    static func kopfwort(_ s: String) -> String {
        guard s.contains("=?") else { return s }
        var aus = "", rest = Substring(s), vorherKodiert = false
        while let a = rest.range(of: "=?") {
            let davor = rest[..<a.lowerBound]
            // Leerraum ZWISCHEN zwei kodierten Wörtern gehört nicht zum Text.
            if !(vorherKodiert && davor.allSatisfy(\.isWhitespace)) { aus += davor }
            let stuecke = rest[a.upperBound...].split(separator: "?", maxSplits: 3, omittingEmptySubsequences: false)
            guard stuecke.count == 4, stuecke[3].first == "=" else { aus += "=?"; rest = rest[a.upperBound...]; vorherKodiert = false; continue }
            let bytes = Array(stuecke[2].utf8)
            let daten = stuecke[1].lowercased() == "b" ? Data(base64Encoded: String(stuecke[2])) ?? Data()
                                                        : Data(druckbar(bytes[...], unterstrich: true))
            aus += Klartext.kodierung(String(stuecke[0])).flatMap { String(data: daten, encoding: $0) } ?? Klartext.dekodieren(daten)
            rest = stuecke[3].dropFirst()
            vorherKodiert = true
        }
        return aus + rest
    }
}
