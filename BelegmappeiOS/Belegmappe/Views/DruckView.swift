import SwiftUI

/// Sammeldruck aus der Übersicht (Ansage des Nutzers, 12/2026): Oben steht,
/// wie viele Ausfertigungen je Beleg gebraucht werden. An jedem Beleg steht,
/// was auf Papier schon da ist (Original, Duplikat) und was die App schon
/// gedruckt hat; gedruckt wird nur die DIFFERENZ. Beispiel: 2 benötigt,
/// Original + Duplikat da → nichts; 3 benötigt → einer.
///
/// Sicherheitsnetz (1.0.9): iOS meldet nur „abgeschickt", nicht „Papier
/// herausgekommen". Nach dem Senden fragt die Ansicht deshalb nach; „Nein"
/// nimmt den Auftrag zurück, und die Belege stehen wieder in der Liste.
/// Unten lassen sich die letzten Aufträge auch später noch zurücknehmen.
struct DruckView: View {
    @Environment(Belegwerk.self) private var werk
    @Environment(\.dismiss) private var schliessen

    @State private var abgewaehlt: Set<UUID> = []
    @State private var druckt = false
    @State private var fehlt: [String] = []
    /// Der eben geschickte Auftrag — solange er hier steht, fragt die Karte nach.
    @State private var gesendet: Druckauftrag?
    @State private var zuruecknehmen: Druckauftrag?

    var body: some View {
        @Bindable var e = werk.einstellungen
        let benoetigt = e.ausfertigungen
        let eigene = werk.personen.filter { $0.ausfertigungen != nil }
        let liste = werk.ausstehendeAusdrucke
        let genug = werk.zumEinreichen.count - liste.count
        let gewaehlt = liste.filter { !abgewaehlt.contains($0.id) }
        let blaetter = gewaehlt.reduce(0) { $0 + ($1.seiten * werk.fehlend($1)) }
        NavigationStack {
            List {
                if let a = gesendet { rueckfrage(a) }
                Section {
                    Stepper(value: $e.ausfertigungen.animation(.spring), in: 1...9) {
                        HStack {
                            Text(eigene.isEmpty ? "Benötigt je Beleg" : "Standard je Beleg")
                            Spacer()
                            Text("\(benoetigt)")
                                .font(.title3.weight(.bold)).monospacedDigit()
                                .contentTransition(.numericText())
                                .foregroundStyle(Stil.petrol)
                        }
                    }
                    Toggle(isOn: $e.beidseitig) {
                        Label("Beidseitig drucken", systemImage: "doc.on.doc")
                    }
                    .tint(Stil.petrol)
                    Toggle(isOn: $e.farbig) {
                        Label("Farbig drucken", systemImage: "paintpalette")
                    }
                    .tint(Stil.petrol)
                    Toggle(isOn: $e.kleineSammeln) {
                        Label("Rezepte und Bons zusammen auf ein Blatt", systemImage: "rectangle.split.2x1")
                    }
                    .tint(Stil.petrol)
                } footer: {
                    Text(standardFuss(eigene)
                         + (e.beidseitig ? " Beidseitig: eine zweiseitige Rechnung kommt auf ein Blatt, jeder Beleg beginnt auf einem neuen Blatt." : "")
                         + (e.farbig ? "" : " Schwarz-weiß: Der Drucker nimmt nur Schwarz.")
                         + (e.kleineSammeln ? " Rezepte und Bons teilen sich ein Blatt." : " Jedes Rezept kommt auf ein eigenes Blatt."))
                }
                if liste.isEmpty {
                    ContentUnavailableView {
                        Label("Nichts zu drucken", systemImage: "printer")
                    } description: {
                        Text(werk.zumEinreichen.isEmpty
                             ? "Alles ist eingereicht."
                             : (eigene.isEmpty
                                ? "Jeder offene Beleg hat schon \(benoetigt) \(benoetigt == 1 ? "Ausfertigung" : "Ausfertigungen") auf Papier."
                                : "Jeder offene Beleg hat schon so viele Ausfertigungen auf Papier, wie seine Person braucht."))
                    }
                } else {
                    Section {
                        ForEach(liste) { r in
                            zeile(r, an: !abgewaehlt.contains(r.id))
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
                letzteAuftraege
            }
            .confirmationDialog("Druckauftrag zurücknehmen?", isPresented: Binding(get: { zuruecknehmen != nil },
                                                                              set: { if !$0 { zuruecknehmen = nil } }),
                                titleVisibility: .visible, presenting: zuruecknehmen) { a in
                Button("Zurücknehmen", role: .destructive) {
                    werk.auftragZuruecknehmen(a.id)
                    if gesendet?.id == a.id { withAnimation(.spring) { gesendet = nil } }
                }
            } message: { a in
                Text("Die \(a.exemplare) \(a.exemplare == 1 ? "Ausfertigung zählt" : "Ausfertigungen zählen") dann nicht mehr als gedruckt; die Belege stehen wieder in der Liste und lassen sich neu drucken.")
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

    /// Die Nachfrage nach dem Senden.
    private func rueckfrage(_ a: Druckauftrag) -> some View {
        Section {
            VStack(alignment: .leading, spacing: 12) {
                Label("Ist alles aus dem Drucker gekommen?", systemImage: "printer.dotmatrix.fill")
                    .font(.headline)
                    .foregroundStyle(Stil.petrol)
                Text("\(a.exemplare) \(a.exemplare == 1 ? "Ausfertigung" : "Ausfertigungen") von \(a.posten.count) \(a.posten.count == 1 ? "Beleg" : "Belegen") wurden geschickt. Bitte am Drucker nachzählen.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                HStack(spacing: 10) {
                    Button {
                        withAnimation(.spring) { gesendet = nil }
                        if fehlt.isEmpty && werk.ausstehendeAusdrucke.isEmpty { schliessen() }
                    } label: {
                        Label("Ja, alles da", systemImage: "checkmark")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Stil.petrol)
                    Button {
                        zuruecknehmen = a
                    } label: {
                        Label("Nein", systemImage: "arrow.uturn.backward")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .tint(Stil.koralle)
                }
            }
            .padding(.vertical, 4)
        } footer: {
            Text("„Nein“ nimmt den ganzen Auftrag zurück. Kam nur ein Teil heraus, beim Beleg über das Menü rechts „auf Papier vorhanden“ anpassen.")
        }
    }

    /// Die letzten Aufträge, auch später noch zurücknehmbar.
    @ViewBuilder private var letzteAuftraege: some View {
        let auftraege = Array(werk.einstellungen.druckauftraege.prefix(8))
        if !auftraege.isEmpty {
            Section {
                ForEach(auftraege) { a in
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(a.datum.formatted(.dateTime.day().month(.abbreviated).hour().minute()))
                                .font(.subheadline.weight(.semibold))
                                .strikethrough(a.zurueckgenommen)
                            Text(auftragText(a))
                                .font(.caption).foregroundStyle(.secondary).lineLimit(2)
                        }
                        Spacer(minLength: 0)
                        if a.zurueckgenommen {
                            Text("zurückgenommen").font(.caption).foregroundStyle(.secondary)
                        } else {
                            Button("Zurücknehmen") { zuruecknehmen = a }
                                .font(.caption.weight(.semibold))
                                .buttonStyle(.bordered)
                                .tint(Stil.koralle)
                        }
                    }
                }
            } header: {
                Text("Letzte Druckaufträge")
            } footer: {
                Text("Kam ein Auftrag nicht aus dem Drucker (Papierstau, Toner leer), hier zurücknehmen — dann fehlen die Ausfertigungen wieder und lassen sich neu drucken.")
            }
        }
    }

    private func auftragText(_ a: Druckauftrag) -> String {
        var teile: [String] = []
        for p in a.posten { teile.append(p.exemplare > 1 ? "\(p.titel) (\(p.exemplare)×)" : p.titel) }
        return teile.joined(separator: ", ")
    }

    /// Erklärt die Zahl oben — und, wer eine eigene Vorgabe hat.
    private func standardFuss(_ eigene: [Person]) -> String {
        let basis = "So viele Ausfertigungen braucht jeder Beleg insgesamt. Gedruckt wird nur, was über das vorhandene Papier hinaus fehlt."
        guard !eigene.isEmpty else {
            return basis + " Braucht eine Person eine andere Zahl, stellst du sie bei der Person ein (Einstellungen → Personen)."
        }
        let namen = eigene.map { "\($0.vorname) \($0.ausfertigungen ?? 0)" }.joined(separator: ", ")
        return "Gilt für Personen ohne eigene Vorgabe. Eigene Vorgabe: \(namen). Gedruckt wird nur, was über das vorhandene Papier hinaus fehlt."
    }

    private func listenFuss(_ genug: Int) -> String {
        let basis = werk.einstellungen.kleineSammeln
            ? "Arztrechnungen je Seite auf ein Blatt; Rezepte und Kassenbons in Originalgröße nebeneinander, mit Schnittlinie."
            : "Jeder Beleg auf eigenen Blättern; Rezepte und Kassenbons in Originalgröße, mit Schnittlinie."
        guard genug > 0 else { return basis }
        return (genug == 1 ? "Ein weiterer offener Beleg hat" : "\(genug) weitere offene Belege haben") + " schon genug Papier. " + basis
    }

    /// Zwei Tippflächen je Zeile: links an- und abwählen, rechts angeben,
    /// was auf Papier da ist. (Ein Menü IN einem Knopf bekäme in der Liste
    /// keinen eigenen Tipp.)
    private func zeile(_ r: Rechnung, an: Bool) -> some View {
        let p = werk.person(r.personID)
        let benoetigt = werk.benoetigt(r)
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
                        Text("benötigt \(benoetigt) · vorhanden: " + r.vorhandenText)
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
            let fehlt = werk.fehlend(r)
            if fehlt > 0 { eintraege.append((r, daten, fehlt)) }
        }
        fehlt = fehlend
        guard !eintraege.isEmpty else { return }
        let name = eintraege.count == 1 ? eintraege[0].rechnung.titel : "Arztrechnungen – \(eintraege.count) Belege"
        if let a = await werk.drucken(eintraege, name: name) {
            withAnimation(.spring) { gesendet = a }
        }
    }
}
