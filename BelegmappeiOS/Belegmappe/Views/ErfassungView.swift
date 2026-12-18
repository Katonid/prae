import SwiftUI
import VisionKit

/// Was zum Erfassen ankommt: Seitenbilder (Kamera, Fotos) oder ein PDF.
struct Erfassungsquelle: Identifiable {
    let id = UUID()
    var bilder: [UIImage] = []
    var pdf: Data?
    /// Fotos aus der Mediathek kommen schief an; der Dokumentscanner hat
    /// schon selbst entzerrt.
    var entzerren = false
    /// Vorgewählt („Apothekenbeleg scannen"); sonst entscheidet der Leser.
    var art: Belegart?

    static func bilder(_ b: [UIImage], entzerren: Bool, art: Belegart? = nil) -> Erfassungsquelle {
        Erfassungsquelle(bilder: b, pdf: nil, entzerren: entzerren, art: art)
    }

    static func pdf(_ d: Data, art: Belegart? = nil) -> Erfassungsquelle {
        Erfassungsquelle(bilder: [], pdf: d, entzerren: false, art: art)
    }
}

/// Apples Dokumentscanner: findet die Blattränder, löst selbst aus, zieht
/// die Seite gerade und nimmt beliebig viele Seiten nacheinander auf. Die
/// Ecken lassen sich darin von Hand nachziehen.
struct Dokumentscanner: UIViewControllerRepresentable {
    var fertig: ([UIImage]) -> Void
    var abbruch: () -> Void

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let c = VNDocumentCameraViewController()
        c.delegate = context.coordinator
        return c
    }

    func updateUIViewController(_ c: VNDocumentCameraViewController, context: Context) {}

    func makeCoordinator() -> Koordinator { Koordinator(self) }

    final class Koordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        let eltern: Dokumentscanner
        init(_ e: Dokumentscanner) { eltern = e }

        func documentCameraViewController(_ c: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
            let seiten = (0..<scan.pageCount).map { scan.imageOfPage(at: $0) }
            eltern.fertig(seiten)
        }

        func documentCameraViewControllerDidCancel(_ c: VNDocumentCameraViewController) {
            eltern.abbruch()
        }

        func documentCameraViewController(_ c: VNDocumentCameraViewController, didFailWithError error: Error) {
            eltern.abbruch()
        }
    }
}

/// Erfassen: Seiten zeigen und verbessern, Text erkennen, Felder prüfen,
/// sichern.
struct ErfassungView: View {
    @Environment(Belegwerk.self) private var werk
    @Environment(\.dismiss) private var schliessen

    let quelle: Erfassungsquelle
    @State var personID: UUID?

    @State private var roh: [UIImage] = []
    @State private var seiten: [UIImage] = []
    @State private var filter: Bildfilter = .farbe
    @State private var seite = 0
    @State private var rechnung = Rechnung()
    @State private var erkannt: Set<String> = []
    @State private var phase: Phase = .vorbereiten
    @State private var strahl: CGFloat = 0
    @State private var kiBenutzt = false
    @State private var text = ""
    /// Text je Seite, Angaben je Seite und — bei einem eingelesenen PDF —
    /// die Größe jeder Seite in der Datei (Punkt).
    @State private var seitentexte: [String] = []
    @State private var blaetter: [Blatt] = []
    @State private var dateigroessen: [CGSize] = []
    @State private var vorschlag = Lesevorschlag()
    /// Felder, die aus einer früheren Rechnung desselben Empfängers kommen.
    @State private var gemerkt: Set<String> = []
    @State private var doppel: Abgleich.Doppelfund?
    @State private var doppelIgnoriert = false
    @State private var doppelFrage = false
    @State private var drucken = false
    /// Wie viele Exemplare auf Papier schon da sind: ein Scan hat ein
    /// Original, ein eingelesenes PDF keins.
    @State private var papier = 1

    enum Phase: Int { case vorbereiten, lesen, deuten, fertig }

    init(quelle: Erfassungsquelle, personID: UUID?) {
        self.quelle = quelle
        _personID = State(initialValue: personID)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    seitenbuehne
                    if quelle.pdf == nil && phase == .fertig { filterwahl }
                    if phase != .fertig {
                        lesestand
                    } else {
                        if let doppel, !doppelIgnoriert { doppelHinweis(doppel) }
                        RechnungsFormular(rechnung: $rechnung, personID: $personID, erkannt: erkannt, gemerkt: gemerkt)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                        formatwahl
                        druckwahl
                    }
                }
                .padding(.vertical)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle(rechnung.istApotheke ? "Neuer Apothekenbeleg" : "Neue Rechnung")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Verwerfen", role: .cancel) { schliessen() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern") { sichern() }
                        .fontWeight(.bold)
                        .disabled(phase != .fertig)
                }
            }
        }
        .interactiveDismissDisabled(phase == .fertig)
        .task { await vorbereiten() }
        .onChange(of: pruefschluessel) { _, _ in doppelPruefen() }
        .confirmationDialog("Diese Rechnung gibt es schon", isPresented: $doppelFrage, titleVisibility: .visible) {
            if let doppel {
                Button("Als \(Mahnung.titel(vorschlag.mahnstufe ?? 1)) zur Rechnung legen") { alsMahnungSichern(doppel) }
                Button("Trotzdem als neue Rechnung sichern") {
                    doppelIgnoriert = true
                    sichern()
                }
                Button("Verwerfen", role: .destructive) { schliessen() }
            }
        } message: {
            if let doppel, let alt = werk.rechnung(doppel.rechnungID) {
                Text("\(alt.titel) vom \(alt.rechnungsdatum?.text ?? "–") über \(alt.betragCent.map { Geld.text($0) } ?? "–") liegt schon in der Mappe.")
            }
        }
        .onChange(of: filter) { _, neu in
            werk.einstellungen.filter = neu
            Task { await filterAnwenden() }
        }
    }

    // MARK: Seiten

    private var seitenbuehne: some View {
        TabView(selection: $seite) {
            ForEach(Array(seiten.enumerated()), id: \.offset) { i, bild in
                Image(uiImage: bild)
                    .resizable()
                    .scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .shadow(color: .black.opacity(0.18), radius: 14, y: 6)
                    .overlay(alignment: .bottomLeading) {
                        if phase == .fertig, blaetter.count > 1, blaetter.indices.contains(i) {
                            Label(blaetter[i].art.titel, systemImage: blaetter[i].art.symbol)
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(.ultraThinMaterial, in: Capsule())
                                .padding(8)
                                .transition(.scale.combined(with: .opacity))
                        }
                    }
                    .overlay {
                        if phase == .lesen || phase == .deuten {
                            GeometryReader { g in
                                ZStack(alignment: .top) {
                                    LinearGradient(colors: [Stil.minze.opacity(0), Stil.minze.opacity(0.35)],
                                                   startPoint: .top, endPoint: .bottom)
                                        .frame(height: 90)
                                        .offset(y: strahl * g.size.height - 90)
                                    Rectangle().fill(Stil.minze).frame(height: 2.5)
                                        .shadow(color: Stil.minze, radius: 8)
                                        .offset(y: strahl * g.size.height)
                                }
                                .frame(width: g.size.width, height: g.size.height, alignment: .top)
                                .clipped()
                            }
                            .allowsHitTesting(false)
                        }
                    }
                    .padding(.horizontal, 28)
                    .tag(i)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: seiten.count > 1 ? .always : .never))
        .indexViewStyle(.page(backgroundDisplayMode: .always))
        .frame(height: phase == .fertig ? 300 : 440)
        .animation(.spring(duration: 0.6), value: phase)
        .overlay {
            if seiten.isEmpty { ProgressView() }
        }
        .overlay(alignment: .topTrailing) {
            // Eine falsch gescannte Seite gleich wieder herausnehmen.
            if phase == .fertig, quelle.pdf == nil, seiten.count > 1 {
                Button(role: .destructive) {
                    seiteEntfernen(seite)
                } label: {
                    Image(systemName: "trash")
                        .font(.subheadline.weight(.semibold))
                        .padding(10)
                }
                .buttonStyle(.glass)
                .padding(.trailing, 36)
                .padding(.top, 6)
                .accessibilityLabel("Seite \(seite + 1) entfernen")
            }
        }
    }

    private func seiteEntfernen(_ i: Int) {
        guard roh.indices.contains(i), seiten.indices.contains(i), seiten.count > 1 else { return }
        withAnimation(.spring) {
            roh.remove(at: i)
            seiten.remove(at: i)
            if blaetter.indices.contains(i) { blaetter.remove(at: i) }
            if seitentexte.indices.contains(i) { seitentexte.remove(at: i) }
            seite = min(seite, seiten.count - 1)
        }
    }

    // MARK: Doppelt?

    /// Ändert sich eines dieser Felder, wird neu geprüft.
    private var pruefschluessel: String {
        [rechnung.rechnungsnummer, rechnung.rechnungsdatum?.iso ?? "", String(rechnung.betragCent ?? -1),
         rechnung.aussteller, personID?.uuidString ?? ""].joined(separator: "|")
    }

    private func doppelPruefen() {
        guard phase == .fertig else { return }
        var r = rechnung
        r.personID = personID
        let neu = werk.doppelt(r, text: text, mahnung: vorschlag.mahnung)
        if neu?.rechnungID != doppel?.rechnungID { doppelIgnoriert = false }
        withAnimation(.spring) { doppel = neu }
    }

    private func doppelHinweis(_ d: Abgleich.Doppelfund) -> some View {
        let alt = werk.rechnung(d.rechnungID)
        let mahnung = d.wohlMahnung
        return VStack(alignment: .leading, spacing: 12) {
            Label(mahnung ? "Das sieht nach einer \(Mahnung.titel(vorschlag.mahnstufe ?? 1)) aus" : "Diese Rechnung liegt schon in der Mappe",
                  systemImage: mahnung ? "envelope.badge.fill" : "doc.on.doc.fill")
                .font(.headline)
                .foregroundStyle(mahnung ? Stil.koralle : Stil.bernstein)
            if let alt {
                VStack(alignment: .leading, spacing: 3) {
                    Text(alt.titel).font(.subheadline.weight(.semibold))
                    Text(kurzfassung(alt))
                        .font(.footnote).foregroundStyle(.secondary)
                    if let b = alt.bezahltAm {
                        Text("Schon bezahlt am \(Kalendertag(b).text) – die Mahnung hat sich vielleicht mit der Zahlung gekreuzt.")
                            .font(.footnote).foregroundStyle(Stil.minze)
                    }
                    if d.mehrCent > 0 {
                        Text("Hier stehen \(Geld.text(d.mehrCent)) mehr – wohl Mahngebühr oder Zinsen.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    Text(d.grund == .gleicheNummer ? "Gleiche Rechnungsnummer." : "Gleicher Absender, gleiches Datum, passender Betrag.")
                        .font(.caption).foregroundStyle(.tertiary)
                }
            }
            HStack(spacing: 10) {
                Button {
                    alsMahnungSichern(d)
                } label: {
                    Label("Als Mahnung ablegen", systemImage: "envelope.badge")
                        .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.glassProminent)
                .tint(mahnung ? Stil.koralle : Stil.petrol)
                Menu {
                    Button("Doch eine neue Rechnung") { withAnimation { doppelIgnoriert = true } }
                    Button("Duplikat verwerfen", role: .destructive) { schliessen() }
                } label: {
                    Text("Andere Wahl").font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.glass)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .karte()
        .padding(.horizontal)
        .transition(.move(edge: .top).combined(with: .opacity))
    }

    private func kurzfassung(_ r: Rechnung) -> String {
        var teile: [String] = []
        if let d = r.rechnungsdatum { teile.append("vom " + d.text) }
        if !r.rechnungsnummer.isEmpty { teile.append("Nr. " + r.rechnungsnummer) }
        if let b = r.betragCent { teile.append(Geld.text(b)) }
        return teile.joined(separator: " · ")
    }

    // MARK: Drucken

    private var druckwahl: some View {
        @Bindable var e = werk.einstellungen
        let benoetigt = werk.benoetigt(fuer: personID)
        let eigene = werk.person(personID)?.ausfertigungen != nil
        let fehlend = max(0, benoetigt - papier)
        return VStack(alignment: .leading, spacing: 12) {
            PapierWahl(anzahl: papier) { papier = $0 }
            Divider()
            Toggle(isOn: $drucken.animation(.spring)) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(fehlend == 0 ? "Nichts zu drucken" : "Fehlende gleich drucken")
                        .font(.subheadline)
                    Text(fehlendText(fehlend, von: benoetigt))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .tint(Stil.petrol)
            .disabled(fehlend == 0)
            if drucken && fehlend > 0 {
                if eigene, let p = werk.person(personID) {
                    Text("Benötigt: \(benoetigt) – Vorgabe für \(p.vorname), einstellbar bei der Person.")
                        .font(.subheadline).monospacedDigit()
                } else {
                    Stepper(value: $e.ausfertigungen, in: 1...9) {
                        Text("Benötigt: \(e.ausfertigungen) \(e.ausfertigungen == 1 ? "Ausfertigung" : "Ausfertigungen")")
                            .font(.subheadline).monospacedDigit()
                    }
                }
                Text(werk.einstellungen.druckerName.map { "Drucker: \($0)" } ?? "mit Druckdialog")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .karte(radius: 18)
        .padding(.horizontal)
    }

    private func fehlendText(_ fehlend: Int, von benoetigt: Int) -> String {
        let basis = "Bei \(benoetigt) benötigten \(benoetigt == 1 ? "Ausfertigung" : "Ausfertigungen")"
        switch fehlend {
        case 0: return basis + " ist genug Papier da."
        case 1: return basis + " fehlt 1. Sonst später gesammelt über das Druckersymbol."
        default: return basis + " fehlen \(fehlend). Sonst später gesammelt über das Druckersymbol."
        }
    }

    // MARK: Papierformat

    private var formatwahl: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 6) {
                Text(blaetter.count > 1 ? "Seiten und Formate" : "Papierformat").font(.subheadline.weight(.semibold))
                if erkannt.contains("format") { ErkanntMarke() }
                Spacer()
            }
            ForEach(blaetter.indices, id: \.self) { i in
                if i > 0 { Divider() }
                BlattZeile(nummer: i + 1,
                           bild: i < seiten.count ? seiten[i] : nil,
                           form: i < seiten.count ? seiten[i].size : nil,
                           blatt: $blaetter[i],
                           dateiMM: dateiMM(i))
            }
            Text("So kommt jede Seite aufs A4-Blatt: in echter Größe, kleine oben links mit Schnittlinie.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(16)
        .karte(radius: 18)
        .padding(.horizontal)
    }

    private func dateiMM(_ i: Int) -> (breite: Double, hoehe: Double)? {
        guard quelle.pdf != nil, i < dateigroessen.count else { return nil }
        return (Papierformat.millimeter(Double(dateigroessen[i].width)),
                Papierformat.millimeter(Double(dateigroessen[i].height)))
    }

    private var filterwahl: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Bildfilter.allCases) { f in
                    Button {
                        withAnimation(.spring) { filter = f }
                    } label: {
                        Label(f.titel, systemImage: f.symbol)
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .foregroundStyle(filter == f ? .white : .primary)
                            .background(filter == f ? AnyShapeStyle(Stil.marke) : AnyShapeStyle(Color(.secondarySystemGroupedBackground)),
                                        in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal)
        }
    }

    private var lesestand: some View {
        VStack(alignment: .leading, spacing: 14) {
            schritt("Seiten aufbereiten", fertig: phase.rawValue > Phase.vorbereiten.rawValue, aktiv: phase == .vorbereiten)
            schritt(seiten.count > 1 ? "Text auf \(seiten.count) Seiten erkennen" : "Text erkennen",
                    fertig: phase.rawValue > Phase.lesen.rawValue, aktiv: phase == .lesen)
            schritt(KILeser.verfuegbar ? "Arzt, Datum und Betrag finden – mit Apple Intelligence" : "Arzt, Datum und Betrag finden",
                    fertig: phase == .fertig, aktiv: phase == .deuten)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .karte()
        .padding(.horizontal)
    }

    private func schritt(_ titel: String, fertig: Bool, aktiv: Bool) -> some View {
        HStack(spacing: 12) {
            ZStack {
                if fertig {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Stil.minze)
                        .transition(.scale.combined(with: .opacity))
                } else if aktiv {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: "circle").foregroundStyle(.tertiary)
                }
            }
            .font(.title3)
            .frame(width: 26)
            Text(titel)
                .font(.subheadline.weight(aktiv ? .semibold : .regular))
                .foregroundStyle(fertig || aktiv ? .primary : .secondary)
        }
        .animation(.spring, value: fertig)
    }

    // MARK: Ablauf

    private func vorbereiten() async {
        guard roh.isEmpty else { return }
        filter = werk.einstellungen.filter
        rechnung.personID = personID
        if let art = quelle.art { rechnung.art = art }
        papier = quelle.pdf != nil ? 0 : 1
        drucken = false
        if let pdf = quelle.pdf {
            seiten = PDFWerk.seitenbilder(pdf, breite: 1400)
            phase = .lesen
            starteStrahl()
            dateigroessen = PDFWerk.seitengroessen(pdf)
            seitentexte = await Texterkennung.seiten(ausPDF: pdf)
        } else {
            var aufbereitet: [UIImage] = []
            for b in quelle.bilder {
                var gerade = b
                if quelle.entzerren { gerade = await Bildwerk.entzerrt(b) }
                aufbereitet.append(Bildwerk.verkleinert(gerade))
            }
            roh = aufbereitet
            await filterAnwenden()
            withAnimation { phase = .lesen }
            starteStrahl()
            // Gelesen wird am unverbesserten Bild — die Texterkennung hat
            // ihre eigene Aufbereitung, und ein harter Schwarzweißfilter
            // kann feine Ziffern verschlucken.
            seitentexte = await Texterkennung.seiten(aus: roh)
        }
        text = seitentexte.joined(separator: "\n\n")
        withAnimation { phase = .deuten }
        seitenEinordnen()
        // Gelesen wird nur, was Rechnung oder Quittung ist: Eine mitgescannte
        // Verordnung darf das Datum nicht stellen, ein Rezept die
        // Arztrechnung nicht zum Apothekenbeleg machen.
        let lesetext = Blatt.lesetext(texte: seitentexte, blaetter: blaetter)
        let regeln = Rechnungsleser.lesen(lesetext, apotheke: quelle.art == .apotheke)
        let ki = await KILeser.lesen(lesetext)
        kiBenutzt = ki != nil
        uebernehmen(KILeser.vereinen(regeln: regeln, ki: ki))
        try? await Task.sleep(for: .milliseconds(300))
        withAnimation(.spring(duration: 0.6)) { phase = .fertig }
        doppelPruefen()
    }

    /// Jede Seite einordnen: Art aus Text und Form, Format passend dazu.
    /// Ein eingelesenes PDF, dessen Seite schon die passende Größe hat,
    /// bleibt an dieser Seite, wie es ist.
    private func seitenEinordnen() {
        let formen = seiten.map { (breite: Double($0.size.width), hoehe: Double($0.size.height)) }
        var neu = Blatt.erkennen(texte: seitentexte, formen: formen, belegart: quelle.art ?? .arztrechnung)
        if quelle.pdf != nil {
            for i in neu.indices where i < dateigroessen.count && PDFWerk.passt(dateigroessen[i], zu: neu[i]) {
                neu[i].format = nil
            }
        }
        blaetter = neu
    }

    private func starteStrahl() {
        strahl = 0
        withAnimation(.easeInOut(duration: 1.3).repeatForever(autoreverses: true)) { strahl = 1 }
    }

    private func filterAnwenden() async {
        let f = filter
        let quelle = roh
        let neu = await Task.detached(priority: .userInitiated) {
            quelle.map { Bildwerk.anwenden(f, auf: $0) }
        }.value
        withAnimation(.easeInOut(duration: 0.25)) { seiten = neu }
    }

    private func uebernehmen(_ v: Lesevorschlag) {
        vorschlag = v
        var r = rechnung
        var e: Set<String> = []
        if quelle.art == nil, v.apotheke { r.art = .apotheke; e.insert("art") }
        if v.direktabrechnung, !v.apotheke { r.aufteilung = .nurBeihilfe; e.insert("aufteilung") }
        if v.pflege { r.versicherung = .pflege; e.insert("versicherung") }
        if blaetter.contains(where: { $0.art != .rechnung || ($0.format != nil && $0.format != .a4) }) {
            e.insert("format")
        }
        func setze(_ wert: String?, _ pfad: WritableKeyPath<Rechnung, String>, _ name: String) {
            if let wert, !wert.isEmpty { r[keyPath: pfad] = wert; e.insert(name) }
        }
        setze(v.aussteller, \.aussteller, "aussteller")
        setze(v.abrechnungsstelle, \.abrechnungsstelle, "abrechnungsstelle")
        setze(v.leistung, \.leistung, "leistung")
        setze(v.behandlung, \.behandlung, "behandlung")
        setze(v.rechnungsnummer, \.rechnungsnummer, "rechnungsnummer")
        setze(v.iban, \.iban, "iban")
        if v.ibanErrechnet, v.iban != nil { e.insert("iban.errechnet") }
        setze(v.bic, \.bic, "bic")
        setze(v.empfaenger, \.empfaenger, "empfaenger")
        setze(v.verwendungszweck, \.verwendungszweck, "verwendungszweck")
        setze(v.verordnetVon, \.verordnetVon, "verordnetVon")
        if let d = v.rechnungsdatum { r.rechnungsdatum = d; e.insert("rechnungsdatum") }
        if let b = v.betragCent { r.betragCent = b; e.insert("betrag") }
        if let f = v.faelligAm { r.faelligAm = f; r.faelligAngenommen = v.faelligAngenommen; e.insert("faellig") }
        // Die behandelte Person, wenn ihr Name auf der Rechnung steht
        if let patient = v.patient?.lowercased(),
           let p = werk.personen.first(where: { patient.contains($0.vorname.lowercased()) && $0.vorname.count >= 2 }) {
            personID = p.id
            e.insert("person")
        }
        r.texterkennung = text
        // Halb erkannt? Was ein früherer Empfänger schon wusste, ergänzen.
        var g: Set<String> = []
        if !r.istApotheke, let bekannt = Abgleich.passend(fuer: r, in: werk.empfaengerbuch) {
            if !Rechnungsleser.ibanGueltig(r.iban) {
                r.iban = bekannt.ibanGruppiert
                e.remove("iban")
                e.remove("iban.errechnet")
                g.insert("iban")
                if !bekannt.bic.isEmpty { r.bic = bekannt.bic; e.remove("bic"); g.insert("bic") }
                r.empfaenger = bekannt.name
                e.remove("empfaenger")
                g.insert("empfaenger")
            } else if r.empfaenger.isEmpty || !e.contains("empfaenger") {
                r.empfaenger = bekannt.name
                g.insert("empfaenger")
            }
        }
        rechnung = r
        erkannt = e
        gemerkt = g
    }

    private var fertigesPDF: Data {
        let roh = quelle.pdf ?? PDFWerk.pdf(aus: seiten, art: rechnung.art)
        return PDFWerk.formatieren(roh, blaetter: blaetter)
    }

    private func sichern() {
        if doppel != nil, !doppelIgnoriert {
            doppelFrage = true
            return
        }
        var r = rechnung
        r.personID = personID
        r.erfasstAm = Date()
        if r.istApotheke {
            // In der Apotheke an der Kasse bezahlt — am Tag des Belegs.
            if r.bezahltAm == nil { r.bezahltAm = r.rechnungsdatum?.datum ?? Date() }
            r.faelligAm = nil
            r.faelligAngenommen = false
        }
        r.blaetter = blaetter
        r.format = nil
        r.formatBreiteMM = nil
        let pdf = fertigesPDF
        r.seiten = max(1, quelle.pdf != nil ? PDFWerk.seitenzahl(pdf) : seiten.count)
        r.papier = papier
        werk.sichern(r, scan: pdf)
        werk.meldung = .init(text: r.istApotheke ? "Apothekenbeleg abgelegt" : "Rechnung abgelegt",
                             symbol: "tray.and.arrow.down.fill")
        let fehlend = werk.fehlend(r)
        if drucken, fehlend > 0 {
            let werk = self.werk
            let gesichert = r
            let kopien = fehlend
            Task {
                // Erst das Blatt schließen lassen, dann den Druckdialog zeigen.
                try? await Task.sleep(for: .milliseconds(700))
                await werk.drucken([(gesichert, pdf, kopien)], name: gesichert.titel)
            }
        }
        Task { _ = await Erinnerungen.erlaubnisHolen() }
        schliessen()
    }

    /// Die Mahnung wird an die bestehende Rechnung gehängt — samt Scan.
    /// Der Betrag der Rechnung bleibt, wie er ist: Überwiesen wird ohne
    /// Mahngebühr (Entscheidung des Nutzers).
    private func alsMahnungSichern(_ d: Abgleich.Doppelfund) {
        let m = Mahnung(datum: rechnung.rechnungsdatum ?? .heute,
                        stufe: vorschlag.mahnstufe ?? 1,
                        gebuehrCent: vorschlag.mahngebuehrCent ?? (d.mehrCent > 0 ? d.mehrCent : nil),
                        forderungCent: rechnung.betragCent,
                        frist: vorschlag.faelligAngenommen ? nil : rechnung.faelligAm)
        werk.mahnungAnhaengen(m, an: d.rechnungID, scan: fertigesPDF)
        werk.meldung = .init(text: "\(m.titel) zur Rechnung gelegt", symbol: "envelope.badge.fill")
        schliessen()
    }
}

// MARK: - Formular

/// Die Felder einer Rechnung — beim Erfassen und beim Bearbeiten dieselben.
struct RechnungsFormular: View {
    /// Nur zeigen, wenn die Person Kasse UND Beihilfe hat — oder schon
    /// etwas anderes eingestellt ist.
    private var zeigeAufteilung: Bool {
        let p = werk.person(personID)
        return rechnung.aufteilung != .geteilt || ((p?.hatKasse ?? true) && (p?.hatBeihilfe ?? true))
    }

    private func aufteilungTitel(_ a: Aufteilung) -> String {
        if a == .nurKasse { return "Ganz an die " + rechnung.versicherung.kasse }
        guard a == .geteilt, let p = werk.person(personID) else { return a.titel }
        return "Nach Satz (\(p.aufteilung))"
    }

    /// Kranken- oder Pflegeversicherung (1.0.10) — beide werden getrennt
    /// eingereicht.
    private var versicherungWahl: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Versicherung")
                if erkannt.contains("versicherung") { ErkanntMarke() }
                Spacer()
                Picker("Versicherung", selection: $rechnung.versicherung.animation(.spring)) {
                    ForEach(Versicherung.allCases) { v in Text(v.kurz).tag(v) }
                }
                .pickerStyle(.segmented)
                .fixedSize()
            }
            if rechnung.versicherung == .pflege {
                Text("Wird getrennt von den Krankheitskosten eingereicht — bei der Beihilfe und bei der Pflegeversicherung.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var aufteilungWahl: some View {
        VStack(alignment: .leading, spacing: 6) {
            Picker(selection: $rechnung.aufteilung.animation(.spring)) {
                ForEach(Aufteilung.allCases) { a in
                    Label(aufteilungTitel(a), systemImage: a.symbol).tag(a)
                }
            } label: {
                HStack {
                    Text("Abrechnung")
                    if erkannt.contains("aufteilung") { ErkanntMarke() }
                }
            }
            if rechnung.aufteilung == .nurBeihilfe {
                Text("Die \(rechnung.versicherung.kasse) hat direkt abgerechnet, etwa mit dem Krankenhaus oder Pflegedienst. Ihr Teil gilt als eingereicht und bezahlt; der Betrag hier geht ganz an die Beihilfe.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else if rechnung.aufteilung == .nurKasse {
                Text("Die Beihilfe entfällt für diese Rechnung; der Betrag geht ganz an die \(rechnung.versicherung.kasse).")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    @Environment(Belegwerk.self) private var werk
    @Binding var rechnung: Rechnung
    @Binding var personID: UUID?
    var erkannt: Set<String> = []
    var gemerkt: Set<String> = []
    @State private var abgelehnt: Set<String> = []
    /// Welches Feld gerade bearbeitet wird — nur dort erscheinen Vorschläge.
    @FocusState private var fokus: String?

    var body: some View {
        let apotheke = rechnung.istApotheke
        VStack(spacing: 16) {
            gruppe("Was und für wen") {
                HStack {
                    Picker("Belegart", selection: $rechnung.art.animation(.spring)) {
                        ForEach(Belegart.allCases) { a in
                            Label(a.titel, systemImage: a.symbol).tag(a)
                        }
                    }
                    .pickerStyle(.segmented)
                    if erkannt.contains("art") { ErkanntMarke() }
                }
                Divider()
                Picker(selection: $personID) {
                    ForEach(werk.personen) { p in
                        Text(p.name).tag(Optional(p.id))
                    }
                } label: {
                    HStack {
                        Text("Person")
                        if erkannt.contains("person") { ErkanntMarke() }
                    }
                }
                Divider()
                versicherungWahl
                if zeigeAufteilung {
                    Divider()
                    aufteilungWahl
                }
            }
            gruppe(apotheke ? "Apotheke und Rezept" : "Wer und was") {
                feld(apotheke ? "Apotheke" : "Arzt oder Praxis", $rechnung.aussteller, "aussteller",
                     namen: apotheke ? .apotheke : .arzt)
                Divider()
                if apotheke {
                    feld("Verordnet von (Arzt)", $rechnung.verordnetVon, "verordnetVon", namen: .arzt)
                    Divider()
                    feld("Arzneimittel", $rechnung.leistung, "leistung", namen: .arzneimittel)
                } else {
                    feld("Abrechnungsstelle (z. B. PVS)", $rechnung.abrechnungsstelle, "abrechnungsstelle", namen: .abrechnungsstelle)
                    Divider()
                    feld("Leistung", $rechnung.leistung, "leistung", namen: .leistung)
                    Divider()
                    feld("Behandlung (Datum/Zeitraum)", $rechnung.behandlung, "behandlung")
                }
            }
            if !apotheke { bekannterEmpfaenger }
            gruppe(apotheke ? "Beleg" : "Rechnung") {
                markiert("rechnungsdatum") {
                    DatumFeld(titel: apotheke ? "Gekauft am" : "Rechnungsdatum", tag: $rechnung.rechnungsdatum)
                }
                Divider()
                feld(apotheke ? "Belegnummer (freiwillig)" : "Rechnungsnummer", $rechnung.rechnungsnummer, "rechnungsnummer")
                Divider()
                markiert("betrag") { BetragFeld(titel: apotheke ? "Bezahlt" : "Betrag", cent: $rechnung.betragCent) }
                if apotheke {
                    Divider()
                    Label("In der Apotheke schon bezahlt – es fehlt nur noch das Einreichen.", systemImage: "checkmark.seal.fill")
                        .font(.footnote)
                        .foregroundStyle(Stil.minze)
                } else {
                    Divider()
                    markiert("faellig") {
                        DatumFeld(titel: "Zahlungsziel", tag: Binding(
                            get: { rechnung.faelligAm },
                            set: { rechnung.faelligAm = $0; rechnung.faelligAngenommen = false }),
                                  hinweis: rechnung.faelligAngenommen ? "Angenommen: 30 Tage ab Rechnungsdatum – bitte prüfen" : nil)
                    }
                }
            }
            if !apotheke {
                gruppe("Überweisung") {
                    feld("Empfänger", $rechnung.empfaenger, "empfaenger", namen: .empfaenger)
                    Divider()
                    HStack {
                        feld("IBAN", $rechnung.iban, "iban", schrift: .body.monospaced())
                            .textInputAutocapitalization(.characters)
                        if !rechnung.iban.isEmpty {
                            Image(systemName: Rechnungsleser.ibanGueltig(rechnung.iban) ? "checkmark.shield.fill" : "exclamationmark.shield.fill")
                                .foregroundStyle(Rechnungsleser.ibanGueltig(rechnung.iban) ? Stil.minze : Stil.koralle)
                                .accessibilityLabel(Rechnungsleser.ibanGueltig(rechnung.iban) ? "IBAN gültig" : "IBAN ungültig")
                        }
                    }
                    Divider()
                    feld("BIC (freiwillig)", $rechnung.bic, "bic", schrift: .body.monospaced())
                        .textInputAutocapitalization(.characters)
                    Divider()
                    feld("Verwendungszweck", $rechnung.verwendungszweck, "verwendungszweck")
                    if !gemerkt.isEmpty {
                        Label("Mit Uhr markiert: aus einer früheren Rechnung an denselben Empfänger – bitte prüfen.",
                              systemImage: "clock.arrow.circlepath")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            gruppe("Notiz") {
                TextField("z. B. „Kopie an Beihilfe geschickt\u{201C}", text: $rechnung.notiz, axis: .vertical)
                    .lineLimit(1...4)
            }
        }
        .padding(.horizontal)
    }

    // MARK: Bekannter Empfänger

    /// Steht oben ein Name, an den schon einmal überwiesen wurde, und fehlt
    /// unten die passende IBAN: hier mit einem Tipp übernehmen.
    @ViewBuilder
    private var bekannterEmpfaenger: some View {
        let buch = werk.empfaengerbuch
        let eingabe = [rechnung.aussteller, rechnung.abrechnungsstelle, rechnung.empfaenger].joined(separator: " ")
        let aktuell = Abgleich.ibanRein(rechnung.iban)
        let kandidaten = (Abgleich.passend(fuer: rechnung, in: buch).map { [$0] } ?? [])
            + Abgleich.vorschlaege(rechnung.aussteller, in: buch)
            + Abgleich.vorschlaege(rechnung.empfaenger, in: buch)
        let passend = kandidaten.reduce(into: [Abgleich.Empfaenger]()) { liste, e in
            if !liste.contains(where: { $0.iban == e.iban }) { liste.append(e) }
        }
        .filter { $0.iban != aktuell && !abgelehnt.contains($0.iban) }
        .prefix(2)
        if !eingabe.trimmingCharacters(in: .whitespaces).isEmpty && !passend.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Label("Schon einmal überwiesen", systemImage: "clock.arrow.circlepath")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Stil.violett)
                ForEach(Array(passend)) { e in
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(e.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                            Text(e.ibanGruppiert).font(.caption.monospaced()).foregroundStyle(.secondary)
                            Text(e.anzahl == 1 ? "1 frühere Rechnung" : "\(e.anzahl) frühere Rechnungen")
                                .font(.caption2).foregroundStyle(.tertiary)
                        }
                        Spacer(minLength: 6)
                        Button("Übernehmen") {
                            withAnimation(.spring) {
                                rechnung.empfaenger = e.name
                                rechnung.iban = e.ibanGruppiert
                                if !e.bic.isEmpty { rechnung.bic = e.bic }
                            }
                        }
                        .buttonStyle(.glassProminent)
                        .tint(Stil.violett)
                        .font(.subheadline.weight(.semibold))
                        Button {
                            withAnimation { _ = abgelehnt.insert(e.iban) }
                        } label: {
                            Image(systemName: "xmark").font(.caption.weight(.bold)).foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Vorschlag ausblenden")
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Stil.violett.opacity(0.08), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .transition(.opacity.combined(with: .move(edge: .top)))
        }
    }

    private func gruppe<Inhalt: View>(_ titel: String, @ViewBuilder _ inhalt: () -> Inhalt) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(titel.uppercased())
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.leading, 6)
            VStack(alignment: .leading, spacing: 10) { inhalt() }
                .padding(16)
                .karte(radius: 18)
        }
    }

    private func feld(_ titel: String, _ wert: Binding<String>, _ schluessel: String, schrift: Font = .body,
                      namen: Namensfeld? = nil) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Text(titel).font(.caption).foregroundStyle(.secondary)
                if erkannt.contains(schluessel) { ErkanntMarke() }
                if gemerkt.contains(schluessel) {
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Stil.violett)
                        .accessibilityLabel("aus einer früheren Rechnung")
                }
                if erkannt.contains(schluessel + ".errechnet") {
                    Text("aus Konto-Nr. und BLZ errechnet – bitte vergleichen")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Stil.koralle)
                }
            }
            TextField(titel, text: wert, axis: .vertical)
                .font(schrift)
                .lineLimit(1...3)
                .focused($fokus, equals: schluessel)
            if let namen, fokus == schluessel {
                vorschlagsleiste(namen, wert: wert)
            }
        }
    }

    /// Früher Eingegebenes, passend zu den ersten Buchstaben. Tippen
    /// übernimmt; Gedrückthalten → „Nicht mehr vorschlagen".
    @ViewBuilder
    private func vorschlagsleiste(_ feld: Namensfeld, wert: Binding<String>) -> some View {
        let treffer = Namensbuch.vorschlaege(wert.wrappedValue, in: werk.namen(feld))
        if !treffer.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Stil.violett)
                        .accessibilityLabel("Früher eingegeben")
                    ForEach(treffer) { e in
                        Button {
                            wert.wrappedValue = e.name
                            fokus = nil
                        } label: {
                            Text(e.name)
                                .font(.subheadline)
                                .lineLimit(1)
                                .padding(.horizontal, 10).padding(.vertical, 6)
                                .background(Stil.violett.opacity(0.12), in: Capsule())
                                .foregroundStyle(.primary)
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button(role: .destructive) {
                                werk.vergiss(e, feld: feld)
                            } label: {
                                Label("Nicht mehr vorschlagen", systemImage: "text.badge.minus")
                            }
                        }
                        .accessibilityHint("Übernimmt den Namen. Gedrückt halten, um ihn nicht mehr vorzuschlagen.")
                    }
                }
                .padding(.vertical, 4)
            }
            .transition(.opacity)
        }
    }

    private func markiert<Inhalt: View>(_ schluessel: String, @ViewBuilder _ inhalt: () -> Inhalt) -> some View {
        HStack(spacing: 6) {
            inhalt()
            if erkannt.contains(schluessel) { ErkanntMarke() }
        }
    }
}
