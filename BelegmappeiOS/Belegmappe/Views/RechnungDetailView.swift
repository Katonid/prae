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
    @State private var seitenOffen = false
    @State private var weitergeben = false
    @State private var neueMahnung = false
    @State private var mahnungBearbeiten: Mahnung?
    @State private var mahnungAnsehen: URL?
    @State private var druckt = false
    @State private var formatOffen = false
    /// Für Belege ohne Format (vor 1.0.5 erfasst), deren PDF nicht zur
    /// erkannten Größe passt — etwa ein Rezept, das als A4 abgelegt wurde.
    @State private var formatVorschlag: [Blatt]?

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
                if let v = formatVorschlag, r.format == nil, r.blaetter.isEmpty { formatHinweis(r, v) }
                if !r.mahnungen.isEmpty { mahnungen(r) }
                if !r.bezahlt { zahlung(r) }
                if !r.eingereicht(p) && !r.imArchiv(p) {
                    einreichen(r, p)
                    ausdrucke(r, p)
                }
                stationen(r, p)
                if r.betragCent != nil && (r.hatKasse(p) || r.hatBeihilfe(p)) {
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
                    Button { seitenOffen = true } label: { Label("Seiten bearbeiten", systemImage: "doc.on.doc") }
                        .disabled(scan == nil)
                    Button { weitergeben = true } label: { Label("Einreichen und weitergeben", systemImage: "paperplane") }
                        .disabled(scan == nil)
                    if !r.istApotheke {
                        Button { neueMahnung = true } label: { Label("Mahnung eintragen", systemImage: "envelope.badge") }
                    }
                    Menu {
                        Picker("Versicherung", selection: Binding(get: { r.versicherung }, set: { neu in
                            var n = werk.rechnung(r.id) ?? r
                            n.versicherung = neu
                            withAnimation(.spring) { werk.sichern(n) }
                        })) {
                            ForEach(Versicherung.allCases) { v in
                                Label(v.titel, systemImage: v.symbol).tag(v)
                            }
                        }
                    } label: {
                        Label("Versicherung: " + r.versicherung.kurz, systemImage: r.versicherung.symbol)
                    }
                    if r.aufteilung != .geteilt || ((p?.hatKasse ?? true) && (p?.hatBeihilfe ?? true)) {
                        Menu {
                            Picker("Abrechnung", selection: Binding(get: { r.aufteilung }, set: { neu in
                                var n = werk.rechnung(r.id) ?? r
                                n.aufteilung = neu
                                withAnimation(.spring) { werk.sichern(n) }
                            })) {
                                ForEach(Aufteilung.allCases) { a in
                                    Label(a == .geteilt ? "Nach Satz (\(p?.aufteilung ?? "50 : 50"))"
                                          : a == .nurKasse ? "Ganz an die " + r.versicherung.kasse : a.titel,
                                          systemImage: a.symbol).tag(a)
                                }
                            }
                        } label: {
                            Label("Abrechnung: " + r.aufteilungText(p), systemImage: "chart.pie")
                        }
                    }
                    Divider()
                    Button { drucken(r) } label: { Label("Drucken", systemImage: "printer") }
                        .disabled(scan == nil)
                    Button { formatOffen = true } label: {
                        Label("Seiten und Formate", systemImage: "ruler")
                    }
                    .disabled(scan == nil)
                    let fehlt = r.fehlend(bei: werk.einstellungen.ausfertigungen)
                    if fehlt > 0 {
                        Button {
                            Task { await kopienDrucken(r, fehlt) }
                        } label: {
                            Label(fehlt == 1 ? "Fehlende Ausfertigung drucken" : "\(fehlt) fehlende Ausfertigungen drucken",
                                  systemImage: "printer.dotmatrix")
                        }
                        .disabled(scan == nil || druckt)
                    }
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
        .sheet(isPresented: $seitenOffen) {
            if let scan { SeitenEditorView(rechnung: r, scan: scan) }
        }
        .sheet(isPresented: $weitergeben) {
            if let scan { WeitergebenView(id: r.id, scan: scan, teilen: teilen) }
        }
        .sheet(isPresented: $neueMahnung) {
            MahnungEditor(rechnungID: r.id, mahnung: Mahnung(datum: .heute, stufe: min(3, (r.mahnstufe ?? 0) + 1)), neu: true)
        }
        .sheet(item: $mahnungBearbeiten) { m in MahnungEditor(rechnungID: r.id, mahnung: m, neu: false) }
        // Dokumente bildschirmfüllend (1.0.11, Ansage des Nutzers: „nur ein
        // kleines Fenster") — ein Blatt ist auf dem iPad ein Formular in der Mitte.
        .fullScreenCover(item: Binding(get: { mahnungAnsehen.map(Ansicht.init) }, set: { mahnungAnsehen = $0?.url })) { a in
            DokumentView(url: a.url, titel: "Mahnung", teilen: nil)
        }
        .sheet(isPresented: $ueberweisen) { UeberweisungView(id: r.id) }
        .sheet(isPresented: $formatOffen) {
            if let scan { FormatView(rechnungID: r.id, scan: scan, vorschlag: formatVorschlag) }
        }
        // Durchwischen in der Reihenfolge der Übersicht (1.0.14).
        .fullScreenCover(isPresented: $dokumentOffen) {
            BlaettererView(folge: werk.blaetterfolge, start: r.id) { id in
                if id != r.id { werk.oeffnen = id }
            }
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
                if r.istPflege {
                    Plakette(text: Versicherung.pflege.titel, symbol: Versicherung.pflege.symbol, farbe: Stil.koralle)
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

    // MARK: Mahnungen

    /// Gemahnt: wie dringend, bis wann, und welche Gebühren NICHT mit
    /// überwiesen werden.
    private func mahnungen(_ r: Rechnung) -> some View {
        let stufe = r.mahnstufe ?? 0
        let farbe = stufe >= 2 ? Stil.rot : Stil.koralle
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(r.letzteMahnung?.titel ?? "Gemahnt", systemImage: "envelope.badge.fill")
                    .font(.headline)
                    .foregroundStyle(farbe)
                Spacer()
                Mahnleiter(stufe: stufe)
            }
            if !r.bezahlt, let bis = r.zahlenBis {
                Text(fristText(bis))
                    .font(.subheadline.weight(.semibold))
                if r.letzteMahnung?.fristAngenommen == true {
                    Text("Keine Frist erkannt – angenommen: eine Woche ab Mahnung.")
                        .font(.caption).foregroundStyle(Stil.bernstein)
                }
                if stufe >= 3 {
                    Text("Letzte Stufe: Als Nächstes droht ein Inkassobüro oder ein Mahnbescheid.")
                        .font(.caption.weight(.semibold)).foregroundStyle(Stil.rot)
                }
            }
            ForEach(r.mahnungen) { m in
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(m.titel) vom \(m.datum.text)").font(.subheadline)
                        Text(mahnungZeile(m))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if m.hatScan {
                        Button {
                            Task { mahnungAnsehen = await werk.ablage?.scanBereitstellen(m.id) }
                        } label: {
                            Image(systemName: "doc.text.magnifyingglass")
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Mahnung ansehen")
                    }
                    Menu {
                        Button { mahnungBearbeiten = m } label: { Label("Bearbeiten", systemImage: "pencil") }
                        Button(role: .destructive) { werk.mahnungEntfernen(m, von: r.id) } label: {
                            Label("Entfernen", systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle").foregroundStyle(.secondary)
                    }
                }
            }
            if r.mahngebuehrenCent > 0 {
                Divider()
                Label("Mahngebühren \(Geld.text(r.mahngebuehrenCent)) – im Überweisungsbetrag NICHT enthalten. Überwiesen wird der Rechnungsbetrag.",
                      systemImage: "info.circle")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(18)
        .karte()
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(farbe.opacity(0.5), lineWidth: 1.5))
    }

    private func mahnungZeile(_ m: Mahnung) -> String {
        var teile: [String] = []
        if let g = m.gebuehrCent { teile.append("Gebühr " + Geld.text(g)) }
        if let f = m.frist { teile.append("Frist " + f.text + (m.fristAngenommen ? " (angenommen)" : "")) }
        if !m.notiz.isEmpty { teile.append(m.notiz) }
        return teile.joined(separator: " · ")
    }

    private func fristText(_ bis: Kalendertag) -> String {
        let t = Kalendertag.heute.tage(bis: bis)
        if t < 0 {
            let tage = -t == 1 ? "1 Tag" : "\(-t) Tagen"
            return "Frist seit \(tage) abgelaufen (\(bis.text))"
        }
        if t == 0 { return "Frist läuft heute ab" }
        let tage = t == 1 ? "1 Tag" : "\(t) Tage"
        return "Frist bis \(bis.lang) – noch \(tage)"
    }

    // MARK: Einreichen

    private func einreichen(_ r: Rechnung, _ p: Person?) -> some View {
        Button {
            weitergeben = true
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "paperplane.fill")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Stil.violett)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Einreichen").font(.headline)
                    Text(einreichText(r, p))
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.subheadline.weight(.bold)).foregroundStyle(.tertiary)
            }
            .padding(18)
            .karte()
        }
        .buttonStyle(.plain)
        .disabled(scan == nil)
    }

    /// Was auf Papier da ist, was gedruckt wurde, was bei der gemerkten
    /// Zahl der Ausfertigungen noch fehlt — und gleich zu drucken.
    private func ausdrucke(_ r: Rechnung, _ p: Person?) -> some View {
        let benoetigt = werk.einstellungen.ausfertigungen
        let offen = r.fehlend(bei: benoetigt)
        return VStack(alignment: .leading, spacing: 12) {
            PapierWahl(anzahl: r.papierExemplare) { werk.papierSetzen($0, fuer: r.id) }
            if r.gedruckt > 0 {
                HStack {
                    Label(gedrucktText(r), systemImage: "printer.fill")
                        .font(.subheadline)
                    Spacer()
                    Button("Zurücksetzen") { werk.gedrucktZuruecksetzen(r.id) }
                        .font(.caption)
                        .buttonStyle(.borderless)
                }
            }
            Text(bilanzText(r, benoetigt: benoetigt))
                .font(.caption)
                .foregroundStyle(offen > 0 ? Stil.koralle : Stil.minze)
            Button { formatOffen = true } label: {
                HStack {
                    Label("Seiten und Formate", systemImage: "ruler")
                    Spacer()
                    Text(seitenText(r)).foregroundStyle(.secondary).lineLimit(1)
                    Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.tertiary)
                }
                .font(.subheadline)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(scan == nil)
            if offen > 0 {
                Button {
                    Task { await kopienDrucken(r, offen) }
                } label: {
                    HStack {
                        Label(offen == 1 ? "Fehlende jetzt drucken" : "\(offen) fehlende jetzt drucken", systemImage: "printer")
                            .font(.subheadline.weight(.semibold))
                        if druckt { Spacer(); ProgressView() }
                    }
                }
                .buttonStyle(.borderless)
                .tint(Stil.petrol)
                .disabled(scan == nil || druckt)
            }
        }
        .padding(18)
        .karte()
    }

    /// Kurz, was die Seiten sind: „Rechnung + Rezept (Rezept)" oder das Format.
    private func seitenText(_ r: Rechnung) -> String {
        if !r.blaetter.isEmpty { return Blattsumme.text(r.blaetter) }
        return Formattext.titel(r.format)
    }

    /// Älterer Beleg, dessen Seiten nach ihrer Form nicht A4 sind: in einem
    /// Tipp auf die richtigen Größen stellen.
    private func formatHinweis(_ r: Rechnung, _ v: [Blatt]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 14) {
                BlattSkizze(belegMM: (210, 297), bild: vorschau, breite: 44)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Wird blattfüllend gedruckt").font(.headline)
                    Text(hinweisText(v))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            HStack {
                Button {
                    Task { await formatSetzen(r, v) }
                } label: {
                    Label("Übernehmen", systemImage: "arrow.down.right.and.arrow.up.left")
                        .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.borderedProminent)
                .tint(Stil.petrol)
                Button("Seiten ansehen …") { formatOffen = true }
                    .buttonStyle(.borderless)
                    .font(.subheadline)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .karte()
    }

    private func hinweisText(_ v: [Blatt]) -> String {
        if v.count == 1, let f = v.first?.format {
            return "Sieht aus wie: \(f.titel) (\(f.hinweis)). In dieser Größe ablegen und drucken?"
        }
        return "Erkannt: " + Blattsumme.text(v) + ". Jede Seite in ihrer echten Größe ablegen und drucken?"
    }

    private func formatSetzen(_ r: Rechnung, _ v: [Blatt]) async {
        guard let scan, let daten = try? Data(contentsOf: scan) else { return }
        let neu = await Task.detached(priority: .userInitiated) {
            PDFWerk.formatieren(daten, blaetter: v)
        }.value
        var geaendert = werk.rechnung(r.id) ?? r
        geaendert.blaetter = v
        geaendert.format = nil
        geaendert.formatBreiteMM = nil
        werk.scanErsetzen(neu, seiten: PDFWerk.seitenzahl(neu), rechnung: geaendert)
        withAnimation { formatVorschlag = nil }
        werk.meldung = .init(text: "Seiten gesichert: " + Blattsumme.text(v), symbol: "ruler")
    }

    private func gedrucktText(_ r: Rechnung) -> String {
        let wann = r.gedrucktAm.map { ", zuletzt am " + Kalendertag($0).text } ?? ""
        return "\(r.gedruckt)× gedruckt" + wann
    }

    /// „2 Ausfertigungen benötigt · vorhanden 1 · fehlt 1"
    private func bilanzText(_ r: Rechnung, benoetigt: Int) -> String {
        let fehlt = r.fehlend(bei: benoetigt)
        let teil = "\(benoetigt) \(benoetigt == 1 ? "Ausfertigung" : "Ausfertigungen") benötigt · vorhanden \(r.vorhanden)"
        let rest: String
        switch fehlt {
        case 0: rest = "genug"
        case 1: rest = "1 fehlt"
        default: rest = "\(fehlt) fehlen"
        }
        return teil + " · " + rest
    }

    private func einreichText(_ r: Rechnung, _ p: Person?) -> String {
        let n = r.fehlend(bei: werk.einstellungen.ausfertigungen)
        guard r.brauchtAusdruck(p, benoetigt: werk.einstellungen.ausfertigungen), n > 0 else {
            return "PDF an die Beihilfe- oder Kassen-App, als Foto oder auf Papier"
        }
        return (n == 1 ? "1 Ausdruck fehlt" : "\(n) Ausdrucke fehlen") + " · oder als PDF an eine App"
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
            station(r, \.bezahltAm, r.istApotheke ? "In der Apotheke bezahlt" : "Bezahlt", "eurosign.circle", Stil.minze,
                    untertitel: r.betragCent.map { Geld.text($0) + (r.istApotheke ? " an der Kasse" : " überwiesen") }, letzte: false)
            if r.kasseDirekt(p) {
                direktStation(r, p)
            }
            if r.hatKasse(p) {
                station(r, \.kasseEingereichtAm, "Bei der \(r.versicherung.kasse) eingereicht", "paperplane", Stil.petrol,
                        untertitel: p?.kasse.isEmpty == false ? p?.kasse : nil, letzte: false)
            }
            if r.hatBeihilfe(p) {
                station(r, \.beihilfeEingereichtAm, "Bei der Beihilfe eingereicht", "paperplane", Stil.violett,
                        untertitel: p?.beihilfestelle.isEmpty == false ? p?.beihilfestelle : nil, letzte: false)
            }
            if r.hatKasse(p) {
                station(r, \.kasseErstattetAm, "Von der \(r.versicherung.kasse) erstattet", "arrow.uturn.backward", Stil.petrol,
                        untertitel: r.erwartetKasse(p).map { "erwartet \(Geld.text($0))" }, letzte: !r.hatBeihilfe(p))
            }
            if r.hatBeihilfe(p) {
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

    /// Die Kasse hat direkt mit dem Krankenhaus abgerechnet: eingereicht und
    /// bezahlt, ohne dass hier etwas zu tun ist.
    private func direktStation(_ r: Rechnung, _ p: Person?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "checkmark")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(Stil.petrol.gradient, in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(r.versicherung.kasse): direkt abgerechnet").font(.subheadline.weight(.semibold))
                    Text(direktText(p)).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
            }
            Rectangle()
                .fill(Stil.petrol.opacity(0.6))
                .frame(width: 2, height: 16)
                .padding(.leading, 21)
                .padding(.vertical, 3)
        }
        .accessibilityElement(children: .combine)
    }

    private func direktText(_ p: Person?) -> String {
        let kasse = p?.kasse.isEmpty == false ? (p?.kasse ?? "") + " · " : ""
        return kasse + "eingereicht und bezahlt – diese Rechnung geht ganz an die Beihilfe"
    }

    private func station(_ r: Rechnung, _ pfad: WritableKeyPath<Rechnung, Date?>, _ titel: String,
                         _ symbol: String, _ farbe: Color, untertitel: String?, letzte: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HaltenSchalter(titel: titel, untertitel: untertitel, symbol: symbol, farbe: farbe,
                           gesetztAm: r[keyPath: pfad]) {
                werk.schritt(pfad, an: r.id, gesetzt: true)
            } zuruecknehmen: {
                werk.schritt(pfad, an: r.id, gesetzt: false)
            } datumAendern: { datum in
                werk.schrittDatum(pfad, an: r.id, datum: datum)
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
                Text(r.aufteilungText(p)).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            }
            if r.hatKasse(p) {
                vergleich(r, titel: r.versicherung.kasse, prozent: r.kasseSatz(p), farbe: Stil.petrol,
                          erwartet: r.erwartetKasse(p) ?? 0, pfad: \.kasseErstattetCent, gesetzt: r.kasseErstattetAm != nil)
            }
            if r.hatBeihilfe(p) {
                vergleich(r, titel: "Beihilfe", prozent: r.beihilfeSatz(p), farbe: Stil.violett,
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
            zeile("Belegart", r.art.titel)
            zeile(r.istApotheke ? "Gekauft am" : "Rechnungsdatum", r.rechnungsdatum?.lang)
            zeile("Verordnet von", r.verordnetVon)
            zeile("Rechnungsnummer", r.rechnungsnummer)
            zeile("Zahlungsziel", r.faelligAm.map { $0.lang + (r.faelligAngenommen ? " (angenommen)" : "") })
            zeile("Abrechnungsstelle", r.abrechnungsstelle)
            zeile("Behandlung", r.behandlung)
            zeile("Notiz", r.notiz)
            zeile("Auf Papier", r.vorhandenText)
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
        formatVorschlag = nil
        // Ältere Rechnung ohne Angaben je Seite: erkennen, und nur dann
        // hinweisen, wenn eine Seite nicht in ihrer Größe liegt. Den Text
        // gibt es nur gesamt; er zählt für Seite 1, die übrigen gehen nach
        // ihrer Form.
        if r.format == nil, r.blaetter.isEmpty, let daten = try? Data(contentsOf: url) {
            let groessen = PDFWerk.seitengroessen(daten)
            let v = Blatt.erkennen(texte: [r.texterkennung],
                                   formen: groessen.map { (breite: Double($0.width), hoehe: Double($0.height)) },
                                   belegart: r.art)
            if zip(groessen, v).contains(where: { !PDFWerk.passt($0.0, zu: $0.1) }) { formatVorschlag = v }
        }
        teilen = Teilen.kopie(von: url, name: (Ablage.belegpfad(r, person: p) as NSString).lastPathComponent)
    }

    private func kopienDrucken(_ r: Rechnung, _ anzahl: Int) async {
        guard anzahl > 0, let scan, let daten = try? Data(contentsOf: scan) else { return }
        druckt = true
        await werk.drucken([(r, daten, anzahl)], name: r.titel)
        druckt = false
    }

    private func drucken(_ r: Rechnung) {
        guard let scan, let daten = try? Data(contentsOf: scan) else { return }
        Task { await Druckwerk.einzeln(daten, name: r.titel) }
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
            .navigationTitle(rechnung.istApotheke ? "Apothekenbeleg" : "Bearbeiten")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { schliessen() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern") {
                        rechnung.personID = personID
                        if rechnung.istApotheke {
                            if rechnung.bezahltAm == nil { rechnung.bezahltAm = rechnung.rechnungsdatum?.datum ?? Date() }
                            rechnung.faelligAm = nil
                        }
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
                            guard let daten = try? Data(contentsOf: url) else { return }
                            Task { await Druckwerk.einzeln(daten, name: titel) }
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

/// Ein PDF zum Ansehen — `fullScreenCover(item:)` braucht etwas Identifizierbares.
struct Ansicht: Identifiable {
    let url: URL
    var id: String { url.path }
}

/// Zeigt die Mahnstufe als Leiter: Erinnerung → 1. → 2. → letzte.
struct Mahnleiter: View {
    var stufe: Int

    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<4, id: \.self) { i in
                Capsule()
                    .fill(i <= stufe ? (stufe >= 2 ? Stil.rot : Stil.koralle) : Color(.tertiarySystemFill))
                    .frame(width: 14, height: 6)
            }
        }
        .accessibilityElement()
        .accessibilityLabel(Mahnung.titel(stufe))
    }
}

// MARK: - Mahnung von Hand

struct MahnungEditor: View {
    @Environment(Belegwerk.self) private var werk
    @Environment(\.dismiss) private var schliessen
    let rechnungID: UUID
    @State var mahnung: Mahnung
    let neu: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Stufe", selection: $mahnung.stufe) {
                        ForEach(0..<4, id: \.self) { Text(Mahnung.titel($0)).tag($0) }
                    }
                    DatumFeld(titel: "Datum der Mahnung", tag: Binding(get: { mahnung.datum }, set: { mahnung.datum = $0 ?? .heute }))
                    DatumFeld(titel: "Neue Frist", tag: Binding(get: { mahnung.frist },
                                                                set: { mahnung.frist = $0; mahnung.fristAngenommen = false }),
                              hinweis: mahnung.fristAngenommen ? "Angenommen: eine Woche ab Mahnung" : nil)
                    BetragFeld(titel: "Mahngebühr", cent: $mahnung.gebuehrCent)
                } footer: {
                    Text("Die Frist der Mahnung ersetzt das Zahlungsziel: Danach richten sich Dringlichkeit und Erinnerungen. Die Gebühr wird nur vermerkt – überwiesen wird der Rechnungsbetrag.")
                }
                Section("Notiz") {
                    TextField("z. B. „Telefonisch Aufschub bis 31.1. vereinbart\u{201C}", text: $mahnung.notiz, axis: .vertical)
                }
            }
            .navigationTitle(neu ? "Mahnung eintragen" : mahnung.titel)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { schliessen() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern") {
                        if neu {
                            werk.mahnungAnhaengen(mahnung, an: rechnungID)
                        } else {
                            werk.mahnungSichern(mahnung, an: rechnungID)
                        }
                        schliessen()
                    }
                    .fontWeight(.bold)
                }
            }
        }
    }
}
