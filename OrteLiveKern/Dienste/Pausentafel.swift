import AVFoundation
import QuartzCore

/// livespotting sendet weiter, wenn eine Kamera aus ist: ein altes Bild mit der
/// blauen Blase „Wir sind bald zurück“. Die Zeit läuft dabei, erkennbar ist es
/// nur am Bild. Die Blase sitzt immer an derselben Stelle (gemessen 01.01.2027).
final class Pausentafel: @unchecked Sendable {
    private let ausgang = AVPlayerItemVideoOutput(pixelBufferAttributes: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
    ])
    private var naechste = Date.distantPast
    private var letzte: Bool?
    private var versuche = 0
    private static let punkte = [(0.80, 0.36), (0.88, 0.36), (0.74, 0.57), (0.83, 0.56), (0.75, 0.75), (0.90, 0.84)]

    init?(_ item: AVPlayerItem, _ adresse: URL) {
        guard adresse.host?.hasSuffix("livespotting.com") == true else { return nil }
        item.add(ausgang)
    }

    /// Sieht höchstens alle 20 Sekunden nach, abseits des Hauptfadens. `nil`: noch
    /// kein Bild zu prüfen, also auch noch keines zeigen.
    func zuSehen() async -> Bool? {
        guard Date() >= naechste else { return letzte }
        let blau = await Task.detached { self.pruefe() }.value
        guard let blau else {
            versuche += 1
            return versuche > 8 ? false : letzte
        }
        naechste = Date().addingTimeInterval(20)
        letzte = blau
        return blau
    }

    private func pruefe() -> Bool? {
        let t = ausgang.itemTime(forHostTime: CACurrentMediaTime())
        guard let b = ausgang.copyPixelBuffer(forItemTime: t, itemTimeForDisplay: nil) else { return nil }
        CVPixelBufferLockBaseAddress(b, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(b, .readOnly) }
        guard let p = CVPixelBufferGetBaseAddress(b)?.assumingMemoryBound(to: UInt8.self) else { return nil }
        let w = Double(CVPixelBufferGetWidth(b)), h = Double(CVPixelBufferGetHeight(b)), zeile = CVPixelBufferGetBytesPerRow(b)
        let treffer = Self.punkte.filter { x, y in
            let q = p + Int(y * h) * zeile + Int(x * w) * 4
            return abs(Int(q[2]) - 67) < 30 && abs(Int(q[1]) - 165) < 30 && abs(Int(q[0]) - 239) < 30
        }
        return treffer.count >= 5
    }
}
