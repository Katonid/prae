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
                        LazyVStack(spacing: 12) {
                            ForEach(liste) { r in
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
                    Button {
                        export = true
                    } label: {
                        Image(systemName: "tablecells")
                    }
                    .accessibilityLabel("Als Tabelle exportieren")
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
        .fullScreenCover(isPresented: $scanner) {
            Dokumentscanner { seiten in
                scanner = false
                if !seiten.isEmpty { quelle = .bilder(seiten, entzerren: false, art: scanArt) }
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

    private var kopf: some View {
        let k = werk.kennzahlen(fuer: werk.aktivePersonID)
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                kennzahl(titel: "Zu zahlen", wert: Geld.text(k.zuZahlen),
                         zeile: k.anzahlOffen == 1 ? "1 Rechnung" : "\(k.anzahlOffen) Rechnungen",
                         symbol: "creditcard.fill", farbe: Stil.petrol)
                kennzahl(titel: "Fällig", wert: "\(k.ueberfaellig + k.faelligBald)",
                         zeile: k.ueberfaellig > 0 ? "\(k.ueberfaellig) überfällig" : "in den nächsten \(werk.einstellungen.vorlaufTage) Tagen",
                         symbol: k.ueberfaellig > 0 ? "exclamationmark.triangle.fill" : "clock.fill",
                         farbe: k.ueberfaellig > 0 ? Stil.rot : Stil.bernstein)
                kennzahl(titel: "Erstattung offen", wert: Geld.text(k.erstattungOffen),
                         zeile: k.anzahlErstattungOffen == 1 ? "aus 1 Rechnung" : "aus \(k.anzahlErstattungOffen) Rechnungen",
                         symbol: "arrow.uturn.backward.circle.fill", farbe: Stil.violett)
            }
            .padding(.horizontal)
            .padding(.vertical, 4)
        }
        .scrollClipDisabled()
    }

    private func kennzahl(titel: String, wert: String, zeile: String, symbol: String, farbe: Color) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: symbol).foregroundStyle(farbe)
                Text(titel).foregroundStyle(.secondary)
            }
            .font(.subheadline.weight(.semibold))
            Text(wert)
                .font(.system(size: 26, weight: .bold, design: .rounded))
                .monospacedDigit()
                .contentTransition(.numericText())
                .animation(.spring, value: wert)
            Text(zeile).font(.caption).foregroundStyle(.secondary)
        }
        .padding(16)
        .frame(width: 186, alignment: .leading)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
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
                        scanArt = .apotheke
                        scanner = true
                    } label: {
                        Label("Apothekenbeleg scannen", systemImage: "pills")
                    }
                }
                Button { fotosOffen = true } label: { Label("Aus Fotos", systemImage: "photo.on.rectangle") }
                Button { dateienOffen = true } label: { Label("Aus Dateien (PDF)", systemImage: "folder") }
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

    @ViewBuilder
    private func kontextmenue(_ r: Rechnung) -> some View {
        let p = werk.person(r.personID)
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
            quelle = .bilder(bilder, entzerren: true)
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
                    quelle = .pdf(d)
                    return
                }
                bilder += PDFWerk.seitenbilder(d, breite: 2000)
            } else if let b = UIImage(data: d) {
                bilder.append(b)
            }
        }
        if bilder.isEmpty {
            importFehler = "Die Datei ist weder ein PDF noch ein Bild."
        } else {
            quelle = .bilder(bilder, entzerren: true)
        }
    }
}

// MARK: - Karte einer Rechnung

struct RechnungKarte: View {
    var rechnung: Rechnung
    var person: Person?
    var zeigePerson: Bool
    var vorlauf: Int

    var body: some View {
        let r = rechnung
        let d = r.dringlichkeit(vorlauf: vorlauf)
        let farbe = Stil.farbe(d)
        let f = r.fortschritt(person)
        HStack(spacing: 14) {
            RoundedRectangle(cornerRadius: 3).fill(farbe.gradient).frame(width: 5)
                .padding(.vertical, 4)
            VStack(alignment: .leading, spacing: 6) {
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
                if !r.leistung.isEmpty {
                    Text(r.leistung).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                }
                HStack(spacing: 6) {
                    if let t = r.faelligText() {
                        Plakette(text: t, symbol: d == .bezahlt ? "checkmark" : (d == .ueberfaellig ? "exclamationmark.triangle.fill" : "clock"),
                                 farbe: farbe)
                    } else if let datum = r.rechnungsdatum {
                        Plakette(text: datum.text, symbol: "calendar", farbe: .secondary)
                    }
                    if !r.bezahlt, let stufe = r.mahnstufe {
                        Plakette(text: Mahnung.titel(stufe), symbol: "envelope.badge.fill",
                                 farbe: stufe >= 2 ? Stil.rot : Stil.koralle)
                    }
                    if r.bezahlt && !r.vollstaendig(person) {
                        Plakette(text: wartetText(r), symbol: "hourglass", farbe: Stil.violett)
                    }
                }
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 8) {
                Text(r.betragCent.map { Geld.text($0) } ?? "–")
                    .font(.system(.title3, design: .rounded).weight(.bold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Fortschrittsring(erledigt: f.erledigt, gesamt: f.gesamt, groesse: 30)
            }
        }
        .padding(14)
        .karte()
        .contentShape(RoundedRectangle(cornerRadius: 22))
        .accessibilityElement(children: .combine)
    }

    private func wartetText(_ r: Rechnung) -> String {
        let p = person
        let kasseOffen = !r.kasseFertig(p)
        let beihilfeOffen = !r.beihilfeFertig(p)
        let eingereicht = (r.kasseEingereichtAm != nil || !kasseOffen) && (r.beihilfeEingereichtAm != nil || !beihilfeOffen)
        if !eingereicht { return "einreichen" }
        if kasseOffen && beihilfeOffen { return "Erstattung offen" }
        return kasseOffen ? "Kasse offen" : "Beihilfe offen"
    }
}
