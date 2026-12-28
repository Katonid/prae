import Foundation

var fehler = 0
func pruefe(_ bedingung: Bool, _ was: String) {
    if !bedingung { fehler += 1; print("FEHLER: \(was)") }
}

// Adressen
func adresse(_ t: String) -> String? { if case .success(let u) = Adresse.lesen(t) { return u.absoluteString }; return nil }
pruefe(adresse(" 192.168.178.20 ") == "https://192.168.178.20:5001", "IP ohne alles")
pruefe(adresse("http://nas") == "http://nas:5000", "HTTP-Vorgabeport")
pruefe(adresse("https://bilder.example.de:443/photo") == "https://bilder.example.de:443", "Port bleibt, Pfad fällt weg")
pruefe(adresse("ftp://nas") == nil && adresse("") == nil, "Unbrauchbares")
pruefe(Adresse.lesen("https://quickconnect.to/meins") == .failure(.quickConnect), "QuickConnect erkannt")

// Ordner
var berlin = Calendar(identifier: .gregorian); berlin.timeZone = TimeZone(identifier: "Europe/Berlin")!
let silvester = Date(timeIntervalSince1970: 1_767_223_800) // 31.12.2025 23:30 UTC = 1.1.2026 00:30 in Berlin
pruefe(Ziel.ordner(stamm: "/home/Photos/", struktur: .jahrMonat, datum: silvester, kalender: berlin) == "/home/Photos/2026/01", "Ortszeit entscheidet")
pruefe(Ziel.ordner(stamm: "/a", struktur: .jahr, datum: silvester, kalender: berlin) == "/a/2026", "nur Jahr")
pruefe(Ziel.ordner(stamm: "/a", struktur: .flach, datum: nil) == "/a", "flach")
pruefe(Ziel.ordner(stamm: "/a", struktur: .jahr, datum: nil) == "/a/Ohne Datum", "ohne Datum")
pruefe(Ziel.sauber("Bild: 1/2") == "Bild_ 1_2" && Ziel.sauber(" . ") == "Bild", "Namen säubern")

// Namenswahl
let live = [Ziel.Teil(anhang: ".HEIC", groesse: 100), Ziel.Teil(anhang: ".MOV", groesse: 200)]
func wahl(_ v: [String: Int64]) -> String { let w = Ziel.waehlen(basis: "IMG_1", teile: live, vorhanden: v); return w.basis + "\(w.da)" }
pruefe(wahl([:]) == "IMG_1[false, false]", "freier Name")
pruefe(wahl(["img_1.heic": 100, "img_1.mov": 200]) == "IMG_1[true, true]", "beides da")
pruefe(wahl(["img_1.heic": 100]) == "IMG_1[true, false]", "nur Video fehlt")
pruefe(wahl(["img_1.mov": 999]) == "IMG_1_1[false, false]", "fremdes Video: das ganze Paar weicht aus")
pruefe(wahl(["img_1.mov": 999, "img_1_1.heic": 5]) == "IMG_1_2[false, false]", "zweimal ausweichen")

// Formular
let kopf = String(decoding: Formular.kopf(grenze: "G", felder: [("path", "/a ü")], dateiname: "ä\"b.HEIC"), as: UTF8.self)
pruefe(kopf == "--G\r\nContent-Disposition: form-data; name=\"path\"\r\n\r\n/a ü\r\n--G\r\nContent-Disposition: form-data; name=\"file\"; filename=\"ä_b.HEIC\"\r\nContent-Type: application/octet-stream\r\n\r\n", "Formularkopf")
pruefe(Formular.anfrage([("passwd", "a&b+c=ü")]) == "passwd=a%26b%2Bc%3D%C3%BC", "Kennwort kodiert")
pruefe(Formular.json(["/a,\"b"]) == "[\"/a,\\u0022b\"]", "Pfad als JSON")

// Antworten
func code(_ t: String, anmeldung: Bool = false) -> Int? {
    do { _ = try Antwort.lesen(Data(t.utf8), anmeldung: anmeldung); return nil }
    catch let f as DSMFehler { return f.code } catch { return -1 }
}
pruefe(code("{\"success\":true}") == nil, "Erfolg ohne Daten")
pruefe(code("{\"success\":false,\"error\":{\"code\":119}}") == 119, "Fehlercode")
pruefe(code("{\"success\":false,\"error\":{\"code\":1100,\"errors\":[{\"code\":416,\"path\":\"/a\"}]}}") == 416, "innerer Fehler")
pruefe(code("<html>502</html>") == -1, "kein JSON")
pruefe(DSMFehler(code: 119).sitzungWeg && !DSMFehler(code: 407).zugangAbgelehnt && DSMFehler(code: 400, anmeldung: true).zugangAbgelehnt, "Einordnung")

// Kacheln
func e(_ n: String, _ t: Double) -> Eintrag { Eintrag(name: n, pfad: "/x/" + n, ordner: false, groesse: 1, geaendert: Date(timeIntervalSince1970: t)) }
let k = Kachel.bilden([e("IMG_1.HEIC", 1), e("IMG_1.MOV", 1), e("IMG_1.DNG", 1), e("IMG_2.MOV", 3), e("notiz.txt", 9)])
pruefe(k.map(\.haupt.name) == ["IMG_2.MOV", "IMG_1.DNG", "IMG_1.HEIC"], "Reihenfolge und Auswahl: \(k.map(\.haupt.name))")
pruefe(k[2].bewegt?.name == "IMG_1.MOV" && k[1].bewegt == nil, "Live Photo erkannt")
let j = Eintrag(json: ["name": "a.jpg", "path": "/b/a.jpg", "isdir": false, "additional": ["size": 5, "time": ["mtime": 10]]])
pruefe(j?.groesse == 5 && j?.geaendert == Date(timeIntervalSince1970: 10) && j?.stamm == "a", "Eintrag aus JSON")

// Abgleich mit dem, was andere Apps gesichert haben
func datei(_ pfad: String, _ g: Int64, _ t: Double) -> Abgleich.Datei {
    Abgleich.Datei(pfad: pfad, art: Abgleich.art(endung: (pfad as NSString).pathExtension)!, groesse: g, zeit: t)
}
func urteil(_ d: [Abgleich.Datei], art: Abgleich.Art = .bild) -> Abgleich.Urteil {
    Abgleich.urteil(stamm: "IMG_1234", art: art, groesse: 500, aufnahme: 1_000_000, gefunden: d)
}
let gleich = datei("/photo/alt/IMG_1234.HEIC", 500, 9), umbenannt = datei("/photo/2024-05-01 IMG_1234.heic", 500, 9)
let anders = datei("/photo/20240501_101010.heic", 500, 1_000_000 + 7200), fremd = datei("/photo/x.heic", 500, 77)
let jpg = datei("/photo/img_1234.JPG", 300, 1_000_001), jpgAlt = datei("/photo/IMG_1234.JPG", 300, 5)
pruefe(urteil([gleich]) == .da(gleich), "gleicher Name, gleiche Größe, anderer Ordner")
pruefe(urteil([umbenannt]) == .da(umbenannt), "Name mit Zusatz")
pruefe(urteil([anders]) == .da(anders), "umbenannt, Aufnahmezeit gleich (Zeitzone verschoben)")
pruefe(urteil([fremd]) == .zweifel([fremd]), "nur gleich groß: Prüfsumme")
pruefe(urteil([jpg]) == .da(jpg), "nach JPG umgewandelt")
pruefe(urteil([jpgAlt]) == .neu, "gleicher Name aus einem anderen Jahr ist ein anderes Bild")
pruefe(urteil([gleich], art: .video) == .neu, "Standbild ersetzt nicht das Video")
pruefe(gleich.ordner == "/photo/alt" && gleich.stamm == "IMG_1234", "Pfad zerlegt")

print(fehler == 0 ? "Kern in Ordnung." : "\(fehler) Fehler.")
exit(fehler == 0 ? 0 : 1)
