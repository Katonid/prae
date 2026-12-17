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

    static func bilder(_ b: [UIImage], entzerren: Bool) -> Erfassungsquelle {
        Erfassungsquelle(bilder: b, pdf: nil, entzerren: entzerren)
    }

    static func pdf(_ d: Data) -> Erfassungsquelle {
        Erfassungsquelle(bilder: [], pdf: d, entzerren: false)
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
                        RechnungsFormular(rechnung: $rechnung, personID: $personID, erkannt: erkannt)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .padding(.vertical)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Neue Rechnung")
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
        if let pdf = quelle.pdf {
            seiten = PDFWerk.seitenbilder(pdf, breite: 1400)
            phase = .lesen
            starteStrahl()
            text = await Texterkennung.text(ausPDF: pdf)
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
            text = await Texterkennung.text(aus: roh)
        }
        withAnimation { phase = .deuten }
        let regeln = Rechnungsleser.lesen(text)
        let ki = await KILeser.lesen(text)
        kiBenutzt = ki != nil
        uebernehmen(KILeser.vereinen(regeln: regeln, ki: ki))
        try? await Task.sleep(for: .milliseconds(300))
        withAnimation(.spring(duration: 0.6)) { phase = .fertig }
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
        var r = rechnung
        var e: Set<String> = []
        func setze(_ wert: String?, _ pfad: WritableKeyPath<Rechnung, String>, _ name: String) {
            if let wert, !wert.isEmpty { r[keyPath: pfad] = wert; e.insert(name) }
        }
        setze(v.aussteller, \.aussteller, "aussteller")
        setze(v.abrechnungsstelle, \.abrechnungsstelle, "abrechnungsstelle")
        setze(v.leistung, \.leistung, "leistung")
        setze(v.behandlung, \.behandlung, "behandlung")
        setze(v.rechnungsnummer, \.rechnungsnummer, "rechnungsnummer")
        setze(v.iban, \.iban, "iban")
        setze(v.bic, \.bic, "bic")
        setze(v.empfaenger, \.empfaenger, "empfaenger")
        setze(v.verwendungszweck, \.verwendungszweck, "verwendungszweck")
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
        rechnung = r
        erkannt = e
    }

    private func sichern() {
        var r = rechnung
        r.personID = personID
        r.erfasstAm = Date()
        let pdf: Data
        if let d = quelle.pdf {
            pdf = d
        } else {
            pdf = PDFWerk.pdf(aus: seiten)
        }
        r.seiten = max(1, quelle.pdf != nil ? PDFWerk.seitenzahl(pdf) : seiten.count)
        werk.sichern(r, scan: pdf)
        werk.meldung = .init(text: "Rechnung abgelegt", symbol: "tray.and.arrow.down.fill")
        Task { _ = await Erinnerungen.erlaubnisHolen() }
        schliessen()
    }
}

// MARK: - Formular

/// Die Felder einer Rechnung — beim Erfassen und beim Bearbeiten dieselben.
struct RechnungsFormular: View {
    @Environment(Belegwerk.self) private var werk
    @Binding var rechnung: Rechnung
    @Binding var personID: UUID?
    var erkannt: Set<String> = []

    var body: some View {
        VStack(spacing: 16) {
            gruppe("Für wen") {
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
            }
            gruppe("Wer und was") {
                feld("Arzt oder Praxis", $rechnung.aussteller, "aussteller")
                Divider()
                feld("Abrechnungsstelle (z. B. PVS)", $rechnung.abrechnungsstelle, "abrechnungsstelle")
                Divider()
                feld("Leistung", $rechnung.leistung, "leistung")
                Divider()
                feld("Behandlung (Datum/Zeitraum)", $rechnung.behandlung, "behandlung")
            }
            gruppe("Rechnung") {
                markiert("rechnungsdatum") { DatumFeld(titel: "Rechnungsdatum", tag: $rechnung.rechnungsdatum) }
                Divider()
                feld("Rechnungsnummer", $rechnung.rechnungsnummer, "rechnungsnummer")
                Divider()
                markiert("betrag") { BetragFeld(titel: "Betrag", cent: $rechnung.betragCent) }
                Divider()
                markiert("faellig") {
                    DatumFeld(titel: "Zahlungsziel", tag: Binding(
                        get: { rechnung.faelligAm },
                        set: { rechnung.faelligAm = $0; rechnung.faelligAngenommen = false }),
                              hinweis: rechnung.faelligAngenommen ? "Angenommen: 30 Tage ab Rechnungsdatum – bitte prüfen" : nil)
                }
            }
            gruppe("Überweisung") {
                feld("Empfänger", $rechnung.empfaenger, "empfaenger")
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
            }
            gruppe("Notiz") {
                TextField("z. B. „Kopie an Beihilfe geschickt\u{201C}", text: $rechnung.notiz, axis: .vertical)
                    .lineLimit(1...4)
            }
        }
        .padding(.horizontal)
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

    private func feld(_ titel: String, _ wert: Binding<String>, _ schluessel: String, schrift: Font = .body) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Text(titel).font(.caption).foregroundStyle(.secondary)
                if erkannt.contains(schluessel) { ErkanntMarke() }
            }
            TextField(titel, text: wert, axis: .vertical)
                .font(schrift)
                .lineLimit(1...3)
        }
    }

    private func markiert<Inhalt: View>(_ schluessel: String, @ViewBuilder _ inhalt: () -> Inhalt) -> some View {
        HStack(spacing: 6) {
            inhalt()
            if erkannt.contains(schluessel) { ErkanntMarke() }
        }
    }
}
