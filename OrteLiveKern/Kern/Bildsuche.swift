import Foundation

/// Liefert die Adresse des aktuellen Fotos einer Kamera.
actor Bildsuche {
    private static let gemeinsam = Bildsuche()
    private var seiten: [URL: (text: String, zeit: Date)] = [:]

    static func adresse(_ kamera: Kamera, klein: Bool) async throws -> URL {
        if let foto = kamera.foto { return klein ? kamera.klein ?? foto : foto }
        guard let seite = kamera.bildseite, let ordner = kamera.bildordner else { throw URLError(.badURL) }
        guard let adresse = neueste(in: try await gemeinsam.text(seite), ordner: ordner) else { throw URLError(.resourceUnavailable) }
        return adresse
    }

    /// Die Zahl im Bildnamen ist die Aufnahmezeit, die größte also das neueste Bild.
    static func neueste(in text: String, ordner: String) -> URL? {
        let anfang = ordner + "media_"
        let zeiten = text.components(separatedBy: anfang).dropFirst().compactMap { Int($0.prefix { $0.isASCII && $0.isNumber }) }
        return zeiten.max().flatMap { URL(string: "https://\(anfang)\($0).jpg") }
    }

    private func text(_ seite: URL) async throws -> String {
        if let da = seiten[seite], Date.now.timeIntervalSince(da.zeit) < 60 { return da.text }
        let (daten, antwort) = try await Netz.sitzung.data(from: seite)
        guard (antwort as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        let text = String(decoding: daten, as: UTF8.self)
        seiten[seite] = (text, .now)
        return text
    }
}
