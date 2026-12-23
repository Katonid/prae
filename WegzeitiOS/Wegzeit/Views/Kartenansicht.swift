import MapKit

enum Kartenansicht: String, CaseIterable, Identifiable {
    case karte, satellit, hybrid, gelaende, rad
    var id: String { rawValue }

    var name: String {
        switch self {
        case .karte: return "Karte"
        case .satellit: return "Satellit"
        case .hybrid: return "Satellit mit Namen"
        case .gelaende: return "Gelände und Wanderwege"
        case .rad: return "Radkarte"
        }
    }

    var symbol: String {
        switch self {
        case .karte: return "map"
        case .satellit: return "globe.europe.africa"
        case .hybrid: return "globe.europe.africa.fill"
        case .gelaende: return "mountain.2"
        case .rad: return "bicycle"
        }
    }

    /// Apples Kartenart; unter einer freien Karte liegt die flache.
    /// Satellitenbilder NICHT mit `.realistic`: Darauf zeichnet MapKit die
    /// Tracklinie um ein Mehrfaches zu dick (im Simulator verglichen).
    var grundkarte: MKMapConfiguration {
        switch self {
        case .karte: return MKStandardMapConfiguration(elevationStyle: .realistic)
        case .satellit: return MKImageryMapConfiguration(elevationStyle: .flat)
        case .hybrid: return MKHybridMapConfiguration(elevationStyle: .flat)
        case .gelaende, .rad: return MKStandardMapConfiguration(elevationStyle: .flat)
        }
    }

    /// Freie Karten auf Grundlage von OpenStreetMap (beide ohne Schlüssel).
    var quelle: Kachelquelle? {
        switch self {
        case .karte, .satellit, .hybrid: return nil
        case .gelaende:
            return Kachelquelle(
                vorlage: "https://{s}.tile.opentopomap.org/{z}/{x}/{y}.png", hoechsteStufe: 17,
                lizenz: "Kartendaten: © OpenStreetMap-Mitwirkende, SRTM | Darstellung: © OpenTopoMap (CC-BY-SA)")
        case .rad:
            return Kachelquelle(
                vorlage: "https://{s}.tile-cyclosm.openstreetmap.fr/cyclosm/{z}/{x}/{y}.png", hoechsteStufe: 20,
                lizenz: "© OpenStreetMap-Mitwirkende · Darstellung: CyclOSM (CC-BY-SA)")
        }
    }
}

struct Kachelquelle {
    var vorlage: String
    var hoechsteStufe: Int
    var lizenz: String

    func adresse(z: Int, x: Int, y: Int) -> URL? {
        let server = ["a", "b", "c"][(x + y) % 3]
        return URL(string: vorlage.replacingOccurrences(of: "{s}", with: server)
            .replacingOccurrences(of: "{z}", with: String(z))
            .replacingOccurrences(of: "{x}", with: String(x))
            .replacingOccurrences(of: "{y}", with: String(y)))
    }
}

/// Holt Kacheln nach den Regeln der freien Kartendienste: eigene Kennung,
/// Zwischenspeicher nach den Verfallszeiten des Servers, höchstens zwei
/// Verbindungen je Server, kein Vorausladen (Bauweise aus dem Routenplaner).
final class Kachelschicht: MKTileOverlay {
    private let quelle: Kachelquelle

    private static let sitzung: URLSession = {
        let k = URLSessionConfiguration.default
        k.timeoutIntervalForRequest = 20
        k.httpMaximumConnectionsPerHost = 2
        k.urlCache = URLCache(memoryCapacity: 24 << 20, diskCapacity: 256 << 20,
                              directory: FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)
                                  .first?.appendingPathComponent("Kacheln", isDirectory: true))
        k.httpAdditionalHeaders = ["User-Agent": "Wegzeit-iOS/1.0"]
        return URLSession(configuration: k)
    }()

    init(quelle: Kachelquelle) {
        self.quelle = quelle
        super.init(urlTemplate: nil)
        canReplaceMapContent = true
        maximumZ = 21
    }

    override func loadTile(at pfad: MKTileOverlayPath, result: @escaping (Data?, Error?) -> Void) {
        // Tiefer, als der Dienst zeichnet: die letzte Kachel vergrößern,
        // sonst würde die Karte beim Hineinzoomen leer.
        let tiefer = max(0, pfad.z - quelle.hoechsteStufe)
        guard let url = quelle.adresse(z: pfad.z - tiefer, x: pfad.x >> tiefer, y: pfad.y >> tiefer) else {
            result(nil, nil)
            return
        }
        Self.sitzung.dataTask(with: url) { daten, antwort, fehler in
            guard let daten, (antwort as? HTTPURLResponse)?.statusCode == 200 else {
                result(nil, fehler ?? URLError(.badServerResponse))
                return
            }
            result(tiefer == 0 ? daten : Self.ausschnitt(daten, pfad: pfad, tiefer: tiefer), nil)
        }.resume()
    }

    private static func ausschnitt(_ daten: Data, pfad: MKTileOverlayPath, tiefer: Int) -> Data? {
        guard let bild = UIImage(data: daten)?.cgImage else { return nil }
        let n = 1 << tiefer
        let teil = CGFloat(bild.width) / CGFloat(n)
        guard let stueck = bild.cropping(to: CGRect(x: CGFloat(pfad.x % n) * teil, y: CGFloat(pfad.y % n) * teil,
                                                    width: teil, height: teil)) else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let flaeche = CGRect(x: 0, y: 0, width: bild.width, height: bild.height)
        return UIGraphicsImageRenderer(size: flaeche.size, format: format).pngData { _ in
            UIImage(cgImage: stueck).draw(in: flaeche)
        }
    }
}
