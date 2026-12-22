import SwiftUI

/// „Frag die Ablage": Suche mit einer Frage in Alltagssprache.
/// Wunsch des Nutzers (12/2026): „Finde alle Dokumente, in denen es um
/// Simons Krankenversicherung geht" oder „alle Nachrichten vom
/// Naturfreundeverein Witten".
struct KISucheView: View {
    @State var frage: String
    @Environment(Ablage.self) private var ablage
    @Environment(\.dismiss) private var dismiss

    private enum Stand: Equatable {
        case bereit, verstehen, suchen, pruefen, fertig
    }

    @State private var stand: Stand = .bereit
    @State private var plan: Fragesuche.Plan?
    @State private var mitKI = false
    @State private var genau: [Fund] = []
    @State private var teilweise: [Fund] = []
    @State private var geprueft = false
    @FocusState private var tippt: Bool

    struct Fund: Identifiable {
        var dokument: Ablagedokument
        var begriff: String?
        var bestaetigt = false
        var id: URL { dokument.url }
    }

    private let beispiele = [
        "Alle Dokumente zu Simons Krankenversicherung",
        "Nachrichten vom Naturfreundeverein Witten",
        "Rechnungen vom Zahnarzt",
        "Alles zur Kfz-Versicherung",
    ]

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "sparkle.magnifyingglass")
                            .font(.title3)
                            .foregroundStyle(Farbe.bernstein)
                            .padding(.top, 2)
                        TextField("Was suchst du?", text: $frage, axis: .vertical)
                            .lineLimit(1...4)
                            .focused($tippt)
                            .submitLabel(.search)
                            .onSubmit { Task { await suchen() } }
                    }
                    Button {
                        Task { await suchen() }
                    } label: {
                        Label(stand == .bereit || stand == .fertig ? "Suchen" : statusText, systemImage: "magnifyingglass")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent)
                    .disabled(frage.trimmingCharacters(in: .whitespaces).count < 3 || laeuft)
                } footer: {
                    Text(KISuche.verfuegbar
                         ? "Apple Intelligence versteht die Frage und kennt Synonyme (Krankenversicherung → Krankenkasse, AOK, TK …). Alles bleibt auf dem Gerät."
                         : "Apple Intelligence ist auf diesem Gerät nicht verfügbar oder ausgeschaltet – gesucht wird mit den Wörtern der Frage.")
                }

                if stand == .bereit {
                    Section("Zum Beispiel") {
                        ForEach(beispiele, id: \.self) { b in
                            Button(b) {
                                frage = b
                                Task { await suchen() }
                            }
                        }
                    }
                }

                if let plan, !plan.gruppen.isEmpty {
                    Section {
                        ForEach(Array(plan.gruppen.enumerated()), id: \.offset) { _, g in
                            Text(g.joined(separator: " · "))
                                .font(.callout)
                        }
                    } header: {
                        Text(mitKI ? "So hat die KI die Frage verstanden" : "Gesucht nach")
                    } footer: {
                        Text("Jede Zeile ist ein Merkmal; eins der Wörter muss vorkommen.")
                    }
                }

                if laeuft {
                    Section {
                        HStack(spacing: 12) {
                            ProgressView()
                            Text(statusText).foregroundStyle(.secondary)
                        }
                    }
                }

                if stand == .fertig {
                    if genau.isEmpty && teilweise.isEmpty {
                        ContentUnavailableView("Nichts gefunden", systemImage: "doc.text.magnifyingglass",
                                               description: Text("Versuch es mit anderen Worten – etwa dem Namen des Absenders."))
                    }
                    if !genau.isEmpty {
                        Section(geprueft ? "Passt (von der KI geprüft)" : "Passt") { zeilen(genau) }
                    }
                    if !teilweise.isEmpty {
                        Section("Passt teilweise") { zeilen(teilweise) }
                    }
                    if ablage.texte.count < ablage.dokumente.count {
                        Section {
                            Label("\(ablage.dokumente.count - ablage.texte.count) Dokumente sind noch nicht gelesen (iCloud lädt noch) und wurden nicht durchsucht.",
                                  systemImage: "icloud.and.arrow.down")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("Frag die Ablage")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: Ablagedokument.self) { DokumentView(dokument: $0).environment(ablage) }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fertig") { dismiss() }
                }
            }
            .task {
                if frage.trimmingCharacters(in: .whitespaces).count >= 3 {
                    await suchen()
                } else {
                    tippt = true
                }
            }
        }
    }

    private var laeuft: Bool { stand == .verstehen || stand == .suchen || stand == .pruefen }

    private var statusText: String {
        switch stand {
        case .verstehen: "Frage wird verstanden …"
        case .suchen: "Durchsucht \(ablage.dokumente.count) Dokumente …"
        case .pruefen: "KI prüft die Treffer …"
        default: "Suchen"
        }
    }

    @ViewBuilder
    private func zeilen(_ funde: [Fund]) -> some View {
        ForEach(funde) { f in
            NavigationLink(value: f.dokument) {
                DokumentZeile(dokument: f.dokument,
                              fundstelle: f.begriff.flatMap { ablage.fundstelle(f.dokument, suche: $0) },
                              ordner: f.dokument.ordner.isEmpty ? nil : Ordnerpfad.anzeige(f.dokument.ordner))
            }
        }
    }

    private func suchen() async {
        let f = frage.trimmingCharacters(in: .whitespacesAndNewlines)
        guard f.count >= 3, !laeuft else { return }
        tippt = false
        genau = []
        teilweise = []
        geprueft = false
        withAnimation { stand = .verstehen }

        let kiPlan = await KISuche.plan(f)
        mitKI = kiPlan != nil
        let p = kiPlan ?? Fragesuche.planOhneKI(f)
        withAnimation { plan = p; stand = .suchen }

        let dokumente = ablage.dokumente.filter { ablage.texte[$0.url] != nil }
        let eingaben = dokumente.map { (name: $0.name, text: ablage.texte[$0.url] ?? "") }
        let treffer = await Task.detached(priority: .userInitiated) { Fragesuche.bewerten(p, dokumente: eingaben) }.value
        let alle = p.gruppen.count
        var g = treffer.filter { $0.gruppen == alle }.map { Fund(dokument: dokumente[$0.index], begriff: $0.begriffe.last) }
        var t = treffer.filter { $0.gruppen < alle && alle > 1 }.prefix(25)
            .map { Fund(dokument: dokumente[$0.index], begriff: $0.begriffe.last) }

        // Die KI liest kurze Ausschnitte der besten Treffer und sortiert aus.
        if mitKI, !(g.isEmpty && t.isEmpty) {
            withAnimation { stand = .pruefen }
            let kandidaten = Array((g + t).prefix(12))
            let auszuege = kandidaten.map { k -> String in
                let stelle = k.begriff.flatMap { ablage.fundstelle(k.dokument, suche: $0) } ?? ""
                let anfang = String((ablage.texte[k.dokument.url] ?? "").prefix(160))
                return "„\(k.dokument.name)“ – \(anfang) … \(stelle)".replacingOccurrences(of: "\n", with: " ")
            }
            if let ja = await KISuche.pruefen(frage: f, auszuege: auszuege), !ja.isEmpty {
                geprueft = true
                let passend = Set(ja.map { kandidaten[$0 - 1].id })
                // Bestätigte nach vorn; genaue Treffer, die die KI ablehnt,
                // bleiben (lieber einer zu viel als einer zu wenig) — als
                // „teilweise".
                let bestaetigt = (g + t).filter { passend.contains($0.id) }
                let rest = (g + t).filter { !passend.contains($0.id) }
                g = bestaetigt.map { var x = $0; x.bestaetigt = true; return x }
                t = rest
            }
        }
        withAnimation {
            genau = g
            teilweise = Array(t)
            stand = .fertig
        }
    }
}
