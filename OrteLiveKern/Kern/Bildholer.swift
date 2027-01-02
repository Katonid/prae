import CoreGraphics
import Foundation
import ImageIO

/// Ein fertig entpacktes Bild und eine winzige Fassung für den weichen Grund.
struct Bild {
    let voll: CGImage
    let grund: CGImage
    let aufnahme: Date?
    let daten: Data
}

enum Bildholer {
    struct Unlesbar: Error {}

    static func hole(_ adresse: URL, breite: Int) async throws -> Bild {
        let (daten, antwort) = try await Netz.sitzung.data(from: adresse)
        guard let http = antwort as? HTTPURLResponse, http.statusCode == 200 else { throw Unlesbar() }
        return try entpacke(try ausgepackt(daten), breite: breite, aufnahme: http.value(forHTTPHeaderField: "Last-Modified").flatMap(zeit))
    }

    /// Die Stadt Prag schickt ihre Fotos als Text in JSON. Für eine ausgefallene Kamera
    /// kommt ein Hinweisbild, erkennbar nur an der immer gleichen Größe.
    private static func ausgepackt(_ daten: Data) throws -> Data {
        guard daten.first == UInt8(ascii: "{") else { return daten }
        struct Huelle: Decodable { let contentBase64: Data }
        let bild = try JSONDecoder().decode(Huelle.self, from: daten).contentBase64
        guard bild.count != 66_854 else { throw Unlesbar() }
        return bild
    }

    static func entpacke(_ daten: Data, breite: Int, aufnahme: Date? = nil) throws -> Bild {
        guard let quelle = CGImageSourceCreateWithData(daten as CFData, nil),
              let voll = verkleinert(quelle, breite), let grund = verkleinert(quelle, 48) else { throw Unlesbar() }
        return Bild(voll: voll, grund: grund, aufnahme: aufnahme, daten: daten)
    }

    private static func verkleinert(_ quelle: CGImageSource, _ breite: Int) -> CGImage? {
        CGImageSourceCreateThumbnailAtIndex(quelle, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: breite,
        ] as CFDictionary)
    }

    static func zeit(_ text: String) -> Date? {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "GMT")
        f.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        return f.date(from: text)
    }
}

/// Dauerbild eines Servers (`multipart/x-mixed-replace`). URLSession meldet
/// jeden Teil als eigene Antwort; was davor ankam, ist ein ganzes Bild.
final class Dauerbild: NSObject, URLSessionDataDelegate {
    private var puffer = Data()
    private var ausgang: AsyncStream<Data>.Continuation?

    static func bilder(_ adresse: URL) -> AsyncStream<Data> {
        AsyncStream(bufferingPolicy: .bufferingNewest(1)) { ausgang in
            let empfang = Dauerbild()
            empfang.ausgang = ausgang
            let sitzung = URLSession(configuration: .ephemeral, delegate: empfang, delegateQueue: nil)
            sitzung.dataTask(with: adresse).resume()
            ausgang.onTermination = { _ in sitzung.invalidateAndCancel() }
        }
    }

    func urlSession(_ s: URLSession, dataTask: URLSessionDataTask, didReceive r: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        if !puffer.isEmpty { ausgang?.yield(puffer) }
        puffer = Data()
        completionHandler(.allow)
    }
    func urlSession(_ s: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) { puffer.append(data) }
    func urlSession(_ s: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) { ausgang?.finish() }
}
