import Foundation

// Prüft das Lesen von GPX und die Reglerachse. Aufruf: Kernpruefung/pruefen.sh

var fehler = 0
func pruefe(_ was: String, _ ok: Bool) {
    print((ok ? "ok      " : "FEHLER  ") + was)
    if !ok { fehler += 1 }
}
func nah(_ a: Double?, _ b: Double, _ e: Double = 0.001) -> Bool { a.map { abs($0 - b) <= e } ?? false }
func lies(_ s: String) -> GPXDatei? { try? GPXLeser.lesen(Data(s.utf8)) }
func pt(_ b: Double, _ l: Double, _ t: String? = nil, _ art: String = "trkpt") -> String {
    "<\(art) lat=\"\(b)\" lon=\"\(l)\"><ele>100</ele>\(t.map { "<time>\($0)</time>" } ?? "")</\(art)>"
}
func trk(_ segmente: String..., name: String = "T") -> String {
    "<trk><name>\(name)</name>" + segmente.map { "<trkseg>\($0)</trkseg>" }.joined() + "</trk>"
}
func gpx(_ s: String) -> String { "<?xml version=\"1.0\"?><gpx version=\"1.1\">\(s)</gpx>" }
func T(_ s: String) -> String { "2026-07-25T\(s)Z" }

// Zeitstempel gegen den Formatierer des Systems
let iso = ISO8601DateFormatter()
for s in ["2026-07-25T10:11:12Z", "2024-02-29T23:59:59Z", "2000-03-01T00:00:00Z",
          "1999-12-31T12:00:00Z", "2026-07-25T10:11:12+02:00", "2026-01-01T00:00:00-04:30"] {
    pruefe("Zeit \(s)", nah(Zeitstempel.lesen(s), iso.date(from: s)!.timeIntervalSince1970))
}
let basis = Zeitstempel.lesen("2026-07-25T10:11:12Z")!
pruefe("Zeit mit Bruchteil", nah(Zeitstempel.lesen("2026-07-25T10:11:12.250Z"), basis + 0.25))
pruefe("Zeit ohne Zone = Weltzeit", nah(Zeitstempel.lesen("2026-07-25T10:11:12"), basis))
pruefe("Versatz ohne Doppelpunkt", nah(Zeitstempel.lesen("2026-07-25T12:11:12+0200"), basis))
pruefe("Unsinn abgelehnt", Zeitstempel.lesen("gestern um halb drei!!") == nil)

// Einfacher Track, 10 s je Punkt
let einfach = lies(gpx(trk(pt(50, 7, T("10:00:00")) + pt(50.001, 7, T("10:00:10")) + pt(50.002, 7, T("10:00:20")), name: "A &amp; B")))!
pruefe("Name", einfach.tracks[0].name == "A & B")
let v = Verlauf(einfach.tracks[0], pausenUeberspringen: false)
pruefe("Länge 20 s", nah(v.laenge, 20))
pruefe("Mitte gemittelt", nah(v.stand(an: 5).ort.breite, 50.0005, 1e-9))
pruefe("Uhrzeit gemittelt", nah(v.stand(an: 5).ort.zeit, Zeitstempel.lesen(T("10:00:05"))!))
pruefe("Strecke 222 m", nah(v.meter, 222.4, 0.1))
pruefe("Tempo 11,1 m/s", nah(v.stand(an: 5).tempo, 11.12, 0.01))
pruefe("Anfang", v.stand(an: 0).ort.breite == 50)
pruefe("Ende", v.stand(an: 20).ort.breite == 50.002)
pruefe("Hinter dem Ende", v.stand(an: 99).ort.breite == 50.002)
pruefe("Nächster/voriger", v.naechster(nach: 3) == 10 && v.voriger(vor: 10) == 0
       && v.naechster(nach: 10) == 20 && v.voriger(vor: 13) == 10
       && v.voriger(vor: 0) == 0 && v.naechster(nach: 20) == 20)

// Pause zwischen zwei Abschnitten
let pause = lies(gpx(trk(pt(50, 7, T("10:00:00")) + pt(50.001, 7, T("10:01:00")),
                         pt(51, 7, T("12:00:00")) + pt(51.001, 7, T("12:01:00")))))!.tracks[0]
let lang = Verlauf(pause, pausenUeberspringen: false), kurz = Verlauf(pause, pausenUeberspringen: true)
pruefe("Pause erkannt", lang.hatPausen && !v.hatPausen)
pruefe("Mit Pause 121 min", nah(lang.laenge, 7260))
pruefe("Ohne Pause 2 min", nah(kurz.laenge, 120))
pruefe("In der Pause steht der Punkt", lang.stand(an: 3000).ort.breite == 50.001 && lang.stand(an: 3000).tempo == nil)
pruefe("Uhr läuft in der Pause", nah(lang.stand(an: 3000).ort.zeit, Zeitstempel.lesen(T("10:50:00"))!))
pruefe("Lücke zählt nicht als Weg", nah(lang.meter, 222.4, 0.1))
pruefe("Übersprungen: Uhr nach der Pause", nah(kurz.stand(an: 90).ort.zeit, Zeitstempel.lesen(T("12:00:30"))!))
pruefe("Stelle zur Uhrzeit", nah(kurz.stelle(zurZeit: Zeitstempel.lesen(T("12:00:30"))!), 90)
       && nah(kurz.stelle(zurZeit: Zeitstempel.lesen(T("11:00:00"))!), 60)
       && nah(lang.stelle(zurZeit: Zeitstempel.lesen(T("11:00:00"))!), 3600)
       && nah(lang.stelle(zurZeit: Zeitstempel.lesen(T("12:01:00"))!), 7260))
var schritte = [0.0]
while schritte.last! < kurz.laenge { schritte.append(kurz.naechster(nach: schritte.last!)) }
pruefe("Schrittweise bis ans Ende", schritte == [0, 60, 120])

// Ohne Zeiten, Route, Namensraum, Erweiterungen
let route = lies(gpx("<rte><name>R</name>" + pt(50, 7, nil, "rtept") + pt(50.001, 7, nil, "rtept") + "</rte>"))!
let rv = Verlauf(route.tracks[0], pausenUeberspringen: true)
pruefe("Route ohne Zeit: Regler in Metern", !rv.hatZeiten && nah(rv.laenge, 111.2, 0.1))
let praefix = lies("<g:gpx xmlns:g=\"x\"><g:trk><g:trkseg><g:trkpt lat=\"1\" lon=\"2\"><g:time>\(T("10:00:00"))</g:time><g:extensions><e:time xmlns:e=\"y\">1970-01-01T00:00:00Z</e:time></g:extensions></g:trkpt><g:trkpt lat=\"1\" lon=\"3\"/></g:trkseg></g:trk></g:gpx>")
pruefe("Namensraum und Erweiterung", nah(praefix?.tracks[0].abschnitte[0][0].zeit, Zeitstempel.lesen(T("10:00:00"))!))
let wp = lies(gpx("<wpt lat=\"50\" lon=\"7\"><name>Hütte</name></wpt>" + trk(pt(50, 7) + pt(50, 8))))!
pruefe("Wegpunkt", wp.wegpunkte.first?.name == "Hütte")

// Lücken und Unordnung in den Zeiten
let luecke = lies(gpx(trk(pt(50, 7, T("10:00:00")) + pt(50.001, 7) + pt(50.002, 7, T("10:00:20")) + pt(50.003, 7))))!
let lv = Verlauf(luecke.tracks[0], pausenUeberspringen: false)
pruefe("Fehlende Zeit verteilt", nah(lv.achse[1], 10, 0.01) && lv.achse.count == 4)
let krumm = lies(gpx(trk(pt(50, 7, T("10:00:10")) + pt(50.001, 7, T("10:00:05")) + pt(50.002, 7, T("10:00:20")))))!
let ka = Verlauf(krumm.tracks[0], pausenUeberspringen: false).achse
pruefe("Achse läuft nie rückwärts", zip(ka, ka.dropFirst()).allSatisfy { $0 <= $1 })
let gleich = lies(gpx(trk(pt(50, 7, T("10:00:00")) + pt(50.001, 7, T("10:00:00")))))!
pruefe("Lauter gleiche Zeiten = keine", !Verlauf(gleich.tracks[0], pausenUeberspringen: false).hatZeiten)
let datumsgrenze = lies(gpx(trk(pt(0, 179.9, T("10:00:00")) + pt(0, -179.9, T("10:00:10")))))!
pruefe("Datumsgrenze", nah(abs(Verlauf(datumsgrenze.tracks[0], pausenUeberspringen: false).stand(an: 5).ort.laenge), 180, 1e-6))

// Mehrere Tracks
func tag(_ a: String, _ b: String, _ n: String) -> String { trk(pt(50, 7, T(a)) + pt(50.1, 7, T(b)), name: n) }
pruefe("Nacheinander: zusammen, sortiert",
       nah(lies(gpx(tag("12:00:00", "13:00:00", "B") + tag("10:00:00", "11:00:00", "A")))!.alleZusammen?.abschnitte[0][0].zeit,
           Zeitstempel.lesen(T("10:00:00"))!))
pruefe("Überlappend: nicht zusammen", lies(gpx(tag("10:00:00", "12:00:00", "A") + tag("11:00:00", "13:00:00", "B")))!.alleZusammen == nil)

// Kaputtes
let halb = lies(String(gpx(trk(pt(50, 7, T("10:00:00")) + pt(50.001, 7, T("10:00:10")) + pt(50.002, 7, T("10:00:20")))).dropLast(40)))
pruefe("Abgeschnittene Datei bleibt lesbar", halb?.abgebrochen == true && halb?.tracks.count == 1)
pruefe("Kein GPX", lies("<html><body/></html>") == nil && lies("hallo") == nil && lies("") == nil)
do { _ = try GPXLeser.lesen(Data(gpx("").utf8)); pruefe("Leer", false) }
catch { pruefe("Leer: eigene Meldung", (error as? GPXFehler) == .ohneStrecke) }

// Name in der Ablage
let voll = ["Tour.gpx": Data("a".utf8), "Tour 2.gpx": Data("b".utf8), "Fern.gpx": nil]
func platz(_ stamm: String, _ s: String) -> Ablageplatz {
    Ablageplatz.suchen(stamm: stamm, daten: Data(s.utf8), belegt: { voll.keys.contains($0) }, inhalt: { voll[$0] ?? nil })
}
pruefe("Ablage: freier Name", platz("Neu", "a") == .frei("Neu.gpx"))
pruefe("Ablage: dieselbe Datei nicht doppelt", platz("Tour", "a") == .schonDa("Tour.gpx"))
pruefe("Ablage: dieselbe Datei unter „2“", platz("Tour", "b") == .schonDa("Tour 2.gpx"))
pruefe("Ablage: gleicher Name, anderer Inhalt", platz("Tour", "c") == .frei("Tour 3.gpx"))
pruefe("Ablage: Vorhandenes nicht lesbar", platz("Fern", "a") == .frei("Fern 2.gpx"))

// Tempo
var viele = ""
for i in 0..<50_000 {
    viele += pt(50 + Double(i) * 1e-5, 7, String(format: "2026-07-%02dT%02d:%02d:%02dZ", 1 + i / 86400, i / 3600 % 24, i / 60 % 60, i % 60))
}
let start = Date()
let gross = Verlauf(lies(gpx(trk(viele)))!.tracks[0], pausenUeberspringen: false)
print(String(format: "50.000 Punkte: %.2f s", Date().timeIntervalSince(start)))
pruefe("50.000 Punkte", gross.punkte.count == 50_000 && nah(gross.laenge, 49_999))

print(fehler == 0 ? "\nAlles in Ordnung." : "\n\(fehler) Fehler")
exit(fehler == 0 ? 0 : 1)
