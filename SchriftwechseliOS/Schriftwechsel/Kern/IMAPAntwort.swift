import Foundation

/// Ein Stück einer IMAP-Antwort.
indirect enum Knoten: Sendable {
    case wort(String), text([UInt8]), liste([Knoten]), nichts

    var string: String? {
        switch self {
        case .wort(let s): s
        case .text(let b): Kodierung.text(b, zeichensatz: nil)
        default: nil
        }
    }
    var bytes: [UInt8]? {
        switch self {
        case .text(let b): b
        case .wort(let s): Array(s.utf8)
        default: nil
        }
    }
    var liste: [Knoten]? { if case .liste(let l) = self { l } else { nil } }

    /// Liest eine vollständige Antwort. Literale stehen darin als `{n}␍␊…`.
    static func lesen(_ d: [UInt8]) -> [Knoten] {
        var p = 0
        return reihe(d, &p, tiefe: 0)
    }

    private static func reihe(_ d: [UInt8], _ p: inout Int, tiefe: Int) -> [Knoten] {
        var aus: [Knoten] = []
        while p < d.count {
            switch d[p] {
            case 32, 13, 10: p += 1
            case 41: p += 1; if tiefe > 0 { return aus }
            case 40:
                p += 1
                if tiefe > 60 { return aus }
                aus.append(.liste(reihe(d, &p, tiefe: tiefe + 1)))
            case 34:
                var s: [UInt8] = []; p += 1
                while p < d.count, d[p] != 34 {
                    if d[p] == 92, p + 1 < d.count { p += 1 }
                    s.append(d[p]); p += 1
                }
                p += 1; aus.append(.text(s))
            case 123:
                var n = 0; p += 1
                while p < d.count, d[p] >= 48, d[p] <= 57, n < 1 << 40 { n = n * 10 + Int(d[p] - 48); p += 1 }
                while p < d.count, d[p] != 10 { p += 1 }
                p = min(p + 1, d.count)
                let ende = min(p + n, d.count)
                aus.append(.text(Array(d[p..<ende]))); p = ende
            default:
                // „BODY[HEADER.FIELDS (FROM TO)]“ ist EIN Wort.
                let anfang = p; var klammer = false
                while p < d.count {
                    let c = d[p]
                    if c == 91 { klammer = true } else if c == 93 { klammer = false }
                    else if !klammer, c == 32 || c == 40 || c == 41 || c == 13 || c == 10 { break }
                    p += 1
                }
                let w = String(decoding: d[anfang..<p], as: UTF8.self)
                aus.append(w.uppercased() == "NIL" ? .nichts : .wort(w))
            }
        }
        return aus
    }
}

/// Ein Blatt im Aufbau einer Mail (Text, Bild, Anhang …).
struct Mailteil: Codable, Hashable, Sendable {
    var pfad: String
    var art: String
    var zeichensatz: String
    var kodierung: String
    var groesse: Int
    var name: String
    /// Content-ID ohne spitze Klammern (Bilder im Text).
    var kennung: String
    var alsAnhang: Bool

    var istText: Bool { art == "text/plain" || art == "text/html" }
    /// Anzeigename, auch wenn der Absender keinen mitgab.
    var titel: String {
        if !name.isEmpty { return name }
        switch art {
        case "message/rfc822": return "Weitergeleitete Mail.eml"
        case "text/calendar": return "Termin.ics"
        default: return "Anhang." + (art.split(separator: "/").last.map(String.init) ?? "dat")
        }
    }
}

struct Mailaufbau: Codable, Hashable, Sendable {
    /// Die Teile für die Textdarstellung (bevorzugt Klartext) …
    var lesbar: [Mailteil] = []
    /// … und für die Originalansicht (bevorzugt HTML).
    var original: [Mailteil] = []
    var anhaenge: [Mailteil] = []
    /// Bilder, auf die der HTML-Text verweist.
    var eingebettet: [Mailteil] = []

    init(_ k: Knoten) { (lesbar, original) = ernten(k, pfad: "") }
    var hatHTML: Bool { original.contains { $0.art == "text/html" } }
    init() {}

    private typealias Fassungen = (lesbar: [Mailteil], original: [Mailteil])

    private mutating func ernten(_ k: Knoten, pfad: String) -> Fassungen {
        guard let l = k.liste, !l.isEmpty else { return ([], []) }
        if l[0].liste != nil {
            let kinder = l.prefix { $0.liste != nil }
            let unterart = l.dropFirst(kinder.count).first?.string?.lowercased() ?? ""
            var f: [Fassungen] = []
            for (i, kind) in kinder.enumerated() { f.append(ernten(kind, pfad: pfad.isEmpty ? "\(i + 1)" : "\(pfad).\(i + 1)")) }
            if unterart == "alternative" {
                // Dieselbe Nachricht mehrfach — EINE Fassung je Darstellung.
                let klar = f.first { $0.lesbar.contains { $0.art == "text/plain" } } ?? f.last { !$0.lesbar.isEmpty }
                let schoen = f.last { $0.original.contains { $0.art == "text/html" } } ?? klar
                return (klar?.lesbar ?? [], schoen?.original ?? [])
            }
            return (f.flatMap(\.lesbar), f.flatMap(\.original))
        }
        guard l.count >= 7, let haupt = l[0].string?.lowercased(), let unter = l[1].string?.lowercased() else { return ([], []) }
        let art = "\(haupt)/\(unter)"
        let angaben = Self.angaben(l[2])
        // Die Anordnung steht je nach Art an anderer Stelle (RFC 3501).
        let stelle = haupt == "text" ? 9 : (art == "message/rfc822" ? 11 : 8)
        var anordnung = "", dispo: [String: String] = [:]
        if l.count > stelle, let d = l[stelle].liste, let w = d.first?.string { anordnung = w.lowercased(); if d.count > 1 { dispo = Self.angaben(d[1]) } }
        let teil = Mailteil(pfad: pfad.isEmpty ? "1" : pfad, art: art, zeichensatz: angaben["charset"] ?? "", kodierung: l[5].string ?? "",
                            groesse: Int(l[6].string ?? "") ?? 0, name: Self.dateiname(dispo["filename"] ?? angaben["name"] ?? ""),
                            kennung: (l[3].string ?? "").trimmingCharacters(in: CharacterSet(charactersIn: "<> ")), alsAnhang: anordnung == "attachment")
        if teil.istText, anordnung != "attachment", teil.name.isEmpty {
            return ([teil], [teil])
        } else if haupt == "image", !teil.kennung.isEmpty, anordnung != "attachment" {
            eingebettet.append(teil)
        } else if art == "application/pkcs7-signature" || art == "application/pgp-signature" || art == "message/delivery-status" {
            // Nichts, was man öffnen wollte.
        } else { anhaenge.append(teil) }
        return ([], [])
    }

    /// Parameterliste; setzt auch nach RFC 2231 zerteilte Werte zusammen.
    private static func angaben(_ k: Knoten) -> [String: String] {
        guard let l = k.liste else { return [:] }
        var aus: [String: String] = [:], stuecke: [String: [(Int, String, Bool)]] = [:]
        var i = 0
        while i + 1 < l.count {
            let name = l[i].string?.lowercased() ?? "", wert = l[i + 1].string ?? ""
            i += 2
            guard let stern = name.firstIndex(of: "*") else { aus[name] = wert; continue }
            let rest = name[name.index(after: stern)...]
            stuecke[String(name[..<stern]), default: []].append((Int(rest.filter(\.isNumber)) ?? 0, wert, rest.isEmpty || rest.hasSuffix("*")))
        }
        for (name, s) in stuecke {
            var satz: String?, b: [UInt8] = []
            for (n, wert, kodiert) in s.sorted(by: { $0.0 < $1.0 }) {
                var w = Substring(wert)
                if kodiert, n == 0 {
                    let t = w.split(separator: "'", maxSplits: 2, omittingEmptySubsequences: false)
                    if t.count == 3 { satz = String(t[0]); w = t[2] }
                }
                b += kodiert ? Kodierung.druckbar(Array(w.replacingOccurrences(of: "=", with: "%3D").replacingOccurrences(of: "%", with: "=").utf8)) : Array(w.utf8)
            }
            aus[name] = Kodierung.text(b, zeichensatz: satz)
        }
        return aus
    }

    private static func dateiname(_ s: String) -> String {
        // Ein Name aus einer fremden Mail wird später zum Dateinamen.
        let n = Kodierung.kopfwort(s).components(separatedBy: CharacterSet(charactersIn: "/\\:\0").union(.newlines)).joined(separator: "_")
        return String(n.trimmingCharacters(in: CharacterSet(charactersIn: " .")).suffix(150))
    }
}
