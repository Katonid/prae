import Foundation
import Observation
import SwiftUI

/// Einstellungen dieses GERÄTS (nicht über iCloud): Erinnerungen, Sperre,
/// Sortierung. Personen und Rechnungen gehören dagegen allen Geräten.
///
/// Kein `@AppStorage` in einem Modell — der Wrapper ist eine
/// `DynamicProperty` und meldet außerhalb einer Ansicht keine Änderung
/// (Lehre aus Abfahrtstafel und Reisebuch).
@Observable
@MainActor
final class Einstellungen {
    private let d = UserDefaults.standard

    var erinnerungenAn: Bool { didSet { d.set(erinnerungenAn, forKey: "erinnerungenAn") } }
    var vorlaufTage: Int { didSet { d.set(vorlaufTage, forKey: "vorlaufTage") } }
    var stunde: Int { didSet { d.set(stunde, forKey: "stunde") } }
    var sperreAn: Bool { didSet { d.set(sperreAn, forKey: "sperreAn") } }
    var sortierung: Sortierung { didSet { d.set(sortierung.rawValue, forKey: "sortierung") } }
    var absteigend: Bool { didSet { d.set(absteigend, forKey: "absteigend") } }
    var letztePerson: String? { didSet { d.set(letztePerson, forKey: "letztePerson") } }
    var filter: Bildfilter { didSet { d.set(filter.rawValue, forKey: "filter") } }
    /// Der gemerkte Drucker: Mit ihm druckt „Kopien drucken" ohne
    /// Rückfrage (`UIPrintInteractionController.print(to:)`).
    var druckerURL: String? { didSet { d.set(druckerURL, forKey: "druckerURL") } }
    var druckerName: String? { didSet { d.set(druckerName, forKey: "druckerName") } }
    /// Wie viele Ausfertigungen je Beleg insgesamt gebraucht werden — beim
    /// Sammeldruck eingestellt und hier gemerkt. Gedruckt wird die Differenz
    /// zu dem, was schon auf Papier da ist.
    var ausfertigungen: Int { didSet { d.set(ausfertigungen, forKey: "ausfertigungen") } }
    /// Beidseitig drucken (1.0.9): Eine zweiseitige Rechnung kommt auf EIN
    /// Blatt, jeder Beleg beginnt auf einem neuen Blatt. `Druckwerk` liest
    /// denselben Schlüssel.
    var beidseitig: Bool { didSet { d.set(beidseitig, forKey: "beidseitig") } }
    /// Farbig drucken (1.0.17, Ansage des Nutzers: „kein Geld für Farbe
    /// ausgeben, wenn es nicht sein muss"). Vorgabe: schwarz-weiß.
    /// `Druckwerk.farbig` liest denselben Schlüssel.
    var farbig: Bool { didSet { d.set(farbig, forKey: "farbig") } }
    /// Kleine Belege zusammen auf ein Blatt (1.0.19, Vorgabe aus: jedes
    /// Rezept auf ein eigenes Blatt). `Druckwerk.sammeln` liest denselben
    /// Schlüssel.
    var kleineSammeln: Bool { didSet { d.set(kleineSammeln, forKey: "kleineSammeln") } }
    /// Ordner „Zum Einreichen" im iCloud-Ordner pflegen (1.0.16, Vorgabe an).
    var einreichOrdner: Bool { didSet { d.set(einreichOrdner, forKey: "einreichOrdner") } }
    /// Die letzten Druckaufträge — zum Zurücknehmen, wenn nichts oder nicht
    /// alles aus dem Drucker kam.
    var druckauftraege: [Druckauftrag] {
        didSet { d.set(try? JSONEncoder().encode(druckauftraege), forKey: "druckauftraege") }
    }

    init() {
        d.register(defaults: ["erinnerungenAn": true, "vorlaufTage": 3, "stunde": 9, "sperreAn": true, "ausfertigungen": 2,
                              "beidseitig": true, "einreichOrdner": true, "farbig": false, "kleineSammeln": false])
        erinnerungenAn = d.bool(forKey: "erinnerungenAn")
        vorlaufTage = d.integer(forKey: "vorlaufTage")
        stunde = d.integer(forKey: "stunde")
        sperreAn = d.bool(forKey: "sperreAn")
        sortierung = Sortierung(rawValue: d.string(forKey: "sortierung") ?? "") ?? .dringlichkeit
        absteigend = d.bool(forKey: "absteigend")
        letztePerson = d.string(forKey: "letztePerson")
        filter = Bildfilter(rawValue: d.string(forKey: "filter") ?? "") ?? .farbe
        druckerURL = d.string(forKey: "druckerURL")
        druckerName = d.string(forKey: "druckerName")
        ausfertigungen = max(1, min(9, d.integer(forKey: "ausfertigungen")))
        beidseitig = d.bool(forKey: "beidseitig")
        farbig = d.bool(forKey: "farbig")
        kleineSammeln = d.bool(forKey: "kleineSammeln")
        einreichOrdner = d.bool(forKey: "einreichOrdner")
        let gemerkt = d.data(forKey: "druckauftraege").flatMap { try? JSONDecoder().decode([Druckauftrag].self, from: $0) } ?? []
        druckauftraege = Druckauftrag.aufraeumen(gemerkt)
    }
}

/// Alles, was die App weiß: Personen, Rechnungen, und wo sie liegen.
@Observable
@MainActor
final class Belegwerk {
    var personen: [Person] = []
    var rechnungen: [Rechnung] = []
    var geladen = false
    var ablage: Ablage?
    var unlesbar = 0
    /// Namen, die nicht mehr vorgeschlagen werden (`Namensbuch`).
    var vergessen: [Vergessen] = []
    var ausstehend = 0

    /// Für wen gerade gearbeitet wird; `nil` heißt „alle".
    var aktivePersonID: UUID?
    /// Ob die Person für diese Sitzung schon gewählt ist (beim Start wird
    /// immer gefragt — Ansage des Nutzers).
    var personGewaehlt = false

    /// Aus einer Benachrichtigung heraus zu öffnen.
    var oeffnen: UUID?
    /// Die Reihenfolge der Belege, wie die Übersicht sie gerade zeigt
    /// (Offen/Archiv, Sortierung, Suche, Gruppen) — zum Durchwischen in der
    /// Dokumentansicht (1.0.14).
    var blaetterfolge: [UUID] = []

    /// Von außen geteilte Dateien („Teilen → Arztrechnungen", 1.0.13).
    /// Die Übersicht fragt, ob Rechnung oder Bescheid, sobald sie zu sehen
    /// ist — also erst nach Face ID und Personenwahl.
    var eingang: Eingang?

    struct Eingang: Identifiable, Equatable {
        let id = UUID()
        var dateien: [Data]
        var name: String
    }
    var meldung: Meldung?

    let einstellungen = Einstellungen()
    private var waechter: Wolkenwaechter?

    struct Meldung: Identifiable, Equatable {
        let id = UUID()
        var text: String
        var symbol: String = "checkmark.circle.fill"
        var feier = false
    }

    // MARK: - Start

    func starten() async {
        guard ablage == nil else { return }
        let a = await Ablage.finden()
        ablage = a
        await neuLaden()
        geladen = true
        if a.inWolke {
            waechter = Wolkenwaechter { [weak self] in
                Task { await self?.neuLaden() }
            }
        }
    }

    func neuLaden() async {
        guard let ablage else { return }
        let bestand = await Task.detached(priority: .userInitiated) { ablage.laden() }.value
        var personen = bestand.personen
        // Personen ohne Datei, aber mit Rechnungen: wiederherstellen statt verlieren.
        let bekannte = Set(personen.map(\.id))
        for id in Set(bestand.rechnungen.compactMap(\.personID)) where !bekannte.contains(id) {
            personen.append(Person(id: id, name: "Person", farbe: personen.count))
        }
        if personen != self.personen { self.personen = personen }
        let sortiert = bestand.rechnungen.sorted { $0.erfasstAm > $1.erfasstAm }
        if sortiert != rechnungen { rechnungen = sortiert }
        unlesbar = bestand.unlesbar
        if bestand.vergessen != vergessen { vergessen = bestand.vergessen }
        ausstehend = bestand.ausstehend
        if let id = aktivePersonID, !personen.contains(where: { $0.id == id }) { aktivePersonID = nil }
        Task.detached(priority: .utility) { ablage.personenOrdnerAnlegen(personen) }
        einreichOrdnerAktualisieren()
        await erinnerungenPlanen()
    }

    // MARK: - Namensvorschläge

    /// Bekannte Einträge eines Feldes aus allen Rechnungen.
    func namen(_ feld: Namensfeld) -> [Namensbuch.Eintrag] {
        Namensbuch.eintraege(rechnungen, feld: feld, vergessen: vergessen)
    }

    /// Ein Eintrag wird nicht mehr vorgeschlagen — bis er in einem neu
    /// erfassten Beleg wieder vorkommt.
    func vergiss(_ e: Namensbuch.Eintrag, feld: Namensfeld) {
        vergessen = Namensbuch.vergessen(e, feld: feld, in: vergessen)
        let liste = vergessen
        let ablage = self.ablage
        Task.detached { try? ablage?.sichern(vergessen: liste) }
        meldung = Meldung(text: "„\(e.name)\u{201C} wird nicht mehr vorgeschlagen", symbol: "text.badge.minus")
    }

    // MARK: - Ordner „Zum Einreichen"

    @ObservationIgnored private var einreichAufgabe: Task<Void, Never>?

    /// Hält „Zum Einreichen" auf dem Stand der Rechnungen. Gesammelt: Viele
    /// Änderungen kurz hintereinander (alle als eingereicht markieren)
    /// lösen EINEN Abgleich aus.
    func einreichOrdnerAktualisieren() {
        guard let ablage else { return }
        einreichAufgabe?.cancel()
        einreichAufgabe = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.5))
            guard let self, !Task.isCancelled else { return }
            let personen = self.personen
            let plan: [String: UUID]? = self.einstellungen.einreichOrdner
                ? Einreichordner.plan(self.rechnungen,
                                      person: { id in personen.first { $0.id == id } },
                                      personenname: { Ablage.ordnername($0) },
                                      dateiname: { Ablage.dateiname($0) })
                : nil
            await Task.detached(priority: .utility) { ablage.einreichOrdnerAbgleichen(plan) }.value
        }
    }

    /// Name des Unterordners in „Zum Einreichen" (für Hinweise und Links).
    func einreichUnterordner(_ ziel: Einreichziel, _ versicherung: Versicherung, person: Person?) -> String {
        Einreichordner.unterordner(ziel, versicherung, person: Ablage.ordnername(person))
    }

    // MARK: - Personen

    func person(_ id: UUID?) -> Person? {
        guard let id else { return nil }
        return personen.first { $0.id == id }
    }

    var aktivePerson: Person? { person(aktivePersonID) }

    func waehle(_ id: UUID?) {
        aktivePersonID = id
        einstellungen.letztePerson = id?.uuidString ?? "alle"
        personGewaehlt = true
    }

    func personSichern(_ p: Person) {
        var neu = p
        neu.geaendert = Date()
        let alterName = person(p.id)?.name
        if let i = personen.firstIndex(where: { $0.id == p.id }) {
            personen[i] = neu
        } else {
            personen.append(neu)
        }
        let liste = personen
        let ablage = self.ablage
        Task.detached {
            try? ablage?.sichern(liste)
            ablage?.personenOrdnerAnlegen(liste)
        }
        einreichOrdnerAktualisieren()
        // Neuer Name → neuer Unterordner für die Kopien dieser Person.
        if let alterName, alterName != p.name {
            for r in rechnungen where r.personID == p.id { sichern(r, still: true) }
        }
    }

    func kannLoeschen(_ p: Person) -> Bool { !rechnungen.contains { $0.personID == p.id } }

    func personLoeschen(_ p: Person) {
        guard kannLoeschen(p) else { return }
        personen.removeAll { $0.id == p.id }
        if aktivePersonID == p.id { aktivePersonID = nil }
        let liste = personen
        let ablage = self.ablage
        Task.detached { try? ablage?.sichern(liste) }
    }

    // MARK: - Rechnungen

    func rechnung(_ id: UUID) -> Rechnung? { rechnungen.first { $0.id == id } }

    /// Sichert eine Rechnung, auf Wunsch samt Scan, und legt die gut benannte
    /// Kopie im sichtbaren Ordner ab.
    func sichern(_ r: Rechnung, scan: Data? = nil, still: Bool = false) {
        var neu = r
        neu.geaendert = Date()
        if let i = rechnungen.firstIndex(where: { $0.id == r.id }) {
            rechnungen[i] = neu
        } else {
            rechnungen.insert(neu, at: 0)
        }
        let person = self.person(neu.personID)
        guard let ablage else { return }
        let fertig = neu
        Task {
            let pfad = await Task.detached(priority: .utility) { () -> Rechnung in
                if let scan { try? ablage.scanSichern(scan, fuer: fertig.id) }
                var mitPfad = fertig
                mitPfad.ordnerpfad = ablage.belegAblegen(fertig, person: person)
                mitPfad.mahnungen = ablage.mahnungenAblegen(fertig, person: person)
                try? ablage.sichern(mitPfad)
                return mitPfad
            }.value
            if let i = rechnungen.firstIndex(where: { $0.id == fertig.id }) {
                if rechnungen[i].ordnerpfad != pfad.ordnerpfad { rechnungen[i].ordnerpfad = pfad.ordnerpfad }
                if rechnungen[i].mahnungen.map(\.ordnerpfad) != pfad.mahnungen.map(\.ordnerpfad),
                   rechnungen[i].mahnungen.map(\.id) == pfad.mahnungen.map(\.id) {
                    rechnungen[i].mahnungen = pfad.mahnungen
                }
            }
            einreichOrdnerAktualisieren()
            await erinnerungenPlanen()
        }
    }

    func loeschen(_ r: Rechnung) {
        rechnungen.removeAll { $0.id == r.id }
        let ablage = self.ablage
        Task.detached { ablage?.loeschen(r) }
        einreichOrdnerAktualisieren()
        Task { await erinnerungenPlanen() }
    }

    /// Setzt oder löscht einen Fortschrittsschritt und meldet, wenn die
    /// Rechnung damit vollständig ist.
    func schritt(_ pfad: WritableKeyPath<Rechnung, Date?>, an id: UUID, gesetzt: Bool) {
        guard var r = rechnung(id) else { return }
        let vorher = r.vollstaendig(person(r.personID))
        r[keyPath: pfad] = gesetzt ? Date() : nil
        // Erstattet heißt auch eingereicht.
        if gesetzt, pfad == \Rechnung.kasseErstattetAm, r.kasseEingereichtAm == nil { r.kasseEingereichtAm = r.kasseErstattetAm }
        if gesetzt, pfad == \Rechnung.beihilfeErstattetAm, r.beihilfeEingereichtAm == nil { r.beihilfeEingereichtAm = r.beihilfeErstattetAm }
        let nachher = r.vollstaendig(person(r.personID))
        sichern(r)
        if !vorher && nachher && r.archivVonHand == nil {
            meldung = Meldung(text: "Vollständig erstattet – ab ins Archiv", symbol: "archivebox.fill", feier: true)
        }
    }

    /// Ändert das Datum eines erledigten Schritts — etwa „überwiesen am",
    /// wenn erst Tage später in der App bestätigt wurde.
    func schrittDatum(_ pfad: WritableKeyPath<Rechnung, Date?>, an id: UUID, datum: Date) {
        guard var r = rechnung(id), r[keyPath: pfad] != nil else { return }
        r[keyPath: pfad] = datum
        sichern(r)
    }

    // MARK: - Mahnungen

    func mahnungAnhaengen(_ m: Mahnung, an id: UUID, scan: Data? = nil) {
        guard var r = rechnung(id) else { return }
        var neu = m
        neu.hatScan = scan != nil
        r.mahnungen.append(neu)
        r.mahnungen.sort { $0.datum < $1.datum }
        guard let scan, let ablage else {
            sichern(r)
            return
        }
        // Erst den Scan schreiben, dann sichern — beim Sichern wird er als
        // Kopie in den Ordner gelegt und muss dafür schon da sein.
        let mid = neu.id
        let fertig = r
        Task {
            await Task.detached(priority: .utility) { try? ablage.scanSichern(scan, fuer: mid) }.value
            sichern(fertig)
        }
    }

    func mahnungSichern(_ m: Mahnung, an id: UUID) {
        guard var r = rechnung(id), let i = r.mahnungen.firstIndex(where: { $0.id == m.id }) else { return }
        r.mahnungen[i] = m
        r.mahnungen.sort { $0.datum < $1.datum }
        sichern(r)
    }

    func mahnungEntfernen(_ m: Mahnung, von id: UUID) {
        guard var r = rechnung(id) else { return }
        r.mahnungen.removeAll { $0.id == m.id }
        let ablage = self.ablage
        Task.detached { ablage?.mahnungEntfernen(m) }
        sichern(r)
    }

    // MARK: - Seiten

    /// Ersetzt den Scan (Seiten hinzugefügt, gelöscht, gedreht, umgestellt).
    /// Die Kopie im Ordner wird beim Sichern neu geschrieben.
    func scanErsetzen(_ pdf: Data, seiten: Int, rechnung r: Rechnung, zusatztext: String = "") {
        var neu = r
        neu.seiten = max(1, seiten)
        if !zusatztext.isEmpty { neu.texterkennung += "\n" + zusatztext }
        Vorschaubilder.shared.vergessen(r.id.uuidString)
        sichern(neu, scan: pdf)
    }

    // MARK: - Abgleich

    var empfaengerbuch: [Abgleich.Empfaenger] { Abgleich.empfaengerbuch(rechnungen) }

    func doppelt(_ r: Rechnung, text: String, mahnung: Bool) -> Abgleich.Doppelfund? {
        Abgleich.doppelt(r, text: text, mahnung: mahnung, in: rechnungen)
    }

    // MARK: - Ausdrucke

    /// Wie viele Exemplare auf Papier schon da sind (0 = nur digital,
    /// 1 = Original, 2 = Original + Duplikat).
    func papierSetzen(_ anzahl: Int, fuer id: UUID) {
        guard var r = rechnung(id) else { return }
        r.papier = max(0, min(9, anzahl))
        sichern(r)
    }

    /// Ausdrucke vergessen — etwa wenn der Drucker nichts herausgegeben hat.
    func gedrucktZuruecksetzen(_ id: UUID) {
        guard var r = rechnung(id) else { return }
        r.gedruckt = 0
        r.gedrucktAm = nil
        sichern(r)
    }

    /// Noch nicht eingereicht und nicht im Archiv — die Kandidaten fürs
    /// Drucken.
    var zumEinreichen: [Rechnung] {
        rechnungen.filter { r in
            let p = person(r.personID)
            return (aktivePersonID == nil || r.personID == aktivePersonID) && !r.eingereicht(p) && !r.imArchiv(p)
        }
        .sorted { ($0.rechnungsdatum ?? Kalendertag($0.erfasstAm)) < ($1.rechnungsdatum ?? Kalendertag($1.erfasstAm)) }
    }

    /// Wie viele Ausfertigungen dieser Beleg braucht: die Vorgabe seiner
    /// Person, sonst der Standard des Geräts (1.0.15).
    func benoetigt(_ r: Rechnung) -> Int { benoetigt(fuer: r.personID) }

    /// Dasselbe für eine Person (beim Erfassen, bevor es die Rechnung gibt).
    func benoetigt(fuer personID: UUID?) -> Int {
        let standard = einstellungen.ausfertigungen
        return person(personID)?.benoetigt(standard: standard) ?? standard
    }

    /// Wie viele Ausdrucke diesem Beleg noch fehlen.
    func fehlend(_ r: Rechnung) -> Int { r.fehlend(bei: benoetigt(r)) }

    /// Rechnungen, denen noch Papier fehlt — jede nach der Vorgabe ihrer Person.
    var ausstehendeAusdrucke: [Rechnung] {
        zumEinreichen.filter { fehlend($0) > 0 }
    }

    /// Druckt die Belege, jeden so oft wie angegeben, auf A4 — ein großer
    /// Beleg je Blatt, kleine (Rezept, Kassenbon) in Originalgröße
    /// nebeneinander. Mit gemerktem Drucker ohne Rückfrage. Gelingt es,
    /// werden die Rechnungen als gedruckt vermerkt.
    /// Liefert den gemerkten Druckauftrag (zum Zurücknehmen) oder `nil`.
    @discardableResult
    func drucken(_ eintraege: [(rechnung: Rechnung, pdf: Data, exemplare: Int)], name: String) async -> Druckauftrag? {
        let auftrag = eintraege.filter { $0.exemplare > 0 }
        var belege: [(pdf: Data, exemplare: Int)] = []
        for e in auftrag { belege.append((pdf: e.pdf, exemplare: e.exemplare)) }
        guard !auftrag.isEmpty,
              let daten = Druckwerk.bogen(belege, beidseitig: einstellungen.beidseitig, sammeln: einstellungen.kleineSammeln) else { return nil }
        let ok = await Druckwerk.drucken(daten, name: name, drucker: einstellungen.druckerURL.flatMap(URL.init(string:)))
        guard ok else { return nil }
        var posten: [Druckauftrag.Posten] = []
        for e in auftrag {
            posten.append(Druckauftrag.Posten(rechnungID: e.rechnung.id, titel: e.rechnung.titel, exemplare: e.exemplare))
        }
        let gemerkt = Druckauftrag(datum: Date(), name: name, posten: posten)
        einstellungen.druckauftraege = Druckauftrag.aufraeumen([gemerkt] + einstellungen.druckauftraege)
        for e in auftrag {
            guard var r = rechnung(e.rechnung.id) else { continue }
            r.gedrucktAm = Date()
            r.gedruckt += e.exemplare
            sichern(r, still: true)
        }
        let blaetter = auftrag.reduce(0) { $0 + $1.exemplare }
        meldung = Meldung(text: blaetter == 1 ? "1 Ausdruck an den Drucker geschickt" : "\(blaetter) Ausdrucke an den Drucker geschickt",
                          symbol: "printer.fill")
        return gemerkt
    }

    /// Nimmt einen Druckauftrag zurück: Was er gedruckt hat, zählt nicht mehr,
    /// die Belege stehen wieder in der Druckliste.
    func auftragZuruecknehmen(_ id: UUID) {
        guard let i = einstellungen.druckauftraege.firstIndex(where: { $0.id == id }),
              !einstellungen.druckauftraege[i].zurueckgenommen else { return }
        let auftrag = einstellungen.druckauftraege[i]
        for rid in Set(auftrag.posten.map(\.rechnungID)) {
            guard var r = rechnung(rid) else { continue }
            auftrag.zuruecknehmen(an: &r)
            sichern(r, still: true)
        }
        einstellungen.druckauftraege[i].zurueckgenommen = true
        meldung = Meldung(text: "Druckauftrag zurückgenommen – die Belege stehen wieder in der Druckliste",
                          symbol: "arrow.uturn.backward.circle.fill")
    }

    /// Übernimmt einen Bescheid (1.0.13): je Rechnung „erstattet am" und den
    /// Betrag; „eingereicht" wird mitgesetzt, wo es fehlt. Ein Betrag `nil`
    /// lässt einen schon eingetragenen stehen.
    func bescheidUebernehmen(_ posten: [(id: UUID, cent: Int?)], ziel: Einreichziel, am datum: Date) {
        var fertig = 0
        for p in posten {
            guard var r = rechnung(p.id) else { continue }
            let vorher = r.vollstaendig(person(r.personID))
            r[keyPath: ziel.erstattet] = datum
            if let cent = p.cent { r[keyPath: ziel.erstattetBetrag] = cent }
            if r[keyPath: ziel.eingereicht] == nil { r[keyPath: ziel.eingereicht] = datum }
            if !vorher && r.vollstaendig(person(r.personID)) && r.archivVonHand == nil { fertig += 1 }
            sichern(r, still: true)
        }
        let text = posten.count == 1 ? "1 Erstattung eingetragen" : "\(posten.count) Erstattungen eingetragen"
        meldung = Meldung(text: fertig > 0 ? text + " – \(fertig) vollständig erstattet" : text,
                          symbol: "checkmark.seal.fill", feier: fertig > 0)
    }

    /// Als eingereicht markieren — alle auf einmal, mit dem Datum von heute.
    func einreichen(_ ids: [UUID], ziel: Einreichziel) {
        for id in ids {
            guard var r = rechnung(id), r[keyPath: ziel.eingereicht] == nil else { continue }
            r[keyPath: ziel.eingereicht] = Date()
            sichern(r, still: true)
        }
        meldung = Meldung(text: ids.count == 1 ? "1 Beleg als eingereicht markiert" : "\(ids.count) Belege als eingereicht markiert",
                          symbol: "paperplane.fill")
    }

    func ablegen(_ r: Rechnung, insArchiv: Bool) {
        var neu = r
        let automatisch = r.vollstaendig(person(r.personID))
        neu.archivVonHand = insArchiv == automatisch ? nil : insArchiv
        sichern(neu)
        meldung = Meldung(text: insArchiv ? "Ins Archiv gelegt" : "Zurück bei den offenen Rechnungen",
                          symbol: insArchiv ? "archivebox.fill" : "tray.and.arrow.up.fill")
    }

    // MARK: - Auswahl

    func sichtbar(archiv: Bool, suche: String) -> [Rechnung] {
        let liste = rechnungen.filter { r in
            (aktivePersonID == nil || r.personID == aktivePersonID)
                && r.imArchiv(person(r.personID)) == archiv
                && (suche.isEmpty || r.suchtext.localizedCaseInsensitiveContains(suche))
        }
        let sortierung: Sortierung = archiv && einstellungen.sortierung == .dringlichkeit ? .rechnungsdatum : einstellungen.sortierung
        return sortierung.sortiere(liste, absteigend: einstellungen.absteigend)
    }

    struct Kennzahlen {
        var zuZahlen = 0
        var anzahlOffen = 0
        var faelligBald = 0
        var ueberfaellig = 0
        var erstattungOffen = 0
        var anzahlErstattungOffen = 0
        /// Noch nicht überall eingereicht (bezahlt oder nicht).
        var anzahlEinzureichen = 0
    }

    func kennzahlen(fuer personID: UUID?) -> Kennzahlen {
        var k = Kennzahlen()
        let heute = Kalendertag.heute
        for r in rechnungen where personID == nil || r.personID == personID {
            let p = person(r.personID)
            guard !r.imArchiv(p) else { continue }
            if !r.bezahlt {
                k.zuZahlen += r.betragCent ?? 0
                k.anzahlOffen += 1
                switch r.dringlichkeit(vorlauf: einstellungen.vorlaufTage, heute: heute) {
                case .ueberfaellig: k.ueberfaellig += 1
                case .heute, .bald: k.faelligBald += 1
                default: break
                }
            }
            if !r.eingereicht(p) { k.anzahlEinzureichen += 1 }
            let offen = r.ausstehendeErstattung(p)
            if offen > 0 {
                k.erstattungOffen += offen
                k.anzahlErstattungOffen += 1
            }
        }
        return k
    }

    struct Jahresbilanz: Identifiable {
        var jahr: Int
        var anzahl = 0
        var summe = 0
        var erstattet = 0
        var id: Int { jahr }
        var eigenanteil: Int { summe - erstattet }
    }

    func bilanz(fuer personID: UUID?) -> [Jahresbilanz] {
        var jahre: [Int: Jahresbilanz] = [:]
        for r in rechnungen where personID == nil || r.personID == personID {
            let jahr = (r.rechnungsdatum ?? Kalendertag(r.erfasstAm)).jahr
            var b = jahre[jahr] ?? Jahresbilanz(jahr: jahr)
            b.anzahl += 1
            b.summe += r.betragCent ?? 0
            b.erstattet += r.erstattetCent
            jahre[jahr] = b
        }
        return jahre.values.sorted { $0.jahr > $1.jahr }
    }

    // MARK: - Erinnerungen

    func erinnerungenPlanen() async {
        let e = einstellungen
        await Erinnerungen.planen(rechnungen, personen: personen, vorlauf: e.vorlaufTage,
                                  stunde: e.stunde, an: e.erinnerungenAn)
    }

    /// Alle Kopien im sichtbaren Ordner neu anlegen.
    func ordnerNeuAufbauen() async -> Int {
        guard let ablage else { return 0 }
        let liste = rechnungen
        let personen = self.personen
        let anzahl = await Task.detached(priority: .utility) { () -> Int in
            var n = 0
            for var r in liste {
                r.ordnerpfad = nil
                if ablage.belegAblegen(r, person: personen.first { $0.id == r.personID }) != nil { n += 1 }
            }
            return n
        }.value
        meldung = Meldung(text: "\(anzahl) Belege im Ordner abgelegt", symbol: "folder.fill")
        return anzahl
    }
}

/// Meldet, wenn iCloud etwas Neues gebracht hat (ein anderes Gerät hat eine
/// Rechnung erfasst oder geändert), damit die Liste ohne Neustart stimmt.
@MainActor
final class Wolkenwaechter {
    private let abfrage = NSMetadataQuery()
    private var beobachter: [NSObjectProtocol] = []
    private var verzoegerung: Task<Void, Never>?

    init(_ geaendert: @escaping @MainActor () -> Void) {
        abfrage.searchScopes = [NSMetadataQueryUbiquitousDataScope]
        abfrage.predicate = NSPredicate(format: "%K LIKE '*.json'", NSMetadataItemFSNameKey)
        let melden: (Notification) -> Void = { [weak self] _ in
            Task { @MainActor in
                self?.verzoegerung?.cancel()
                self?.verzoegerung = Task {
                    try? await Task.sleep(for: .milliseconds(600))
                    guard !Task.isCancelled else { return }
                    geaendert()
                }
            }
        }
        let zentrale = NotificationCenter.default
        beobachter.append(zentrale.addObserver(forName: .NSMetadataQueryDidFinishGathering, object: abfrage, queue: .main, using: melden))
        beobachter.append(zentrale.addObserver(forName: .NSMetadataQueryDidUpdate, object: abfrage, queue: .main, using: melden))
        abfrage.start()
    }
}
