import Foundation
#if canImport(CZlib)
import CZlib
#else
import zlib
#endif

/// Liest ZIP-Archive (DOCX, XLSX, PPTX, ODF, iWork) — nur das Nötige.
struct ZIP {
    struct Eintrag { var name: String; var methode: Int; var gepackt: Int; var entpackt: Int; var stelle: Int; var geschuetzt: Bool }

    /// Obergrenze je Eintrag: schützt vor „ZIP-Bomben“.
    static let hoechstens = 400 << 20

    let daten: Data
    private(set) var eintraege: [String: Eintrag] = [:]
    private(set) var reihenfolge: [String] = []

    init(_ url: URL) throws { try self.init(daten: Klartext.daten(url)) }

    init(daten eingang: Data) throws {
        daten = Data(eingang.startIndex == 0 ? eingang : Data(eingang))
        let n = daten.count
        guard n >= 22 else { throw Auszugsfehler.beschaedigt("Kein ZIP-Archiv") }
        var ende = n - 22
        let grenze = max(0, n - 22 - 65_535)
        while ende >= grenze, u32(ende) != 0x0605_4b50 { ende -= 1 }
        guard ende >= grenze else { throw Auszugsfehler.beschaedigt("Unvollständiges Archiv") }
        var anzahl = u16(ende + 10), p = u32(ende + 16)
        // ZIP64
        if (anzahl == 0xFFFF || p == 0xFFFF_FFFF), ende >= 20, u32(ende - 20) == 0x0706_4b50 {
            let z = u64(ende - 12)
            if z + 56 <= n, u32(z) == 0x0606_4b50 { anzahl = u64(z + 32); p = u64(z + 48) }
        }
        for _ in 0..<anzahl {
            guard p + 46 <= n, u32(p) == 0x0201_4b50 else { throw Auszugsfehler.beschaedigt("Unvollständiges Archiv") }
            let (nl, el, kl) = (u16(p + 28), u16(p + 30), u16(p + 32))
            guard p + 46 + nl <= n else { throw Auszugsfehler.beschaedigt("Unvollständiges Archiv") }
            let name = String(decoding: daten[(p + 46)..<(p + 46 + nl)], as: UTF8.self)
            var e = Eintrag(name: name, methode: u16(p + 10), gepackt: u32(p + 20), entpackt: u32(p + 24), stelle: u32(p + 42),
                            geschuetzt: u16(p + 8) & 1 != 0)
            var x = p + 46 + nl
            let xEnde = min(n, x + el)
            while x + 4 <= xEnde {
                let (id, l) = (u16(x), u16(x + 2))
                if id == 1 {
                    var q = x + 4
                    if e.entpackt == 0xFFFF_FFFF, q + 8 <= xEnde { e.entpackt = u64(q); q += 8 }
                    if e.gepackt == 0xFFFF_FFFF, q + 8 <= xEnde { e.gepackt = u64(q); q += 8 }
                    if e.stelle == 0xFFFF_FFFF, q + 8 <= xEnde { e.stelle = u64(q) }
                }
                x += 4 + l
            }
            if eintraege.updateValue(e, forKey: name) == nil { reihenfolge.append(name) }
            p += 46 + nl + el + kl
        }
    }

    private func u16(_ i: Int) -> Int { Int(daten[i]) | Int(daten[i + 1]) << 8 }
    private func u32(_ i: Int) -> Int { u16(i) | u16(i + 2) << 16 }
    private func u64(_ i: Int) -> Int { let h = u32(i + 4); return h > 0x7FFF_FFFF ? .max >> 1 : u32(i) | h << 32 }

    func inhalt(_ name: String) throws -> Data? {
        guard let e = eintraege[name] else { return nil }
        if e.geschuetzt { throw Auszugsfehler.verschluesselt }
        guard e.stelle + 30 <= daten.count, u32(e.stelle) == 0x0403_4b50 else { throw Auszugsfehler.beschaedigt("Archiveintrag fehlt") }
        let von = e.stelle + 30 + u16(e.stelle + 26) + u16(e.stelle + 28)
        guard e.gepackt >= 0, von + e.gepackt <= daten.count else { throw Auszugsfehler.beschaedigt("Archiveintrag unvollständig") }
        let roh = daten[von..<(von + e.gepackt)]
        switch e.methode {
        case 0: return Data(roh)
        case 8:
            guard e.entpackt <= Self.hoechstens else { throw Auszugsfehler.zuGross }
            return try Self.entpackt(Data(roh), hoechstens: Self.hoechstens)
        default: throw Auszugsfehler.beschaedigt("Unbekanntes Packverfahren")
        }
    }

    /// Rohes Deflate.
    static func entpackt(_ d: Data, hoechstens: Int) throws -> Data {
        var strom = z_stream()
        guard inflateInit2_(&strom, -15, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size)) == Z_OK else {
            throw Auszugsfehler.beschaedigt("Entpacken nicht möglich")
        }
        defer { inflateEnd(&strom) }
        var ergebnis = Data()
        var puffer = [UInt8](repeating: 0, count: 1 << 17)
        var eingang = [UInt8](d)
        let fehler = eingang.withUnsafeMutableBufferPointer { e -> Auszugsfehler? in
            strom.next_in = e.baseAddress
            strom.avail_in = UInt32(e.count)
            while true {
                let code = puffer.withUnsafeMutableBufferPointer { p -> Int32 in
                    strom.next_out = p.baseAddress
                    strom.avail_out = UInt32(p.count)
                    return inflate(&strom, Z_NO_FLUSH)
                }
                ergebnis.append(contentsOf: puffer[0..<(puffer.count - Int(strom.avail_out))])
                if ergebnis.count > hoechstens { return .zuGross }
                if code == Z_STREAM_END { return nil }
                if code != Z_OK || (strom.avail_in == 0 && strom.avail_out > 0) { return .beschaedigt("Archiv beschädigt") }
            }
        }
        if let fehler { throw fehler }
        return ergebnis
    }
}

/// Dateien stückweise mit gzip packen — für die Indexpakete.
enum Gzip {
    static func packen(_ von: URL, nach: URL) throws {
        let ein = try FileHandle(forReadingFrom: von)
        defer { try? ein.close() }
        guard let aus = gzopen(nach.path, "wb4") else { throw CocoaError(.fileWriteUnknown) }
        var gut = true
        while gut, let stueck = try ein.read(upToCount: 1 << 20), !stueck.isEmpty {
            gut = stueck.withUnsafeBytes { gzwrite(aus, $0.baseAddress, UInt32($0.count)) } == Int32(stueck.count)
        }
        let zu = gzclose(aus)
        guard gut, zu == Z_OK else { try? FileManager.default.removeItem(at: nach); throw CocoaError(.fileWriteOutOfSpace) }
    }

    static func entpacken(_ von: URL, nach: URL) throws {
        guard let ein = gzopen(von.path, "rb") else { throw CocoaError(.fileReadUnknown) }
        defer { gzclose(ein) }
        _ = FileManager.default.createFile(atPath: nach.path, contents: nil)
        let aus = try FileHandle(forWritingTo: nach)
        defer { try? aus.close() }
        var puffer = [UInt8](repeating: 0, count: 1 << 20)
        while true {
            let n = gzread(ein, &puffer, UInt32(puffer.count))
            if n < 0 { throw CocoaError(.fileReadCorruptFile) }
            if n == 0 { break }
            try aus.write(contentsOf: puffer[0..<Int(n)])
        }
    }
}
