import Foundation
#if canImport(CryptoKit)
import CryptoKit
#endif

/// SHA-256 — auf Apple-Geräten aus CryptoKit. Der eigene Weg darunter ist nur
/// für den Prüfstand unter Linux da.
struct Pruefsumme {
    #if canImport(CryptoKit)
    private var kern = CryptoKit.SHA256()
    mutating func dazu(_ d: Data) { kern.update(data: d) }
    func ergebnis() -> [UInt8] { Array(kern.finalize()) }
    #else
    private var h: [UInt32] = [0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19]
    private var rest: [UInt8] = []
    private var laenge: UInt64 = 0
    private static let k: [UInt32] = {
        // Nachkommastellen der Kubikwurzeln der ersten 64 Primzahlen.
        var primzahlen: [Int] = [], n = 2
        while primzahlen.count < 64 { if !primzahlen.contains(where: { n % $0 == 0 }) { primzahlen.append(n) }; n += 1 }
        return primzahlen.map { p in
            var x: UInt64 = 0      // größtes x mit x³ ≤ p·2^96, ganzzahlig gesucht
            for bit in stride(from: UInt64(35), through: 0, by: -1) {
                let v = x | 1 << bit
                let q = v.multipliedFullWidth(by: v)
                let (h2, l2) = (q.high, q.low)
                let a = l2.multipliedFullWidth(by: v), b = h2.multipliedReportingOverflow(by: v)
                let hoch = a.high.addingReportingOverflow(b.partialValue)
                if !b.overflow, !hoch.overflow, hoch.partialValue < UInt64(p) << 32 { x = v }
            }
            return UInt32(truncatingIfNeeded: x)
        }
    }()

    mutating func dazu(_ d: Data) {
        laenge += UInt64(d.count)
        rest += d
        var p = 0
        while p + 64 <= rest.count { block(rest[p..<(p + 64)]); p += 64 }
        rest.removeFirst(p)
    }

    private mutating func block(_ b: ArraySlice<UInt8>) {
        var w = [UInt32](repeating: 0, count: 64)
        for i in 0..<16 { for j in 0..<4 { w[i] = w[i] << 8 | UInt32(b[b.startIndex + i * 4 + j]) } }
        func r(_ x: UInt32, _ n: UInt32) -> UInt32 { x >> n | x << (32 - n) }
        for i in 16..<64 {
            w[i] = w[i - 16] &+ (r(w[i - 15], 7) ^ r(w[i - 15], 18) ^ w[i - 15] >> 3) &+ w[i - 7]
                &+ (r(w[i - 2], 17) ^ r(w[i - 2], 19) ^ w[i - 2] >> 10)
        }
        var v = h
        for i in 0..<64 {
            let t1 = v[7] &+ (r(v[4], 6) ^ r(v[4], 11) ^ r(v[4], 25)) &+ (v[4] & v[5] ^ ~v[4] & v[6]) &+ Self.k[i] &+ w[i]
            let t2 = (r(v[0], 2) ^ r(v[0], 13) ^ r(v[0], 22)) &+ (v[0] & v[1] ^ v[0] & v[2] ^ v[1] & v[2])
            v = [t1 &+ t2, v[0], v[1], v[2], v[3] &+ t1, v[4], v[5], v[6]]
        }
        for i in 0..<8 { h[i] = h[i] &+ v[i] }
    }

    func ergebnis() -> [UInt8] {
        var kopie = self
        let bits = laenge * 8
        var ende: [UInt8] = [0x80]
        while (rest.count + ende.count) % 64 != 56 { ende.append(0) }
        ende += (0..<8).map { UInt8(truncatingIfNeeded: bits >> (56 - 8 * UInt64($0))) }
        kopie.dazu(Data(ende))
        return kopie.h.flatMap { x in (0..<4).map { UInt8(truncatingIfNeeded: x >> (24 - 8 * UInt32($0))) } }
    }
    #endif

    static func von(_ d: Data) -> [UInt8] { var p = Pruefsumme(); p.dazu(d); return p.ergebnis() }

    static func von(_ datei: URL) throws -> String {
        let h = try FileHandle(forReadingFrom: datei)
        defer { try? h.close() }
        var p = Pruefsumme()
        while let d = try h.read(upToCount: 1 << 20), !d.isEmpty { p.dazu(d) }
        return p.ergebnis().map { String(format: "%02x", $0) }.joined()
    }
}
