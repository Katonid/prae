import Foundation
import PDFKit

// Prüft den Kern gegen `pruefserver.py`. Aufruf über pruefen.sh.
var fehler = 0
func gleich<T: Equatable>(_ ist: T, _ soll: T, _ was: String) {
    if ist == soll { print("  ok  \(was)") } else { fehler += 1; print("FEHLER \(was)\n   ist:  \(ist)\n   soll: \(soll)") }
}
func wahr(_ b: Bool, _ was: String) { gleich(b, true, was) }

if CommandLine.arguments.contains("--echte-server") {
    // Nur Verbindung, Zertifikat und Begrüßung; keine Anmeldung.
    for a in Anbieter.alle where !a.server.isEmpty {
        do { let v = try IMAPVerbindung(server: a.server, port: 993); try await v.begruessen(); print("  ok  \(a.name) IMAP  \(v.faehigkeiten.filter { $0.hasPrefix("AUTH") || $0 == "LOGINDISABLED" || $0 == "SPECIAL-USE" }.sorted())"); v.schliessen() }
        catch { print("FEHLER \(a.name) IMAP: \(error)") }
        do { let (l, kann) = try await SMTP.verbinden(server: a.versand, port: a.versandport); print("  ok  \(a.name) SMTP \(a.versandport)  \(kann.split(separator: "\n").first { $0.uppercased().hasPrefix("AUTH") } ?? "kein AUTH")"); l.schliessen() }
        catch { print("FEHLER \(a.name) SMTP: \(error)") }
    }
    for d in ["all-inkl.com", "one.com", "ionos.de", "posteo.de", "gibt-es-nicht-4711.de"] { print("      \(d): \(await Anbietersuche.suchen(adresse: "x@" + d)?.0.name ?? "–") \(await Anbietersuche.maileintraege(d))") }
    exit(0)
}

print("Kodierung")
gleich(Kodierung.kopfwort("=?utf-8?Q?M=C3=BCller?= =?utf-8?Q?_&_S=C3=B6hne?= GmbH"), "Müller & Söhne GmbH", "Kopfwort Q")
gleich(Kodierung.kopfwort("=?utf-8?B?RsO8w58=?= =?utf-8?B?w58=?="), "Füßß", "Kopfwort B")
gleich(Kodierung.kopfwort("=?utf-8?Q?M=C3?= =?utf-8?Q?=BC?="), "Mü", "Umlaut über zwei Wörter")
gleich(Kodierung.ordnername("Entw&APw-rfe &- mehr"), "Entwürfe & mehr", "Ordnername")
for s in ["Grüße aus Köln — eine ziemlich lange Betreffzeile mit vielen Umlauten äöüß ÄÖÜ und 🎉 am Ende", "kurz", "Zeile\r\nBcc: boese@x.de"] {
    gleich(Kodierung.kopfwort(Kodierung.alsKopfwort(s).replacingOccurrences(of: "\r\n ", with: " ")), s.components(separatedBy: .newlines).joined(separator: " "), "Betreff hin und zurück")
}
let lang = "Ein = Zeichen, Umlaute äöü " + String(repeating: "lang ", count: 40) + "\n.Punkt am Anfang\nEnde "
gleich(String(decoding: Kodierung.druckbar(Array(Kodierung.alsDruckbar(lang).utf8)), as: UTF8.self).replacingOccurrences(of: "\r\n", with: "\n"), lang, "Text hin und zurück")
wahr(Kodierung.alsDruckbar(lang).components(separatedBy: "\r\n").allSatisfy { $0.count <= 76 }, "Zeilen höchstens 76 Zeichen")

print("Kopfzeilen")
let iso = ISO8601DateFormatter()
gleich(Kopf.datum("Tue, 3 Mar 2026 10:12:00 +0100"), iso.date(from: "2026-03-03T09:12:00Z"), "Datum")
gleich(Kopf.datum("29 Feb 2024 23:59:59 -0530 (XYZ)"), iso.date(from: "2024-03-01T05:29:59Z"), "Datum westlich, Schalttag")
gleich(Kopf.datum("05-Sep-2026 10:00:00 +0200"), iso.date(from: "2026-09-05T08:00:00Z"), "Datum IMAP")
gleich(Kopf.datum("Thu, 1 Jan 1998 00:00:00 GMT"), iso.date(from: "1998-01-01T00:00:00Z"), "Datum GMT")
gleich(Kopf.datum("Unsinn"), nil, "kein Datum")
gleich(Kopf.adressen("\"Huber, Jörg\" <JOERG@x.de>, a@b.c (Anna), =?utf-8?Q?M=2C_K?= <k@m.de>, undisclosed-recipients:;"),
       [Adresse(name: "Huber, Jörg", adresse: "joerg@x.de"), Adresse(name: "", adresse: "a@b.c"), Adresse(name: "M, K", adresse: "k@m.de")], "Adressen")

print("Text")
gleich(HTMLText.text("<p>Hallo&nbsp;Max,</p><p>1 &lt; 2<br>neu</p><blockquote>alt<br>älter</blockquote>"), "Hallo Max,\n\n1 < 2\nneu\n\n> alt\n> älter", "HTML")
gleich(Zitat.trennen("Ja, gern.\n\nAm Mo., 3. Mai 2026 um 10:12 Uhr schrieb Erika Müller <\nerika@muster.de>:\n\n> Kommst du?").neu, "Ja, gern.", "Zitat umbrochen")
gleich(Zitat.trennen("Gut.\n\nVon: Erika <e@m.de>\nGesendet: Montag, 3. Mai\nAn: Max\nBetreff: X\n\nalt").neu, "Gut.", "Zitat Outlook")
gleich(Zitat.trennen("Erika schrieb:\n> Kommst du?\nJa!\n> Wann?\nUm drei.").zitat, "", "Antworten im Zitat bleiben ganz")
gleich(Zitat.trennen("Zur Info\n\nVon: E <e@m.de>\nGesendet: Montag\nAn: Max\n\nInhalt", betreff: "WG: Info").zitat, "", "Weiterleitung bleibt ganz")
gleich(Zitat.trennen("Am 3. Mai treffen wir uns.\nBis dann").zitat, "", "Kein Zitat")

print("Aufbau")
let a1 = Mailaufbau(Knoten.lesen(Array("((\"TEXT\" \"HTML\" NIL NIL NIL \"7BIT\" 5 1 NIL NIL)(\"TEXT\" \"PLAIN\" NIL NIL NIL \"7BIT\" 5 1 NIL NIL)(\"MESSAGE\" \"RFC822\" NIL NIL NIL \"7BIT\" 5 (NIL) (\"TEXT\" \"PLAIN\" NIL NIL NIL \"7BIT\" 1 1) 3 NIL NIL NIL) \"MIXED\")".utf8))[0])
gleich(a1.lesbar.map(\.pfad), ["1", "2"], "HTML und angehängter Textfuß")
gleich(a1.anhaenge.map(\.titel), ["Weitergeleitete Mail.eml"], "angehängte Mail")

print("Übernahme aus Apple Mail")
let f = "\u{1F}", e = "\u{1E}"
let uebernommen = AppleMail.lesen(["iCloud", "max", "p01-imap.mail.me.com", "993", "Max B", "max@icloud.com max@me.com ", "missing value", "missing value"].joined(separator: f) + e
    + ["Verein", "max-verein", "mail.verein.example", "993", "Max B", "max@verein.example ", "smtp.verein.example", "587"].joined(separator: f) + e
    + ["Auf meinem Mac", "", "", "", "", "", "", ""].joined(separator: f) + e)
gleich(uebernommen.map(\.server), ["imap.mail.me.com", "mail.verein.example"], "Server")
gleich(uebernommen.map(\.versandserver), ["smtp.mail.me.com", "smtp.verein.example"], "Versand")
gleich(uebernommen.map(\.benutzer), ["", "max-verein"], "Benutzername nur, wenn er abweicht")
gleich(uebernommen[0].weitereAdressen, ["max@me.com"], "Alias")

print("Konto am Prüfserver")
var konto = Konto(adresse: "ich@beispiel.de", server: "localhost", port: 11430, versandserver: "localhost", versandport: 11465)
let pfad = NSTemporaryDirectory() + "pruefung-\(UUID().uuidString).sqlite"
let sp = try Postspeicher(pfad)
let eigene = Set(konto.eigeneAdressen)
do { _ = try await IMAPVerbindung.anmelden(konto, passwort: "falsch"); wahr(false, "falsches Passwort") }
catch { if case Mailfehler.anmeldung = error { wahr(true, "falsches Passwort wird erkannt") } else { wahr(false, "\(error)") } }
let ab = Abgleich(konto: konto, passwort: "test", speicher: sp, eigene: eigene)
let t0 = Date()
try await ab.lauf { _ in }
print("      \(sp.anzahl) Mails in \(String(format: "%.2f", Date().timeIntervalSince(t0))) s")
var leute = try sp.personen(eigene: eigene)
func person(_ a: String) -> Person? { leute.first { $0.adressen.contains(a) } }
gleich(person("erika@muster.de").map { [$0.empfangen, $0.gesendet] }, [9, 10], "Erika gezählt, Doppeltes einmal, Blindkopie dabei")
gleich(person("erika@muster.de")?.name, "Erika Müller", "Name")
gleich(person("joerg@verein.de")?.name, "Jörg Huber", "Name aus Latin-1-Kopf")
wahr(person("gewinn@spam.example") == nil && person("ich@beispiel.de") == nil, "Spam und ich selbst fehlen")
var v = try sp.verlauf(["erika@muster.de"])
gleich(v.count, 19, "Verlauf vollständig")
wahr(zip(v, v.dropFirst()).allSatisfy { $0.datum <= $1.datum }, "chronologisch")
gleich(v.prefix(4).map(\.vonMir), [false, true, false, true], "hin und her")
wahr(!v.contains { $0.betreff.contains("Entwurf") || $0.betreff.contains("Gelöscht") }, "ohne Entwürfe und Papierkorb")
gleich(try sp.verlauf(["joerg@verein.de"]).map(\.betreff), ["Kassenbericht für den Verein", "Kassenbericht"], "Betreff über zwei Kopfwörter")

let lader = Textlader(konto: konto, passwort: "test")
func laden(_ v: [Mailzeile]) async throws {
    for (o, z) in Dictionary(grouping: v.filter { $0.text == nil }, by: \.ordner) {
        let t = try await lader.texte(ordner: o, nummern: z.map(\.nummer))
        for m in z { if let e = t[m.nummer] { try sp.textAblegen(m.id, text: e.0, aufbau: e.1) } }
    }
}
// Zwei Aufrufe zugleich dürfen sich nicht ins Gespräch fallen.
async let eins: Void = laden(v)
async let zwei: Void = laden(try sp.verlauf(["erika.privat@post.de", "joerg@verein.de"]))
_ = try await (eins, zwei)
v = try sp.verlauf(["erika@muster.de"])
wahr(v.allSatisfy { $0.text != nil }, "alle Texte da")
let vertrag = v[2]
gleich(vertrag.text, "Prima, anbei der Vertrag und der Lageplan.\n\nErika", "Klartext bevorzugt")
gleich(vertrag.aufbau.anhaenge.map(\.titel), ["Mietvertrag für das Waldhaus – Entwurf.pdf", "Lageplan.png"], "Anhänge mit Umlaut im Namen")
wahr(vertrag.aufbau.hatHTML, "Original vorhanden")
let pdf = try await lader.teil(ordner: vertrag.ordner, nummer: vertrag.nummer, vertrag.aufbau.anhaenge[0])
gleich(pdf.count, 18 + 4000, "Anhang vollständig")
let kuchen = try sp.verlauf(["erika.privat@post.de"])[0]
gleich(kuchen.text, "Hallo Max,\n\nwer backt was?\n• Apfelkuchen – ich\n• Käsekuchen – Jörg\nGrüße\n> Alter Text", "reine HTML-Mail")
gleich(kuchen.aufbau.eingebettet.map(\.kennung), ["bild1"], "Bild im Text")
gleich(try sp.verlauf(["joerg@verein.de"])[0].text, "Hallo Max,\nder Kassenbericht ist fällig. Schöne Grüße", "Latin-1-Text")

print("Personen")
try sp.zusammenfassen(person("erika@muster.de")!, person("erika.privat@post.de")!)
leute = try sp.personen(eigene: eigene)
gleich(person("erika.privat@post.de")?.adressen.sorted(), ["erika.privat@post.de", "erika@muster.de"], "zusammengefasst")
gleich(try sp.verlauf(person("erika@muster.de")!.adressen).count, 20, "gemeinsamer Verlauf")
try sp.trennen(person("erika@muster.de")!)
gleich(try sp.personen(eigene: eigene).first { $0.id == "erika@muster.de" }?.adressen, ["erika@muster.de"], "wieder getrennt")

print("Versand")
var post = Ausgang(von: Adresse(name: "Max Bäcker", adresse: konto.adresse))
post.an = [Adresse(name: "Erika Müller", adresse: "erika@muster.de")]
post.blindkopie = [Adresse(name: "", adresse: "geheim@x.de")]
post.betreff = "Re: Schöne Grüße"
post.text = "Hallo,\n.Punktzeile\nGrüße"
post.bezug = ["<fest1@muster.de>"]
post.datum = iso.date(from: "2026-12-30T10:00:00Z")!
post.anhaenge = [Dateianhang(name: "Plan für März.txt", art: "text/plain", daten: Data("Inhalt äöü".utf8))]
wahr(!String(decoding: post.daten(mitBlindkopie: false), as: UTF8.self).contains("geheim@"), "Blindkopie bleibt geheim")
try await SMTP.senden(post, konto: konto, passwort: "test")
try await lader.ablegen(post.daten(mitBlindkopie: true), in: try sp.gesendetOrdner(konto.id)!)
try await ab.lauf { _ in }
v = try sp.verlauf(["erika@muster.de"])
try await laden(v)
let neu = try sp.verlauf(["erika@muster.de"]).last!
gleich(neu.betreff, "Re: Schöne Grüße", "Verschicktes im Verlauf")
gleich(neu.text, "Hallo,\n.Punktzeile\nGrüße", "Text angekommen")
gleich(neu.von.name, "Max Bäcker", "Absendername")
gleich(neu.aufbau.anhaenge.map(\.titel), ["Plan für März.txt"], "Anhang verschickt")
post.an = [Adresse(name: "", adresse: "unbekannt@x.de")]
do { try await SMTP.senden(post, konto: konto, passwort: "test"); wahr(false, "unbekannter Empfänger") }
catch { wahr(error.localizedDescription.contains("unbekannt@x.de"), "unbekannter Empfänger wird genannt") }

print("Suche")
func suche(_ t: String, _ mehr: (inout Suchanfrage) -> Void = { _ in }) throws -> [String] { var a = Suchanfrage(); a.text = t; a.aeltesteZuerst = true; mehr(&a); return try sp.suchen(a).mails.map(\.betreff) }
for (ordner, z) in Dictionary(grouping: try sp.ohneText(konto.id), by: \.ordner) {
    let t = try await lader.texte(ordner: ordner, nummern: z.map(\.nummer))
    for m in z { if let e = t[m.nummer] { try sp.textAblegen(m.id, text: e.0, aufbau: e.1) } }
}
let st = try sp.textstand()
gleich(st.mit, st.alle, "alle Texte geladen")
gleich(try suche("waldhaus vertrag"), ["AW: Sommerfest am Waldhaus"], "zwei Wörter, auch Anhang")
gleich(try suche("sekuch"), ["Kuchenliste"], "Wortteil mitten im Wort")
gleich(try suche("käsekuchen"), ["Kuchenliste"], "Umlaut")
gleich(try suche("KASEKUCHEN"), ["Kuchenliste"], "ohne Umlaut, groß")
gleich(try suche("\"bis Freitag\""), ["Sommerfest am Waldhaus"], "genaue Wortfolge")
gleich(try suche("\"Freitag bis\""), [], "falsche Folge")
gleich(try suche("Waldhaus -Vertrag"), ["Sommerfest am Waldhaus", "Re: Sommerfest am Waldhaus"], "Ausschluss")
gleich(try suche("apfelkuchen ODER kassenbericht"), ["Kuchenliste", "Kassenbericht für den Verein", "Kassenbericht"], "ODER")
gleich(try suche("mietvertrag") { $0.bereich = .anhang }, ["AW: Sommerfest am Waldhaus"], "nur Anhangnamen")
gleich(try suche("waldhaus") { $0.vonMir = true }, ["Re: Sommerfest am Waldhaus"], "nur von mir")
gleich(try suche("") { $0.person = "jörg huber" }.count, 2, "Person nach Namen")
gleich(try suche("") { $0.person = "joerg@verein.de"; $0.vonMir = true }, ["Kassenbericht"], "Person nach Adresse")
gleich(try suche("") { $0.nurAnhang = true }.count, 2, "nur mit Anhang")
gleich(try suche("waldhaus") { $0.ab = iso.date(from: "2026-09-02T12:00:00Z"); $0.bis = iso.date(from: "2026-09-03T03:00:00Z") }.count, 2, "Zeitraum")
for boese in ["\"", "-", "a\"b", "*", "ODER", "(x", "NEAR(", "betreff:x", "-x", "ab"] { _ = try suche(boese) }
wahr(true, "Sonderzeichen stören nicht")
gleich(try suche("gewonnen"), [], "Spam bleibt draußen")
gleich(Ausschnitt.bilden(String(repeating: "vorher ", count: 40) + "Fundstelle hier", ["fundstelle"]).hasSuffix("Fundstelle hier"), true, "Ausschnitt")

print("Papierkorb")
do {
    var mitKorb = ab; mitKorb.mitPapierkorb = true
    func lage(_ b: String) throws -> Mailzeile? { try sp.verlauf(["erika@muster.de"]).first { $0.betreff == b } }
    wahr(try lage("Gelöschte Mail") == nil, "abgeschaltet: nicht dabei")
    let vorher = try sp.verlauf(["erika@muster.de"]).count
    try await mitKorb.lauf { _ in }
    gleich(try sp.verlauf(["erika@muster.de"]).filter(\.imPapierkorb).map(\.betreff), ["Gelöschte Mail", "Gelöschte Antwort"], "markiert sind nur die gelöschten")
    gleich(try sp.verlauf(["erika@muster.de"]).count, vorher + 2, "auch Gelöschtes nur einmal")
    gleich(try lage("Sommerfest am Waldhaus")?.imPapierkorb, false, "zweite Kopie im Posteingang: nicht markiert")
    gleich(try suche("") { $0.nurPapierkorb = true }, ["Gelöschte Mail", "Gelöschte Antwort"], "Suche nur im Papierkorb")
    gleich(Abgleich.auswahl(["Papierkorb", "Papierkorb/Alt", "Papierkorbliste"].map { IMAPOrdner(antwort: Knoten.lesen(Array("LIST () \"/\" \"\($0)\"".utf8)))! }, mitPapierkorb: true).map(\.art), [.sonst, .papierkorb, .papierkorb], "Ordner im Papierkorb")
    // Erst mit MOVE, beim zweiten Mal bietet der Prüfserver nur noch COPY an.
    for (b, ziel) in [("Gelöschte Mail", "INBOX"), ("Gelöschte Antwort", "Gesendet")] {
        let m = try lage(b)!, weg = try sp.rueckweg(m)!
        gleich(weg.ziel, ziel, "\(b): Ziel")
        let l = Textlader(konto: konto, passwort: "test")
        do { try await l.zurueckholen(m.nummer, aus: m.ordner, gueltigkeit: weg.gueltigkeit + 1, nach: ziel); wahr(false, "fremde Nummer abgelehnt") } catch { wahr(true, "fremde Nummer abgelehnt") }
        try await l.zurueckholen(m.nummer, aus: m.ordner, gueltigkeit: weg.gueltigkeit, nach: ziel)
        try await mitKorb.lauf { _ in }
        let n = try lage(b)
        gleich(n?.imPapierkorb, false, "\(b): zurück"); gleich(n?.ordner, ziel, "\(b): im richtigen Ordner")
        let v = try await IMAPVerbindung.anmelden(konto, passwort: "test")
        _ = try await v.oeffnen(ziel)
        let flaggen = try await v.holen([n!.nummer], "FLAGS")[n!.nummer]?["FLAGS"]?.liste?.compactMap(\.string)
        gleich(flaggen, [], "\(b): ohne Löschmarke")
        gleich(try await v.oeffnen("Papierkorb").anzahl, b == "Gelöschte Mail" ? 2 : 1, "\(b): aus dem Papierkorb heraus")
        v.schliessen()
    }
    try await ab.lauf { _ in }
    gleich(try sp.verlauf(["erika@muster.de"]).filter(\.imPapierkorb).count, 0, "wieder abgeschaltet: weg")
}

print("Anbieter erkennen")
gleich(["a@gmx.de", "a@web.de", "a@arcor.de", "a@t-online.de"].map { Anbieter.fuer(adresse: $0)?.name }, ["GMX", "WEB.DE", "Vodafone / Arcor", "T-Online"], "an der Adresse")
gleich(["smtpin.rzone.de", "mx00.ionos.de", "mx01.kundenserver.de", "w0123456.kasserver.com", "aspmx.l.google.com", "firma-de.mail.protection.outlook.com", "boese-rzone.de"].map { Anbieter.fuer(posteingang: $0)?.name },
       ["STRATO", "IONOS (1&1)", "IONOS (1&1)", "ALL-INKL", "Gmail", "Outlook / Hotmail / Microsoft 365", nil], "am Posteingangsserver")
gleich(Anbieter.fuer(server: "")?.name, nil, "leerer Server ist kein Anbieter")
gleich(Anbieter.fuer(server: "w0123456.kasserver.com")?.name, "ALL-INKL", "ALL-INKL am Server")
gleich(Anbietersuche.lesen([0, 5, 6] + Array("smtpin".utf8) + [5] + Array("rzone".utf8) + [2] + Array("de".utf8) + [0])?.1, "smtpin.rzone.de", "Maileintrag lesen")
gleich(Anbietersuche.lesen([0, 5, 60, 1])?.1, nil, "kaputter Maileintrag")
gleich(Set(Anbieter.alle.map(\.name)).count, Anbieter.alle.count, "jeder Anbieter einmal")

print("Apple Mail startet noch")
do {
    var folge: [AppleMail.Antwort] = [.fehler(-1708), .fehler(-600), .text("")]
    gleich(try await AppleMail.konten(pause: .zero) { folge.removeFirst() }.count, 0, "fragt erneut, bis Mail antwortet"); gleich(folge.count, 0, "alle Versuche gebraucht")
    for (n, soll) in [(-1743, 1), (-2753, 1), (-1708, 15)] {
        var fragen = 0
        do { _ = try await AppleMail.konten(pause: .zero) { fragen += 1; return .fehler(n) }; wahr(false, "Fehler \(n) gemeldet") } catch { gleich(fragen, soll, "Fehler \(n): \(soll) Versuch(e)") }
    }
}

print("Als PDF sichern")
do {
    let ziel = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("pdf-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: ziel, withIntermediateDirectories: true)
    func mail(_ betreff: String, _ text: String?) -> Mailzeile {
        Mailzeile(id: 1, konto: "k", ordner: "INBOX", nummer: 1, kennung: "<1@x>", bezuege: "", datum: iso.date(from: "2026-11-13T23:30:00Z")!, betreff: betreff,
                  von: Adresse(name: "Erika Müller", adresse: "erika@muster.de"), an: [Adresse(name: "Max", adresse: "ich@beispiel.de")], kopie: [], antwortAn: [], vonMir: false, text: text, aufbau: Mailaufbau())
    }
    let berlin = TimeZone(identifier: "Europe/Berlin")!
    gleich(Mailpdf.name(mail("Re: Plan A/B: \"neu\"?", ""), zone: berlin), "2026-11-14 Erika Müller - Re Plan A B neu", "Dateiname, Datum nach Ortszeit")
    gleich(Mailpdf.name(mail("", ""), zone: berlin), "2026-11-14 Erika Müller - (ohne Betreff)", "Dateiname ohne Betreff")
    wahr(Mailpdf.name(mail(String(repeating: "ä🎉", count: 200), "")).utf8.count <= 180, "langer Betreff gekürzt")
    gleich(mail("AW: Re: WG: Sommerfest", "").gespraech, mail("Sommerfest", "").gespraech, "dasselbe Gespräch")
    let langer = (1...400).map { "Zeile \($0): Grüße aus Köln 🎉" }.joined(separator: "\n")
    let a = try Mailpdf.ablegen(mail("Fest", langer), in: ziel), b = try Mailpdf.ablegen(mail("Fest", "anders"), in: ziel)
    wahr(a != b && b.lastPathComponent.hasSuffix(" (2).pdf"), "gleicher Name überschreibt nichts")
    let p = PDFDocument(url: a)!, inhalt = p.string ?? ""
    wahr(p.pageCount > 5, "mehrere Seiten (\(p.pageCount))")
    wahr((1...400).allSatisfy { inhalt.contains("Zeile \($0): Grüße aus Köln") }, "kein Text geht am Seitenumbruch verloren")
    wahr(inhalt.contains("erika@muster.de") && inhalt.contains("Seite 1 von \(p.pageCount)"), "Kopf und Seitenzahl")
    let x = Mailpdf.name(mail("Fest", ""), anhang: "../Plan: neu.final.pdf", zone: berlin)
    gleich(x.stamm + "|" + x.endung, "2026-11-14 Erika Müller - Fest - .. Plan neu.final|pdf", "Anhangname, kein Ausbruch aus dem Ordner")
    wahr(Mailpdf.name(mail(String(repeating: "ä", count: 200), ""), anhang: String(repeating: "ö", count: 200) + ".docx").stamm.utf8.count < 230, "langer Anhangname gekürzt")
    let an1 = try Mailpdf.ablegen(Data([1]), anhang: "a.txt", zu: mail("Fest", ""), in: ziel), an2 = try Mailpdf.ablegen(Data([2]), anhang: "a.txt", zu: mail("Fest", ""), in: ziel)
    let zuerst = try Data(contentsOf: an1); wahr(an1 != an2 && zuerst == Data([1]), "gleichnamige Anhänge bleiben beide")
    let druck = PDFDocument(data: Mailpdf.daten([mail("Eins", langer), mail("Zwei", "kurz")]))!
    wahr(druck.pageCount == p.pageCount + 1 && druck.page(at: druck.pageCount - 1)?.string?.contains("Seite 1 von 1") == true, "Druck: jede Mail auf neuer Seite")
    if let merken = ProcessInfo.processInfo.environment["PDF_BEHALTEN"] { try? FileManager.default.copyItem(atPath: a.path, toPath: merken) }
}

print("Threads")
do {
    let v = try sp.verlauf(["erika@muster.de"]), t = Thema(name: "Sommerfest", kennungen: Set(v.prefix(3).map(\.kennung)))
    try sp.themaSichern(t)
    gleich(try sp.themen(), [t], "gespeichert und unverändert gelesen")
    let neuer = Thema(id: t.id, name: "Fest", kennungen: [], geaendert: t.geaendert + 1, geloescht: true), anderer = Thema(name: "B", kennungen: ["x"])
    var p = Thema.abgleich(hier: [t], dort: [neuer, anderer])
    gleich(Set(p.uebernehmen), [neuer, anderer], "jüngere Änderung und Neues übernehmen"); gleich(p.hochladen, [], "nichts Älteres hochladen")
    p = Thema.abgleich(hier: [neuer], dort: [t]); gleich(p.uebernehmen, [], "Gelöschtes kommt nicht zurück"); gleich(p.hochladen, [neuer], "Löschung weitergeben")
    p = Thema.abgleich(hier: [t], dort: [t]); wahr(p.uebernehmen.isEmpty && p.hochladen.isEmpty, "gleicher Stand: nichts zu tun")
    let ueber = try JSONDecoder().decode(Thema.self, from: JSONEncoder().encode(t)); gleich(ueber, t, "Zeitpunkt übersteht das Übertragen")

    print("Verlauf als ein PDF")
    var mails = Array(v.prefix(5)).shuffled()
    let titel = Verlaufstitel(titel: "Sommer/Fest", mit: "Erika Müller")
    gleich(Verlaufspdf.name(mails, titel, zone: TimeZone(identifier: "Europe/Berlin")!).hasPrefix("2026-09-01 bis 2026-"), true, "Dateiname mit Zeitraum")
    wahr(!Verlaufspdf.name(mails, titel).contains("/"), "Dateiname ohne Schrägstrich")
    let text = PDFDocument(data: Verlaufspdf.daten(mails, titel))!.string ?? ""
    let orte = ["Rückmeldung", "am 12. September frei", "anbei der Vertrag", "hier ist er zurück"].map { text.range(of: $0)?.lowerBound }
    wahr(orte.allSatisfy { $0 != nil } && orte.compactMap { $0 } == orte.compactMap { $0 }.sorted(), "älteste zuerst, auch wenn anders ausgewählt")
    wahr(text.contains("5 Nachrichten") && text.contains("Tag") && text.contains("Mietvertrag für das Waldhaus"), "Kopf, Abstand und Anhänge")
    wahr(!text.contains("können wir das Waldhaus mieten?"), "Zitat fällt weg")
    mails[0].text = (1...300).map { "Zeile \($0): Grüße" }.joined(separator: "\n")
    let lang = PDFDocument(data: Verlaufspdf.daten(mails, titel))!, inhalt = lang.string ?? ""
    wahr((1...300).allSatisfy { inhalt.contains("Zeile \($0): Grüße") }, "langer Text geht am Seitenumbruch nicht verloren (\(lang.pageCount) Seiten)")
    wahr(inhalt.contains("Seite 1 von \(lang.pageCount)"), "Seitenzahl")
    if let merken = ProcessInfo.processInfo.environment["PDF_BEHALTEN"] { try Verlaufspdf.daten(mails, titel).write(to: URL(fileURLWithPath: merken + "-verlauf.pdf")) }
}

print("Benachrichtigen")
do {
    let v = try sp.verlauf(["erika@muster.de"]), t = Thema(name: "Fest", kennungen: ["<fest1@muster.de>"])
    var m = Meldung(adressen: ["erika@muster.de"], seit: .distantPast)
    func neu(_ betreff: String, _ text: String = "", bezug: String = "") -> Mailzeile { var z = v[0]; z.kennung = "<neu@x>"; z.betreff = betreff; z.text = text; z.bezuege = bezug; return z }
    func passt(_ z: Mailzeile, _ themen: [Thema] = [t]) throws -> Bool { try Meldefilter(m, themen: themen, speicher: sp).passt(z) }
    gleich(try passt(neu("Ganz anderes")), true, "ohne Filter: alles")
    m.nurThemen = true; m.threads = [t.id]
    gleich(try passt(neu("Ganz anderes", "Hallo")), false, "anderes Thema bleibt stumm")
    gleich(try passt(neu("AW: Re: Sommerfest am Waldhaus")), true, "gleicher Betreff")
    gleich(try passt(neu("Neuer Betreff", bezug: "<a@b> <fest1@muster.de>\r\n <c@d>")), true, "Antwort auf eine Mail des Threads")
    m.worte = "Mietvertrag, Kaution"
    gleich(try passt(neu("Noch etwas", "wegen der kaution")), true, "Stichwort im Text")
    gleich(try passt(neu("Noch etwas", "Hallo\n\nAm 01.09.2026 um 09:00 schrieb Max <ich@beispiel.de>:\n\n> Kaution")), false, "Stichwort nur im Zitat zählt nicht")
    m.ohne = "Werbung"
    gleich(try passt(neu("Sommerfest am Waldhaus", "Werbung")), false, "Ausschluss geht vor")
    m.worte = ""; m.ohne = ""
    gleich(try passt(neu("Ganz anderes"), []), true, "Thread aufgelöst: lieber alles melden")
    let offen = try sp.ungemeldete(["erika@muster.de"], seit: .distantPast)
    wahr(offen.count > 5 && offen.allSatisfy { !$0.vonMir }, "nur Erhaltene (\(offen.count))")
    try sp.erledigt(offen.dropLast().map(\.kennung))
    gleich(try sp.ungemeldete(["erika@muster.de"], seit: .distantPast).map(\.kennung), [offen.last!.kennung], "jede nur einmal")
    gleich(try sp.ungemeldete(["erika@muster.de"], seit: .distantFuture).count, 0, "Älteres nicht")
    gleich(try sp.ungemeldete([], seit: .distantPast).count, 0, "ohne Adresse nichts")

    // Regeln auf allen Geräten.
    let alt = #"{"id":"A","adressen":["a@x"],"seit":100,"nurThemen":false,"threads":[],"worte":"","ohne":""}"#
    let a = try JSONDecoder().decode(Meldung.self, from: Data(alt.utf8))
    wahr(a.geaendert == a.seit && !a.geloescht, "Regel aus 1.0.7 lesbar")
    var aus = a; aus.geloescht = true; aus.geaendert += 10
    gleich(Meldung.vereint([a], [aus]), [aus], "anderswo abgeschaltet")
    gleich(Meldung.vereint([aus], [a]), [aus], "kommt nicht zurück")
    let b = Meldung(adressen: ["a@x", "b@x"])
    let v1 = Meldung.vereint([a], [b]), v2 = Meldung.vereint([b], [a])
    gleich(v1.filter { !$0.geloescht }, [b], "je Person nur die jüngste Regel")
    gleich(Set(v1), Set(v2), "beide Geräte kommen zum selben Ergebnis")
    gleich(Set(Meldung.vereint(v1, v2)), Set(v1), "danach Ruhe")
    gleich(try JSONDecoder().decode(Meldung.self, from: JSONEncoder().encode(aus)), aus, "hin und zurück")

    // Horchen: Der Server sagt Bescheid, sobald etwas eintrifft.
    let h = try await IMAPVerbindung.anmelden(konto, passwort: "test")
    _ = try await h.oeffnen("INBOX")
    for runde in 1...2 {
        let beginn = Date()
        let sender = Task {
            try await Task.sleep(for: .milliseconds(600))
            var p = Ausgang(von: Adresse(name: "", adresse: "horch@muster.de")); p.an = [Adresse(name: "", adresse: "ich@beispiel.de")]
            p.betreff = "Horch"; p.text = "x"; p.datum = Date()
            try await SMTP.senden(p, konto: konto, passwort: "test")
        }
        try await h.horchen()
        let t = Date().timeIntervalSince(beginn)
        wahr(t > 0.5 && t < 5, "neue Mail sofort bemerkt (\(runde))")
        try await sender.value
    }
    wahr(try await h.alleNummern().count > 2, "Leitung danach weiter brauchbar")
    await h.abmelden()

    // Eine gelesene und eine ungelesene Mail treffen ein.
    for gelesen in [true, false] {
        var p = Ausgang(von: Adresse(name: "Erika Müller", adresse: "erika@muster.de")); p.an = [Adresse(name: "", adresse: "ich@beispiel.de")]
        p.betreff = gelesen ? "X-Gelesen" : "Ungelesen"; p.text = "Hallo"; p.datum = Date()
        try await SMTP.senden(p, konto: konto, passwort: "test")
    }
    var eingang = ab; eingang.nurEingang = true
    let vorher = try sp.verlauf(["erika@muster.de"]).count
    try await eingang.lauf { _ in }
    gleich(try sp.verlauf(["erika@muster.de"]).count, vorher + 2, "nur Posteingang: Neues kommt, der Rest bleibt")
    let da = try sp.ungemeldete(["erika@muster.de"], seit: Date() - 3600)
    gleich(Set(da.map(\.betreff)), ["X-Gelesen", "Ungelesen"], "beide als neu erkannt")
    let schon = try await Textlader(konto: konto, passwort: "test").gelesen(ordner: "INBOX", nummern: da.map(\.nummer))
    gleich(da.filter { schon.contains($0.nummer) }.map(\.betreff), ["X-Gelesen"], "anderswo Gelesenes erkannt")
}

print("Konten auf allen Geräten")
do {
    let a = Konto(id: "a", adresse: "ich@beispiel.de"), b = Konto(id: "b", adresse: "Ich@Beispiel.de"), c = Konto(id: "c", adresse: "zwei@beispiel.de")
    let t = Date(timeIntervalSince1970: 1000), spaeter = Date(timeIntervalSince1970: 2000)
    func g(_ k: Konto, _ z: Date, weg: Bool = false) -> GeteiltesKonto { GeteiltesKonto(konto: weg ? Konto(id: k.id) : k, passwort: weg ? "" : "p", geaendert: z, geloescht: weg) }
    func plan(_ hier: [Konto], _ z: [String: Date], _ dort: [GeteiltesKonto]) -> Kontenabgleich { Kontenabgleich(hier: hier, zeiten: z, dort: dort) }
    gleich(plan([], [:], [g(a, t), g(c, t)]).uebernehmen.map(\.konto.id), ["a", "c"], "neues Gerät übernimmt alle")
    gleich(plan([a], ["a": t], []).hochladen, ["a"], "fehlender Eintrag wird ergänzt")
    gleich(plan([a], ["a": t], []).entfernen, [], "fehlender Eintrag löscht nichts")
    gleich(plan([a], ["a": t], [g(a, t)]) == plan([], [:], []), true, "gleicher Stand: nichts zu tun")
    gleich(plan([a], ["a": t], [g(a, spaeter)]).uebernehmen.count, 1, "neuere Fassung von dort")
    gleich(plan([a], ["a": spaeter], [g(a, t)]).hochladen, ["a"], "neuere Fassung von hier")
    gleich(plan([a], ["a": t], [g(a, spaeter, weg: true)]).entfernen, ["a"], "anderswo gelöscht")
    gleich(plan([], [:], [g(a, t, weg: true)]).uebernehmen.count, 0, "Gelöschtes kommt nicht zurück")
    // Dasselbe Postfach auf zwei Geräten angelegt: Beide enden bei „a“.
    gleich(plan([b], ["b": t], [g(a, t)]).ersetzt, ["b"], "doppelt angelegt: b weicht")
    gleich(plan([b], ["b": t], [g(a, t)]).uebernehmen.map(\.konto.id), ["a"], "doppelt angelegt: a kommt")
    let p = plan([a], ["a": t], [g(b, spaeter)])
    gleich(p.hochladen, ["a"], "doppelt angelegt: a bleibt"); gleich(p.uebernehmen.count, 0, "doppelt angelegt: b kommt nicht")
    gleich(try JSONDecoder().decode(GeteiltesKonto.self, from: JSONEncoder().encode(g(a, Date()))).konto, a, "Eintrag übersteht das Ablegen")
}

print("Große Menge")
let viele = try Postspeicher(NSTemporaryDirectory() + "pruefung-\(UUID().uuidString).sqlite")
let o = try viele.ordner(konto: "k", IMAPOrdner(antwort: Knoten.lesen(Array("LIST () \"/\" \"INBOX\"".utf8)))!)
var t1 = Date()
try viele.aufnehmen(ordner: o.id, gesendet: false, eigene: eigene, (1...100_000).map { i in
    (i, Kopf(Array((i % 3 == 0 ? "From: ich@beispiel.de\r\nTo: P \(i % 2000) <p\(i % 2000)@x.de>" : "From: P \(i % 2000) <p\(i % 2000)@x.de>\r\nTo: ich@beispiel.de").utf8) + Array("\r\nSubject: Nr \(i)\r\nMessage-ID: <\(i)@x>\r\nDate: Tue, 3 Mar 2026 10:12:00 +0100\r\n\r\n".utf8)), nil) })
print("      100.000 aufgenommen: \(String(format: "%.1f", Date().timeIntervalSince(t1))) s"); t1 = Date()
gleich(try viele.personen(eigene: eigene).count, 2000, "Personen"); print("      \(String(format: "%.2f", Date().timeIntervalSince(t1))) s"); t1 = Date()
gleich(try viele.verlauf(["p7@x.de"]).count, 50, "Verlauf"); print("      \(String(format: "%.3f", Date().timeIntervalSince(t1))) s")

t1 = Date()
var ga = Suchanfrage(); ga.text = "nr 777"
gleich(try viele.suchen(ga).gesamt, 280, "Suche in 100.000"); print("      \(String(format: "%.2f", Date().timeIntervalSince(t1))) s")
t1 = Date(); try viele.kontoEntfernen("k"); ga.text = "nr"
gleich(try viele.suchen(ga).gesamt, 0, "Konto entfernt, Volltext leer"); print("      \(String(format: "%.1f", Date().timeIntervalSince(t1))) s")

print(fehler == 0 ? "\nAlles in Ordnung." : "\n\(fehler) FEHLER")
exit(fehler == 0 ? 0 : 1)
