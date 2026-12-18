// Prüft den Rechnungsleser an nachgebauten Arztrechnungen — ohne iPhone.
//
// Aufruf (Linux oder Mac, Swift 6):   sh BelegmappeiOS/Tests/pruefen.sh
//
// Die Texte sind so geschrieben, wie die Texterkennung sie zeilenweise
// liefert: Spalten einer Tabellenzeile stehen in EINER Zeile, durch
// Leerzeichen getrennt; Kopf, Anschrift und Fußzeile je für sich.

import Foundation

var fehler = 0
var geprueft = 0

func erwarte<T: Equatable>(_ name: String, _ ist: T?, _ soll: T?, _ fall: String) {
    geprueft += 1
    if ist != soll {
        fehler += 1
        print("✗ \(fall) – \(name): erwartet \(soll.map { "\($0)" } ?? "nil"), gelesen \(ist.map { "\($0)" } ?? "nil")")
    }
}

let heute = Kalendertag(jahr: 2026, monat: 12, tag: 17)!
func tag(_ t: Int, _ m: Int, _ j: Int) -> Kalendertag { Kalendertag(jahr: j, monat: m, tag: t)! }

// MARK: 1. Internist, Rechnung direkt von der Praxis

let internist = """
Dr. med. Andreas Huber · Facharzt für Innere Medizin · Leopoldstr. 12 · 80802 München
Herrn
Thomas Beispiel
Musterweg 5
81375 München
Dr. med. Andreas Huber
Facharzt für Innere Medizin
Telefon 089 123456
München, den 03.12.2026
Rechnung Nr. 2026-1187
Patient: Thomas Beispiel, geb. 14.05.1975
Diagnose: Hypertonie, Verdacht auf Fettleber
Datum GOÄ Leistung Faktor Betrag
12.11.2026 1 Beratung, auch telefonisch 2,3 10,72
12.11.2026 7 Vollständige körperliche Untersuchung 2,3 21,45
12.11.2026 410 Ultraschalluntersuchung eines Organs 2,3 26,81
12.11.2026 250 Blutentnahme 1,8 4,20
19.11.2026 651 EKG in Ruhe 1,8 14,75
Rechnungsbetrag 77,93 €
Bitte überweisen Sie den Betrag innerhalb von 30 Tagen nach Erhalt der Rechnung.
Bankverbindung: Stadtsparkasse München IBAN DE89 3704 0044 0532 0130 00 BIC COBADEFFXXX
"""

var v = Rechnungsleser.lesen(internist, heute: heute)
erwarte("Aussteller", v.aussteller, "Dr. med. Andreas Huber", "Internist")
erwarte("Abrechnungsstelle", v.abrechnungsstelle, nil, "Internist")
erwarte("Datum", v.rechnungsdatum, tag(3, 12, 2026), "Internist")
erwarte("Nummer", v.rechnungsnummer, "2026-1187", "Internist")
erwarte("Betrag", v.betragCent, 7793, "Internist")
erwarte("Frist", v.zahlungsfristTage, 30, "Internist")
erwarte("Fällig", v.faelligAm, tag(2, 1, 2027), "Internist")
erwarte("angenommen", v.faelligAngenommen, false, "Internist")
erwarte("IBAN", v.iban, "DE89 3704 0044 0532 0130 00", "Internist")
erwarte("BIC", v.bic, "COBADEFFXXX", "Internist")
erwarte("Patient", v.patient, "Thomas Beispiel", "Internist")
erwarte("Behandlung", v.behandlung, "12.11.2026 – 19.11.2026", "Internist")
erwarte("Leistung", v.leistung, "Innere Medizin: Beratung, Untersuchung, Labor, Ultraschall", "Internist")

// MARK: 2. Über eine privatärztliche Verrechnungsstelle

let pvs = """
PVS bayern GmbH · Arnulfstraße 31 · 80636 München
Frau
Sabine Beispiel
Musterweg 5
81375 München
Rechnungsdatum Rechnungsnummer Kundennummer
28.11.2026 R-55120934 774512
Liquidation für ärztliche Leistungen
Leistungserbringer: Dr. med. Petra Wolf, Hautärztin
Behandelte Person: Sabine Beispiel
Behandlungszeitraum: 04.11.2026 - 04.11.2026
Ziffer Bezeichnung Anzahl Faktor EUR
1 Beratung 1 2,3 10,72
750 Auflichtmikroskopie (Dermatoskopie) 1 2,3 30,83
Gesamtbetrag 41,55 EUR
Zahlbar bis zum 28.12.2026 ohne Abzug.
Zahlungsempfänger: PVS bayern GmbH
IBAN: DE20 7002 0270 0000 1234 56   BIC: HYVEDEMMXXX
"""

v = Rechnungsleser.lesen(pvs, heute: heute)
erwarte("Aussteller", v.aussteller, "Dr. med. Petra Wolf", "PVS")
erwarte("Abrechnungsstelle", v.abrechnungsstelle, "PVS bayern GmbH", "PVS")
erwarte("Datum", v.rechnungsdatum, tag(28, 11, 2026), "PVS")
erwarte("Nummer", v.rechnungsnummer, "R-55120934", "PVS")
erwarte("Betrag", v.betragCent, 4155, "PVS")
erwarte("Fällig", v.faelligAm, tag(28, 12, 2026), "PVS")
erwarte("Empfänger", v.empfaenger, "PVS bayern GmbH", "PVS")
erwarte("Patient", v.patient, "Sabine Beispiel", "PVS")
erwarte("Behandlung", v.behandlung, "04.11.2026", "PVS")
erwarte("Leistung", v.leistung, "Beratung, Hautkrebsvorsorge", "PVS")

// MARK: 3. Zahnarzt, Datum ausgeschrieben, Zahlungsziel ohne Angabe

let zahnarzt = """
Zahnarztpraxis Dr. Lena Brandt
Hauptstraße 8, 82110 Germering
Tel. 089 8402211
Herrn
Max Beispiel
Musterweg 5
81375 München
Germering, 10. Dezember 2026
Liquidation Nr. 6634
Leistungen nach GOZ
05.12.26 1040 Professionelle Zahnreinigung 28 Zähne 3,5 88,48
05.12.26 0010 Eingehende Untersuchung 2,3 12,94
Zwischensumme 101,42
Summe 101,42 EUR
IBAN DE12 5001 0517 0648 4898 90
"""

v = Rechnungsleser.lesen(zahnarzt, heute: heute)
erwarte("Aussteller", v.aussteller, "Zahnarztpraxis Dr. Lena Brandt", "Zahnarzt")
erwarte("Datum", v.rechnungsdatum, tag(10, 12, 2026), "Zahnarzt")
erwarte("Nummer", v.rechnungsnummer, "6634", "Zahnarzt")
erwarte("Betrag", v.betragCent, 10142, "Zahnarzt")
erwarte("Fällig", v.faelligAm, tag(9, 1, 2027), "Zahnarzt")
erwarte("angenommen", v.faelligAngenommen, true, "Zahnarzt")
erwarte("IBAN", v.iban, "DE12 5001 0517 0648 4898 90", "Zahnarzt")
erwarte("Behandlung", v.behandlung, "05.12.2026", "Zahnarzt")
erwarte("Leistung", v.leistung, "Untersuchung, Zahnreinigung", "Zahnarzt")

// MARK: 4. Labor, OCR-Fehler in der IBAN (O statt 0)

let labor = """
Labor Dr. Schreiber MVZ GmbH
Medizinisches Versorgungszentrum für Laboratoriumsmedizin
Rechnung
Rg.-Nr.: L 2611-0452 Datum: 01.12.2026
Patient: Max Beispiel
Einsender: Dr. med. Andreas Huber
3550 Blutbild 1,15 4,02
3561 CRP 1,15 10,05
4030 TSH 1,15 16,76
Zu zahlender Betrag: 30,83 €
Bitte begleichen Sie die Rechnung binnen 14 Tagen.
IBAN DE89 37O4 OO44 O532 O13O OO
"""

v = Rechnungsleser.lesen(labor, heute: heute)
erwarte("Aussteller", v.aussteller, "Labor Dr. Schreiber MVZ GmbH", "Labor")
erwarte("Datum", v.rechnungsdatum, tag(1, 12, 2026), "Labor")
erwarte("Betrag", v.betragCent, 3083, "Labor")
erwarte("Frist", v.zahlungsfristTage, 14, "Labor")
erwarte("Fällig", v.faelligAm, tag(15, 12, 2026), "Labor")
erwarte("IBAN", v.iban, "DE89 3704 0044 0532 0130 00", "Labor")
erwarte("Leistung", v.leistung, "Labor", "Labor")

// MARK: 5. Privatrezept mit Taxe der Apotheke

let rezept = """
Privatrezept
Herrn
Thomas Beispiel
Musterweg 5
81375 München
Rp.
Ibuprofen 600 mg 50 Stück N2
Pantoprazol 20 mg 30 Stück
Dr. med. Andreas Huber
Facharzt für Innere Medizin
Leopoldstr. 12 · 80802 München
München, den 08.12.2026
Löwen-Apotheke · Marktplatz 3 · 80331 München
Abgabedatum 09.12.2026
PZN 01016070 18,45
PZN 01117932 21,03
Gesamt-Brutto 39,48
"""

v = Rechnungsleser.lesen(rezept, heute: heute)
erwarte("Apotheke", v.apotheke, true, "Rezept")
erwarte("Apothekenname", v.aussteller, "Löwen-Apotheke", "Rezept")
erwarte("Verordnet", v.verordnetVon, "Dr. med. Andreas Huber", "Rezept")
erwarte("Betrag", v.betragCent, 3948, "Rezept")
erwarte("kein Ziel", v.faelligAm, nil, "Rezept")
erwarte("keine Mahnung", v.mahnung, false, "Rezept")
erwarte("Arzneimittel aus Rp.", v.leistung, "Ibuprofen 600 mg, Pantoprazol 20 mg", "Rezept")

// Stempel des Hausarztes mit „Akupunktur" (Ansage des Nutzers, 1.0.18):
// Das ist sein Angebot, nicht das Gekaufte.
let stempelRezept = """
Privatrezept
Rp.
Amoxicillin 1000 mg 20 Stück N2
Dr. med. Petra Sommer
Allgemeinmedizin · Akupunktur · Naturheilverfahren
Ahornweg 2 · 48143 Münster
Münster, den 10.12.2026
Apotheke am Dom
PZN 04567890 14,20
"""
v = Rechnungsleser.lesen(stempelRezept, heute: heute)
erwarte("kein Akupunktur", v.leistung, "Amoxicillin 1000 mg", "Rezept mit Stempel")
erwarte("Verordnet", v.verordnetVon?.contains("Sommer"), true, "Rezept mit Stempel")
let ohneRp = Rechnungsleser.lesen("Dr. med. Petra Sommer\nAllgemeinmedizin · Akupunktur\nBetrag 14,20 €", heute: heute, apotheke: true)
erwarte("gewählt Apotheke → Apotheke", ohneRp.apotheke, true, "Rezept mit Stempel")
erwarte("ohne Rp. → Arzneimittel", ohneRp.leistung, "Arzneimittel", "Rezept mit Stempel")
let kiAkupunktur = Lesevorschlag()
var kiA = kiAkupunktur; kiA.leistung = "Akupunktur"
erwarte("KI überschreibt Apotheke nicht", KILeser.vereinen(regeln: v, ki: kiA).leistung, "Amoxicillin 1000 mg", "Rezept mit Stempel")

// MARK: 6. Kassenbon einer Apotheke

let bon = """
Apotheke am Rathaus
Rathausplatz 1, 48143 Münster
Tel. 0251 123456
Nasenspray 0,1% 1 x 4,95
Vitamin D3 1000 IE 1 x 12,90
SUMME EUR 17,85
Gegeben BAR 20,00
Rückgeld 2,15
17.12.2026 10:42 Bon 4471
"""

v = Rechnungsleser.lesen(bon, heute: heute)
erwarte("Arzneimittel vom Bon", v.leistung, "Nasenspray 0,1%, Vitamin D3 1000 IE", "Bon")
erwarte("Apotheke", v.apotheke, true, "Bon")
erwarte("Apothekenname", v.aussteller, "Apotheke am Rathaus", "Bon")
erwarte("Betrag", v.betragCent, 1785, "Bon")
erwarte("Datum", v.rechnungsdatum, tag(17, 12, 2026), "Bon")

// MARK: 7. Mahnung zur Rechnung des Internisten

let mahnung = """
Dr. med. Andreas Huber · Facharzt für Innere Medizin · Leopoldstr. 12 · 80802 München
Herrn
Thomas Beispiel
Musterweg 5
81375 München
München, den 10.01.2027
2. Mahnung
Rechnung Nr. 2026-1187 vom 03.12.2026
Leider konnten wir bis heute keinen Zahlungseingang feststellen.
Rechnungsbetrag 77,93 €
Mahngebühr 5,00 €
Offener Betrag 82,93 €
Bitte überweisen Sie den Betrag bis zum 24.01.2027.
IBAN DE89 3704 0044 0532 0130 00
"""

let morgen = Kalendertag(jahr: 2027, monat: 1, tag: 12)!
v = Rechnungsleser.lesen(mahnung, heute: morgen)
erwarte("Mahnung", v.mahnung, true, "Mahnung")
erwarte("Stufe", v.mahnstufe, 2, "Mahnung")
erwarte("Gebühr", v.mahngebuehrCent, 500, "Mahnung")
erwarte("Frist", v.faelligAm, tag(24, 1, 2027), "Mahnung")
erwarte("Nummer", v.rechnungsnummer, "2026-1187", "Mahnung")

let hinweis = Rechnungsleser.lesen(internist, heute: heute)
erwarte("Rechnung ist keine Mahnung", hinweis.mahnung, false, "Mahnung")

// MARK: 8. Doppelt erfasst? Bekannte Empfänger?

let thomas = UUID()
let lena = UUID()
func rechnung(_ person: UUID, _ aussteller: String, _ nummer: String, _ datum: Kalendertag, _ cent: Int,
              iban: String = "", empfaenger: String = "") -> Rechnung {
    var r = Rechnung(personID: person)
    r.aussteller = aussteller
    r.rechnungsnummer = nummer
    r.rechnungsdatum = datum
    r.betragCent = cent
    r.iban = iban
    r.empfaenger = empfaenger
    return r
}

let alt = rechnung(thomas, "Dr. med. Andreas Huber", "2026-1187", tag(3, 12, 2026), 7793,
                   iban: "DE89 3704 0044 0532 0130 00", empfaenger: "Dr. med. Andreas Huber")
let drk = rechnung(thomas, "DRK Blutspendedienst West", "B-99812", tag(2, 11, 2026), 4500,
                   iban: "DE02 1203 0000 0000 2020 51", empfaenger: "Deutsches Rotes Kreuz Blutspendedienst")
let bestand = [alt, drk]

// Dieselbe Rechnung noch einmal gescannt
var nochmal = rechnung(thomas, "Dr. med. Andreas Huber", "2026-1187", tag(3, 12, 2026), 7793)
var fund = Abgleich.doppelt(nochmal, text: "", mahnung: false, in: bestand)
erwarte("Duplikat", fund?.rechnungID, alt.id, "Doppelt")
erwarte("Duplikat Grund", fund?.grund, .gleicheNummer, "Doppelt")
erwarte("Duplikat keine Mahnung", fund?.wohlMahnung, false, "Doppelt")

// Nummer schlecht erkannt, aber gleiche Angaben
nochmal.rechnungsnummer = "2O26-1l87"
fund = Abgleich.doppelt(nochmal, text: "", mahnung: false, in: bestand)
erwarte("Angaben", fund?.grund, .gleicheAngaben, "Doppelt")

// Die Mahnung: neues Datum, höherer Betrag, alte Nummer steht im Text
let gemahnt = rechnung(thomas, "Dr. med. Andreas Huber", "", tag(10, 1, 2027), 8293)
fund = Abgleich.doppelt(gemahnt, text: mahnung, mahnung: true, in: bestand)
erwarte("Mahnung gefunden", fund?.rechnungID, alt.id, "Doppelt")
erwarte("Mahnung mehr", fund?.mehrCent, 500, "Doppelt")
erwarte("Mahnung erkannt", fund?.wohlMahnung, true, "Doppelt")

// Gleiche Angaben, aber andere Person: zwei Kinder, eine Impfung — kein Duplikat
let geschwister = rechnung(lena, "Dr. med. Andreas Huber", "", tag(3, 12, 2026), 7793)
erwarte("andere Person", Abgleich.doppelt(geschwister, text: "", mahnung: false, in: bestand)?.rechnungID, nil, "Doppelt")

// Zu großer Abstand im Betrag: eine andere Rechnung
let andere = rechnung(thomas, "Dr. med. Andreas Huber", "", tag(3, 12, 2026), 24000)
erwarte("anderer Betrag", Abgleich.doppelt(andere, text: "", mahnung: false, in: bestand)?.rechnungID, nil, "Doppelt")

// Empfängerbuch
let buch = Abgleich.empfaengerbuch(bestand)
erwarte("Buch", buch.count, 2, "Empfänger")
var halb = Rechnung(personID: thomas)
halb.aussteller = "Rotes Kreuz Blutspende"
let passend = Abgleich.passend(fuer: halb, in: buch)
erwarte("Rotes Kreuz", passend?.iban, "DE02120300000000202051", "Empfänger")
erwarte("Name", passend?.name, "Deutsches Rotes Kreuz Blutspendedienst", "Empfänger")
halb.aussteller = "Dr. Meier"
erwarte("Unbekannt", Abgleich.passend(fuer: halb, in: buch)?.iban, nil, "Empfänger")
erwarte("Tippen", Abgleich.vorschlaege("Rotes Kr", in: buch).first?.iban, "DE02120300000000202051", "Empfänger")
erwarte("Zu kurz", Abgleich.vorschlaege("Rot", in: buch).count, 0, "Empfänger")
var mitIBAN = Rechnung()
mitIBAN.iban = "DE89370400440532013000"
erwarte("Über IBAN", Abgleich.passend(fuer: mitIBAN, in: buch)?.name, "Dr. med. Andreas Huber", "Empfänger")

// Mahnung verschiebt die Frist
var mitMahnung = alt
mitMahnung.mahnungen = [Mahnung(datum: tag(10, 1, 2027), stufe: 2, gebuehrCent: 500, frist: tag(24, 1, 2027))]
erwarte("Frist", mitMahnung.zahlenBis, tag(24, 1, 2027), "Mahnung")
erwarte("Stufe", mitMahnung.mahnstufe, 2, "Mahnung")
erwarte("Dringlich", mitMahnung.dringlichkeit(vorlauf: 3, heute: tag(12, 1, 2027)), .bald, "Mahnung")
let ohneFrist = Mahnung(datum: tag(10, 1, 2027), stufe: 0)
erwarte("Frist angenommen", ohneFrist.frist, tag(17, 1, 2027), "Mahnung")
erwarte("Titel", ohneFrist.titel, "Zahlungserinnerung", "Mahnung")

// MARK: 9. Ausfertigungen: vorhanden auf Papier, gedruckt wird die Differenz

let person9 = Person(name: "Thomas Beispiel")
var beleg = Rechnung(personID: person9.id)
erwarte("ohne Angabe: ein Original", beleg.vorhanden, 1, "Ausfertigungen")
beleg.papier = 2
erwarte("Original + Duplikat, 2 benötigt", beleg.fehlend(bei: 2), 0, "Ausfertigungen")
erwarte("Original + Duplikat, 3 benötigt", beleg.fehlend(bei: 3), 1, "Ausfertigungen")
erwarte("braucht nichts bei 2", beleg.brauchtAusdruck(person9, benoetigt: 2), false, "Ausfertigungen")
beleg.papier = 1
erwarte("Original, 2 benötigt", beleg.fehlend(bei: 2), 1, "Ausfertigungen")
beleg.papier = 0
erwarte("nur digital, 2 benötigt", beleg.fehlend(bei: 2), 2, "Ausfertigungen")
beleg.gedruckt = 1
erwarte("einer gedruckt", beleg.fehlend(bei: 2), 1, "Ausfertigungen")
erwarte("Text", beleg.vorhandenText, "Nur digital · 1× gedruckt", "Ausfertigungen")
erwarte("braucht", beleg.brauchtAusdruck(person9, benoetigt: 2), true, "Ausfertigungen")
beleg.kasseEingereichtAm = Date()
beleg.beihilfeEingereichtAm = Date()
erwarte("eingereicht braucht nicht", beleg.brauchtAusdruck(person9, benoetigt: 2), false, "Ausfertigungen")
erwarte("nie unter null", beleg.fehlend(bei: 0), 0, "Ausfertigungen")
let alterDruck = #"{"id":"6F1C2E9A-1111-4E0B-9C7A-2B1D3E4F5A6B","kopien":2,"gedrucktAm":700000000}"#
let alterDruckGelesen = try? JSONDecoder().decode(Rechnung.self, from: Data(alterDruck.utf8))
erwarte("alter Druck zählt", alterDruckGelesen?.gedruckt, 2, "Ausfertigungen")
erwarte("alter Druck: Original", alterDruckGelesen?.papierExemplare, 1, "Ausfertigungen")
if let wieder = try? JSONDecoder().decode(Rechnung.self, from: JSONEncoder().encode(beleg)) {
    erwarte("Papier gesichert", wieder.papier, 0, "Ausfertigungen")
    erwarte("Gedruckt gesichert", wieder.gedruckt, 1, "Ausfertigungen")
}
let altesJSON = #"{"id":"6F1C2E9A-1111-4E0B-9C7A-2B1D3E4F5A6B","aussteller":"Dr. Alt"}"#
let gelesen = try? JSONDecoder().decode(Rechnung.self, from: Data(altesJSON.utf8))
erwarte("alte Rechnung lesbar", gelesen?.aussteller, "Dr. Alt", "Kopien")
erwarte("alte Rechnung nichts gedruckt", gelesen?.gedruckt, 0, "Kopien")

// MARK: Papierformat

func mm(_ w: (breite: Double, hoehe: Double)) -> String { "\(Int(w.breite.rounded())) × \(Int(w.hoehe.rounded()))" }
let rezepttext = "Muster 16\nGebühr frei\naut idem\nBetriebsstätten-Nr 123456789"
erwarte("Rezept quer", Papierformat.erkennen(breite: 1480, hoehe: 1050, text: "", art: .arztrechnung), .rezept, "Format")
erwarte("Rezept hochkant mit Marke", Papierformat.erkennen(breite: 1050, hoehe: 1480, text: rezepttext, art: .arztrechnung), .rezept, "Format")
erwarte("Privatrezept", Papierformat.erkennen(breite: 2100, hoehe: 2970, text: "PRIVATREZEPT\nRp.", art: .apotheke), .rezept, "Format")
erwarte("Arztrechnung", Papierformat.erkennen(breite: 2100, hoehe: 2970, text: "Ausstellung Wiederholungsrezept", art: .arztrechnung), .a4, "Format")
erwarte("Kassenbon", Papierformat.erkennen(breite: 600, hoehe: 1800, text: "Apotheke am Markt", art: .apotheke), .bon, "Format")
erwarte("Apothekenquittung", Papierformat.erkennen(breite: 1480, hoehe: 2100, text: "Quittung", art: .apotheke), .a5, "Format")
erwarte("Rezept quer mm", mm(Papierformat.rezept.seite(breite: 1480, hoehe: 1050)), "148 × 105", "Format")
erwarte("Rezept hochkant mm", mm(Papierformat.rezept.seite(breite: 1050, hoehe: 1480)), "105 × 148", "Format")
erwarte("A4 mm", mm(Papierformat.a4.seite(breite: 1000, hoehe: 1414)), "210 × 297", "Format")
erwarte("A4 schmaler Scan passt hinein", mm(Papierformat.a4.seite(breite: 1000, hoehe: 1500)), "198 × 297", "Format")
erwarte("A5 mm", mm(Papierformat.a5.seite(breite: 1000, hoehe: 1414)), "148 × 209", "Format")
erwarte("Bon mm", mm(Papierformat.bon.seite(breite: 600, hoehe: 1800)), "80 × 240", "Format")
erwarte("Eigen mm", mm(Papierformat.eigen.seite(breite: 1000, hoehe: 500, eigeneBreiteMM: 170)), "170 × 85", "Format")
erwarte("Punkte A4", Int(Papierformat.punkte(210).rounded()), 595, "Format")
if var r = gelesen {
    r.format = .eigen
    r.formatBreiteMM = 170
    let wieder = try? JSONDecoder().decode(Rechnung.self, from: JSONEncoder().encode(r))
    erwarte("Format gesichert", wieder?.format, .eigen, "Format")
    erwarte("Breite gesichert", wieder?.formatBreiteMM, 170, "Format")
}
erwarte("alte Rechnung ohne Format", gelesen.map { $0.format == nil }, true, "Format")
let unbekannt = #"{"id":"6F1C2E9A-1111-4E0B-9C7A-2B1D3E4F5A6B","format":"b5"}"#
erwarte("unbekanntes Format stört nicht", (try? JSONDecoder().decode(Rechnung.self, from: Data(unbekannt.utf8))).map { $0.format == nil }, true, "Format")

// MARK: Aufteilung (Krankenhaus rechnet direkt mit der Kasse ab)

let klinik = """
Universitätsklinikum Musterstadt · Abteilung Patientenabrechnung
Herrn
Thomas Beispiel
Rechnungsnummer: KH-2026-55120
Rechnungsdatum: 02.12.2026
Stationäre Behandlung vom 10.11.2026 bis 14.11.2026
Gesamtkosten 8.420,00 EUR
abzüglich Zahlung Ihrer privaten Krankenversicherung 2.526,00 EUR
Rechnungsbetrag 5.894,00 EUR
Zahlbar bis 02.01.2027
IBAN DE89 3704 0044 0532 0130 00
"""
v = Rechnungsleser.lesen(klinik, heute: heute)
erwarte("Direktabrechnung erkannt", v.direktabrechnung, true, "Aufteilung")
erwarte("Restbetrag", v.betragCent, 589400, "Aufteilung")
erwarte("Internist keine Direktabrechnung", Rechnungsleser.lesen(internist, heute: heute).direktabrechnung, false, "Aufteilung")
let siebzig = Person(name: "Thomas Beispiel", beihilfeProzent: 70)
var kh = Rechnung()
kh.betragCent = 589400
erwarte("geteilt Beihilfe", kh.erwartetBeihilfe(siebzig), 412580, "Aufteilung")
kh.aufteilung = .nurBeihilfe
erwarte("nur Beihilfe: voller Betrag", kh.erwartetBeihilfe(siebzig), 589400, "Aufteilung")
erwarte("nur Beihilfe: Kasse 0", kh.erwartetKasse(siebzig), 0, "Aufteilung")
erwarte("Kasse entfällt", kh.hatKasse(siebzig), false, "Aufteilung")
erwarte("Kasse direkt angezeigt", kh.kasseDirekt(siebzig), true, "Aufteilung")
erwarte("Kasse fertig", kh.kasseFertig(siebzig), true, "Aufteilung")
kh.beihilfeEingereichtAm = Date()
erwarte("eingereicht ohne Kasse", kh.eingereicht(siebzig), true, "Aufteilung")
erwarte("Schritte", kh.fortschritt(siebzig).gesamt, 3, "Aufteilung")
kh.aufteilung = .nurKasse
erwarte("nur Kasse: Beihilfe 0", kh.erwartetBeihilfe(siebzig), 0, "Aufteilung")
erwarte("nur Kasse: voller Betrag", kh.erwartetKasse(siebzig), 589400, "Aufteilung")
if let wieder = try? JSONDecoder().decode(Rechnung.self, from: JSONEncoder().encode(kh)) {
    erwarte("Aufteilung gesichert", wieder.aufteilung, .nurKasse, "Aufteilung")
}
erwarte("alte Rechnung geteilt", gelesen?.aufteilung, .geteilt, "Aufteilung")

// MARK: Seiten (Rechnung + Verordnung + Rezept in einem Scan)

let verordnungstext = "Heilmittelverordnung\nKrankengymnastik 6 x\nDiagnose: Lumbalgie\nDatum 03.10.2026"
let seitentexte = [internist, "Pos. GOÄ 5 Faktor 2,3 Zwischensumme", verordnungstext, rezepttext, ""]
let formen: [(breite: Double, hoehe: Double)] = [(1000, 1414), (1000, 1414), (1000, 1414), (1480, 1050), (600, 1900)]
let blaetter = Blatt.erkennen(texte: seitentexte, formen: formen, belegart: .arztrechnung)
erwarte("Seite 1", blaetter.first?.art, .rechnung, "Seiten")
erwarte("Seite 2 setzt fort", blaetter.count > 1 ? blaetter[1].art : nil, .rechnung, "Seiten")
erwarte("Seite 3 Verordnung", blaetter.count > 2 ? blaetter[2].art : nil, .verordnung, "Seiten")
erwarte("Seite 3 A5", blaetter.count > 2 ? blaetter[2].format : nil, .a5, "Seiten")
erwarte("Seite 4 Rezept", blaetter.count > 3 ? blaetter[3].art : nil, .rezept, "Seiten")
erwarte("Seite 4 Rezeptformat", blaetter.count > 3 ? blaetter[3].format : nil, .rezept, "Seiten")
erwarte("Seite 5 Bon", blaetter.count > 4 ? blaetter[4].format : nil, .bon, "Seiten")
erwarte("Seite 1 A4", blaetter.first?.format, .a4, "Seiten")
let lesetext = Blatt.lesetext(texte: seitentexte, blaetter: blaetter)
erwarte("Verordnung nicht gelesen", lesetext.contains("Heilmittelverordnung"), false, "Seiten")
erwarte("Rezept nicht gelesen", lesetext.contains("Muster 16"), false, "Seiten")
// Mit dem Rezept im Text wäre die Arztrechnung als Apothekenbeleg gelesen worden.
erwarte("Rechnung bleibt Rechnung", Rechnungsleser.lesen(lesetext, heute: heute).apotheke, false, "Seiten")
erwarte("nur Rezept: alles gelesen", Blatt.lesetext(texte: [rezepttext], blaetter: [Blatt(art: .rezept, format: .rezept)]), rezepttext, "Seiten")
let arztbrief = Seitenart.erkennen(text: "Sehr geehrter Herr Kollege, Befund vom 1.12.", breite: 1000, hoehe: 1414, vorherige: .rechnung, belegart: .arztrechnung)
erwarte("Arztbrief", arztbrief, .befund, "Seiten")
var mehrseitig = Rechnung()
mehrseitig.blaetter = blaetter
erwarte("Seitenarten-Text", mehrseitig.seitenartenText, "Rechnung + Verordnung + Rezept + Quittung/Bon", "Seiten")
erwarte("Blatt hinter dem Ende", mehrseitig.blatt(9).art, .quittung, "Seiten")
var alt105 = Rechnung()
alt105.format = .rezept
erwarte("alte Gesamtangabe gilt je Seite", alt105.blatt(1).format, .rezept, "Seiten")
if let wieder = try? JSONDecoder().decode(Rechnung.self, from: JSONEncoder().encode(mehrseitig)) {
    erwarte("Seiten gesichert", wieder.blaetter, blaetter, "Seiten")
}
let kaputt = #"{"id":"6F1C2E9A-1111-4E0B-9C7A-2B1D3E4F5A6B","blaetter":[{"art":"neuartig","format":"a5"}]}"#
let kaputtGelesen = try? JSONDecoder().decode(Rechnung.self, from: Data(kaputt.utf8))
erwarte("unbekannte Seitenart stört nicht", kaputtGelesen?.blaetter.first?.art, .sonstiges, "Seiten")
erwarte("Format daneben bleibt", kaputtGelesen?.blaetter.first?.format, .a5, "Seiten")

// MARK: Bankverbindung in der Fußzeile (1.0.8)

// Drei Spalten einer Fußzeile, wie Vision sie liefert: Stücke mit Lage.
let fuss: [Zeilenbau.Stueck] = [
    .init(text: "Dr. med. Andreas Huber", rahmen: CGRect(x: 0.06, y: 0.060, width: 0.22, height: 0.008)),
    .init(text: "Kontoinhaber: Dr. med. Andreas Huber", rahmen: CGRect(x: 0.36, y: 0.060, width: 0.30, height: 0.008)),
    .init(text: "Tel. 089 123456", rahmen: CGRect(x: 0.74, y: 0.060, width: 0.16, height: 0.008)),
    .init(text: "Leopoldstr. 12", rahmen: CGRect(x: 0.06, y: 0.048, width: 0.14, height: 0.008)),
    .init(text: "IBAN DE89 3704 0044 0532 0130 00", rahmen: CGRect(x: 0.36, y: 0.048, width: 0.30, height: 0.008)),
    .init(text: "Fax 089 123457", rahmen: CGRect(x: 0.74, y: 0.048, width: 0.16, height: 0.008)),
    .init(text: "80802 München", rahmen: CGRect(x: 0.06, y: 0.036, width: 0.14, height: 0.008)),
    .init(text: "BIC COBADEFFXXX", rahmen: CGRect(x: 0.36, y: 0.036, width: 0.16, height: 0.008)),
]
let fusszeilen = Zeilenbau.zeilen(aus: fuss)
erwarte("drei Zeilen", fusszeilen.count, 3, "Fußzeile")
erwarte("Spalten mit Tab", fusszeilen.first?.contains("\t"), true, "Fußzeile")
erwarte("Wörter einer Spalte mit Leerzeichen", Zeilenbau.zeilen(aus: [
    .init(text: "Rechnungsbetrag", rahmen: CGRect(x: 0.10, y: 0.5, width: 0.2, height: 0.01)),
    .init(text: "77,93 €", rahmen: CGRect(x: 0.305, y: 0.5, width: 0.08, height: 0.01)),
]).first, "Rechnungsbetrag 77,93 €", "Fußzeile")
v = Rechnungsleser.lesen("Praxis Dr. med. Andreas Huber\nRechnungsbetrag 77,93 €\n" + fusszeilen.joined(separator: "\n"), heute: heute)
erwarte("Kontoinhaber aus der Spalte", v.empfaenger, "Dr. med. Andreas Huber", "Fußzeile")
erwarte("IBAN aus der Spalte", v.iban, "DE89 3704 0044 0532 0130 00", "Fußzeile")
erwarte("BIC aus der Spalte", v.bic, "COBADEFFXXX", "Fußzeile")
// Bis 1.0.7: Spalten nur mit Leerzeichen — der Name lief in „IBAN" hinein und fiel weg.
erwarte("Name endet vor IBAN", Rechnungsleser.kontoinhaber(["Kontoinhaber: Praxis Dr. Weber IBAN DE89 3704 0044 0532 0130 00"]), "Praxis Dr. Weber", "Fußzeile")
erwarte("ohne Doppelpunkt", Rechnungsleser.kontoinhaber(["Kontoinhaber Gemeinschaftspraxis Weber & Partner"]), "Gemeinschaftspraxis Weber & Partner", "Fußzeile")
erwarte("Zahlungsempfänger", Rechnungsleser.kontoinhaber(["Zahlungsempfänger: PVS Südwest GmbH, Postfach 1234"]), "PVS Südwest GmbH", "Fußzeile")
erwarte("Kto.-Inh.", Rechnungsleser.kontoinhaber(["Kto.-Inh.: Dr. Anna Schmidt Bank: Sparkasse Köln"]), "Dr. Anna Schmidt", "Fußzeile")
erwarte("Leistungsempfänger ist nicht der Empfänger", Rechnungsleser.kontoinhaber(["Leistungsempfänger: Thomas Beispiel"]), nil, "Fußzeile")
erwarte("Rechnungsempfänger auch nicht", Rechnungsleser.kontoinhaber(["Rechnungsempfänger: Thomas Beispiel"]), nil, "Fußzeile")
erwarte("IBAN über zwei Zeilen", Rechnungsleser.iban(["IBAN: DE89 3704 0044", "0532 0130 00"]), "DE89 3704 0044 0532 0130 00", "Fußzeile")
erwarte("IBAN mit Punkten", Rechnungsleser.iban(["IBAN DE89.3704.0044.0532.0130.00"]), "DE89 3704 0044 0532 0130 00", "Fußzeile")
erwarte("Prüfziffer verlesen", Rechnungsleser.iban(["IBAN DEB9 3704 0044 0532 0130 00"]), "DE89 3704 0044 0532 0130 00", "Fußzeile")
erwarte("IBAN hinter Bankname", Rechnungsleser.iban(["Sparkasse München IBAN DE89 3704 0044 0532 0130 00"]), "DE89 3704 0044 0532 0130 00", "Fußzeile")
erwarte("BIC ohne Beschriftung", Rechnungsleser.bicOhneMarke(["Stadtsparkasse IBAN DE89 3704 0044 0532 0130 00 COBADEFFXXX"], iban: "DE89 3704"), "COBADEFFXXX", "Fußzeile")
erwarte("kein BIC aus Fließtext", Rechnungsleser.bicOhneMarke(["BEHANDLUNG DEUTSCHLAND"], iban: nil), nil, "Fußzeile")
v = Rechnungsleser.lesen("Dr. Weber\nRechnungsbetrag 50,00 €\nKonto-Nr. 532013000 · BLZ 370 400 44 · Stadtsparkasse", heute: heute)
erwarte("IBAN aus Konto und BLZ", v.iban, "DE89 3704 0044 0532 0130 00", "Fußzeile")
erwarte("als errechnet markiert", v.ibanErrechnet, true, "Fußzeile")
erwarte("echte IBAN nicht errechnet", Rechnungsleser.lesen(internist, heute: heute).ibanErrechnet, false, "Fußzeile")
erwarte("beste Lesart", Rechnungsleser.besteLesart(["IBAN DE89 3704 0044 0532 0130 08", "IBAN DE89 3704 0044 0532 0130 00"]), "IBAN DE89 3704 0044 0532 0130 00", "Fußzeile")
erwarte("Lesart ohne IBAN bleibt", Rechnungsleser.besteLesart(["Rechnungsbetrag 77,93", "Rechnungsbetrag 77.93"]), "Rechnungsbetrag 77,93", "Fußzeile")
erwarte("nachlesen bei kaputter IBAN", Rechnungsleser.bankdatenNachlesen(["IBAN DE89 3704 0044 0532 0130 08"]), true, "Fußzeile")
erwarte("nicht nachlesen bei guter", Rechnungsleser.bankdatenNachlesen(["IBAN DE89 3704 0044 0532 0130 00"]), false, "Fußzeile")
erwarte("nicht nachlesen ohne Bank", Rechnungsleser.bankdatenNachlesen(["Rechnungsbetrag 77,93 €"]), false, "Fußzeile")

// MARK: Beidseitig drucken (1.0.9)

let seiteA4 = CGSize(width: 595, height: 842)
let rezeptA6 = CGSize(width: 420, height: 298)
var plan = Bogenplan.planen([(seiten: [seiteA4, seiteA4], exemplare: 1)], beidseitig: true)
erwarte("zweiseitig ohne Leerseite", plan, [.seite(beleg: 0, seite: 0, klein: false), .seite(beleg: 0, seite: 1, klein: false)], "Bogenplan")
plan = Bogenplan.planen([(seiten: [seiteA4], exemplare: 1), (seiten: [seiteA4, seiteA4], exemplare: 1)], beidseitig: true)
erwarte("einseitig: leere Rückseite", plan, [.seite(beleg: 0, seite: 0, klein: false), .leer,
                                            .seite(beleg: 1, seite: 0, klein: false), .seite(beleg: 1, seite: 1, klein: false)], "Bogenplan")
plan = Bogenplan.planen([(seiten: [seiteA4], exemplare: 2)], beidseitig: true)
erwarte("zwei Exemplare auf zwei Blättern", plan, [.seite(beleg: 0, seite: 0, klein: false), .leer, .seite(beleg: 0, seite: 0, klein: false)], "Bogenplan")
plan = Bogenplan.planen([(seiten: [seiteA4], exemplare: 2)], beidseitig: false)
erwarte("einseitig ohne Leerseiten", plan, [.seite(beleg: 0, seite: 0, klein: false), .seite(beleg: 0, seite: 0, klein: false)], "Bogenplan")
plan = Bogenplan.planen([(seiten: [seiteA4, seiteA4, seiteA4], exemplare: 1)], beidseitig: true)
erwarte("dreiseitig: keine Leerseite am Ende", plan.count, 3, "Bogenplan")
plan = Bogenplan.planen([(seiten: [rezeptA6], exemplare: 1), (seiten: [rezeptA6], exemplare: 1), (seiten: [seiteA4], exemplare: 1)], beidseitig: true)
erwarte("großer Beleg zuerst, dann Leerseite", Array(plan.prefix(2)), [.seite(beleg: 2, seite: 0, klein: false), .leer], "Bogenplan")
if case .sammel(let plaetze)? = plan.last {
    erwarte("zwei Rezepte auf einem Sammelblatt", plaetze.map(\.beleg), [0, 1], "Bogenplan")
    let ueberlappt = plaetze.count == 2 && plaetze[0].rahmen.intersects(plaetze[1].rahmen)
    erwarte("Rezepte überlappen nicht", ueberlappt, false, "Bogenplan")
    let a4Rahmen = CGRect(origin: .zero, size: Bogenplan.a4)
    erwarte("Rezepte auf dem Blatt", plaetze.allSatisfy { a4Rahmen.contains($0.rahmen) }, true, "Bogenplan")
} else {
    erwarte("Sammelblatt am Ende", false, true, "Bogenplan")
}
plan = Bogenplan.planen([(seiten: [rezeptA6, seiteA4], exemplare: 1)], beidseitig: true)
erwarte("Rezept + Verordnung als Beleg", plan, [.seite(beleg: 0, seite: 0, klein: true), .seite(beleg: 0, seite: 1, klein: false)], "Bogenplan")
plan = Bogenplan.planen([(seiten: [seiteA4], exemplare: 0)], beidseitig: true)
erwarte("nichts zu drucken", plan.isEmpty, true, "Bogenplan")
// Jedes Rezept auf ein eigenes Blatt (1.0.19)
plan = Bogenplan.planen([(seiten: [rezeptA6], exemplare: 2), (seiten: [rezeptA6], exemplare: 1)], beidseitig: false, sammeln: false)
erwarte("einzeln: drei Blätter", plan, [.seite(beleg: 0, seite: 0, klein: true), .seite(beleg: 0, seite: 0, klein: true),
                                       .seite(beleg: 1, seite: 0, klein: true)], "Bogenplan")
plan = Bogenplan.planen([(seiten: [rezeptA6], exemplare: 1), (seiten: [rezeptA6], exemplare: 1)], beidseitig: true, sammeln: false)
erwarte("einzeln beidseitig: Rückseite leer", plan, [.seite(beleg: 0, seite: 0, klein: true), .leer,
                                                    .seite(beleg: 1, seite: 0, klein: true)], "Bogenplan")
erwarte("einzeln: kein Sammelblatt", plan.contains { if case .sammel = $0 { return true } else { return false } }, false, "Bogenplan")

// MARK: Druckauftrag zurücknehmen (1.0.9)

var gedrucktR = Rechnung()
gedrucktR.papier = 1
gedrucktR.gedruckt = 1
gedrucktR.gedrucktAm = Date()
let auftrag1 = Druckauftrag(datum: Date(), name: "Test", posten: [.init(rechnungID: gedrucktR.id, titel: "Dr. Weber", exemplare: 1)])
erwarte("fehlt nach dem Druck nichts", gedrucktR.fehlend(bei: 2), 0, "Druckauftrag")
auftrag1.zuruecknehmen(an: &gedrucktR)
erwarte("zurückgenommen: gedruckt 0", gedrucktR.gedruckt, 0, "Druckauftrag")
erwarte("zurückgenommen: Datum weg", gedrucktR.gedrucktAm == nil, true, "Druckauftrag")
erwarte("fehlt wieder einer", gedrucktR.fehlend(bei: 2), 1, "Druckauftrag")
var zweimal = Rechnung()
zweimal.gedruckt = 3
zweimal.gedrucktAm = Date()
Druckauftrag(datum: Date(), name: "x", posten: [.init(rechnungID: zweimal.id, titel: "a", exemplare: 2)]).zuruecknehmen(an: &zweimal)
erwarte("nur der Auftrag wird abgezogen", zweimal.gedruckt, 1, "Druckauftrag")
erwarte("Datum bleibt bei Rest", zweimal.gedrucktAm != nil, true, "Druckauftrag")
var fremd = Rechnung()
fremd.gedruckt = 2
auftrag1.zuruecknehmen(an: &fremd)
erwarte("fremde Rechnung unberührt", fremd.gedruckt, 2, "Druckauftrag")
var nieUnterNull = Rechnung()
Druckauftrag(datum: Date(), name: "x", posten: [.init(rechnungID: nieUnterNull.id, titel: "a", exemplare: 2)]).zuruecknehmen(an: &nieUnterNull)
erwarte("nie unter null", nieUnterNull.gedruckt, 0, "Druckauftrag")
let jetzt = Date()
var viele: [Druckauftrag] = []
for i in 0..<30 { viele.append(Druckauftrag(datum: jetzt.addingTimeInterval(Double(-i) * 3600), name: "\(i)", posten: [])) }
viele.append(Druckauftrag(datum: jetzt.addingTimeInterval(-90 * 24 * 3600), name: "alt", posten: []))
let aufgeraeumt = Druckauftrag.aufraeumen(viele.shuffled(), jetzt: jetzt)
erwarte("höchstens 20 gemerkt", aufgeraeumt.count, 20, "Druckauftrag")
erwarte("jüngster zuerst", aufgeraeumt.first?.name, "0", "Druckauftrag")
erwarte("alter fällt weg", aufgeraeumt.contains { $0.name == "alt" }, false, "Druckauftrag")
let kodiert = try! JSONEncoder().encode([auftrag1])
erwarte("Auftrag lässt sich merken", try? JSONDecoder().decode([Druckauftrag].self, from: kodiert), [auftrag1], "Druckauftrag")

// MARK: Einreichen — Anzahl und Summe (1.0.9)

let mitBeihilfe = Person(name: "Thomas Beispiel", beihilfeProzent: 70)
var e1 = Rechnung(personID: mitBeihilfe.id)
e1.betragCent = 7793
e1.rechnungsdatum = tag(3, 12, 2026)
var e2 = Rechnung(personID: mitBeihilfe.id)
e2.betragCent = 12000
e2.rechnungsdatum = tag(1, 12, 2026)
var e3 = Rechnung(personID: mitBeihilfe.id)
e3.betragCent = 5000
e3.beihilfeEingereichtAm = Date()
var e4 = Rechnung(personID: mitBeihilfe.id)
e4.aufteilung = .nurKasse
e4.betragCent = 999
var e5 = Rechnung(personID: mitBeihilfe.id)
var e6 = Rechnung(personID: mitBeihilfe.id)
e6.betragCent = 100
e6.archivVonHand = true
let alleE = [e1, e2, e3, e4, e5, e6]
let finde: (UUID?) -> Person? = { $0 == mitBeihilfe.id ? mitBeihilfe : nil }
let offenB = Einreichung.offen(alleE, ziel: .beihilfe, person: finde)
erwarte("offen bei der Beihilfe", Set(offenB.map(\.id)), Set([e1.id, e2.id, e5.id]), "Einreichung")
erwarte("nach Rechnungsdatum", offenB.first?.id, e2.id, "Einreichung")
let summeB = Einreichung.summe(offenB)
erwarte("Anzahl", summeB.anzahl, 3, "Einreichung")
erwarte("Summe der Aufwendungen", summeB.summeCent, 19793, "Einreichung")
erwarte("ohne Betrag gezählt", summeB.ohneBetrag, 1, "Einreichung")
erwarte("Kasse: nurKasse ist dabei", Einreichung.offen(alleE, ziel: .kasse, person: finde).contains { $0.id == e4.id }, true, "Einreichung")
let frueherB = Einreichung.frueher(alleE, ziel: .beihilfe)
erwarte("frühere Einreichung", frueherB.first?.summe.summeCent, 5000, "Einreichung")
var erstattetOhneEingereicht = Rechnung(personID: mitBeihilfe.id)
erstattetOhneEingereicht.beihilfeErstattetAm = Date()
erwarte("erstattet ist nicht offen", Einreichung.offen([erstattetOhneEingereicht], ziel: .beihilfe, person: finde).isEmpty, true, "Einreichung")

// MARK: Kranken- oder Pflegeversicherung (1.0.10)

let pflegedienst = """
Ambulanter Pflegedienst Sonnenschein GmbH
Rechnung Nr. P-2026-118
Leistungsempfänger: Thomas Beispiel, Pflegegrad 3
Abrechnungszeitraum November 2026
Pflegesachleistungen nach § 36 SGB XI
Rechnungsbetrag 1.234,50 €
"""
erwarte("Pflegedienst erkannt", Rechnungsleser.lesen(pflegedienst, heute: heute).pflege, true, "Pflege")
erwarte("Entlastungsbetrag", Rechnungsleser.istPflege(["Entlastungsbetrag nach § 45b SGB XI"]), true, "Pflege")
erwarte("Verhinderungspflege", Rechnungsleser.istPflege(["Verhinderungspflege 14.11.–28.11.2026"]), true, "Pflege")
erwarte("Pflegekasse", Rechnungsleser.istPflege(["Bitte reichen Sie die Rechnung bei Ihrer Pflegekasse ein"]), true, "Pflege")
erwarte("Arztrechnung ist keine Pflege", Rechnungsleser.lesen(internist, heute: heute).pflege, false, "Pflege")
erwarte("häusliche Krankenpflege bleibt Krankheit", Rechnungsleser.istPflege(["Pflegedienst Mustermann", "Häusliche Krankenpflege nach § 37 SGB V", "Pflegegrad 2"]), false, "Pflege")
erwarte("Behandlungspflege bleibt Krankheit", Rechnungsleser.istPflege(["Behandlungspflege: Verbandswechsel"]), false, "Pflege")
erwarte("SGB VI ist nicht SGB V", Rechnungsleser.istPflege(["Pflegegrad 4", "Rentenversicherung nach SGB VI"]), true, "Pflege")

var altePflege = Rechnung()
altePflege.betragCent = 100
var altDaten = try! JSONSerialization.jsonObject(with: JSONEncoder().encode(altePflege)) as! [String: Any]
altDaten.removeValue(forKey: "versicherung")
let altGelesen = try? JSONDecoder().decode(Rechnung.self, from: JSONSerialization.data(withJSONObject: altDaten))
erwarte("ältere Rechnung: Krankenversicherung", altGelesen?.versicherung, .kranken, "Pflege")
var pflegeR = Rechnung()
pflegeR.versicherung = .pflege
let pflegeGelesen = try? JSONDecoder().decode(Rechnung.self, from: JSONEncoder().encode(pflegeR))
erwarte("Pflege bleibt gespeichert", pflegeGelesen?.versicherung, .pflege, "Pflege")

var p1 = Rechnung(personID: mitBeihilfe.id)
p1.versicherung = .pflege
p1.betragCent = 123450
var p2 = Rechnung(personID: mitBeihilfe.id)
p2.versicherung = .pflege
p2.betragCent = 4000
p2.beihilfeEingereichtAm = Date()
let gemischt = alleE + [p1, p2]
let nurKrank = Einreichung.offen(gemischt, ziel: .beihilfe, versicherung: .kranken, person: finde)
erwarte("Krankheit ohne Pflege", Einreichung.summe(nurKrank).summeCent, 19793, "Pflege")
let nurPflege = Einreichung.offen(gemischt, ziel: .beihilfe, versicherung: .pflege, person: finde)
erwarte("Pflege getrennt", nurPflege.map(\.id), [p1.id], "Pflege")
erwarte("Pflege-Summe", Einreichung.summe(nurPflege).summeCent, 123450, "Pflege")
erwarte("ohne Wahl alle", Einreichung.offen(gemischt, ziel: .beihilfe, person: finde).count, 4, "Pflege")
erwarte("frühere Pflege-Einreichung", Einreichung.frueher(gemischt, ziel: .beihilfe, versicherung: .pflege).first?.summe.summeCent, 4000, "Pflege")
erwarte("frühere Kranken-Einreichung", Einreichung.frueher(gemischt, ziel: .beihilfe, versicherung: .kranken).first?.summe.summeCent, 5000, "Pflege")

// MARK: Phase und Stand in der Übersicht (1.0.12)

var ph = Rechnung(personID: mitBeihilfe.id)
erwarte("unbezahlt: zahlen", ph.phase(mitBeihilfe), .zahlen, "Phase")
ph.beihilfeEingereichtAm = Date()
erwarte("eingereicht, aber unbezahlt: zahlen", ph.phase(mitBeihilfe), .zahlen, "Phase")
ph.bezahltAm = Date()
erwarte("bezahlt, Kasse fehlt: einreichen", ph.phase(mitBeihilfe), .einreichen, "Phase")
erwarte("Kasse offen", ph.kasseStand(mitBeihilfe), .offen, "Phase")
erwarte("Beihilfe eingereicht", ph.beihilfeStand(mitBeihilfe), .eingereicht, "Phase")
ph.kasseEingereichtAm = Date()
erwarte("alles eingereicht: Erstattung", ph.phase(mitBeihilfe), .erstattung, "Phase")
ph.kasseErstattetAm = Date()
ph.beihilfeErstattetAm = Date()
erwarte("alles erstattet: erledigt", ph.phase(mitBeihilfe), .erledigt, "Phase")
erwarte("Kasse erstattet", ph.kasseStand(mitBeihilfe), .erstattet, "Phase")
var direktR = Rechnung(personID: mitBeihilfe.id)
direktR.aufteilung = .nurBeihilfe
erwarte("Kasse direkt", direktR.kasseStand(mitBeihilfe), .direkt, "Phase")
var nurKasseR = Rechnung(personID: mitBeihilfe.id)
nurKasseR.aufteilung = .nurKasse
erwarte("Beihilfe entfällt", nurKasseR.beihilfeStand(mitBeihilfe), .entfaellt, "Phase")
erwarte("Reihenfolge der Phasen", Rechnung.Phase.allCases.sorted(), [.zahlen, .einreichen, .erstattung, .erledigt], "Phase")

// MARK: Bescheid lesen (1.0.13)

let karin = Person(name: "Karin Beispiel", beihilfeProzent: 70)
var bA = Rechnung(personID: karin.id)
bA.aussteller = "Dr. med. Andreas Huber"
bA.rechnungsdatum = tag(3, 11, 2026)
bA.betragCent = 7793
bA.rechnungsnummer = "R-2026-4711"
var bB = Rechnung(personID: karin.id)
bB.aussteller = "Katholisches Krankenhaus West"
bB.rechnungsdatum = tag(12, 10, 2026)
bB.betragCent = 342688
var bC = Rechnung(personID: karin.id)
bC.aussteller = "Zahnarztpraxis Sonnenberg"
bC.rechnungsdatum = tag(20, 11, 2026)
bC.betragCent = 12000
var bD = Rechnung(personID: karin.id)
bD.aussteller = "Labor Dr. Wisplinghoff"
bD.rechnungsdatum = tag(1, 11, 2026)
bD.betragCent = 7793
let kandidatenB = [bA, bB, bC, bD].map { Bescheidleser.Kandidat($0) }

let beihilfebescheid = """
Landesamt für Besoldung und Versorgung NRW
Beihilfebescheid vom 10.12.2026
Festsetzung der Beihilfe zu Ihrem Antrag vom 25.11.2026
Lfd.	Belegdatum	Rechnungsbetrag	beihilfefähig	Bemessungssatz	Beihilfe
1	03.11.2026	77,93	77,93	70 %	54,55
2	12.10.2026	3.426,88	3.100,00	70 %	2.170,00
3	15.11.2026	45,00	45,00	70 %	31,50
Festgesetzte Beihilfe	2.256,05
Der Betrag wird auf Ihr Konto überwiesen.
"""
let zeilenB = beihilfebescheid.components(separatedBy: "\n")
erwarte("Ziel Beihilfe", Bescheidleser.ziel(beihilfebescheid), .beihilfe, "Bescheid")
erwarte("Bescheiddatum", Bescheidleser.datum(zeilenB), tag(10, 12, 2026), "Bescheid")
erwarte("Gesamt laut Bescheid", Bescheidleser.gesamt(zeilenB), 225605, "Bescheid")
let trefferB = Bescheidleser.zuordnen(zeilenB, kandidaten: kandidatenB)
erwarte("zwei Treffer", trefferB.count, 2, "Bescheid")
erwarte("Huber erkannt", trefferB.first { $0.rechnungID == bA.id }?.erstattetCent, 5455, "Bescheid")
erwarte("Huber sicher", trefferB.first { $0.rechnungID == bA.id }?.sicher, true, "Bescheid")
erwarte("Krankenhaus: Beihilfe, nicht beihilfefähig", trefferB.first { $0.rechnungID == bB.id }?.erstattetCent, 217000, "Bescheid")
erwarte("gleicher Betrag, anderes Datum: kein Treffer", trefferB.contains { $0.rechnungID == bD.id }, false, "Bescheid")
erwarte("nicht im Bescheid: kein Treffer", trefferB.contains { $0.rechnungID == bC.id }, false, "Bescheid")

let leistungsabrechnung = """
Debeka Krankenversicherungsverein a. G.
Leistungsabrechnung	Datum: 14.12.2026
Versicherungsnummer 1234567 · Versicherte Person: Karin Beispiel
Rechnung R-2026-4711 Huber	77,93 EUR	erstattungsfähig 77,93	Erstattung 23,38
Zahnarztpraxis Sonnenberg	120,00	36,00
Auszahlungsbetrag	59,38
"""
let zeilenL = leistungsabrechnung.components(separatedBy: "\n")
erwarte("Ziel Versicherung", Bescheidleser.ziel(leistungsabrechnung), .kasse, "Bescheid")
erwarte("Datum der Abrechnung", Bescheidleser.datum(zeilenL), tag(14, 12, 2026), "Bescheid")
erwarte("Auszahlung", Bescheidleser.gesamt(zeilenL), 5938, "Bescheid")
let trefferL = Bescheidleser.zuordnen(zeilenL, kandidaten: kandidatenB)
erwarte("über Nummer sicher", trefferL.first { $0.rechnungID == bA.id }?.sicher, true, "Bescheid")
erwarte("Erstattung Huber", trefferL.first { $0.rechnungID == bA.id }?.erstattetCent, 2338, "Bescheid")
erwarte("über Namen, bitte prüfen", trefferL.first { $0.rechnungID == bC.id }?.sicher, false, "Bescheid")
erwarte("Erstattung Zahnarzt", trefferL.first { $0.rechnungID == bC.id }?.erstattetCent, 3600, "Bescheid")
erwarte("Labor nicht verwechselt", trefferL.contains { $0.rechnungID == bD.id }, false, "Bescheid")
erwarte("Prozent ist kein Betrag", Bescheidleser.betraege("77,93 70,00 % 54,55"), [7793, 5455], "Bescheid")
erwarte("Pflegebescheid", Bescheidleser.pflege("Leistungen der Pflegepflichtversicherung"), true, "Bescheid")
erwarte("ohne Hinweis kein Ziel", Bescheidleser.ziel("Sehr geehrte Frau Beispiel"), nil, "Bescheid")

// MARK: Steuer-Jahresübersicht (1.0.13)

func bezahltAm(_ t: Int, _ m: Int, _ j: Int) -> Date {
    Calendar.current.date(from: DateComponents(year: j, month: m, day: t, hour: 12))!
}
var s1 = Rechnung(personID: karin.id)
s1.betragCent = 10000
s1.bezahltAm = bezahltAm(5, 3, 2026)
s1.kasseErstattetAm = Date()
s1.kasseErstattetCent = 3000
s1.beihilfeErstattetAm = Date()
s1.beihilfeErstattetCent = 6500
var s2 = Rechnung(personID: karin.id)
s2.betragCent = 20000
s2.bezahltAm = bezahltAm(1, 6, 2026)
s2.versicherung = .pflege
var s3 = Rechnung(personID: karin.id)
s3.betragCent = 5000
s3.bezahltAm = bezahltAm(30, 12, 2025)
var s4 = Rechnung(personID: karin.id)
s4.betragCent = 9999
var s5 = Rechnung(personID: karin.id)
s5.betragCent = 40000
s5.bezahltAm = bezahltAm(2, 2, 2026)
s5.aufteilung = .nurBeihilfe
let findeK: (UUID?) -> Person? = { $0 == karin.id ? karin : nil }
let alleS = [s1, s2, s3, s4, s5]
erwarte("Steuerjahre", Steuerjahr.jahre(alleS), [2026, 2025], "Steuer")
let p2026 = Steuerjahr.posten(alleS, jahr: 2026, person: findeK)
erwarte("drei bezahlte Posten 2026", p2026.count, 3, "Steuer")
erwarte("nach Datum", p2026.first?.rechnungID, s5.id, "Steuer")
let st1 = p2026.first { $0.rechnungID == s1.id }
erwarte("echte Erstattung", st1?.eigenanteilCent, 500, "Steuer")
erwarte("nicht geschätzt", st1?.geschaetzt, false, "Steuer")
let st2 = p2026.first { $0.rechnungID == s2.id }
erwarte("geschätzt nach Satz", st2?.eigenanteilCent, 0, "Steuer")
erwarte("als geschätzt markiert", st2?.geschaetzt, true, "Steuer")
let st5 = p2026.first { $0.rechnungID == s5.id }
erwarte("Kasse direkt: nur Beihilfe", st5?.kasseCent, 0, "Steuer")
erwarte("Kasse direkt: Beihilfe voll", st5?.beihilfeCent, 40000, "Steuer")
let sum2026 = Steuerjahr.summe(p2026)
erwarte("Summe Aufwendungen", sum2026.betragCent, 70000, "Steuer")
erwarte("Summe Eigenanteil", sum2026.eigenanteilCent, 500, "Steuer")
erwarte("davon geschätzt", sum2026.geschaetzt, 2, "Steuer")
erwarte("nur Pflege", Steuerjahr.summe(p2026, versicherung: .pflege).betragCent, 20000, "Steuer")
erwarte("je Person", Steuerjahr.jePerson(p2026).count, 1, "Steuer")

// MARK: Ausfertigungen je Person (1.0.15)

do {
    let ohne = Person(name: "Karin Beispiel")
    erwarte("ohne Vorgabe → Standard", ohne.benoetigt(standard: 2), 2, "Ausfertigungen je Person")
    let mit = Person(name: "Lena Beispiel", ausfertigungen: 1)
    erwarte("eigene Vorgabe", mit.benoetigt(standard: 3), 1, "Ausfertigungen je Person")
    erwarte("Text Standard", ohne.ausfertigungenText(standard: 2), "Standard (2)", "Ausfertigungen je Person")
    erwarte("Text eigene", mit.ausfertigungenText(standard: 2), "1 Ausfertigung", "Ausfertigungen je Person")
    erwarte("begrenzt", Person(name: "X", ausfertigungen: 15).ausfertigungen, 9, "Ausfertigungen je Person")
    let daten = try! JSONEncoder().encode(mit)
    let zurueck = try! JSONDecoder().decode(Person.self, from: daten)
    erwarte("bleibt beim Sichern", zurueck.ausfertigungen, 1, "Ausfertigungen je Person")
    let alt = #"{"id":"\#(UUID().uuidString)","name":"Alt","beihilfeProzent":70,"kopien":2}"#
    let altP = try! JSONDecoder().decode(Person.self, from: Data(alt.utf8))
    erwarte("alte Daten → Standard", altP.ausfertigungen, nil, "Ausfertigungen je Person")
    let kaputt = #"{"id":"\#(UUID().uuidString)","name":"K","ausfertigungen":0}"#
    erwarte("0 wird 1", (try! JSONDecoder().decode(Person.self, from: Data(kaputt.utf8))).ausfertigungen, 1, "Ausfertigungen je Person")
}

// MARK: Ordner „Zum Einreichen" (1.0.16)

do {
    let karin = Person(name: "Karin Beispiel", beihilfeProzent: 50)
    let lena = Person(name: "Lena Beispiel", beihilfeProzent: 80)
    let leute = [karin, lena]
    let such: (UUID?) -> Person? = { id in leute.first { $0.id == id } }
    var o1 = Rechnung(personID: karin.id); o1.aussteller = "Dr. Huber"
    var o2 = Rechnung(personID: karin.id); o2.aussteller = "Dr. Huber"
    o2.beihilfeEingereichtAm = Date()
    var o3 = Rechnung(personID: lena.id); o3.aussteller = "Pflegedienst"; o3.versicherung = .pflege
    var o4 = Rechnung(personID: karin.id); o4.aussteller = "Klinik"; o4.aufteilung = .nurBeihilfe
    let plan = Einreichordner.plan([o1, o2, o3, o4], person: such, dateiname: { $0.aussteller })
    let fall = "Einreichordner"
    erwarte("Beihilfe Karin: o1", plan["Beihilfe – Karin Beispiel/Dr. Huber.pdf"], o1.id, fall)
    erwarte("Kasse Karin: o1 und o2", plan["Krankenkasse – Karin Beispiel/Dr. Huber.pdf"] != nil
            && plan["Krankenkasse – Karin Beispiel/Dr. Huber (2).pdf"] != nil, true, fall)
    erwarte("eingereicht fehlt bei Beihilfe", plan.filter { $0.value == o2.id && $0.key.hasPrefix("Beihilfe") }.isEmpty, true, fall)
    erwarte("Pflege eigener Ordner", plan["Beihilfe Pflege – Lena Beispiel/Pflegedienst.pdf"], o3.id, fall)
    erwarte("Pflegekasse", plan["Pflegekasse – Lena Beispiel/Pflegedienst.pdf"], o3.id, fall)
    erwarte("Kasse direkt: nicht im Kassenordner", plan["Krankenkasse – Karin Beispiel/Klinik.pdf"], nil, fall)
    erwarte("Kasse direkt: aber bei der Beihilfe", plan["Beihilfe – Karin Beispiel/Klinik.pdf"], o4.id, fall)
    erwarte("Anzahl", plan.count, 6, fall)
    erwarte("ohne Person", Einreichordner.unterordner(.kasse, .kranken, person: " "), "Krankenkasse – Ohne Person", fall)
}

// MARK: Namensvorschläge (1.0.18)

do {
    let fall = "Namensbuch"
    let t0 = Date(timeIntervalSince1970: 1_700_000_000)
    func beleg(_ arzt: String, _ tage: Double, apotheke: Bool = false, verordnet: String = "") -> Rechnung {
        var r = Rechnung()
        r.aussteller = arzt
        r.erfasstAm = t0.addingTimeInterval(tage * 86_400)
        if apotheke { r.art = .apotheke; r.verordnetVon = verordnet; r.leistung = "Arzneimittel" }
        return r
    }
    let liste = [beleg("Dr. med. Petra Sommer", 1), beleg("Dr. med. Petra Sommer", 2), beleg("dr. med. petra sommer ", 0),
                 beleg("Dr. Andreas Huber", 3), beleg("Dr. Hubre", 4),
                 beleg("Löwen-Apotheke", 5, apotheke: true, verordnet: "Dr. med. Petra Sommer")]
    let arzte = Namensbuch.eintraege(liste, feld: .arzt, vergessen: [])
    erwarte("zusammengefasst + Rezept zählt mit", arzte.first?.anzahl, 4, fall)
    erwarte("häufigster zuerst", arzte.first?.name, "Dr. med. Petra Sommer", fall)
    erwarte("Apotheke nicht bei Ärzten", arzte.contains { $0.name.contains("Apotheke") }, false, fall)
    erwarte("Apotheke bei Apotheken", Namensbuch.eintraege(liste, feld: .apotheke, vergessen: []).first?.name, "Löwen-Apotheke", fall)
    erwarte("„som\u{201C} → Sommer", Namensbuch.vorschlaege("som", in: arzte).map(\.name), ["Dr. med. Petra Sommer"], fall)
    erwarte("„hub\u{201C} → beide", Set(Namensbuch.vorschlaege("Hub", in: arzte).map(\.name)), ["Dr. Andreas Huber", "Dr. Hubre"], fall)
    erwarte("„dr an\u{201C}", Namensbuch.vorschlaege("dr an", in: arzte).map(\.name), ["Dr. Andreas Huber"], fall)
    erwarte("ein Buchstabe: nichts", Namensbuch.vorschlaege("s", in: arzte).isEmpty, true, fall)
    erwarte("schon genau da: nichts", Namensbuch.vorschlaege("Dr. Andreas Huber", in: arzte).isEmpty, true, fall)
    erwarte("Mitte eines Wortes zählt nicht", Namensbuch.vorschlaege("ommer", in: arzte).isEmpty, true, fall)
    let falsch = arzte.first { $0.name == "Dr. Hubre" }!
    let weg = Namensbuch.vergessen(falsch, feld: .arzt, in: [], am: t0.addingTimeInterval(10 * 86_400))
    let danach = Namensbuch.eintraege(liste, feld: .arzt, vergessen: weg)
    erwarte("vergessen", danach.contains { $0.name == "Dr. Hubre" }, false, fall)
    erwarte("nur in diesem Feld", Namensbuch.eintraege(liste, feld: .empfaenger, vergessen: weg).isEmpty, true, fall)
    let neuErfasst = liste + [beleg("Dr. Hubre", 11)]
    erwarte("neu erfasst → wieder da", Namensbuch.eintraege(neuErfasst, feld: .arzt, vergessen: weg).contains { $0.name == "Dr. Hubre" }, true, fall)
    let daten = try! JSONEncoder().encode(weg)
    erwarte("Liste sichern und lesen", try! JSONDecoder().decode([Vergessen].self, from: daten), weg, fall)
    erwarte("Umlaut gleich", Namensbuch.schluessel("Dr. Müller"), Namensbuch.schluessel("dr. muller"), fall)
}

// MARK: Viereck (Ecken nachträglich gerade ziehen)

do {
    let f = "Viereck"
    // Vision: Ursprung unten links → Oberfläche: oben links.
    let v = Viereck.ausVision(obenLinks: CGPoint(x: 0.1, y: 0.9), obenRechts: CGPoint(x: 0.9, y: 0.85),
                              untenRechts: CGPoint(x: 0.95, y: 0.1), untenLinks: CGPoint(x: 0.05, y: 0.2))
    erwarte("oben links y", (Double(v.obenLinks.y) * 100).rounded(), 10, f)
    erwarte("unten rechts y", (Double(v.untenRechts.y) * 100).rounded(), 90, f)
    erwarte("konvex", v.konvex, true, f)
    erwarte("brauchbar", v.brauchbar, true, f)
    erwarte("nicht voll", v.istVoll, false, f)
    // CoreImage: Bildpunkte, Ursprung wieder unten links.
    let p = v.bildpunkte(breite: 1000, hoehe: 2000)
    erwarte("CI oben links", "\(Int(Double(p[0].x).rounded())),\(Int(Double(p[0].y).rounded()))", "100,1800", f)
    erwarte("CI unten rechts", "\(Int(Double(p[2].x).rounded())),\(Int(Double(p[2].y).rounded()))", "950,200", f)
    erwarte("ganzes Bild voll", Viereck.voll.istVoll, true, f)
    erwarte("ganzes Bild Fläche", Viereck.voll.flaeche, 1.0, f)
    erwarte("ganzes Bild brauchbar", Viereck.voll.brauchbar, true, f)
    // Linke Ecke über die rechte gezogen → Kanten kreuzen sich.
    var x = Viereck.voll
    x.obenLinks = CGPoint(x: 1, y: 0.1)
    x.obenRechts = CGPoint(x: 0, y: 0)
    erwarte("gekreuzt nicht konvex", x.konvex, false, f)
    erwarte("gekreuzt unbrauchbar", x.brauchbar, false, f)
    // Ganz gespiegelt (links und rechts getauscht) → abgelehnt.
    let sp = Viereck(obenLinks: CGPoint(x: 1, y: 0), obenRechts: CGPoint(x: 0, y: 0),
                     untenRechts: CGPoint(x: 0, y: 1), untenLinks: CGPoint(x: 1, y: 1))
    erwarte("gespiegelt abgelehnt", sp.konvex, false, f)
    // Ziehen über den Rand hinaus wird begrenzt.
    var y = Viereck.voll
    y[.obenRechts] = CGPoint(x: 1.4, y: -0.3)
    erwarte("begrenzt", "\(Double(y.obenRechts.x)),\(Double(y.obenRechts.y))", "1.0,0.0", f)
    // Winzig → unbrauchbar.
    let w = Viereck(obenLinks: CGPoint(x: 0.4, y: 0.4), obenRechts: CGPoint(x: 0.5, y: 0.4),
                    untenRechts: CGPoint(x: 0.5, y: 0.5), untenLinks: CGPoint(x: 0.4, y: 0.5))
    erwarte("winzig konvex", w.konvex, true, f)
    erwarte("winzig unbrauchbar", w.brauchbar, false, f)
}

// MARK: Grundtypen

erwarte("Geld 1", Geld.cent(aus: "1.234,56 €"), 123456, "Geld")
erwarte("Geld 2", Geld.cent(aus: "12.5"), 1250, "Geld")
erwarte("Geld 3", Geld.cent(aus: "1.234"), 123400, "Geld")
erwarte("Geld 4", Geld.cent(aus: "EUR 7"), 700, "Geld")
erwarte("Geld 5", Geld.cent(aus: "abc"), nil, "Geld")
erwarte("Text", Geld.text(123456), "1.234,56 €", "Geld")
erwarte("Anteil", Geld.anteil(7793, prozent: 70), 5455, "Geld")
erwarte("Tage", tag(3, 12, 2026).tage(bis: tag(2, 1, 2027)), 30, "Kalender")
erwarte("29.2.", Kalendertag(jahr: 2027, monat: 2, tag: 29), nil, "Kalender")
erwarte("IBAN falsch", Rechnungsleser.ibanGueltig("DE89370400440532013001"), false, "IBAN")

print("\(geprueft - fehler) von \(geprueft) Prüfungen bestanden.")
exit(fehler == 0 ? 0 : 1)
