import Foundation
import JavaScriptCore

/// Eine Kamera, so wie sie in der `kameras.js` des Ortes steht.
struct Kamera: Identifiable, Hashable, Decodable {
    let id: String
    let ort: String
    let blick: String
    let farben: [String]
    let seite: URL
    var stream: URL?
    var player: URL?
    var mjpeg: URL?
    var foto: URL?
    var klein: URL?
    /// Wechselt der Bildname mit jeder Aufnahme: Seite, auf der das neueste `media_<Zeit>.jpg` aus `bildordner` steht.
    var bildseite: URL?
    var bildordner: String?
    var takt: Double?
    var neu: String?
    var stoerung: String?
    /// Kennung eines Livestreams bei YouTube.
    var youtube: String?
    /// Eigener Abschnitt am Ende der Übersicht, etwa „Umland“.
    var gruppe: String?
    /// Sehr breites Foto: zieht in der großen Ansicht langsam vorbei.
    var rundblick: Bool?

    enum Art { case foto, video, dauerbild, youtube, web }
    var art: Art {
        if foto != nil || bildseite != nil { return .foto }
        if stream != nil { return .video }
        if mjpeg != nil { return .dauerbild }
        if youtube != nil { return .youtube }
        return .web
    }
    var istFoto: Bool { art == .foto }
    /// tvOS kennt keine Webansicht: YouTube und fremde Player gibt es dort nicht.
    var zeigbar: Bool {
        #if os(tvOS)
        art != .youtube && art != .web
        #else
        true
        #endif
    }
    /// Bei fremden Playern lässt sich nicht feststellen, ob ein Bild da ist.
    var showtauglich: Bool { stoerung == nil && art != .web }
}

struct Anbieterseite: Hashable, Decodable {
    let ort: String
    let blick: String
    let seite: URL
}

/// Die Liste liegt der App bei und wird beim Start von der Webseite
/// aufgefrischt: Eine geänderte Kameraadresse braucht so keine neue App.
struct Kameraliste: Decodable {
    let kameras: [Kamera]
    let extern: [Anbieterseite]

    struct Abschnitt { let name: String; let kameras: [Kamera] }
    /// Livevideo, Fotos, dann die Gruppen in der Reihenfolge der Liste.
    var abschnitte: [Abschnitt] { Self.sortiert(kameras) }

    private static func sortiert(_ alle: [Kamera]) -> [Abschnitt] {
        let haupt = alle.filter { $0.gruppe == nil }
        var gruppen: [String] = []
        for g in alle.compactMap(\.gruppe) where !gruppen.contains(g) { gruppen.append(g) }
        return ([Abschnitt(name: "Livevideo", kameras: haupt.filter { !$0.istFoto }),
                 Abschnitt(name: "Aktuelle Fotos", kameras: haupt.filter(\.istFoto))]
            + gruppen.map { g in Abschnitt(name: g, kameras: alle.filter { $0.gruppe == g }) })
            .filter { !$0.kameras.isEmpty }
    }

    /// `kameras.js` ist reine Datenbeschreibung; der JSContext hat weder Netz
    /// noch Zugriff auf die App.
    static func lies(_ skript: String) -> Kameraliste? {
        guard let js = JSContext(),
              let text = js.evaluateScript(skript + "\n;JSON.stringify({kameras: KAMERAS, extern: EXTERN})"),
              text.isString,
              let liste = try? JSONDecoder().decode(Kameraliste.self, from: Data(text.toString().utf8)),
              !liste.kameras.isEmpty else { return nil }
        // Geblättert wird in der Reihenfolge der Übersicht.
        return Kameraliste(kameras: sortiert(liste.kameras.filter(\.zeigbar)).flatMap(\.kameras), extern: liste.extern)
    }

    /// Die Listen liegen nur in der App. Das Widget steckt in ihr und liest sie dort.
    private static let app: Bundle = {
        var ort = Bundle.main.bundleURL
        guard ort.pathExtension == "appex" else { return .main }
        while ort.pathExtension != "app", ort.pathComponents.count > 1 { ort.deleteLastPathComponent() }
        return Bundle(url: ort) ?? .main
    }()

    static func beigelegt(_ ort: Ort) -> Kameraliste {
        guard let datei = Self.app.url(forResource: "\(ort.id).js", withExtension: "txt"),
              let text = try? String(contentsOf: datei, encoding: .utf8),
              let liste = lies(text) else { return Kameraliste(kameras: [], extern: []) }
        return liste
    }

    static func ausDemNetz(_ ort: Ort) async -> Kameraliste? {
        guard let (daten, antwort) = try? await Netz.sitzung.data(from: ort.liste),
              (antwort as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return lies(String(decoding: daten, as: UTF8.self))
    }
}

enum Netz {
    static let sitzung: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        c.urlCache = nil
        c.timeoutIntervalForRequest = 14
        return URLSession(configuration: c)
    }()
}
