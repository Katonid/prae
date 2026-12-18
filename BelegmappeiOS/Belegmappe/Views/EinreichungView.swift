import SwiftUI

/// Zahlen für den Antrag (Ansage des Nutzers, 1.0.9): Die Beihilfe fragt,
/// wie viele Belege eingereicht werden und wie hoch die Aufwendungen
/// insgesamt sind. Hier stehen beide Zahlen zum Kopieren, darunter die
/// Belege zum An- und Abwählen. „Als eingereicht markieren" setzt bei allen
/// gewählten das Datum von heute — danach stehen sie unter „Frühere
/// Einreichungen" mit Tag, Anzahl und Summe.
///
/// Kranken- und Pflegekosten werden getrennt eingereicht (1.0.10): Der
/// zweite Umschalter wählt die Versicherung, Zahlen und Liste gelten nur
/// für sie.
struct EinreichungView: View {
    @Environment(Belegwerk.self) private var werk
    @Environment(\.dismiss) private var schliessen
    @Environment(\.openURL) private var oeffneLink

    @State private var ziel: Einreichziel = .beihilfe
    @State private var versicherung: Versicherung = .kranken
    @State private var abgewaehlt: Set<UUID> = []
    @State private var fragen = false

    var body: some View {
        let offen = Einreichung.offen(sichtbar, ziel: ziel, versicherung: versicherung, person: { werk.person($0) })
        let gewaehlt = offen.filter { !abgewaehlt.contains($0.id) }
        let summe = Einreichung.summe(gewaehlt)
        let frueher = Einreichung.frueher(sichtbar, ziel: ziel, versicherung: versicherung)
        NavigationStack {
            List {
                Section {
                    Picker("Einreichen bei", selection: $ziel.animation(.spring)) {
                        ForEach(Einreichziel.allCases) { z in Text(titel(z)).tag(z) }
                    }
                    .pickerStyle(.segmented)
                    Picker("Versicherung", selection: $versicherung.animation(.spring)) {
                        ForEach(Versicherung.allCases) { v in
                            Label(v.titel, systemImage: v.symbol).tag(v)
                        }
                    }
                    .pickerStyle(.segmented)
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                if offen.isEmpty {
                    ContentUnavailableView {
                        Label("Nichts einzureichen", systemImage: "paperplane")
                    } description: {
                        Text("Keine offenen Belege der \(versicherung.titel) für die \(titel(ziel)).")
                    }
                } else {
                    karte(summe, gewaehlt: gewaehlt)
                    Section {
                        ForEach(offen) { r in zeile(r, an: !abgewaehlt.contains(r.id)) }
                    } header: {
                        Text("\(versicherung.kurz) · noch nicht bei der \(titel(ziel)) eingereicht")
                    } footer: {
                        Text("Abgewählte Belege zählen nicht mit und bleiben offen.")
                    }
                    ordnerHinweis(offen)
                    Section {
                        Button {
                            fragen = true
                        } label: {
                            Label("Als bei der \(titel(ziel)) eingereicht markieren", systemImage: "paperplane.fill")
                                .fontWeight(.semibold)
                        }
                        .disabled(gewaehlt.isEmpty)
                    } footer: {
                        Text("Setzt bei allen gewählten Belegen „eingereicht“ auf heute. Einzeln zurücknehmen lässt es sich in der Rechnung.")
                    }
                }
                if !frueher.isEmpty {
                    Section("Frühere Einreichungen") {
                        ForEach(0..<min(12, frueher.count), id: \.self) { i in
                            let f = frueher[i]
                            HStack {
                                Text(f.tag.text).monospacedDigit()
                                Spacer()
                                Text("\(f.summe.anzahl) \(f.summe.anzahl == 1 ? "Beleg" : "Belege") · \(Geld.text(f.summe.summeCent))")
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                            }
                            .font(.subheadline)
                        }
                    }
                }
            }
            .navigationTitle("Einreichen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Fertig") { schliessen() } }
            }
            .onChange(of: ziel) { abgewaehlt = [] }
            .onChange(of: versicherung) { abgewaehlt = [] }
            .confirmationDialog("\(summe.anzahl) \(summe.anzahl == 1 ? "Beleg" : "Belege") als eingereicht markieren?",
                                isPresented: $fragen, titleVisibility: .visible) {
                Button("Bei der \(titel(ziel)) eingereicht") {
                    werk.einreichen(gewaehlt.map(\.id), ziel: ziel)
                    abgewaehlt = []
                }
            } message: {
                Text("\(versicherung.titel). Datum: heute. Summe der Aufwendungen: \(Geld.text(summe.summeCent)).")
            }
        }
    }

    /// „Beihilfe", „Krankenkasse" oder „Pflegekasse".
    /// Wo die PDFs für die Beihilfe- oder Kassen-App liegen — je Person ein
    /// Ordner, mit Knopf direkt in die Dateien-App.
    @ViewBuilder
    private func ordnerHinweis(_ offen: [Rechnung]) -> some View {
        if werk.einstellungen.einreichOrdner, werk.ablage != nil {
            let ids = Array(Set(offen.map(\.personID)))
            let ordner = ids.map { werk.einreichUnterordner(ziel, versicherung, person: werk.person($0)) }.sorted()
            Section {
                ForEach(ordner, id: \.self) { name in
                    Button {
                        if let link = werk.ablage?.einreichLink(name) { oeffneLink(link) }
                    } label: {
                        Label(name, systemImage: "folder.fill")
                    }
                }
            } header: {
                Text("PDFs zum Hochladen")
            } footer: {
                Text("In der App der \(titel(ziel)): „PDF hochladen\u{201C} → Dateien → iCloud Drive → Arztrechnungen → Zum Einreichen → dieser Ordner. Dort liegen alle offenen Belege der Person, auch abgewählte. Nach „Als eingereicht markieren\u{201C} verschwinden sie von selbst.")
            }
        }
    }

    private func titel(_ z: Einreichziel) -> String {
        z == .kasse ? versicherung.kasse : z.titel
    }

    /// Die Rechnungen der gewählten Person (oder aller).
    private var sichtbar: [Rechnung] {
        werk.rechnungen.filter { werk.aktivePersonID == nil || $0.personID == werk.aktivePersonID }
    }

    /// Die beiden Zahlen für den Antrag — groß und zum Kopieren.
    private func karte(_ summe: Einreichsumme, gewaehlt: [Rechnung]) -> some View {
        Section {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(summe.anzahl)")
                        .font(.system(size: 40, weight: .bold, design: .rounded)).monospacedDigit()
                        .contentTransition(.numericText())
                    Text(summe.anzahl == 1 ? "Beleg" : "Belege").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(Geld.text(summe.summeCent))
                        .font(.system(size: 30, weight: .bold, design: .rounded)).monospacedDigit()
                        .contentTransition(.numericText())
                    Text("Aufwendungen insgesamt").font(.caption).foregroundStyle(.secondary)
                }
            }
            .foregroundStyle(Stil.petrol)
            .padding(.vertical, 6)
            KopierZeile(titel: "Anzahl der Belege", wert: "\(summe.anzahl)")
            KopierZeile(titel: "Gesamtbetrag der Aufwendungen", wert: Geld.text(summe.summeCent, zeichen: false))
            if summe.ohneBetrag > 0 {
                Label(summe.ohneBetrag == 1
                      ? "Ein Beleg hat keinen Betrag – er zählt mit, fehlt aber in der Summe."
                      : "\(summe.ohneBetrag) Belege haben keinen Betrag – sie zählen mit, fehlen aber in der Summe.",
                      systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote)
                    .foregroundStyle(Stil.koralle)
            }
            let personen = jePerson(gewaehlt)
            ForEach(0..<personen.count, id: \.self) { i in
                let z = personen[i]
                HStack {
                    Text(z.name)
                    Spacer()
                    Text("\(z.summe.anzahl) · \(Geld.text(z.summe.summeCent))")
                        .monospacedDigit().foregroundStyle(.secondary)
                }
                .font(.subheadline)
            }
        } header: {
            Text("Für den Antrag")
        } footer: {
            Text("Summe der vollen Rechnungsbeträge — so fragt der Beihilfeantrag nach den Aufwendungen.")
        }
    }

    /// Aufteilung nach Person — nur, wenn mehrere dabei sind.
    private func jePerson(_ liste: [Rechnung]) -> [(name: String, summe: Einreichsumme)] {
        var gruppen: [String: [Rechnung]] = [:]
        for r in liste {
            let name = werk.person(r.personID)?.vorname ?? "Ohne Person"
            gruppen[name, default: []].append(r)
        }
        guard gruppen.count > 1 else { return [] }
        var ergebnis: [(name: String, summe: Einreichsumme)] = []
        for (name, rechnungen) in gruppen { ergebnis.append((name: name, summe: Einreichung.summe(rechnungen))) }
        return ergebnis.sorted { $0.name < $1.name }
    }

    private func zeile(_ r: Rechnung, an: Bool) -> some View {
        let p = werk.person(r.personID)
        return Button {
            withAnimation(.spring) {
                if an { abgewaehlt.insert(r.id) } else { abgewaehlt.remove(r.id) }
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: an ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(an ? Stil.petrol : Color.secondary)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        if r.istApotheke { Image(systemName: "pills.fill").foregroundStyle(Stil.minze) }
                        Text(r.titel).font(.body.weight(.semibold)).foregroundStyle(.primary).lineLimit(1)
                    }
                    Text(([p?.vorname, r.rechnungsdatum?.text] as [String?]).compactMap { $0 }.joined(separator: " · "))
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Text(r.betragCent.map { Geld.text($0) } ?? "ohne Betrag")
                    .font(.subheadline.weight(.semibold)).monospacedDigit()
                    .foregroundStyle(r.betragCent == nil ? Stil.koralle : .primary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
    }
}
