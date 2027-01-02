import Foundation
import Network
import Observation
import UserNotifications
#if os(macOS)
import AppKit
#endif

/// Eine Mail, die gerade geschrieben wird.
struct Entwurf: Identifiable {
    let id = UUID()
    var absender: Absender?
    var an = "", kopie = "", blindkopie = ""
    var betreff = ""
    var text = ""
    var bezug: [String] = []
    var istAntwort: Bool { !bezug.isEmpty }
}

struct Absender: Hashable, Identifiable {
    var konto: String
    var adresse: String
    var id: String { konto + "|" + adresse }
}

@MainActor @Observable
final class Zentrale {
    enum Stand: Equatable { case ruht, laeuft(String), fehler(String) }

    private(set) var konten: [Konto] = []
    private(set) var personen: [Person] = []
    private(set) var stand: [String: Stand] = [:]
    /// Erhöht sich, wenn neue oder geänderte Mails gespeichert sind.
    private(set) var fassung = 0
    private(set) var ersteListeDa = false
    /// Wie viele Mails die Volltextsuche schon ganz kennt.
    private(set) var textstand = (mit: 0, alle: 0)
    private(set) var wartetAufWLAN = false
    var anfrage = Suchanfrage()
    /// Ausgewählte Personen — oder allein `suchbereich`.
    var auswahl: Set<String> = []
    static let suchbereich = "#suche"
    /// Kennung der Mail, zu der der Verlauf rollen soll.
    var sprung: String?
    /// Person, deren Verlauf über einen Suchtreffer geöffnet wurde.
    var ausSuche: String?
    var startfehler: String?
    var entwurf: Entwurf?
    var hinweis: String?
    /// Läuft gerade Sichern oder Druckvorbereitung: wie viele von wie vielen.
    private(set) var export: (fertig: Int, gesamt: Int, druck: Bool)?

    /// Von Hand zusammengestellte Threads, ohne die gelöschten.
    private(set) var themen: [Thema] = []
    /// Kennung einer Mail → Threads, in denen sie steckt.
    private(set) var themenJe: [String: [Thema]] = [:]

    /// Welche Verläufe melden; gilt je Gerät.
    private(set) var meldungen: [Meldung] = []
    private(set) static weak var aktuelle: Zentrale?
    /// Mac: holt das geschlossene Fenster zurück.
    @ObservationIgnored var fensterZeigen: () -> Void = {}
    @ObservationIgnored private let melder = Melder()
    @ObservationIgnored private var pruefung: Task<Void, Never>?
    @ObservationIgnored private var zuOeffnen: (kennung: String, adresse: String)?
    @ObservationIgnored private var wach: NSObjectProtocol?

    @ObservationIgnored let speicher: Postspeicher?
    @ObservationIgnored private var laeufe: [String: (id: UUID, aufgabe: Task<Void, Never>)] = [:]
    @ObservationIgnored private var lader: [String: Textlader] = [:]
    @ObservationIgnored private var letzteListe = Date.distantPast
    @ObservationIgnored private var nachladen: [String: Task<Void, Never>] = [:]
    @ObservationIgnored private let netz = NWPathMonitor()
    /// Mails, die gerade aus dem Papierkorb zurückkommen.
    private(set) var kommtZurueck: Set<String> = []
    @ObservationIgnored private var exportauftrag: Task<Void, Never>?
    @ObservationIgnored private var gemeldet: Set<String> = []
    @ObservationIgnored private var listenauftrag: Task<Void, Never>?

    var eigene: Set<String> { Set(konten.flatMap(\.eigeneAdressen)) }
    var mitPapierkorb: Bool {
        get { UserDefaults.standard.object(forKey: "mitPapierkorb") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "mitPapierkorb"); abgleichen() }
    }

    /// Alle Mailtexte holen, damit die Suche sie kennt.
    var alleTexte: Bool {
        get { UserDefaults.standard.object(forKey: "alleTexte") as? Bool ?? true }
        set {
            UserDefaults.standard.set(newValue, forKey: "alleTexte")
            if newValue { abgleichen() } else { nachladen.values.forEach { $0.cancel() }; nachladen = [:] }
        }
    }

    init() {
        #if DEBUG
        if CommandLine.arguments.contains("-pruefschluesselbund") { print("Schlüsselbund: " + Schluesselbund.pruefen()); exit(0) }
        #endif
        if Prueflauf.an { konten = [Prueflauf.konto] }
        else if let d = UserDefaults.standard.data(forKey: "konten"), let k = try? JSONDecoder().decode([Konto].self, from: d) { konten = k }
        do {
            var ordner = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
                .appendingPathComponent("Schriftwechsel", isDirectory: true)
            try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
            // Alles wieder vom Server zu holen — nicht in die Datensicherung.
            var w = URLResourceValues(); w.isExcludedFromBackup = true
            try? ordner.setResourceValues(w)
            #if os(iOS)
            try? FileManager.default.setAttributes([.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication], ofItemAtPath: ordner.path)
            #endif
            speicher = try Postspeicher(Prueflauf.an ? Prueflauf.datei() : ordner.appendingPathComponent("post.sqlite").path)
        } catch {
            speicher = nil
            startfehler = error.localizedDescription
        }
        netz.start(queue: .global(qos: .utility))
        Anlagen.aufraeumen()
        themenLesen()
        Self.aktuelle = self
        melder.zentrale = self
        UNUserNotificationCenter.current().delegate = melder
        if !Prueflauf.an, let d = UserDefaults.standard.data(forKey: "meldungen"), let m = try? JSONDecoder().decode([Meldung].self, from: d) { meldungen = m }
        wachBleiben()
        listeLaden()
        #if os(macOS)
        // Nicht am Fenster: Gemeldet wird auch, wenn es geschlossen ist.
        Task { await kontenBeobachten() }
        Task { await dauerbetrieb() }
        #endif
    }

    // MARK: Konten

    private func kontenSichern() { if Prueflauf.an { return }; UserDefaults.standard.set(try? JSONEncoder().encode(konten), forKey: "konten") }

    /// Prüft Empfang und Versand und übernimmt das Konto erst danach.
    func kontoSichern(_ k: Konto, passwort: String) async throws {
        guard !konten.contains(where: { $0.id != k.id && $0.adresse.lowercased() == k.adresse.lowercased() }) else {
            throw Mailfehler.abgelehnt("Dieses Konto ist schon eingerichtet.")
        }
        let v = try await IMAPVerbindung.anmelden(k, passwort: passwort)
        await v.abmelden()
        if !k.versandserver.isEmpty {
            do { try await SMTP.pruefen(k, passwort: passwort) }
            catch { throw Mailfehler.abgelehnt("Empfang geht, Versand nicht. \(error.localizedDescription)") }
        }
        try Schluesselbund.schreiben(k.id, passwort)
        einsetzen(k, Date())
        kontenAbgleichen()
    }

    private func einsetzen(_ k: Konto, _ zeit: Date) {
        anhalten(k.id)
        if let i = konten.firstIndex(where: { $0.id == k.id }) { konten[i] = k } else { konten.append(k) }
        kontenzeiten[k.id] = zeit
        kontenSichern()
        try? speicher?.eigeneZuordnen(eigene)
        listeLaden()
        abgleichen(k.id)
    }

    /// Entfernt das Konto hier und, wenn die Konten geteilt werden, überall.
    func kontoEntfernen(_ k: Konto) {
        if kontenTeilen { vermerkeGeloescht(k.id) }
        entfernen(k.id)
    }

    private func vermerkeGeloescht(_ id: String) {
        if Prueflauf.an { return }
        do { try Schluesselbund.teilen(GeteiltesKonto(konto: Konto(id: id), passwort: "", geaendert: Date(), geloescht: true)) }
        catch { hinweis = "Auf den anderen Geräten bleibt das Konto bestehen. \(error.localizedDescription)" }
    }

    private func entfernen(_ id: String) {
        anhalten(id)
        konten.removeAll { $0.id == id }
        stand[id] = nil
        kontenzeiten[id] = nil
        kontenSichern()
        Schluesselbund.loeschen(id)
        let speicher = speicher, eigene = eigene
        Task.detached {
            try? speicher?.kontoEntfernen(id)
            try? speicher?.eigeneZuordnen(eigene)
            await self.geaendert()
        }
    }

    // MARK: Konten auf allen Geräten

    /// Gilt je Gerät: Konten über den iCloud-Schlüsselbund teilen.
    var kontenTeilen: Bool {
        get { UserDefaults.standard.object(forKey: "kontenTeilen") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "kontenTeilen"); kontenAbgleichen() }
    }
    private var kontenzeiten: [String: Date] {
        get { UserDefaults.standard.dictionary(forKey: "kontenzeiten") as? [String: Date] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: "kontenzeiten") }
    }

    /// Bewusst am Stück im Hauptfaden: Zwischen Lesen und Anwenden darf sich
    /// kein Konto ändern, sonst käme ein eben gelöschtes zurück.
    func kontenAbgleichen() {
        guard !Prueflauf.an, kontenTeilen, let dort = Schluesselbund.geteilteLesen() else { return }
        let plan = Kontenabgleich(hier: konten, zeiten: kontenzeiten, dort: dort)
        for id in plan.entfernen { entfernen(id) }
        for id in plan.ersetzt { vermerkeGeloescht(id); entfernen(id) }
        for g in plan.uebernehmen {
            do { try Schluesselbund.schreiben(g.konto.id, g.passwort); einsetzen(g.konto, g.geaendert) }
            catch { einmalMelden("Ein Konto von einem anderen Gerät ließ sich nicht übernehmen. \(error.localizedDescription)") }
        }
        for id in plan.hochladen {
            guard let k = konten.first(where: { $0.id == id }), let p = Schluesselbund.lesen(id) else { continue }
            let zeit = kontenzeiten[id] ?? Date()
            kontenzeiten[id] = zeit
            do { try Schluesselbund.teilen(GeteiltesKonto(konto: k, passwort: p, geaendert: zeit)) }
            catch { einmalMelden("Das Konto ist hier eingerichtet, geht aber nicht an deine anderen Geräte. \(error.localizedDescription)") }
        }
    }

    /// Nachgesehen wird alle 20 Sekunden, gemeldet nur einmal je Start.
    private func einmalMelden(_ s: String) { if gemeldet.insert(s).inserted { hinweis = s } }

    /// Der Schlüsselbund meldet Änderungen nicht, also regelmäßig nachsehen.
    func kontenBeobachten() async {
        while !Task.isCancelled {
            kontenAbgleichen()
            themenAbgleichen()
            try? await Task.sleep(for: .seconds(20))
        }
    }

    private func anhalten(_ id: String) {
        laeufe[id]?.aufgabe.cancel(); laeufe[id] = nil
        nachladen.removeValue(forKey: id)?.cancel()
        if let l = lader.removeValue(forKey: id) { Task { await l.schliessen() } }
    }

    // MARK: Abgleich

    var laeuft: Bool { !laeufe.isEmpty }

    func abgleichen(_ nur: String? = nil) {
        guard let speicher else { return }
        for k in konten where nur == nil || k.id == nur {
            guard laeufe[k.id] == nil else { continue }
            guard let passwort = Schluesselbund.lesen(k.id) else {
                stand[k.id] = .fehler("Das Passwort fehlt auf diesem Gerät. Bitte beim Konto neu eintragen."); continue
            }
            stand[k.id] = .laeuft("verbindet …")
            let a = Abgleich(konto: k, passwort: passwort, speicher: speicher, eigene: eigene, mitPapierkorb: mitPapierkorb)
            let id = UUID()
            laeufe[k.id] = (id, Task.detached { [self] in
                var ausgang = Stand.ruht
                do {
                    try await a.lauf { f in await self.fortschritt(k.id, id, f) }
                } catch is CancellationError { return }
                catch { ausgang = .fehler(error.localizedDescription) }
                await self.beendet(k.id, id, ausgang)
            })
        }
    }

    private func fortschritt(_ konto: String, _ lauf: UUID, _ f: Abgleich.Fortschritt) {
        guard laeufe[konto]?.id == lauf else { return }
        stand[konto] = .laeuft("\(f.ordner == "INBOX" ? "Posteingang" : f.ordner): \(f.fertig.formatted()) von \(f.gesamt.formatted())")
        geaendert()
    }
    private func beendet(_ konto: String, _ lauf: UUID, _ s: Stand) {
        guard laeufe[konto]?.id == lauf else { return }
        laeufe[konto] = nil
        stand[konto] = s
        geaendert()
        if s == .ruht { texteNachladen(konto); Task { await meldungenPruefen() } }
    }

    /// Im Hintergrund, in kleinen Paketen: Wer gerade einen Verlauf öffnet,
    /// kommt beim Textlader zwischendurch dran.
    private func texteNachladen(_ konto: String) {
        guard alleTexte, nachladen[konto] == nil, let speicher, let lader = try? lader(konto) else { return }
        wartetAufWLAN = netz.currentPath.isExpensive || netz.currentPath.isConstrained
        if wartetAufWLAN { return }
        let netz = netz
        nachladen[konto] = Task.detached(priority: .utility) { [weak self] in
            do {
                let offen = try speicher.ohneText(konto)
                var i = 0
                while i < offen.count, !Task.isCancelled {
                    if netz.currentPath.isExpensive || netz.currentPath.isConstrained { break }
                    // Aufeinanderfolgende Mails desselben Ordners zusammen.
                    var j = i
                    while j < offen.count, j - i < 30, offen[j].ordner == offen[i].ordner { j += 1 }
                    let texte = try await lader.texte(ordner: offen[i].ordner, nummern: offen[i..<j].map(\.nummer))
                    for m in offen[i..<j] { if let (t, a) = texte[m.nummer] { try speicher.textAblegen(m.id, text: t, aufbau: a) } }
                    i = j
                    if i / 300 != (i - 30) / 300 { await self?.textstandLesen() }
                }
            } catch {} // Der nächste Abgleich setzt fort.
            if !Task.isCancelled { await self?.nachladenFertig(konto) }
        }
    }
    private func nachladenFertig(_ konto: String) { nachladen[konto] = nil; textstandLesen() }

    func textstandLesen() {
        guard let speicher else { return }
        Task { if let s = await Task.detached(operation: { try? speicher.textstand() }).value { textstand = s } }
    }

    /// Solange die App offen ist, alle fünf Minuten nachsehen; alle zwei,
    /// wenn etwas zu melden sein könnte.
    func dauerbetrieb() async {
        while !Task.isCancelled {
            abgleichen()
            try? await Task.sleep(for: .seconds(meldungen.isEmpty ? 300 : 120))
        }
    }

    // MARK: Personenliste

    private func geaendert() { listeLaden() }

    /// Höchstens alle anderthalb Sekunden — beim ersten Abgleich kommen die
    /// Pakete dichter, als sich die Liste sinnvoll neu ordnen ließe.
    func listeLaden(sofort: Bool = false) {
        guard let speicher else { return }
        if listenauftrag != nil { if sofort { listenauftrag?.cancel() } else { return } }
        let warten = sofort ? 0 : max(0, 1.5 - Date().timeIntervalSince(letzteListe))
        listenauftrag = Task {
            try? await Task.sleep(for: .seconds(warten))
            if Task.isCancelled { return }
            listenauftrag = nil
            letzteListe = Date()
            let eigene = eigene
            if let neu = await Task.detached(operation: { try? speicher.personen(eigene: eigene) }).value { personen = neu }
            ersteListeDa = true
            if let z = zuOeffnen { meldungOeffnen(z.kennung, z.adresse) }
            textstandLesen()
            fassung += 1
        }
    }

    func favorit(_ p: Person) { try? speicher?.favorit(p.id, !p.favorit); listeLaden(sofort: true) }
    func zusammenfassen(_ a: Person, _ b: Person) { try? speicher?.zusammenfassen(a, b); listeLaden(sofort: true) }
    func trennen(_ p: Person) { try? speicher?.trennen(p); listeLaden(sofort: true) }

    // MARK: Texte und Anhänge

    func lader(_ konto: String) throws -> Textlader {
        if let l = lader[konto] { return l }
        guard let k = konten.first(where: { $0.id == konto }), let p = Schluesselbund.lesen(konto) else { throw Mailfehler.anmeldung("") }
        let l = Textlader(konto: k, passwort: p)
        lader[konto] = l
        return l
    }

    func anhang(_ m: Mailzeile, _ t: Mailteil) async throws -> URL {
        try Anlagen.ablegen(try await lader(m.konto).teil(ordner: m.ordner, nummer: m.nummer, t), name: t.titel)
    }

    // MARK: Benachrichtigen

    func meldung(_ adressen: [String]) -> Meldung? { meldungen.first { !$0.adressen.isDisjoint(with: adressen) } }

    func meldungSetzen(_ m: Meldung?, fuer adressen: [String]) {
        let neu = meldung(adressen) == nil
        meldungen.removeAll { !$0.adressen.isDisjoint(with: adressen) }
        if var m {
            m.adressen = Set(adressen)
            if neu {
                m.seit = Date()
                // Was schon da ist, ist nicht neu.
                if let da = try? speicher?.ungemeldete(adressen, seit: gestern(m)) { try? speicher?.erledigt(da.map(\.kennung)) }
            }
            meldungen.append(m)
        }
        if !Prueflauf.an { UserDefaults.standard.set(try? JSONEncoder().encode(meldungen), forKey: "meldungen") }
        wachBleiben()
    }
    /// Uhren gehen verschieden, und manche Mail ist lange unterwegs.
    private func gestern(_ m: Meldung) -> Date { m.seit.addingTimeInterval(-86_400) }

    /// Ohne das hielte macOS die App ohne sichtbares Fenster fast an.
    private func wachBleiben() {
        #if os(macOS)
        if meldungen.isEmpty { if let w = wach { ProcessInfo.processInfo.endActivity(w); wach = nil } }
        else if wach == nil { wach = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "Nach neuen Mails sehen") }
        #endif
    }

    /// Nacheinander, sonst meldeten zwei Konten dieselbe Mail doppelt.
    func meldungenPruefen() async {
        guard !meldungen.isEmpty else { return }
        let vorher = pruefung
        let t = Task { await vorher?.value; for m in meldungen { try? await pruefen(m) } }
        pruefung = t
        await t.value
    }

    private func pruefen(_ m: Meldung) async throws {
        guard let speicher else { return }
        // Inzwischen zusammengefasste Adressen gehören dazu.
        let adressen = personen.filter { !m.adressen.isDisjoint(with: $0.adressen) }.reduce(into: m.adressen) { $0.formUnion($1.adressen) }
        let seit = gestern(m), themen = themen
        let neue = try await Task.detached { try speicher.ungemeldete(Array(adressen), seit: seit) }.value
        if neue.isEmpty { return }
        let filter = try await Task.detached { try Meldefilter(m, themen: themen, speicher: speicher) }.value
        var gelesen = Set<String>()
        for (ort, l) in Dictionary(grouping: neue, by: { [$0.konto, $0.ordner] }) {
            if let n = try? await lader(ort[0]).gelesen(ordner: ort[1], nummern: l.map(\.nummer)) { gelesen.formUnion(l.filter { n.contains($0.nummer) }.map(\.kennung)) }
        }
        var melden: [Mailzeile] = [], stumm: [String] = []
        for n in neue {
            if gelesen.contains(n.kennung) { stumm.append(n.kennung); continue }
            // Ohne Text wäre die Entscheidung geraten: beim nächsten Mal.
            guard let voll = try? await mitText(n) else { continue }
            if filter.passt(voll) { melden.append(voll) } else { stumm.append(n.kennung) }
        }
        try speicher.erledigt(stumm)
        let chat = adressen.min() ?? m.id
        if melden.count > 5, let letzte = melden.last { try await Melder.melden(anzahl: melden.count, letzte: letzte, chat: chat) }
        else { for n in melden { try await Melder.melden(n, chat: chat) } }
        try speicher.erledigt(melden.map(\.kennung))
    }

    func zeigtGerade(_ adresse: String) -> Bool {
        #if os(macOS)
        guard NSApp.isActive, NSApp.windows.contains(where: { $0.isVisible && $0.canBecomeMain }) else { return false }
        #endif
        return personen.contains { auswahl.contains($0.id) && $0.adressen.contains(adresse) }
    }

    /// Nach dem Antippen einer Meldung. Beim Kaltstart ist die Liste noch
    /// nicht da, dann holt `listeLaden` es nach.
    func meldungOeffnen(_ kennung: String, _ adresse: String) {
        #if os(macOS)
        NSApp.activate(); fensterZeigen()
        #endif
        guard let p = personen.first(where: { $0.adressen.contains(adresse) }) else { zuOeffnen = (kennung, adresse); return }
        zuOeffnen = nil
        ausSuche = nil
        sprung = kennung
        auswahl = [p.id]
    }

    #if os(iOS)
    /// Von iOS geweckt: zuerst nur die Posteingänge, dann, soweit die Zeit
    /// reicht, alles. Kehrt bei Ablauf sofort zurück, sonst beendet iOS die App.
    func hintergrundabruf() async {
        guard !meldungen.isEmpty, let speicher else { return }
        Hintergrund.anmelden()
        var fertig = false
        let arbeit = Task {
            defer { fertig = true }
            if personen.isEmpty, let p = try? speicher.personen(eigene: eigene) { personen = p }
            await withTaskGroup(of: Void.self) { g in
                for k in konten {
                    guard let p = Schluesselbund.lesen(k.id) else { continue }
                    let a = Abgleich(konto: k, passwort: p, speicher: speicher, eigene: eigene, nurEingang: true)
                    g.addTask { try? await a.lauf { _ in } }
                }
            }
            await meldungenPruefen()
            if Task.isCancelled { return }
            abgleichen()
            while laeuft, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(300)) }
            await meldungenPruefen()
        }
        while !fertig, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(200)) }
        arbeit.cancel()
    }
    #endif

    // MARK: Papierkorb

    /// Legt die Mail auf dem Server zurück. Die Markierung verschwindet erst,
    /// wenn der Abgleich sie am neuen Ort gefunden hat.
    func wiederherstellen(_ m: Mailzeile) {
        guard m.imPapierkorb, kommtZurueck.insert(m.kennung).inserted else { return }
        Task {
            defer { kommtZurueck.remove(m.kennung) }
            do {
                guard let weg = try speicher?.rueckweg(m) else { throw Mailfehler.abgelehnt("Der Papierkorb ist nicht mehr bekannt.") }
                try await lader(m.konto).zurueckholen(m.nummer, aus: m.ordner, gueltigkeit: weg.gueltigkeit, nach: weg.ziel)
            } catch { hinweis = "„\(m.titel)“ ließ sich nicht wiederherstellen. \(error.localizedDescription)"; return }
            // Ein laufender Abgleich könnte am Posteingang schon vorbei sein.
            await laeufe[m.konto]?.aufgabe.value
            abgleichen(m.konto)
            await laeufe[m.konto]?.aufgabe.value
            listeLaden(sofort: true)
            await listenauftrag?.value
        }
    }

    // MARK: Threads

    private func themenLesen() {
        let neu = ((try? speicher?.themen()) ?? []).filter { !$0.geloescht }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        if neu == themen { return }
        themen = neu
        themenJe = neu.reduce(into: [:]) { aus, t in for k in t.kennungen { aus[k, default: []].append(t) } }
    }

    private func themaSichern(_ t: Thema) {
        do { try speicher?.themaSichern(t) } catch { hinweis = "Der Thread ließ sich nicht speichern. \(error.localizedDescription)" }
        themenLesen()
        themenAbgleichen()
    }

    func themaAnlegen(_ name: String, _ kennungen: Set<String>) -> String {
        let t = Thema(name: name, kennungen: kennungen)
        themaSichern(t)
        return t.id
    }

    /// Ein Thread ohne Mails wäre nirgends mehr zu sehen und wird aufgelöst.
    func themaAendern(_ id: String, _ tun: (inout Thema) -> Void) {
        guard var t = themen.first(where: { $0.id == id }) else { return }
        let alt = t
        tun(&t)
        if t == alt { return }
        t.geaendert = Date()
        if t.kennungen.isEmpty { t.geloescht = true; t.name = "" }
        themaSichern(t)
    }

    /// Über denselben Weg wie die Konten, mit demselben Schalter.
    private func themenAbgleichen() {
        guard !Prueflauf.an, kontenTeilen, let speicher, let hier = try? speicher.themen(), let dort = Schluesselbund.threadsLesen() else { return }
        let plan = Thema.abgleich(hier: hier, dort: dort)
        for t in plan.uebernehmen { try? speicher.themaSichern(t) }
        for t in plan.hochladen {
            do { try Schluesselbund.teilen(t) } catch { einmalMelden("Deine Threads bleiben vorerst nur auf diesem Gerät. \(error.localizedDescription)") }
        }
        if !plan.uebernehmen.isEmpty { themenLesen() }
    }

    // MARK: Als PDF sichern

    /// Jede Mail als eigenes PDF in den gewählten Ordner, auf Wunsch mit ihren
    /// Anhängen. Fehlende Texte werden vorher vom Server geholt.
    func alsPDF(_ mails: [Mailzeile], mitAnhaengen: Bool, in ordner: URL) {
        guard export == nil, !mails.isEmpty else { return }
        export = (0, mails.count, false)
        exportauftrag = Task {
            let frei = ordner.startAccessingSecurityScopedResource()
            defer { if frei { ordner.stopAccessingSecurityScopedResource() }; export = nil; exportauftrag = nil }
            var fertig = 0, anhaenge = 0, gescheitert: [String] = []
            for (i, m) in mails.enumerated() {
                if Task.isCancelled { break }
                do {
                    let voll = try await mitText(m)
                    _ = try await Task.detached { try Mailpdf.ablegen(voll, in: ordner) }.value
                    fertig += 1
                    if mitAnhaengen { try await anhaengeSichern(voll, in: ordner, &anhaenge, &gescheitert) }
                } catch is CancellationError { break }
                catch { gescheitert.append("„\(m.titel)“: \(error.localizedDescription)") }
                export = (i + 1, mails.count, false)
            }
            hinweis = bericht(fertig == 1 ? "1 PDF" : "\(fertig.formatted()) PDFs", einzeln: fertig == 1, anhaenge, ordner, gescheitert)
        }
    }

    /// Alle Mails als EIN fortlaufendes PDF. Fehlt ein Text, entsteht keines:
    /// Ein lückenhafter Verlauf sähe vollständig aus.
    func verlaufSichern(_ mails: [Mailzeile], _ titel: Verlaufstitel, mitAnhaengen: Bool, in ordner: URL) {
        guard export == nil, !mails.isEmpty else { return }
        export = (0, mails.count, false)
        exportauftrag = Task {
            let frei = ordner.startAccessingSecurityScopedResource()
            defer { if frei { ordner.stopAccessingSecurityScopedResource() }; export = nil; exportauftrag = nil }
            do {
                let voll = try await mitTexten(mails, druck: false)
                _ = try await Task.detached { try Verlaufspdf.ablegen(voll, titel, in: ordner) }.value
                var anhaenge = 0, gescheitert: [String] = []
                do { if mitAnhaengen { for m in voll { try await anhaengeSichern(m, in: ordner, &anhaenge, &gescheitert) } } } catch is CancellationError {}
                hinweis = bericht("Der Verlauf", einzeln: true, anhaenge, ordner, gescheitert)
            } catch { hinweis = Task.isCancelled ? "Abgebrochen, der Verlauf ist nicht gesichert." : "Der Verlauf ist nicht gesichert. \(error.localizedDescription)" }
        }
    }

    private func anhaengeSichern(_ m: Mailzeile, in ordner: URL, _ zahl: inout Int, _ gescheitert: inout [String]) async throws {
        for t in m.aufbau.anhaenge {
            do {
                let d = try await lader(m.konto).teil(ordner: m.ordner, nummer: m.nummer, t)
                try Task.checkCancellation()
                _ = try await Task.detached { try Mailpdf.ablegen(d, anhang: t.titel, zu: m, in: ordner) }.value
                zahl += 1
            } catch {
                if Task.isCancelled { throw CancellationError() }
                gescheitert.append("Anhang „\(t.titel)“: \(error.localizedDescription)")
            }
        }
    }

    private func bericht(_ was: String, einzeln: Bool, _ anhaenge: Int, _ ordner: URL, _ gescheitert: [String]) -> String {
        let name = (try? ordner.resourceValues(forKeys: [.localizedNameKey]).localizedName) ?? ordner.lastPathComponent
        let dazu = anhaenge == 0 ? "" : anhaenge == 1 ? " und 1 Anhang" : " und \(anhaenge.formatted()) Anhänge"
        var s = was + dazu + (einzeln && anhaenge == 0 ? " liegt" : " liegen") + " \(name == "File Provider Storage" ? "im gewählten Ordner" : "im Ordner „\(name)“")."
        if Task.isCancelled { s = "Abgebrochen. " + s }
        if !gescheitert.isEmpty {
            s += "\n\nNicht gesichert: \(gescheitert.count.formatted())\n" + gescheitert.prefix(3).joined(separator: "\n") + (gescheitert.count > 3 ? "\n…" : "")
        }
        return s
    }

    private func mitTexten(_ mails: [Mailzeile], druck: Bool) async throws -> [Mailzeile] {
        var voll: [Mailzeile] = []
        for m in mails {
            try Task.checkCancellation()
            voll.append(try await mitText(m))
            export = (voll.count, mails.count, druck)
        }
        return voll
    }

    /// Ein Druckauftrag für alle gewählten Mails: jede auf eigener Seite oder,
    /// mit Titel, als fortlaufender Verlauf.
    func drucken(_ mails: [Mailzeile], verlauf: Verlaufstitel? = nil) {
        guard export == nil, !mails.isEmpty else { return }
        export = (0, mails.count, true)
        exportauftrag = Task {
            defer { export = nil; exportauftrag = nil }
            do {
                let fertig = try await mitTexten(mails, druck: true)
                let pdf = await Task.detached { verlauf.map { Verlaufspdf.daten(fertig, $0) } ?? Mailpdf.daten(fertig) }.value
                try Task.checkCancellation()
                try Drucker.drucken(pdf, titel: verlauf?.titel ?? (mails.count == 1 ? mails[0].titel : "\(mails.count.formatted()) Mails"))
            } catch { if !Task.isCancelled { hinweis = "Gedruckt wurde nichts. \(error.localizedDescription)" } }
        }
    }
    func exportAbbrechen() { exportauftrag?.cancel() }

    private func mitText(_ m: Mailzeile) async throws -> Mailzeile {
        if m.text != nil { return m }
        guard let (t, a) = try await lader(m.konto).texte(ordner: m.ordner, nummern: [m.nummer])[m.nummer] else {
            throw Mailfehler.abgelehnt("Der Text ist auf dem Server nicht mehr zu finden.")
        }
        try speicher?.textAblegen(m.id, text: t, aufbau: a)
        var n = m; n.text = t; n.aufbau = a
        return n
    }

    // MARK: Suche

    func sucheOeffnen(_ text: String? = nil) {
        if let text { anfrage = Suchanfrage(text: text) }
        auswahl = [Self.suchbereich]
    }

    /// Zeigt eine gefundene Mail an ihrer Stelle im Schriftwechsel.
    /// Falsch, wenn sie zu niemandem in der Liste gehört.
    func zeigeImVerlauf(_ m: Mailzeile) -> Bool {
        let gegenueber = m.vonMir ? (m.an + m.kopie).map(\.adresse) : [m.von.adresse]
        guard let p = gegenueber.lazy.compactMap({ a in self.personen.first { $0.adressen.contains(a) } }).first else { return false }
        sprung = m.kennung
        ausSuche = p.id
        auswahl = [p.id]
        return true
    }

    // MARK: Schreiben

    var absender: [Absender] {
        konten.filter { !$0.versandserver.isEmpty }.flatMap { k in
            ([k.adresse] + k.weitereAdressen).filter { $0.contains("@") }.map { Absender(konto: k.id, adresse: $0) }
        }
    }

    func neueMail(an p: [Person], konto: String? = nil) {
        entwurf = Entwurf(absender: absender.first { $0.konto == konto } ?? absender.first,
                          an: p.map { Adresse(name: $0.name, adresse: $0.adressen[0]).feld }.joined(separator: ", "))
    }

    func antworten(_ m: Mailzeile, allen: Bool) {
        let eigene = eigene
        func fremd(_ l: [Adresse]) -> [Adresse] { l.filter { !eigene.contains($0.adresse) } }
        var e = Entwurf()
        // Mit der Adresse antworten, an die geschrieben wurde.
        let beteiligt = Set((m.an + m.kopie + [m.von]).map(\.adresse))
        e.absender = absender.first { $0.konto == m.konto && beteiligt.contains($0.adresse.lowercased()) } ?? absender.first { $0.konto == m.konto } ?? absender.first
        var an = m.vonMir ? m.an : (m.antwortAn.isEmpty ? [m.von] : m.antwortAn)
        var kopie: [Adresse] = []
        if allen {
            if !m.vonMir { an += fremd(m.an) }
            kopie = fremd(m.kopie)
        }
        var gesehen = Set<String>()
        an = an.filter { !$0.adresse.isEmpty && gesehen.insert($0.adresse).inserted }
        kopie = kopie.filter { gesehen.insert($0.adresse).inserted }
        e.an = an.map(\.feld).joined(separator: ", ")
        e.kopie = kopie.map(\.feld).joined(separator: ", ")
        let b = m.betreff
        e.betreff = ["re:", "aw:"].contains(where: b.lowercased().hasPrefix) ? b : "Re: " + b
        let f = Date.FormatStyle(date: .numeric, time: .shortened, locale: Locale(identifier: "de_DE"))
        e.text = "\n\nAm \(m.datum.formatted(f)) schrieb \(m.von.voll):\n\n" + (m.text ?? "").components(separatedBy: "\n").map { $0.hasPrefix(">") ? ">" + $0 : "> " + $0 }.joined(separator: "\n")
        if m.kennung.hasPrefix("<") { e.bezug = m.bezuege.matches(of: /<[^<>\s]+>/).map { String($0.output) } + [m.kennung] }
        entwurf = e
    }

    /// Verschickt und legt die Kopie ab. Wirft nur, solange nichts verschickt ist.
    func senden(_ a: Ausgang, konto id: String) async throws {
        guard let k = konten.first(where: { $0.id == id }), let passwort = Schluesselbund.lesen(id) else { throw Mailfehler.anmeldung("") }
        try await SMTP.senden(a, konto: k, passwort: passwort)
        if Anbieter.fuer(server: k.server)?.legtSelbstAb != true {
            do {
                guard let ordner = try speicher?.gesendetOrdner(id) else { throw Mailfehler.abgelehnt("kein Ordner „Gesendet“ gefunden") }
                try await lader(id).ablegen(a.daten(mitBlindkopie: true), in: ordner)
            } catch { hinweis = "Die Mail ist verschickt. Nur die Kopie im Ordner „Gesendet“ ließ sich nicht ablegen: \(error.localizedDescription)" }
        }
        abgleichen(id)
    }
}

extension Adresse {
    /// Schreibweise fürs Eingabefeld; Namen mit Komma brauchen Anführung.
    var feld: String {
        if name.isEmpty { return adresse }
        let n = name.replacingOccurrences(of: "\"", with: "")
        return (n.contains { ",;<>():@".contains($0) } ? "\"\(n)\"" : n) + " <\(adresse)>"
    }
}

/// Geöffnete Anhänge: liegen nur vorübergehend auf der Platte.
enum Anlagen {
    private static var ordner: URL { FileManager.default.temporaryDirectory.appendingPathComponent("Anlagen", isDirectory: true) }
    static func aufraeumen() { try? FileManager.default.removeItem(at: ordner) }
    static func ablegen(_ d: Data, name: String) throws -> URL {
        let o = ordner.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: o, withIntermediateDirectories: true)
        let ziel = o.appendingPathComponent(name.isEmpty ? "Anhang" : name)
        try d.write(to: ziel)
        return ziel
    }
}

/// Start mit `-pruefkonto` (nur Debug-Bau): erfundenes Konto am örtlichen
/// `Kernpruefung/pruefserver.py`, eigene Datenbank, nichts bleibt zurück.
enum Prueflauf {
    #if DEBUG
    static let an = CommandLine.arguments.contains("-pruefkonto")
    #else
    static let an = false
    #endif
    static let konto = Konto(id: "pruefung", adresse: "ich@beispiel.de", server: "localhost", port: 11430, versandserver: "localhost", versandport: 11465, absendername: "Max Beispiel")
    static let passwort = "test"
    static func datei() -> String { FileManager.default.temporaryDirectory.appendingPathComponent("pruefung-\(UUID().uuidString).sqlite").path }
}
