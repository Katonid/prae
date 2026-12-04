import AVFoundation

/// Misst die Lautheit einer Audiodatei nach ITU-R BS.1770 (wie Streamingdienste
/// und Rundfunk): K-Filter, Blöcke von 400 ms mit 75 % Überlappung, absolute
/// Schwelle −70 LUFS, relative Schwelle −10 LU. Stille am Anfang und Ende
/// zählt damit nicht mit – ein kurzer Türknall wird an seinem Knall gemessen.
enum LoudnessMeter {

    /// Wert für Dateien, die sich nicht messen lassen (still oder unlesbar).
    static let unmeasurable: Double = -99

    static func integratedLoudness(of url: URL) -> Double {
        guard let file = try? AVAudioFile(forReading: url) else { return unmeasurable }
        let format = file.processingFormat
        let sampleRate = format.sampleRate
        let channels = Int(format.channelCount)
        guard sampleRate > 0, channels > 0, format.commonFormat == .pcmFormatFloat32 else { return unmeasurable }

        let stepFrames = max(1, Int(sampleRate / 10))           // 100 ms
        var filters = (0..<channels).map { _ in KWeighting(sampleRate: sampleRate) }
        var stepEnergy: [Double] = []                            // Summe über Kanäle, je 100 ms
        var frameIndex = 0

        let capacity: AVAudioFrameCount = 1 << 16
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity) else { return unmeasurable }
        while true {
            do { try file.read(into: buffer, frameCount: capacity) } catch { break }
            let count = Int(buffer.frameLength)
            guard count > 0, let data = buffer.floatChannelData else { break }
            let lastStep = (frameIndex + count - 1) / stepFrames
            if stepEnergy.count <= lastStep {
                stepEnergy.append(contentsOf: repeatElement(0, count: lastStep + 1 - stepEnergy.count))
            }
            for channel in 0..<channels {
                var filter = filters[channel]
                let samples = data[channel]
                var step = frameIndex / stepFrames
                var stepEnd = (step + 1) * stepFrames - frameIndex
                var sum = 0.0
                for i in 0..<count {
                    if i == stepEnd {
                        stepEnergy[step] += sum
                        sum = 0
                        step += 1
                        stepEnd += stepFrames
                    }
                    let y = filter.process(Double(samples[i]))
                    sum += y * y
                }
                stepEnergy[step] += sum
                filters[channel] = filter
            }
            frameIndex += count
        }
        guard frameIndex > 0, !stepEnergy.isEmpty else { return unmeasurable }

        // Mittlere Energie je 400-ms-Block (vier Schritte zu 100 ms).
        var blocks: [Double] = []
        let fullSteps = frameIndex / stepFrames
        if fullSteps >= 4 {
            for start in 0...(fullSteps - 4) {
                let energy = stepEnergy[start..<(start + 4)].reduce(0, +)
                blocks.append(energy / Double(4 * stepFrames))
            }
        } else {
            // Kürzer als 400 ms: die ganze Datei als ein Block.
            blocks.append(stepEnergy.reduce(0, +) / Double(frameIndex))
        }

        func lufs(_ energy: Double) -> Double { -0.691 + 10 * log10(energy) }

        let aboveAbsolute = blocks.filter { $0 > 0 && lufs($0) > -70 }
        guard !aboveAbsolute.isEmpty else { return unmeasurable }
        let relativeGate = lufs(aboveAbsolute.reduce(0, +) / Double(aboveAbsolute.count)) - 10
        let gated = aboveAbsolute.filter { lufs($0) > relativeGate }
        guard !gated.isEmpty else { return unmeasurable }
        let result = lufs(gated.reduce(0, +) / Double(gated.count))
        return result.isFinite ? result : unmeasurable
    }
}

/// K-Filter aus BS.1770: Hochton-Anhebung plus Hochpass, Koeffizienten für
/// beliebige Abtastraten (nach libebur128).
private struct KWeighting {
    private var shelf: Biquad
    private var highpass: Biquad

    init(sampleRate: Double) {
        var f0 = 1681.974450955533
        let gainDB = 3.999843853973347
        var q = 0.7071752369554196
        var k = tan(Double.pi * f0 / sampleRate)
        let vh = pow(10, gainDB / 20)
        let vb = pow(vh, 0.4996667741545416)
        var a0 = 1 + k / q + k * k
        shelf = Biquad(b0: (vh + vb * k / q + k * k) / a0,
                       b1: 2 * (k * k - vh) / a0,
                       b2: (vh - vb * k / q + k * k) / a0,
                       a1: 2 * (k * k - 1) / a0,
                       a2: (1 - k / q + k * k) / a0)

        f0 = 38.13547087602444
        q = 0.5003270373238773
        k = tan(Double.pi * f0 / sampleRate)
        a0 = 1 + k / q + k * k
        highpass = Biquad(b0: 1, b1: -2, b2: 1,
                          a1: 2 * (k * k - 1) / a0,
                          a2: (1 - k / q + k * k) / a0)
    }

    mutating func process(_ x: Double) -> Double {
        highpass.process(shelf.process(x))
    }
}

private struct Biquad {
    let b0, b1, b2, a1, a2: Double
    var z1 = 0.0
    var z2 = 0.0

    init(b0: Double, b1: Double, b2: Double, a1: Double, a2: Double) {
        self.b0 = b0; self.b1 = b1; self.b2 = b2; self.a1 = a1; self.a2 = a2
    }

    mutating func process(_ x: Double) -> Double {
        let y = b0 * x + z1
        z1 = b1 * x - a1 * y + z2
        z2 = b2 * x - a2 * y
        return y
    }
}
