import Foundation
import JavaScriptCore

/// Eine Kamera, so wie sie in `harz-webcams/kameras.js` steht.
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
    var takt: Double?
    var neu: String?
    var stoerung: String?

    enum Art { case foto, video, dauerbild, web }
    var art: Art {
        if foto != nil { return .foto }
        if stream != nil { return .video }
        if mjpeg != nil { return .dauerbild }
        return .web
    }
    var istFoto: Bool { art == .foto }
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

    static let adresse = URL(string: "https://katonid.github.io/prae/harz-webcams/kameras.js")!

    /// `kameras.js` ist reine Datenbeschreibung; der JSContext hat weder Netz
    /// noch Zugriff auf die App.
    static func lies(_ skript: String) -> Kameraliste? {
        guard let js = JSContext(),
              let text = js.evaluateScript(skript + "\n;JSON.stringify({kameras: KAMERAS, extern: EXTERN})"),
              text.isString,
              let liste = try? JSONDecoder().decode(Kameraliste.self, from: Data(text.toString().utf8)),
              !liste.kameras.isEmpty else { return nil }
        let videosZuerst = liste.kameras.filter { !$0.istFoto } + liste.kameras.filter(\.istFoto)
        return Kameraliste(kameras: videosZuerst, extern: liste.extern)
    }

    static func beigelegt() -> Kameraliste {
        guard let ort = Bundle.main.url(forResource: "kameras.js", withExtension: "txt"),
              let text = try? String(contentsOf: ort, encoding: .utf8),
              let liste = lies(text) else { return Kameraliste(kameras: [], extern: []) }
        return liste
    }

    static func ausDemNetz() async -> Kameraliste? {
        guard let (daten, antwort) = try? await Netz.sitzung.data(from: adresse),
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
