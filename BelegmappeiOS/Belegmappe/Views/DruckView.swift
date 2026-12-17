import SwiftUI

/// „Kopien drucken" aus der Übersicht (Ansage des Nutzers, 12/2026): Die
/// App sucht selbst, welche noch nicht eingereichten Rechnungen Ausdrucke
/// brauchen (`Rechnung.brauchtKopien`), setzt sie auf A4 und schickt sie an
/// den Drucker — an den gemerkten ohne Rückfrage. Danach gelten sie als
/// gedruckt und tauchen hier nicht mehr auf.
struct DruckView: View {
    @Environment(Belegwerk.self) private var werk
    @Environment(\.dismiss) private var schliessen

    @State private var abgewaehlt: Set<UUID> = []
    @State private var druckt = false
    @State private var fehlt: [String] = []

    var body: some View {
        let liste = werk.ausstehendeKopien
        let gewaehlt = liste.filter { !abgewaehlt.contains($0.id) }
        let blaetter = gewaehlt.reduce(0) { $0 + ($1.seiten * $1.exemplare(werk.person($1.personID))) }
        NavigationStack {
            List {
                if liste.isEmpty {
                    ContentUnavailableView {
                        Label("Nichts zu drucken", systemImage: "printer")
                    } description: {
                        Text("Keine offene Rechnung braucht noch Ausdrucke. Die Zahl lässt sich je Person (Einstellungen → Personen) und an jeder Rechnung einstellen.")
                    }
                } else {
                    Section {
                        ForEach(liste) { r in
                            zeile(r, an: !abgewaehlt.contains(r.id))
                        }
                    } header: {
                        Text("Noch nicht eingereicht, noch nicht gedruckt")
                    } footer: {
                        Text("Arztrechnungen je Seite auf ein Blatt; Rezepte und Kassenbons in Originalgröße nebeneinander, mit Schnittlinie.")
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
            .navigationTitle("Kopien drucken")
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

    /// Zwei Tippflächen je Zeile: links an- und abwählen, rechts die Zahl
    /// der Ausdrucke ändern. (Ein Menü IN einem Knopf bekäme in der Liste
    /// keinen eigenen Tipp.)
    private func zeile(_ r: Rechnung, an: Bool) -> some View {
        let p = werk.person(r.personID)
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
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            Menu {
                Picker("Ausdrucke", selection: Binding(get: { r.exemplare(p) },
                                                     set: { werk.kopienSetzen($0, fuer: r.id) })) {
                    ForEach(1...4, id: \.self) { n in Text(n == 1 ? "1 Ausdruck" : "\(n) Ausdrucke").tag(n) }
                }
                Button("Keinen Ausdruck mehr nötig", role: .destructive) { werk.kopienSetzen(0, fuer: r.id) }
            } label: {
                Text("\(r.exemplare(p))×")
                    .font(.subheadline.weight(.bold)).monospacedDigit()
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(Stil.petrol.opacity(0.12), in: Capsule())
                    .foregroundStyle(Stil.petrol)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Anzahl der Ausdrucke für \(r.titel)")
            .accessibilityValue("\(r.exemplare(p))")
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
            eintraege.append((r, daten, max(1, r.exemplare(werk.person(r.personID)))))
        }
        fehlt = fehlend
        guard !eintraege.isEmpty else { return }
        let ok = await werk.drucken(eintraege, name: eintraege.count == 1 ? eintraege[0].rechnung.titel : "Arztrechnungen – \(eintraege.count) Belege")
        if ok && fehlend.isEmpty { schliessen() }
    }
}
