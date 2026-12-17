import PDFKit
import SwiftUI

/// Eine Rechnung im Ganzen: Betrag und Ziel, der Weg von „bezahlt" bis
/// „erstattet", der Vergleich mit dem erwarteten Satz, die Angaben.
struct RechnungDetailView: View {
    @Environment(Belegwerk.self) private var werk
    @Environment(\.dismiss) private var schliessen
    let id: UUID

    @State private var vorschau: UIImage?
    @State private var scan: URL?
    @State private var teilen: URL?
    @State private var bearbeiten = false
    @State private var ueberweisen = false
    @State private var dokumentOffen = false
    @State private var loeschfrage = false

    var body: some View {
        if let r = werk.rechnung(id) {
            inhalt(r)
        } else {
            ContentUnavailableView("Rechnung nicht mehr da", systemImage: "doc.questionmark")
        }
    }

    private func inhalt(_ r: Rechnung) -> some View {
        let p = werk.person(r.personID)
        return ScrollView {
            VStack(spacing: 18) {
                kopf(r, p)
                if !r.bezahlt { zahlung(r) }
                stationen(r, p)
                if r.betragCent != nil && (p?.hatKasse ?? true || p?.hatBeihilfe ?? true) {
                    erstattung(r, p)
                }
                angaben(r, p)
            }
            .padding()
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(r.titel)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if let teilen {
                    ShareLink(item: teilen) { Image(systemName: "square.and.arrow.up") }
                }
                Menu {
                    Button { bearbeiten = true } label: { Label("Bearbeiten", systemImage: "pencil") }
                    Button { drucken(r) } label: { Label("Drucken", systemImage: "printer") }
                        .disabled(scan == nil)
                    Button { dokumentOffen = true } label: { Label("Rechnung ansehen", systemImage: "doc.text.magnifyingglass") }
                        .disabled(scan == nil)
                    Divider()
                    Button {
                        werk.ablegen(r, insArchiv: !r.imArchiv(p))
                    } label: {
                        if r.imArchiv(p) {
                            Label("Aus dem Archiv holen", systemImage: "tray.and.arrow.up")
                        } else {
                            Label("Ins Archiv legen", systemImage: "archivebox")
                        }
                    }
                    Button(role: .destructive) { loeschfrage = true } label: { Label("Löschen", systemImage: "trash") }
                } label: {
                    Image(systemName: "ellipsis")
                }
            }
        }
        .sheet(isPresented: $bearbeiten) { BearbeitenView(rechnung: r) }
        .sheet(isPresented: $ueberweisen) { UeberweisungView(id: r.id) }
        .sheet(isPresented: $dokumentOffen) {
            if let scan { DokumentView(url: scan, titel: r.titel, teilen: teilen) }
        }
        .confirmationDialog("Rechnung löschen?", isPresented: $loeschfrage, titleVisibility: .visible) {
            Button("Löschen", role: .destructive) {
                werk.loeschen(r)
                schliessen()
            }
        } message: {
            Text("Der Scan und die Kopie im iCloud-Ordner werden ebenfalls gelöscht.")
        }
        .task(id: r.geaendert) { await laden(r, p) }
    }

    // MARK: Kopf

    private func kopf(_ r: Rechnung, _ p: Person?) -> some View {
        let d = r.dringlichkeit(vorlauf: werk.einstellungen.vorlaufTage)
        return HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Avatar(person: p, groesse: 26)
                    Text(p?.name ?? "Ohne Person").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                }
                Text(r.titel)
                    .font(.title2.weight(.bold))
                    .fixedSize(horizontal: false, vertical: true)
                if !r.leistung.isEmpty {
                    Text(r.leistung).font(.subheadline).foregroundStyle(.secondary)
                }
                Text(r.betragCent.map { Geld.text($0) } ?? "Betrag fehlt")
                    .font(.system(size: 38, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .foregroundStyle(r.betragCent == nil ? AnyShapeStyle(HierarchicalShapeStyle.secondary) : AnyShapeStyle(Stil.marke))
                if let t = r.faelligText() {
                    Plakette(text: t, symbol: d == .bezahlt ? "checkmark.circle.fill" : "clock.fill", farbe: Stil.farbe(d))
                }
            }
            Spacer(minLength: 0)
            Button { dokumentOffen = true } label: {
                Group {
                    if let vorschau {
                        Image(uiImage: vorschau).resizable().scaledToFit()
                    } else {
                        RoundedRectangle(cornerRadius: 8).fill(Color(.tertiarySystemFill))
                            .overlay(ProgressView())
                    }
                }
                .frame(width: 96, height: 132)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .shadow(color: .black.opacity(0.18), radius: 8, y: 4)
                .overlay(alignment: .bottomTrailing) {
                    if r.seiten > 1 {
                        Text("\(r.seiten) S.").font(.caption2.weight(.bold))
                            .padding(.horizontal, 6).padding(.vertical, 3)
                            .background(.ultraThinMaterial, in: Capsule())
                            .padding(4)
                    }
                }
            }
            .buttonStyle(.plain)
            .disabled(scan == nil)
            .accessibilityLabel("Rechnung ansehen")
        }
        .padding(18)
        .karte()
    }

    // MARK: Zahlung

    private func zahlung(_ r: Rechnung) -> some View {
        Button {
            ueberweisen = true
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "qrcode.viewfinder")
                    .font(.title2.weight(.semibold))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Überweisen").font(.headline)
                    Text(Rechnungsleser.ibanGueltig(r.iban) ? "GiroCode für die Banking-App, IBAN zum Kopieren" : "Zahlungsdaten ergänzen")
                        .font(.caption).opacity(0.85)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.subheadline.weight(.bold)).opacity(0.7)
            }
            .foregroundStyle(.white)
            .padding(18)
            .background(Stil.marke, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .shadow(color: Stil.petrol.opacity(0.35), radius: 14, y: 6)
        }
        .buttonStyle(.plain)
    }

    // MARK: Stationen

    private func stationen(_ r: Rechnung, _ p: Person?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Stationen").font(.headline)
                Spacer()
                let f = r.fortschritt(p)
                Fortschrittsring(erledigt: f.erledigt, gesamt: f.gesamt, groesse: 30)
            }
            .padding(.bottom, 12)
            station(r, \.bezahltAm, "Bezahlt", "eurosign.circle", Stil.minze,
                    untertitel: r.betragCent.map { "\(Geld.text($0)) überwiesen" }, letzte: false)
            if p?.hatKasse ?? true {
                station(r, \.kasseEingereichtAm, "Bei der Krankenkasse eingereicht", "paperplane", Stil.petrol,
                        untertitel: p?.kasse.isEmpty == false ? p?.kasse : nil, letzte: false)
            }
            if p?.hatBeihilfe ?? true {
                station(r, \.beihilfeEingereichtAm, "Bei der Beihilfe eingereicht", "paperplane", Stil.violett,
                        untertitel: p?.beihilfestelle.isEmpty == false ? p?.beihilfestelle : nil, letzte: false)
            }
            if p?.hatKasse ?? true {
                station(r, \.kasseErstattetAm, "Von der Krankenkasse erstattet", "arrow.uturn.backward", Stil.petrol,
                        untertitel: r.erwartetKasse(p).map { "erwartet \(Geld.text($0))" }, letzte: !(p?.hatBeihilfe ?? true))
            }
            if p?.hatBeihilfe ?? true {
                station(r, \.beihilfeErstattetAm, "Von der Beihilfe erstattet", "arrow.uturn.backward", Stil.violett,
                        untertitel: r.erwartetBeihilfe(p).map { "erwartet \(Geld.text($0))" }, letzte: true)
            }
            if r.imArchiv(p) {
                Label(r.archivVonHand == true ? "Von Hand ins Archiv gelegt" : "Vollständig – liegt im Archiv",
                      systemImage: "archivebox.fill")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Stil.minze)
                    .padding(.top, 12)
            }
        }
        .padding(18)
        .karte()
    }

    private func station(_ r: Rechnung, _ pfad: WritableKeyPath<Rechnung, Date?>, _ titel: String,
                         _ symbol: String, _ farbe: Color, untertitel: String?, letzte: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HaltenSchalter(titel: titel, untertitel: untertitel, symbol: symbol, farbe: farbe,
                           gesetztAm: r[keyPath: pfad]) {
                werk.schritt(pfad, an: r.id, gesetzt: true)
            } zuruecknehmen: {
                werk.schritt(pfad, an: r.id, gesetzt: false)
            }
            if !letzte {
                Rectangle()
                    .fill(r[keyPath: pfad] != nil ? farbe.opacity(0.6) : Color(.separator))
                    .frame(width: 2, height: 16)
                    .padding(.leading, 21)
                    .padding(.vertical, 3)
            }
        }
    }

    // MARK: Erstattung

    private func erstattung(_ r: Rechnung, _ p: Person?) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Erstattung").font(.headline)
                Spacer()
                Text(p?.aufteilung ?? "50 : 50").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            }
            if p?.hatKasse ?? true {
                vergleich(r, titel: "Krankenkasse", prozent: p?.kasseProzent ?? 50, farbe: Stil.petrol,
                          erwartet: r.erwartetKasse(p) ?? 0, pfad: \.kasseErstattetCent, gesetzt: r.kasseErstattetAm != nil)
            }
            if p?.hatBeihilfe ?? true {
                vergleich(r, titel: "Beihilfe", prozent: p?.beihilfeProzent ?? 50, farbe: Stil.violett,
                          erwartet: r.erwartetBeihilfe(p) ?? 0, pfad: \.beihilfeErstattetCent, gesetzt: r.beihilfeErstattetAm != nil)
            }
            if let eigen = r.eigenanteil(p) {
                Divider()
                HStack {
                    Text("Eigenanteil").font(.subheadline.weight(.semibold))
                    Spacer()
                    Text(Geld.text(eigen))
                        .font(.subheadline.weight(.bold)).monospacedDigit()
                        .foregroundStyle(eigen > 0 ? Stil.koralle : Stil.minze)
                }
            }
        }
        .padding(18)
        .karte()
    }

    private func vergleich(_ r: Rechnung, titel: String, prozent: Int, farbe: Color, erwartet: Int,
                           pfad: WritableKeyPath<Rechnung, Int?>, gesetzt: Bool) -> some View {
        let ist = r[keyPath: pfad]
        let abweichung = ist.map { $0 - erwartet }
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Circle().fill(farbe).frame(width: 9, height: 9)
                Text("\(titel) · \(prozent) %").font(.subheadline.weight(.semibold))
                Spacer()
                Text("erwartet \(Geld.text(erwartet))").font(.caption).foregroundStyle(.secondary).monospacedDigit()
            }
            BetragFeld(titel: "Erstattet", cent: Binding(
                get: { r[keyPath: pfad] },
                set: { neu in
                    guard var aktuell = werk.rechnung(r.id) else { return }
                    aktuell[keyPath: pfad] = neu
                    werk.sichern(aktuell)
                }), vorschlag: erwartet)
            if ist == nil {
                Button {
                    guard var aktuell = werk.rechnung(r.id) else { return }
                    aktuell[keyPath: pfad] = erwartet
                    werk.sichern(aktuell)
                } label: {
                    Label("Wie erwartet eintragen (\(Geld.text(erwartet)))", systemImage: "equal.circle")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.borderless)
                .tint(farbe)
            }
            GeometryReader { g in
                let anteil = erwartet > 0 ? CGFloat(ist ?? 0) / CGFloat(erwartet) : 0
                ZStack(alignment: .leading) {
                    Capsule().fill(farbe.opacity(0.15))
                    Capsule().fill(farbe.gradient)
                        .frame(width: g.size.width * min(1, max(0, anteil)))
                        .animation(.spring(duration: 0.6), value: anteil)
                }
            }
            .frame(height: 8)
            if let abweichung, abweichung != 0 {
                Label(abweichung < 0 ? "\(Geld.text(-abweichung)) weniger als erwartet" : "\(Geld.text(abweichung)) mehr als erwartet",
                      systemImage: abweichung < 0 ? "exclamationmark.triangle.fill" : "plus.circle.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(abweichung < 0 ? Stil.koralle : Stil.minze)
            } else if ist != nil {
                Label("Genau wie erwartet", systemImage: "checkmark.circle.fill")
                    .font(.caption.weight(.semibold)).foregroundStyle(Stil.minze)
            }
        }
    }

    // MARK: Angaben

    private func angaben(_ r: Rechnung, _ p: Person?) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Angaben").font(.headline)
            zeile("Rechnungsdatum", r.rechnungsdatum?.lang)
            zeile("Rechnungsnummer", r.rechnungsnummer)
            zeile("Zahlungsziel", r.faelligAm.map { $0.lang + (r.faelligAngenommen ? " (angenommen)" : "") })
            zeile("Abrechnungsstelle", r.abrechnungsstelle)
            zeile("Behandlung", r.behandlung)
            zeile("Notiz", r.notiz)
            zeile("Erfasst", r.erfasstAm.formatted(.dateTime.day().month().year().hour().minute().locale(Locale(identifier: "de_DE"))))
            if let pfad = r.ordnerpfad {
                Label(pfad, systemImage: "folder")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .karte()
    }

    @ViewBuilder
    private func zeile(_ titel: String, _ wert: String?) -> some View {
        if let wert, !wert.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                Text(titel).font(.caption).foregroundStyle(.secondary)
                Text(wert).font(.subheadline)
            }
        }
    }

    // MARK: Laden, Drucken

    private func laden(_ r: Rechnung, _ p: Person?) async {
        guard let ablage = werk.ablage, let url = await ablage.scanBereitstellen(r.id) else { return }
        scan = url
        vorschau = await Vorschaubilder.shared.laden(url: url, schluessel: r.id.uuidString, breite: 300)
        teilen = Teilen.kopie(von: url, name: (Ablage.belegpfad(r, person: p) as NSString).lastPathComponent)
    }

    private func drucken(_ r: Rechnung) {
        guard let scan else { return }
        let info = UIPrintInfo(dictionary: nil)
        info.jobName = r.titel
        info.outputType = .general
        let steuerung = UIPrintInteractionController.shared
        steuerung.printInfo = info
        steuerung.printingItem = scan
        steuerung.present(animated: true)
    }
}

/// Eine Kopie mit gutem Namen zum Teilen — das Teilen-Blatt nimmt den
/// Dateinamen, und „8A1F….pdf" sagt der Beihilfestelle nichts.
enum Teilen {
    static func kopie(von url: URL, name: String) -> URL? {
        let ordner = FileManager.default.temporaryDirectory.appendingPathComponent("Teilen", isDirectory: true)
        try? FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
        let ziel = ordner.appendingPathComponent(name)
        try? FileManager.default.removeItem(at: ziel)
        do {
            try FileManager.default.copyItem(at: url, to: ziel)
            return ziel
        } catch {
            return url
        }
    }
}

// MARK: - Bearbeiten

struct BearbeitenView: View {
    @Environment(Belegwerk.self) private var werk
    @Environment(\.dismiss) private var schliessen
    @State var rechnung: Rechnung
    @State private var personID: UUID?

    init(rechnung: Rechnung) {
        _rechnung = State(initialValue: rechnung)
        _personID = State(initialValue: rechnung.personID)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                RechnungsFormular(rechnung: $rechnung, personID: $personID)
                    .padding(.vertical)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Bearbeiten")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { schliessen() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern") {
                        rechnung.personID = personID
                        werk.sichern(rechnung)
                        schliessen()
                    }
                    .fontWeight(.bold)
                }
            }
        }
    }
}

// MARK: - Dokument

struct DokumentView: View {
    let url: URL
    let titel: String
    let teilen: URL?
    @Environment(\.dismiss) private var schliessen

    var body: some View {
        NavigationStack {
            PDFAnsicht(url: url)
                .ignoresSafeArea(edges: .bottom)
                .navigationTitle(titel)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) { Button("Fertig") { schliessen() } }
                    ToolbarItemGroup(placement: .topBarLeading) {
                        ShareLink(item: teilen ?? url) { Image(systemName: "square.and.arrow.up") }
                        Button {
                            let s = UIPrintInteractionController.shared
                            let info = UIPrintInfo(dictionary: nil)
                            info.jobName = titel
                            s.printInfo = info
                            s.printingItem = url
                            s.present(animated: true)
                        } label: {
                            Image(systemName: "printer")
                        }
                    }
                }
        }
    }
}

struct PDFAnsicht: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> PDFView {
        let v = PDFView()
        v.autoScales = true
        v.displayMode = .singlePageContinuous
        v.displayDirection = .vertical
        v.backgroundColor = .secondarySystemBackground
        v.document = PDFDocument(url: url)
        return v
    }

    func updateUIView(_ v: PDFView, context: Context) {
        if v.document?.documentURL != url { v.document = PDFDocument(url: url) }
    }
}
