import PhotosUI
import SwiftUI
import UniformTypeIdentifiers
import VisionKit

/// Die Grundoberfläche: alle Rechnungen der gewählten Person, oben die
/// Kennzahlen, unten der Knopf zum Scannen.
struct UebersichtView: View {
    @Environment(Belegwerk.self) private var werk
    @State private var archiv = false
    @State private var suche = ""
    @State private var pfad = NavigationPath()
    @State private var einstellungen = false
    @State private var export = false
    @State private var kopien = false
    @State private var einreichen = false
    @State private var steuer = false
    /// Scanner, Fotos und Dateien liefern an den Bescheidleser statt an die
    /// Erfassung (1.0.13).
    @State private var fuerBescheid = false
    @State private var bescheidQuelle: Erfassungsquelle?
    @State private var eingangFrage: Belegwerk.Eingang?
    /// Blätterer direkt aus der Übersicht (Kontextmenü „Beleg ansehen").
    @State private var blaettern: Ansicht2?

    struct Ansicht2: Identifiable { let id: UUID }
    /// Was der Scanner liefern soll: `nil` = der Leser entscheidet.
    @State private var scanArt: Belegart?
    @State private var quelle: Erfassungsquelle?
    @State private var scanner = false
    @State private var fotoauswahl: [PhotosPickerItem] = []
    @State private var fotosOffen = false
    @State private var dateienOffen = false
    @State private var importFehler: String?

    var body: some View {
        @Bindable var e = werk.einstellungen
        NavigationStack(path: $pfad) {
            ScrollView {
                VStack(spacing: 18) {
                    kopf
                    Picker("Ansicht", selection: $archiv.animation(.spring(duration: 0.4))) {
                        Text("Offen").tag(false)
                        Text("Archiv").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal)

                    if archiv { bilanz }

                    let liste = werk.sichtbar(archiv: archiv, suche: suche)
                    if liste.isEmpty {
                        leer
                    } else {
                        LazyVStack(alignment: .leading, spacing: 12) {
                            ForEach(gruppen(liste), id: \.titel) { g in
                                if let titel = g.titel {
                                    gruppenkopf(titel, symbol: g.symbol, anzahl: g.rechnungen.count, summe: g.summe)
                                }
                                ForEach(g.rechnungen) { r in
                                    NavigationLink(value: r.id) {
                                        RechnungKarte(rechnung: r, person: werk.person(r.personID),
                                                      zeigePerson: werk.aktivePersonID == nil,
                                                      vorlauf: werk.einstellungen.vorlaufTage)
                                    }
                                    .buttonStyle(.plain)
                                    .contextMenu { kontextmenue(r) }
                                    .transition(.asymmetric(insertion: .scale(scale: 0.92).combined(with: .opacity),
                                                            removal: .opacity))
                                }
                            }
                        }
                        .padding(.horizontal)
                        .animation(.spring(duration: 0.45), value: liste.map(\.id))
                    }
                    Spacer(minLength: 110)
                }
            }
            .background(alignment: .top) {
                Aurora(dunkel: false, tempo: 0.12)
                    .frame(height: 380)
                    .mask(LinearGradient(colors: [.black, .black.opacity(0)], startPoint: .top, endPoint: .bottom))
                    .ignoresSafeArea()
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle(werk.aktivePerson?.name ?? "Alle")
            .searchable(text: $suche, prompt: "Arzt, Leistung, Nummer …")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        withAnimation(.spring(duration: 0.5)) { werk.personGewaehlt = false }
                    } label: {
                        Avatar(person: werk.aktivePerson, groesse: 32)
                    }
                    .accessibilityLabel("Person wechseln")
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Menu {
                        Picker("Sortieren nach", selection: $e.sortierung) {
                            ForEach(Sortierung.allCases) { s in
                                Label(s.titel, systemImage: s.symbol).tag(s)
                            }
                        }
                        Toggle(isOn: $e.absteigend) {
                            Label("Umgekehrt", systemImage: "arrow.up.arrow.down")
                        }
                    } label: {
                        Image(systemName: "arrow.up.arrow.down")
                    }
                    .accessibilityLabel("Sortieren")
                    if !werk.zumEinreichen.isEmpty {
                        Button {
                            kopien = true
                        } label: {
                            Image(systemName: "printer")
                                .overlay(alignment: .topTrailing) {
                                    let n = werk.ausstehendeAusdrucke.count
                                    if n > 0 {
                                        Text("\(n)")
                                            .font(.caption2.weight(.bold))
                                            .foregroundStyle(.white)
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 1)
                                            .background(Stil.koralle, in: Capsule())
                                            .offset(x: 10, y: -8)
                                    }
                                }
                        }
                        .accessibilityLabel("Ausfertigungen drucken")
                        .accessibilityValue("\(werk.ausstehendeAusdrucke.count) Belege")
                    }
                    Button {
                        einreichen = true
                    } label: {
                        Image(systemName: "paperplane")
                    }
                    .accessibilityLabel("Einreichen: Anzahl und Summe")
                    .disabled(werk.rechnungen.isEmpty)
                    Menu {
                        Button { export = true } label: { Label("Excel-Tabelle", systemImage: "tablecells") }
                        Button { steuer = true } label: {
                            Label("Jahresübersicht für die Steuer", systemImage: "doc.text.below.ecg")
                        }
                    } label: {
                        Image(systemName: "tablecells")
                    }
                    .accessibilityLabel("Tabelle und Steuer-Jahresübersicht")
                    .disabled(werk.rechnungen.isEmpty)
                    Button {
                        einstellungen = true
                    } label: {
                        Image(systemName: "gearshape")
                    }
                    .accessibilityLabel("Einstellungen")
                }
            }
            .safeAreaInset(edge: .bottom) { scanleiste }
            .navigationDestination(for: UUID.self) { id in
                RechnungDetailView(id: id)
            }
        }
        .sheet(isPresented: $einstellungen) { EinstellungenView() }
        .sheet(isPresented: $export) { ExportView(personID: werk.aktivePersonID) }
        .sheet(isPresented: $kopien) { DruckView() }
        .sheet(isPresented: $einreichen) { EinreichungView() }
        .sheet(isPresented: $steuer) { SteuerView() }
        .fullScreenCover(item: $blaettern) { start in
            BlaettererView(folge: werk.blaetterfolge, start: start.id) { id in
                pfad = NavigationPath([id])
            }
        }
        .onChange(of: folgeIDs, initial: true) { _, neu in werk.blaetterfolge = neu }
        .sheet(item: $bescheidQuelle) { q in BescheidView(quelle: q) }
        .confirmationDialog("Was ist das?", isPresented: Binding(get: { eingangFrage != nil },
                                                                 set: { if !$0 { eingangFrage = nil; werk.eingang = nil } }),
                            titleVisibility: .visible, presenting: eingangFrage) { e in
            Button("Rechnung oder Beleg erfassen") { eingangVerarbeiten(e, bescheid: false) }
            Button("Bescheid einlesen (Erstattung)") { eingangVerarbeiten(e, bescheid: true) }
            Button("Abbrechen", role: .cancel) { werk.eingang = nil }
        } message: { e in
            Text(e.dateien.count == 1 ? "„\(e.name)“ wurde mit Arztrechnungen geteilt." : "\(e.dateien.count) Dateien wurden mit Arztrechnungen geteilt.")
        }
        .onChange(of: werk.eingang) { _, neu in if let neu { eingangFrage = neu } }
        .onAppear { if let e = werk.eingang { eingangFrage = e } }
        .fullScreenCover(isPresented: $scanner) {
            Dokumentscanner { seiten in
                scanner = false
                if !seiten.isEmpty { weiter(.bilder(seiten, entzerren: false, art: scanArt)) }
            } abbruch: {
                scanner = false
            }
            .ignoresSafeArea()
        }
        .sheet(item: $quelle) { q in
            ErfassungView(quelle: q, personID: werk.aktivePersonID ?? werk.personen.first?.id)
        }
        .photosPicker(isPresented: $fotosOffen, selection: $fotoauswahl, maxSelectionCount: 12, matching: .images)
        .onChange(of: fotoauswahl) { _, neu in
            guard !neu.isEmpty else { return }
            Task { await fotosLaden(neu) }
        }
        .fileImporter(isPresented: $dateienOffen, allowedContentTypes: [.pdf, .image], allowsMultipleSelection: true) { ergebnis in
            dateienLaden(ergebnis)
        }
        .alert("Einlesen fehlgeschlagen", isPresented: Binding(get: { importFehler != nil }, set: { if !$0 { importFehler = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(importFehler ?? "")
        }
        .onChange(of: werk.oeffnen) { _, id in
            guard let id, werk.rechnung(id) != nil else { return }
            werk.oeffnen = nil
            pfad = NavigationPath([id])
        }
    }

    // MARK: Kopf

    /// Vier Kennzahlen. Auf dem iPad nebeneinander über die ganze Breite,
    /// auf dem iPhone zum Wischen (1.0.12: bis dahin feste Breite — auf dem
    /// iPad brach „21.228,60 €" um, und die Karten waren verschieden hoch).
    private var kopf: some View {
        let k = werk.kennzahlen(fuer: werk.aktivePersonID)
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { kennzahlen(k, breit: true) }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal)
                .padding(.vertical, 4)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) { kennzahlen(k, breit: false) }
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal)
                    .padding(.vertical, 4)
            }
            .scrollClipDisabled()
        }
    }

    @ViewBuilder
    private func kennzahlen(_ k: Belegwerk.Kennzahlen, breit: Bool) -> some View {
        kennzahl(titel: "Zu zahlen", wert: Geld.text(k.zuZahlen),
                 zeile: k.anzahlOffen == 1 ? "1 Rechnung" : "\(k.anzahlOffen) Rechnungen",
                 symbol: "creditcard.fill", farbe: Stil.petrol, breit: breit)
        kennzahl(titel: "Fällig", wert: "\(k.ueberfaellig + k.faelligBald)",
                 zeile: k.ueberfaellig > 0 ? "\(k.ueberfaellig) überfällig" : "in den nächsten \(werk.einstellungen.vorlaufTage) Tagen",
                 symbol: k.ueberfaellig > 0 ? "exclamationmark.triangle.fill" : "clock.fill",
                 farbe: k.ueberfaellig > 0 ? Stil.rot : Stil.bernstein, breit: breit)
        kennzahl(titel: "Einzureichen", wert: "\(k.anzahlEinzureichen)",
                 zeile: k.anzahlEinzureichen == 1 ? "Beleg noch nicht eingereicht" : "Belege noch nicht eingereicht",
                 symbol: "paperplane.fill", farbe: Stil.bernstein, breit: breit)
        kennzahl(titel: "Erstattung offen", wert: Geld.text(k.erstattungOffen),
                 zeile: k.anzahlErstattungOffen == 1 ? "aus 1 Rechnung" : "aus \(k.anzahlErstattungOffen) Rechnungen",
                 symbol: "arrow.uturn.backward.circle.fill", farbe: Stil.violett, breit: breit)
    }

    private func kennzahl(titel: String, wert: String, zeile: String, symbol: String, farbe: Color, breit: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: symbol).foregroundStyle(farbe)
                Text(titel).foregroundStyle(.secondary)
            }
            .font(.subheadline.weight(.semibold))
            Text(wert)
                .font(.system(size: 26, weight: .bold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.55)
                .contentTransition(.numericText())
                .animation(.spring, value: wert)
            Text(zeile).font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(minWidth: breit ? 170 : 186, maxWidth: breit ? .infinity : 186, maxHeight: .infinity, alignment: .topLeading)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    // MARK: Gruppen

    struct Gruppe {
        /// `nil` = ohne Überschrift (eine einzige Liste).
        var titel: String?
        var symbol: String
        var rechnungen: [Rechnung]
        var summe: Int
    }

    /// Offen und nach Dringlichkeit sortiert: gruppiert nach dem nächsten
    /// Schritt (Zu bezahlen → Einzureichen → Warten auf Erstattung), die
    /// Reihenfolge in der Gruppe bleibt. Sonst (Archiv, Suche, andere
    /// Sortierung) eine Liste ohne Überschriften.
    private func gruppen(_ liste: [Rechnung]) -> [Gruppe] {
        guard !archiv, suche.isEmpty, werk.einstellungen.sortierung == .dringlichkeit else {
            return [Gruppe(titel: nil, symbol: "", rechnungen: liste, summe: 0)]
        }
        var ergebnis: [Gruppe] = []
        for phase in Rechnung.Phase.allCases {
            var drin: [Rechnung] = []
            var summe = 0
            for r in liste where r.phase(werk.person(r.personID)) == phase {
                drin.append(r)
                summe += r.betragCent ?? 0
            }
            if !drin.isEmpty { ergebnis.append(Gruppe(titel: phase.titel, symbol: phase.symbol, rechnungen: drin, summe: summe)) }
        }
        return ergebnis
    }

    private func gruppenkopf(_ titel: String, symbol: String, anzahl: Int, summe: Int) -> some View {
        HStack(spacing: 8) {
            Label(titel, systemImage: symbol)
                .font(.subheadline.weight(.bold))
            Text("\(anzahl)")
                .font(.caption.weight(.bold)).monospacedDigit()
                .padding(.horizontal, 7).padding(.vertical, 2)
                .background(Color.secondary.opacity(0.18), in: Capsule())
            Spacer()
            Text(Geld.text(summe))
                .font(.subheadline.weight(.semibold)).monospacedDigit()
                .foregroundStyle(.secondary)
        }
        .foregroundStyle(.secondary)
        .padding(.horizontal, 6)
        .padding(.top, 10)
        .accessibilityElement(children: .combine)
    }

    // MARK: Archiv-Bilanz

    @ViewBuilder
    private var bilanz: some View {
        let jahre = werk.bilanz(fuer: werk.aktivePersonID).prefix(3)
        if !jahre.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Label("Jahresbilanz", systemImage: "chart.bar.xaxis").font(.headline)
                ForEach(Array(jahre)) { b in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(String(b.jahr)).font(.subheadline.weight(.bold))
                            Spacer()
                            Text("\(b.anzahl) Rechnungen · \(Geld.text(b.summe))")
                                .font(.subheadline).foregroundStyle(.secondary).monospacedDigit()
                        }
                        GeometryReader { g in
                            let anteil = b.summe > 0 ? CGFloat(b.erstattet) / CGFloat(b.summe) : 0
                            ZStack(alignment: .leading) {
                                Capsule().fill(Stil.koralle.opacity(0.25))
                                Capsule().fill(Stil.minze.gradient).frame(width: g.size.width * min(1, max(0, anteil)))
                            }
                        }
                        .frame(height: 10)
                        HStack {
                            Text("erstattet \(Geld.text(b.erstattet))").foregroundStyle(Stil.minze)
                            Spacer()
                            Text("Eigenanteil \(Geld.text(b.eigenanteil))").foregroundStyle(Stil.koralle)
                        }
                        .font(.caption.weight(.semibold)).monospacedDigit()
                    }
                }
            }
            .padding(18)
            .karte()
            .padding(.horizontal)
        }
    }

    // MARK: Leer

    private var leer: some View {
        VStack(spacing: 14) {
            Image(systemName: archiv ? "archivebox" : (suche.isEmpty ? "doc.viewfinder" : "magnifyingglass"))
                .font(.system(size: 54, weight: .light))
                .foregroundStyle(Stil.marke)
                .symbolEffect(.pulse, options: .repeating, isActive: !archiv && suche.isEmpty)
            Text(archiv ? "Das Archiv ist leer" : (suche.isEmpty ? "Keine offenen Rechnungen" : "Nichts gefunden"))
                .font(.title3.weight(.bold))
            Text(archiv
                 ? "Bezahlte und vollständig erstattete Rechnungen wandern von selbst hierher."
                 : (suche.isEmpty ? "Tippe unten auf „Scannen\u{201C} und halte die Kamera über die erste Seite." : "Versuche einen anderen Suchbegriff."))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
        }
        .padding(.top, 50)
    }

    // MARK: Scannen

    private var scanleiste: some View {
        HStack(spacing: 12) {
            Button {
                scanArt = nil
                fuerBescheid = false
                if VNDocumentCameraViewController.isSupported {
                    scanner = true
                } else {
                    fotosOffen = true
                }
            } label: {
                Label("Rechnung scannen", systemImage: "doc.viewfinder.fill")
                    .font(.headline)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
            }
            .buttonStyle(.glassProminent)
            .tint(Stil.petrol)
            .disabled(werk.personen.isEmpty)

            Menu {
                if VNDocumentCameraViewController.isSupported {
                    Button {
                        fuerBescheid = false
                        scanArt = .apotheke
                        scanner = true
                    } label: {
                        Label("Apothekenbeleg scannen", systemImage: "pills")
                    }
                }
                Button { fuerBescheid = false; fotosOffen = true } label: { Label("Aus Fotos", systemImage: "photo.on.rectangle") }
                Button { fuerBescheid = false; dateienOffen = true } label: { Label("Aus Dateien (PDF)", systemImage: "folder") }
                Section("Bescheid – Erstattung eintragen") {
                    if VNDocumentCameraViewController.isSupported {
                        Button {
                            fuerBescheid = true
                            scanArt = nil
                            scanner = true
                        } label: {
                            Label("Bescheid scannen", systemImage: "checkmark.seal")
                        }
                    }
                    Button { fuerBescheid = true; dateienOffen = true } label: {
                        Label("Bescheid aus Dateien", systemImage: "doc.badge.checkmark")
                    }
                    Button { fuerBescheid = true; fotosOffen = true } label: {
                        Label("Bescheid aus Fotos", systemImage: "photo")
                    }
                }
            } label: {
                Image(systemName: "plus")
                    .font(.headline)
                    .frame(width: 30, height: 34)
            }
            .buttonStyle(.glass)
            .accessibilityLabel("Weitere Quellen")
        }
        .padding(.bottom, 8)
    }

    /// Die Belege in der Reihenfolge, in der sie gerade zu sehen sind —
    /// für das Durchwischen.
    private var folgeIDs: [UUID] {
        var ids: [UUID] = []
        for g in gruppen(werk.sichtbar(archiv: archiv, suche: suche)) {
            for r in g.rechnungen { ids.append(r.id) }
        }
        return ids
    }

    @ViewBuilder
    private func kontextmenue(_ r: Rechnung) -> some View {
        let p = werk.person(r.personID)
        Button { blaettern = Ansicht2(id: r.id) } label: {
            Label("Beleg ansehen und durchwischen", systemImage: "rectangle.stack")
        }
        if !r.bezahlt {
            Button { werk.schritt(\.bezahltAm, an: r.id, gesetzt: true) } label: {
                Label("Als bezahlt markieren", systemImage: "checkmark.circle")
            }
        }
        Button {
            werk.ablegen(r, insArchiv: !r.imArchiv(p))
        } label: {
            if r.imArchiv(p) {
                Label("Aus dem Archiv holen", systemImage: "tray.and.arrow.up")
            } else {
                Label("Ins Archiv legen", systemImage: "archivebox")
            }
        }
    }

    // MARK: Einlesen

    private func fotosLaden(_ auswahl: [PhotosPickerItem]) async {
        var bilder: [UIImage] = []
        for eintrag in auswahl {
            if let d = try? await eintrag.loadTransferable(type: Data.self), let b = UIImage(data: d) {
                bilder.append(b)
            }
        }
        fotoauswahl = []
        if bilder.isEmpty {
            importFehler = "Die gewählten Fotos ließen sich nicht laden."
        } else {
            weiter(.bilder(bilder, entzerren: true))
        }
    }

    /// An die Erfassung oder an den Bescheidleser.
    private func weiter(_ q: Erfassungsquelle) {
        if fuerBescheid {
            fuerBescheid = false
            bescheidQuelle = q
        } else {
            quelle = q
        }
    }

    /// Eine geteilte Datei (oder mehrere): ein einzelnes PDF bleibt PDF,
    /// sonst werden Seitenbilder gesammelt.
    private func eingangVerarbeiten(_ e: Belegwerk.Eingang, bescheid: Bool) {
        werk.eingang = nil
        eingangFrage = nil
        fuerBescheid = bescheid
        if e.dateien.count == 1, let d = e.dateien.first, d.starts(with: Array("%PDF".utf8)) {
            weiter(.pdf(d))
            return
        }
        var bilder: [UIImage] = []
        for d in e.dateien {
            if d.starts(with: Array("%PDF".utf8)) {
                bilder += PDFWerk.seitenbilder(d, breite: 2000)
            } else if let b = UIImage(data: d) {
                bilder.append(b)
            }
        }
        if bilder.isEmpty {
            fuerBescheid = false
            importFehler = "Die geteilte Datei ist weder ein PDF noch ein Bild."
        } else {
            weiter(.bilder(bilder, entzerren: true))
        }
    }

    private func dateienLaden(_ ergebnis: Result<[URL], Error>) {
        guard case .success(let urls) = ergebnis, !urls.isEmpty else { return }
        var bilder: [UIImage] = []
        for url in urls {
            let zugriff = url.startAccessingSecurityScopedResource()
            defer { if zugriff { url.stopAccessingSecurityScopedResource() } }
            guard let d = try? Data(contentsOf: url) else { continue }
            if d.starts(with: Array("%PDF".utf8)) {
                if urls.count == 1 {
                    weiter(.pdf(d))
                    return
                }
                bilder += PDFWerk.seitenbilder(d, breite: 2000)
            } else if let b = UIImage(data: d) {
                bilder.append(b)
            }
        }
        if bilder.isEmpty {
            fuerBescheid = false
            importFehler = "Die Datei ist weder ein PDF noch ein Bild."
        } else {
            weiter(.bilder(bilder, entzerren: true))
        }
    }
}

// MARK: - Karte einer Rechnung

/// Eine Rechnung in der Übersicht (neu gefasst in 1.0.12, Ansage des
/// Nutzers: „nicht so übersichtlich, Rechnungsdatum und so weiter müssten
/// da sein"). Oben Titel und Betrag, darunter eine Infozeile (Rechnungsdatum,
/// Nummer, bezahlt am, Seiten) und eine Standzeile: Fälligkeit bzw.
/// „bezahlt", Mahnung, dann je Teil eine Marke „Kasse/Beihilfe: offen ·
/// eingereicht · erstattet". Sie ersetzt den Ring „2/5", der nicht sagte,
/// WAS fehlt.
struct RechnungKarte: View {
    var rechnung: Rechnung
    var person: Person?
    var zeigePerson: Bool
    var vorlauf: Int

    var body: some View {
        let r = rechnung
        let d = r.dringlichkeit(vorlauf: vorlauf)
        let farbe = Stil.farbe(d)
        HStack(spacing: 14) {
            RoundedRectangle(cornerRadius: 3).fill(farbe.gradient).frame(width: 5)
                .padding(.vertical, 4)
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        titelzeile(r)
                        if !r.leistung.isEmpty {
                            Text(r.leistung).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                    Spacer(minLength: 4)
                    Text(r.betragCent.map { Geld.text($0) } ?? "–")
                        .font(.system(.title3, design: .rounded).weight(.bold))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .layoutPriority(1)
                }
                infozeile(r)
                Fluss(abstand: 6, zeilenabstand: 6) {
                    faelligMarken(r, d: d, farbe: farbe)
                    teilMarken(r)
                }
            }
        }
        .padding(14)
        .karte()
        .contentShape(RoundedRectangle(cornerRadius: 22))
        .accessibilityElement(children: .combine)
    }

    private func titelzeile(_ r: Rechnung) -> some View {
        HStack(spacing: 8) {
            if zeigePerson { Avatar(person: person, groesse: 22) }
            if r.istApotheke {
                Image(systemName: "pills.fill").font(.subheadline).foregroundStyle(Stil.minze)
                    .accessibilityLabel("Apotheke")
            }
            if r.istPflege {
                Image(systemName: Versicherung.pflege.symbol).font(.subheadline).foregroundStyle(Stil.koralle)
                    .accessibilityLabel("Pflegeversicherung")
            }
            Text(r.titel)
                .font(.headline)
                .lineLimit(1)
        }
    }

    /// Rechnungsdatum, Nummer, bezahlt am, Seiten — was man beim Suchen
    /// im Papierstapel braucht.
    private func infozeile(_ r: Rechnung) -> some View {
        var teile: [(symbol: String, text: String)] = []
        if zeigePerson, let p = person { teile.append((symbol: "person", text: p.vorname)) }
        if let datum = r.rechnungsdatum {
            teile.append((symbol: "calendar", text: (r.istApotheke ? "Beleg vom " : "Rechnung vom ") + datum.text))
        }
        let nummer = r.rechnungsnummer.trimmingCharacters(in: .whitespaces)
        if !nummer.isEmpty { teile.append((symbol: "number", text: nummer)) }
        if let bezahlt = r.bezahltAm, !r.istApotheke {
            teile.append((symbol: "checkmark.circle", text: "bezahlt " + Kalendertag(bezahlt).text))
        } else if !r.bezahlt, let bis = r.zahlenBis {
            teile.append((symbol: "clock", text: "zahlbar bis " + bis.text))
        }
        if r.seiten > 1 { teile.append((symbol: "doc.on.doc", text: "\(r.seiten) Seiten")) }
        return Fluss(abstand: 14, zeilenabstand: 4) {
            ForEach(0..<teile.count, id: \.self) { i in
                Label(teile[i].text, systemImage: teile[i].symbol)
                    .labelStyle(InfoLabel())
                    .lineLimit(1)
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }

    @ViewBuilder
    private func faelligMarken(_ r: Rechnung, d: Rechnung.Dringlichkeit, farbe: Color) -> some View {
        if !r.bezahlt, let t = r.faelligText() {
            Plakette(text: t, symbol: d == .ueberfaellig ? "exclamationmark.triangle.fill" : "clock", farbe: farbe)
        } else if r.bezahlt {
            Plakette(text: "bezahlt", symbol: "checkmark", farbe: Stil.minze)
        }
        if !r.bezahlt, let stufe = r.mahnstufe {
            Plakette(text: Mahnung.titel(stufe), symbol: "envelope.badge.fill",
                     farbe: stufe >= 2 ? Stil.rot : Stil.koralle)
        }
    }

    @ViewBuilder
    private func teilMarken(_ r: Rechnung) -> some View {
        let kasse = r.versicherung == .pflege ? "Pflegekasse" : "Kasse"
        teilMarke(kasse, r.kasseStand(person))
        teilMarke("Beihilfe", r.beihilfeStand(person))
    }

    @ViewBuilder
    private func teilMarke(_ name: String, _ stand: Rechnung.Teilstand) -> some View {
        switch stand {
        case .entfaellt:
            EmptyView()
        case .offen:
            Plakette(text: name + " offen", symbol: "circle.dashed", farbe: .secondary)
        case .eingereicht:
            Plakette(text: name + " eingereicht", symbol: "paperplane.fill", farbe: Stil.violett)
        case .erstattet:
            Plakette(text: name + " erstattet", symbol: "checkmark.circle.fill", farbe: Stil.minze)
        case .direkt:
            Plakette(text: name + " direkt", symbol: "checkmark.circle.fill", farbe: Stil.minze)
        }
    }
}

/// Kleines Symbol vor dem Text, enger als der Standard.
private struct InfoLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.icon
            configuration.title
        }
    }
}

/// Legt Kinder nebeneinander und bricht um, wenn die Zeile voll ist — auf
/// dem iPad steht alles in einer Zeile, auf dem iPhone in zwei.
struct Fluss: Layout {
    var abstand: CGFloat = 6
    var zeilenabstand: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let breite = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, zeile: CGFloat = 0, weiteste: CGFloat = 0
        for v in subviews {
            let g = v.sizeThatFits(.unspecified)
            if x > 0, x + g.width > breite {
                y += zeile + zeilenabstand
                x = 0
                zeile = 0
            }
            x += g.width + abstand
            zeile = max(zeile, g.height)
            weiteste = max(weiteste, x - abstand)
        }
        return CGSize(width: min(weiteste, breite), height: y + zeile)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, zeile: CGFloat = 0
        for v in subviews {
            var g = v.sizeThatFits(.unspecified)
            if x > bounds.minX, x + g.width > bounds.maxX {
                y += zeile + zeilenabstand
                x = bounds.minX
                zeile = 0
            }
            g.width = min(g.width, bounds.width)
            v.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(g))
            x += g.width + abstand
            zeile = max(zeile, g.height)
        }
    }
}
