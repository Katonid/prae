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

    init() {
        d.register(defaults: ["erinnerungenAn": true, "vorlaufTage": 3, "stunde": 9, "sperreAn": true])
        erinnerungenAn = d.bool(forKey: "erinnerungenAn")
        vorlaufTage = d.integer(forKey: "vorlaufTage")
        stunde = d.integer(forKey: "stunde")
        sperreAn = d.bool(forKey: "sperreAn")
        sortierung = Sortierung(rawValue: d.string(forKey: "sortierung") ?? "") ?? .dringlichkeit
        absteigend = d.bool(forKey: "absteigend")
        letztePerson = d.string(forKey: "letztePerson")
        filter = Bildfilter(rawValue: d.string(forKey: "filter") ?? "") ?? .farbe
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
    var ausstehend = 0

    /// Für wen gerade gearbeitet wird; `nil` heißt „alle".
    var aktivePersonID: UUID?
    /// Ob die Person für diese Sitzung schon gewählt ist (beim Start wird
    /// immer gefragt — Ansage des Nutzers).
    var personGewaehlt = false

    /// Aus einer Benachrichtigung heraus zu öffnen.
    var oeffnen: UUID?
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
        ausstehend = bestand.ausstehend
        if let id = aktivePersonID, !personen.contains(where: { $0.id == id }) { aktivePersonID = nil }
        await erinnerungenPlanen()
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
        Task.detached { try? ablage?.sichern(liste) }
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
            let pfad = await Task.detached(priority: .utility) { () -> String? in
                if let scan { try? ablage.scanSichern(scan, fuer: fertig.id) }
                let pfad = ablage.belegAblegen(fertig, person: person)
                var mitPfad = fertig
                mitPfad.ordnerpfad = pfad
                try? ablage.sichern(mitPfad)
                return pfad
            }.value
            if let i = rechnungen.firstIndex(where: { $0.id == fertig.id }), rechnungen[i].ordnerpfad != pfad {
                rechnungen[i].ordnerpfad = pfad
            }
            await erinnerungenPlanen()
        }
    }

    func loeschen(_ r: Rechnung) {
        rechnungen.removeAll { $0.id == r.id }
        let ablage = self.ablage
        Task.detached { ablage?.loeschen(r) }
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
