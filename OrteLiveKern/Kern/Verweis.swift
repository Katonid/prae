import Foundation

/// Adresse, mit der das Widget eine Kamera in der App öffnet: `webcamslive://<Ort>/<Kamera>`.
enum Verweis {
    static func adresse(_ ort: Ort, _ kamera: Kamera) -> URL { URL(string: "webcamslive://\(ort.id)/\(kamera.id)")! }

    static func lies(_ adresse: URL) -> (ort: Ort, kamera: String)? {
        guard adresse.scheme == "webcamslive", let ort = Ort.alle.first(where: { $0.id == adresse.host() }) else { return nil }
        return (ort, adresse.lastPathComponent)
    }
}
