import SwiftUI

/// Bescheid scannen (Ansage des Nutzers, 1.0.13): Beihilfebescheid oder
/// Leistungsabrechnung der Versicherung einlesen, die Erstattungen den
/// Rechnungen zuordnen (`Bescheidleser`), prüfen, übernehmen. Gesetzt wird
/// je Rechnung „erstattet am" (Datum des Bescheids), der Betrag und — falls
/// es fehlt — „eingereicht". Der Bescheid selbst landet auf Wunsch im
/// sichtbaren Ordner unter „Bescheide".
struct BescheidView: View {
    @Environment(Belegwerk.self) private var werk
    @Environment(\.dismiss) private var schliessen
    let quelle: Erfassungsquelle

    /// Was zu einer Rechnung übernommen wird.
    struct Eintrag: Equatable {
        var an: Bool
        var cent: Int?
        /// `true` sicher, `false` bitte prüfen, `nil` von Hand dazugenommen.
        var sicher: Bool?
    }

    @State private var liest = true
    @State private var text = ""
    @State private var pdf: Data?
    @State private var ziel: Einreichziel = .beihilfe
    @State private var pflege = false
    @State private var datum: Kalendertag? = .heute
    @State private var gesamt: Int?
    @State private var eintraege: [UUID: Eintrag] = [:]
    @State private var ablegen = true
    @State private var weitereOffen = false
    @State private var dokument: URL?

    var body: some View {
        NavigationStack {
            Group {
                if liest {
                    VStack(spacing: 16) {
                        ProgressView()
                        Text("Bescheid wird gelesen …").foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    liste
                }
            }
            .navigationTitle("Bescheid")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { schliessen() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Übernehmen") { uebernehmen() }
                        .fontWeight(.bold)
                        .disabled(liest || gewaehlt.isEmpty)
                }
            }
            .fullScreenCover(item: Binding(get: { dokument.map(Ansicht.init) }, set: { dokument = $0?.url })) { a in
                DokumentView(url: a.url, titel: "Bescheid", teilen: nil)
            }
        }
        .task { await lesen() }
    }

    // MARK: Liste

    private var liste: some View {
        let offen = kandidaten
        let gefunden = offen.filter { eintraege[$0.id] != nil }
        let weitere = offen.filter { eintraege[$0.id] == nil }
        return List {
            Section {
                Picker("Bescheid von", selection: $ziel) {
                    ForEach(Einreichziel.allCases) { z in Text(z.titel).tag(z) }
                }
                .pickerStyle(.segmented)
                DatumFeld(titel: "Datum des Bescheids", tag: $datum)
                if pflege {
                    Label("Der Bescheid betrifft die Pflegeversicherung.", systemImage: Versicherung.pflege.symbol)
                        .font(.footnote).foregroundStyle(Stil.koralle)
                }
                if pdf != nil {
                    Button { bescheidZeigen() } label: { Label("Bescheid ansehen", systemImage: "doc.text.magnifyingglass") }
                }
            } footer: {
                Text("Erkannt aus dem Text; bitte prüfen. „Erstattet am“ bekommt das Datum des Bescheids.")
            }

            vergleich

            Section {
                if gefunden.isEmpty {
                    Text("Keine Rechnung eindeutig gefunden. Unten unter „Weitere offene Rechnungen“ von Hand dazunehmen.")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                ForEach(gefunden) { r in zeile(r) }
            } header: {
                Text("Im Bescheid gefunden")
            } footer: {
                Text("Grün: Betrag und Datum oder Nummer stimmen. Orange: nur Betrag und Name – bitte prüfen. Den erstatteten Betrag kannst du ändern.")
            }

            if !weitere.isEmpty {
                Section {
                    DisclosureGroup(isExpanded: $weitereOffen) {
                        ForEach(weitere) { r in
                            Button {
                                withAnimation(.spring) {
                                    eintraege[r.id] = Eintrag(an: true, cent: nil, sicher: nil)
                                }
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(r.titel).foregroundStyle(.primary).lineLimit(1)
                                        Text(unterzeile(r)).font(.caption).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Image(systemName: "plus.circle.fill").foregroundStyle(Stil.petrol)
                                }
                            }
                        }
                    } label: {
                        Text("Weitere offene Rechnungen (\(weitere.count))")
                    }
                }
            }

            Section {
                Toggle(isOn: $ablegen) {
                    Label("Bescheid im Ordner ablegen", systemImage: "folder")
                }
                .tint(Stil.petrol)
            } footer: {
                Text("Unter „Arztrechnungen/Bescheide“ in iCloud Drive.")
            }
        }
        .onChange(of: ziel) { zuordnen() }
    }

    /// Summe der Auswahl gegen den Gesamtbetrag laut Bescheid.
    @ViewBuilder
    private var vergleich: some View {
        let summe = gewaehlt.reduce(0) { $0 + ($1.cent ?? 0) }
        Section {
            HStack {
                Text("Summe der Auswahl")
                Spacer()
                Text(Geld.text(summe)).monospacedDigit().fontWeight(.semibold)
            }
            if let gesamt {
                HStack {
                    Text("Laut Bescheid")
                    Spacer()
                    Text(Geld.text(gesamt)).monospacedDigit()
                    Image(systemName: gesamt == summe ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                        .foregroundStyle(gesamt == summe ? Stil.minze : Stil.koralle)
                }
            }
        } footer: {
            if let gesamt, gesamt != summe {
                Text("Weicht um \(Geld.text(abs(gesamt - summe))) ab – fehlt eine Rechnung, oder stimmt ein Betrag nicht?")
            }
        }
    }

    private func zeile(_ r: Rechnung) -> some View {
        let e = eintraege[r.id] ?? Eintrag(an: false, cent: nil, sicher: nil)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Button {
                    eintraege[r.id]?.an.toggle()
                } label: {
                    Image(systemName: e.an ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundStyle(e.an ? Stil.petrol : Color.secondary)
                }
                .buttonStyle(.borderless)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        if let sicher = e.sicher {
                            Image(systemName: sicher ? "checkmark.seal.fill" : "questionmark.circle.fill")
                                .foregroundStyle(sicher ? Stil.minze : Stil.bernstein)
                        }
                        Text(r.titel).font(.body.weight(.semibold)).lineLimit(1)
                    }
                    Text(unterzeile(r)).font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                if e.sicher == nil {
                    Button(role: .destructive) {
                        withAnimation(.spring) { eintraege[r.id] = nil }
                    } label: {
                        Image(systemName: "minus.circle")
                    }
                    .buttonStyle(.borderless)
                }
            }
            BetragFeld(titel: "Erstattet", cent: Binding(get: { eintraege[r.id]?.cent },
                                                         set: { eintraege[r.id]?.cent = $0 }),
                       vorschlag: ziel == .beihilfe ? r.erwartetBeihilfe(werk.person(r.personID))
                                                    : r.erwartetKasse(werk.person(r.personID)))
                .opacity(e.an ? 1 : 0.4)
        }
        .padding(.vertical, 2)
    }

    private func unterzeile(_ r: Rechnung) -> String {
        let teile: [String?] = [werk.person(r.personID)?.vorname,
                                r.rechnungsdatum.map { "vom " + $0.text },
                                r.betragCent.map { Geld.text($0) }]
        return teile.compactMap { $0 }.joined(separator: " · ")
    }

    // MARK: Daten

    /// Rechnungen, die bei diesem Ziel noch auf eine Erstattung warten —
    /// aller Personen: Ein Bescheid deckt oft die ganze Familie ab.
    private var kandidaten: [Rechnung] {
        werk.rechnungen.filter { r in
            let p = werk.person(r.personID)
            let hatTeil = ziel == .beihilfe ? r.hatBeihilfe(p) : r.hatKasse(p)
            return hatTeil && r[keyPath: ziel.erstattet] == nil
        }
        .sorted { ($0.rechnungsdatum ?? Kalendertag($0.erfasstAm)) > ($1.rechnungsdatum ?? Kalendertag($1.erfasstAm)) }
    }

    private var gewaehlt: [Eintrag] { eintraege.values.filter(\.an) }

    private func lesen() async {
        if let d = quelle.pdf {
            pdf = d
            text = await Texterkennung.text(ausPDF: d)
        } else {
            pdf = quelle.bilder.isEmpty ? nil : PDFWerk.pdf(aus: quelle.bilder)
            text = await Texterkennung.text(aus: quelle.bilder)
        }
        let zeilen = text.components(separatedBy: "\n")
        ziel = Bescheidleser.ziel(text) ?? .beihilfe
        pflege = Bescheidleser.pflege(text)
        datum = Bescheidleser.datum(zeilen) ?? .heute
        gesamt = Bescheidleser.gesamt(zeilen)
        zuordnen()
        withAnimation(.spring) { liest = false }
    }

    private func zuordnen() {
        let zeilen = text.components(separatedBy: "\n")
        var kandidatenListe: [Bescheidleser.Kandidat] = []
        for r in kandidaten { kandidatenListe.append(Bescheidleser.Kandidat(r)) }
        var neu: [UUID: Eintrag] = [:]
        for t in Bescheidleser.zuordnen(zeilen, kandidaten: kandidatenListe) {
            neu[t.rechnungID] = Eintrag(an: true, cent: t.erstattetCent, sicher: t.sicher)
        }
        eintraege = neu
    }

    private func bescheidZeigen() {
        guard let pdf else { return }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Bescheid.pdf")
        try? pdf.write(to: url, options: .atomic)
        dokument = url
    }

    private func uebernehmen() {
        var posten: [(id: UUID, cent: Int?)] = []
        for (id, e) in eintraege where e.an { posten.append((id: id, cent: e.cent)) }
        let tag = datum ?? .heute
        werk.bescheidUebernehmen(posten, ziel: ziel, am: tag.datum)
        if ablegen, let pdf, let ablage = werk.ablage {
            let name = "\(tag.iso) – \(ziel == .beihilfe ? "Beihilfebescheid" : "Leistungsabrechnung")\(pflege ? " Pflege" : "").pdf"
            _ = try? ablage.ablegen(pdf, ordner: "Bescheide", name: name)
        }
        schliessen()
    }
}
