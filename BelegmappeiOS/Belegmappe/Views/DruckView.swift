import SwiftUI

/// Sammeldruck aus der Übersicht (Ansage des Nutzers, 12/2026): Oben steht,
/// wie viele Ausfertigungen je Beleg gebraucht werden. An jedem Beleg steht,
/// was auf Papier schon da ist (Original, Duplikat) und was die App schon
/// gedruckt hat; gedruckt wird nur die DIFFERENZ. Beispiel: 2 benötigt,
/// Original + Duplikat da → nichts; 3 benötigt → einer.
struct DruckView: View {
    @Environment(Belegwerk.self) private var werk
    @Environment(\.dismiss) private var schliessen

    @State private var abgewaehlt: Set<UUID> = []
    @State private var druckt = false
    @State private var fehlt: [String] = []

    var body: some View {
        @Bindable var e = werk.einstellungen
        let benoetigt = e.ausfertigungen
        let liste = werk.ausstehend(bei: benoetigt)
        let genug = werk.zumEinreichen.count - liste.count
        let gewaehlt = liste.filter { !abgewaehlt.contains($0.id) }
        let blaetter = gewaehlt.reduce(0) { $0 + ($1.seiten * $1.fehlend(bei: benoetigt)) }
        NavigationStack {
            List {
                Section {
                    Stepper(value: $e.ausfertigungen.animation(.spring), in: 1...9) {
                        HStack {
                            Text("Benötigt je Beleg")
                            Spacer()
                            Text("\(benoetigt)")
                                .font(.title3.weight(.bold)).monospacedDigit()
                                .contentTransition(.numericText())
                                .foregroundStyle(Stil.petrol)
                        }
                    }
                } footer: {
                    Text("So viele Ausfertigungen braucht jeder Beleg insgesamt. Gedruckt wird nur, was über das vorhandene Papier hinaus fehlt.")
                }
                if liste.isEmpty {
                    ContentUnavailableView {
                        Label("Nichts zu drucken", systemImage: "printer")
                    } description: {
                        Text(werk.zumEinreichen.isEmpty
                             ? "Alles ist eingereicht."
                             : "Jeder offene Beleg hat schon \(benoetigt) \(benoetigt == 1 ? "Ausfertigung" : "Ausfertigungen") auf Papier.")
                    }
                } else {
                    Section {
                        ForEach(liste) { r in
                            zeile(r, an: !abgewaehlt.contains(r.id), benoetigt: benoetigt)
                        }
                    } header: {
                        Text("Noch nicht eingereicht · es fehlt Papier")
                    } footer: {
                        Text(listenFuss(genug))
                    }
                    Section {
                        HStack {
                            Label(werk.einstellungen.druckerName ?? "Druckdialog", systemImage: "printer.fill")
                            Spacer()
                            Text("etwa \(blaetter) \(blaetter == 1 ? "Seite" : "Seiten")")
                                .foregroundStyle(.secondary)
                        }
                    } footer: {
                        if werk.einstellungen.druckerName == nil {
                            Text("Einen Drucker in den Einstellungen merken, dann geht der Auftrag ohne Rückfrage hinaus.")
                        }
                    }
                    if !fehlt.isEmpty {
                        Section {
                            Label("Noch nicht aus iCloud geladen: " + fehlt.joined(separator: ", "), systemImage: "icloud.and.arrow.down")
                                .font(.footnote)
                                .foregroundStyle(Stil.koralle)
                        }
                    }
                }
            }
            .navigationTitle("Ausfertigungen drucken")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Schließen") { schliessen() } }
                ToolbarItem(placement: .confirmationAction) {
                    if druckt {
                        ProgressView()
                    } else {
                        Button("Drucken") { Task { await drucken(gewaehlt) } }
                            .fontWeight(.bold)
                            .disabled(gewaehlt.isEmpty)
                    }
                }
            }
        }
    }

    private func listenFuss(_ genug: Int) -> String {
        let basis = "Arztrechnungen je Seite auf ein Blatt; Rezepte und Kassenbons in Originalgröße nebeneinander, mit Schnittlinie."
        guard genug > 0 else { return basis }
        return (genug == 1 ? "Ein weiterer offener Beleg hat" : "\(genug) weitere offene Belege haben") + " schon genug Papier. " + basis
    }

    /// Zwei Tippflächen je Zeile: links an- und abwählen, rechts angeben,
    /// was auf Papier da ist. (Ein Menü IN einem Knopf bekäme in der Liste
    /// keinen eigenen Tipp.)
    private func zeile(_ r: Rechnung, an: Bool, benoetigt: Int) -> some View {
        let p = werk.person(r.personID)
        let fehlt = r.fehlend(bei: benoetigt)
        return HStack(spacing: 12) {
            Button {
                if an { abgewaehlt.insert(r.id) } else { abgewaehlt.remove(r.id) }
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
                        Text(([p?.vorname, r.rechnungsdatum?.text, r.betragCent.map { Geld.text($0) }] as [String?])
                            .compactMap { $0 }.joined(separator: " · "))
                            .font(.caption).foregroundStyle(.secondary)
                        Text("vorhanden: " + r.vorhandenText)
                            .font(.caption2).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            Menu {
                Picker("Auf Papier vorhanden", selection: Binding(get: { r.papierExemplare },
                                                                set: { werk.papierSetzen($0, fuer: r.id) })) {
                    ForEach(0...3, id: \.self) { n in Text(Rechnung.papierText(n)).tag(n) }
                }
                if r.gedruckt > 0 {
                    Button("Gedruckte zurücksetzen (\(r.gedruckt)×)", role: .destructive) { werk.gedrucktZuruecksetzen(r.id) }
                }
            } label: {
                Text("\(fehlt)×")
                    .font(.subheadline.weight(.bold)).monospacedDigit()
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(Stil.petrol.opacity(0.12), in: Capsule())
                    .foregroundStyle(Stil.petrol)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Fehlende Ausfertigungen für \(r.titel)")
            .accessibilityValue("\(fehlt)")
        }
    }

    private func drucken(_ liste: [Rechnung]) async {
        guard let ablage = werk.ablage else { return }
        druckt = true
        defer { druckt = false }
        var eintraege: [(rechnung: Rechnung, pdf: Data, exemplare: Int)] = []
        var fehlend: [String] = []
        for r in liste {
            guard let url = await ablage.scanBereitstellen(r.id), let daten = try? Data(contentsOf: url) else {
                fehlend.append(r.titel)
                continue
            }
            let fehlt = r.fehlend(bei: werk.einstellungen.ausfertigungen)
            if fehlt > 0 { eintraege.append((r, daten, fehlt)) }
        }
        fehlt = fehlend
        guard !eintraege.isEmpty else { return }
        let ok = await werk.drucken(eintraege, name: eintraege.count == 1 ? eintraege[0].rechnung.titel : "Arztrechnungen – \(eintraege.count) Belege")
        if ok && fehlend.isEmpty { schliessen() }
    }
}
