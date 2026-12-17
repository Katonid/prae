import SwiftUI

/// Jahresübersicht für die Steuer (Ansage des Nutzers, 1.0.13): Jahr und
/// Person wählen, Summen sehen, PDF teilen (dort auch Drucken — das PDF ist
/// A4 quer, `Druckwerk` druckt 1 : 1 auf A4 hoch) oder im Ordner „Steuer"
/// ablegen.
struct SteuerView: View {
    @Environment(Belegwerk.self) private var werk
    @Environment(\.dismiss) private var schliessen

    @State private var jahr: Int = Kalendertag.heute.jahr
    @State private var personID: UUID?
    @State private var datei: URL?

    var body: some View {
        let jahre = Steuerjahr.jahre(werk.rechnungen)
        let posten = Steuerjahr.posten(werk.rechnungen, jahr: jahr, personID: personID, person: { werk.person($0) })
        let summe = Steuerjahr.summe(posten)
        let pflege = Steuerjahr.summe(posten, versicherung: .pflege)
        NavigationStack {
            List {
                Section {
                    Picker("Jahr", selection: $jahr) {
                        ForEach(jahre.isEmpty ? [jahr] : jahre, id: \.self) { j in Text(String(j)).tag(j) }
                    }
                    Picker("Person", selection: $personID) {
                        Text("Alle").tag(UUID?.none)
                        ForEach(werk.personen) { p in Text(p.name).tag(Optional(p.id)) }
                    }
                } footer: {
                    Text("Gezählt wird, was im gewählten Jahr bezahlt wurde.")
                }

                if posten.isEmpty {
                    ContentUnavailableView("Nichts bezahlt", systemImage: "doc.text",
                                           description: Text("In \(String(jahr)) ist keine Rechnung als bezahlt eingetragen."))
                } else {
                    Section {
                        zahl("Aufwendungen", summe.betragCent, fett: false)
                        zahl("Erstattet von der Kasse", summe.kasseCent, fett: false)
                        zahl("Erstattet von der Beihilfe", summe.beihilfeCent, fett: false)
                        zahl("Eigenanteil", summe.eigenanteilCent, fett: true)
                        if pflege.anzahl > 0 {
                            zahl("davon Pflege – Eigenanteil", pflege.eigenanteilCent, fett: false)
                        }
                        KopierZeile(titel: "Eigenanteil zum Kopieren", wert: Geld.text(summe.eigenanteilCent, zeichen: false))
                    } header: {
                        Text("\(summe.anzahl) \(summe.anzahl == 1 ? "Rechnung" : "Rechnungen")")
                    } footer: {
                        if summe.geschaetzt > 0 {
                            Text("\(summe.geschaetzt) \(summe.geschaetzt == 1 ? "Rechnung ist" : "Rechnungen sind") noch nicht (ganz) erstattet – dort ist die Erstattung nach dem Satz geschätzt und im PDF mit * markiert.")
                        }
                    }

                    Section {
                        Button { pdfBauen(posten) } label: { Label("PDF erstellen", systemImage: "doc.richtext") }
                        if let datei {
                            ShareLink(item: datei) { Label("PDF teilen", systemImage: "square.and.arrow.up") }
                            Button { ablegen(datei) } label: { Label("Im Ordner „Steuer“ ablegen", systemImage: "folder") }
                        }
                    }

                    Section("Rechnungen") {
                        ForEach(posten, id: \.rechnungID) { p in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(p.aussteller).lineLimit(1)
                                    Text("\(p.bezahlt.text) · \(p.person)\(p.versicherung == .pflege ? " · Pflege" : "")")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                VStack(alignment: .trailing, spacing: 2) {
                                    Text(Geld.text(p.betragCent)).monospacedDigit()
                                    Text("selbst " + Geld.text(p.eigenanteilCent) + (p.geschaetzt ? "*" : ""))
                                        .font(.caption).monospacedDigit().foregroundStyle(.secondary)
                                }
                            }
                        }
                    }

                    Section {
                        Text("Keine Steuerberatung. Krankheits- und Pflegekosten zählen als außergewöhnliche Belastungen; die zumutbare Belastung zieht das Finanzamt ab. Maßgeblich ist die Anleitung zur Steuererklärung.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Steuer-Jahresübersicht")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Fertig") { schliessen() } }
            }
            .onAppear {
                personID = werk.aktivePersonID
                // Vorgabe: das Vorjahr, wenn es eines gibt — die Erklärung
                // macht man im Folgejahr.
                let vorjahr = Kalendertag.heute.jahr - 1
                if jahre.contains(vorjahr) { jahr = vorjahr } else if let j = jahre.first { jahr = j }
            }
            .onChange(of: jahr) { datei = nil }
            .onChange(of: personID) { datei = nil }
        }
    }

    private func zahl(_ titel: String, _ cent: Int, fett: Bool) -> some View {
        HStack {
            Text(titel)
            Spacer()
            Text(Geld.text(cent)).monospacedDigit()
        }
        .fontWeight(fett ? .bold : .regular)
    }

    private var dateiname: String {
        let wer = personID.flatMap { werk.person($0)?.name } ?? "Alle"
        return "Krankheitskosten \(jahr) – \(wer).pdf"
    }

    private func pdfBauen(_ posten: [Steuerposten]) {
        let wer = personID.flatMap { werk.person($0)?.name } ?? "alle Personen"
        let daten = Steuerbericht.pdf(jahr: jahr, posten: posten, titelZusatz: wer)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(dateiname)
        try? daten.write(to: url, options: .atomic)
        datei = url
    }

    private func ablegen(_ url: URL) {
        guard let ablage = werk.ablage, let d = try? Data(contentsOf: url) else { return }
        if (try? ablage.ablegen(d, ordner: "Steuer", name: url.lastPathComponent)) != nil {
            werk.meldung = Belegwerk.Meldung(text: "Im Ordner „Steuer“ abgelegt", symbol: "folder.fill")
        }
    }
}
