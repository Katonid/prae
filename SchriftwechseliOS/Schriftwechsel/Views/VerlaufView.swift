import SwiftUI

/// Der durchgehende Schriftwechsel mit einer oder mehreren Personen.
struct VerlaufView: View {
    var personen: [Person]
    var zentrale: Zentrale
    @State private var modell: Verlaufsmodell
    @State private var offen: Set<Int64> = []
    @State private var hervor: String?
    @AppStorage("kompakt") private var kompakt = false

    init(personen: [Person], zentrale: Zentrale) {
        self.personen = personen; self.zentrale = zentrale
        _modell = State(initialValue: Verlaufsmodell(zentrale))
    }

    private var adressen: [String] { personen.flatMap(\.adressen) }
    private var titel: String { personen.count == 1 ? personen[0].anzeige : "\(personen.count) Personen" }

    var body: some View {
        ScrollViewReader { leser in
            ScrollView {
                LazyVStack(spacing: kompakt ? 4 : 10) {
                    ForEach(modell.sichtbar) { tag in
                        Text(tag.id.formatted(.dateTime.weekday(.wide).day().month(.wide).year()))
                            .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                            .padding(.top, 12).accessibilityAddTraits(.isHeader)
                        ForEach(tag.mails) { e in
                            MailKarte(eintrag: e, marken: modell.suchwoerter, kompakt: kompakt && !offen.contains(e.id), hervor: hervor == e.mail.kennung,
                                      offen: .init(get: { offen.contains(e.id) }, set: { if $0 { offen.insert(e.id) } else { offen.remove(e.id) } }))
                                .id(e.mail.kennung)
                        }
                    }
                }
                .padding(.horizontal).padding(.bottom, 16)
                .frame(maxWidth: 860).frame(maxWidth: .infinity)
            }
            // Beim Umsortieren und beim Personenwechsel neu beginnen — dort,
            // wo die neuesten Mails stehen.
            .id("\(modell.neuesteZuerst)\(adressen)")
            .defaultScrollAnchor(modell.neuesteZuerst ? .top : .bottom)
            .onChange(of: modell.geladen ? zentrale.sprung : nil, initial: true) { springen(leser) }
        }
        .overlay {
            if !modell.geladen { ProgressView() }
            else if modell.sichtbar.isEmpty {
                ContentUnavailableView(modell.suche.isEmpty && !modell.gefiltert ? "Keine Mails" : "Keine passenden Mails", systemImage: "magnifyingglass")
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) { hinweiszeile }
        .searchable(text: $modell.suche, prompt: "In diesem Verlauf suchen")
        .navigationTitle(titel)
        #if os(macOS)
        .navigationSubtitle(untertitel)
        #else
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar { werkzeuge }
        .task(id: [adressen.sorted().joined(separator: ","), "\(zentrale.fassung)"]) { await modell.zeigen(adressen) }
        .onChange(of: adressen) { offen = []; hervor = nil }
    }

    private var untertitel: String {
        let n = modell.alle.count
        return modell.treffer == n ? "\(n.formatted()) Mails" : "\(modell.treffer.formatted()) von \(n.formatted()) Mails"
    }

    private func springen(_ leser: ScrollViewProxy) {
        guard modell.geladen, let k = zentrale.sprung, let e = modell.alle.first(where: { $0.mail.kennung == k }) else { return }
        zentrale.sprung = nil
        modell.suche = ""; modell.richtung = .alle; modell.konto = nil; modell.nurAnhang = false
        hervor = k; offen.insert(e.id)
        Task {
            // Zweimal: Beim ersten Mal kennt die Liste die Höhen auf dem
            // Weg dorthin nur geschätzt.
            for pause in [150, 350] {
                try? await Task.sleep(for: .milliseconds(pause))
                leser.scrollTo(k, anchor: .top)
            }
        }
    }

    /// Nur sichtbar, wenn es etwas zu sagen gibt.
    @ViewBuilder private var hinweiszeile: some View {
        let zeigeZahl = modell.treffer != modell.alle.count
        let zurueck = personen.count == 1 && zentrale.ausSuche == personen[0].id
        if zurueck || modell.ausstehend > 0 || modell.fehler != nil || zeigeZahl {
            HStack(spacing: 8) {
                if zurueck { Button("Zur Suche", systemImage: "chevron.left") { zentrale.sucheOeffnen() } }
                if let f = modell.fehler {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.red)
                    Text("Texte fehlen noch. \(f)").lineLimit(2)
                    Button("Erneut") { modell.erneutVersuchen() }
                } else if modell.ausstehend > 0 {
                    ProgressView().controlSize(.mini)
                    Text("Noch \(modell.ausstehend.formatted()) Texte werden geladen")
                }
                Spacer(minLength: 0)
                if zeigeZahl { Text("\(modell.treffer.formatted()) von \(modell.alle.count.formatted()) Mails") }
                if modell.gefiltert { Button("Filter aus") { modell.richtung = .alle; modell.konto = nil; modell.nurAnhang = false } }
            }
            .font(.caption).buttonStyle(.borderless).padding(.horizontal).padding(.vertical, 6).background(.bar)
        }
    }

    @ToolbarContentBuilder private var werkzeuge: some ToolbarContent {
        ToolbarItem {
            Menu {
                Picker("Reihenfolge", selection: $modell.neuesteZuerst) { Text("Älteste oben").tag(false); Text("Neueste oben").tag(true) }
                Picker("Darstellung", selection: $kompakt) { Text("Mit Text").tag(false); Text("Nur Betreffzeilen").tag(true) }
                Picker("Richtung", selection: $modell.richtung) {
                    Text("Beide Richtungen").tag(Verlaufsmodell.Richtung.alle)
                    Text("Nur erhaltene").tag(Verlaufsmodell.Richtung.erhalten)
                    Text("Nur von mir").tag(Verlaufsmodell.Richtung.gesendet)
                }
                if zentrale.konten.count > 1 {
                    Picker("Konto", selection: $modell.konto) {
                        Text("Alle Konten").tag(String?.none)
                        ForEach(zentrale.konten) { Text($0.titel).tag(String?.some($0.id)) }
                    }
                }
                Section {
                    Toggle("Nur mit Anhang", isOn: $modell.nurAnhang)
                    Toggle("Auch in Zitaten suchen", isOn: $modell.inZitaten)
                }
            } label: { Label("Ansicht", systemImage: modell.gefiltert ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle") }
                .pickerStyle(.inline)
        }
        ToolbarItem {
            Button { zentrale.neueMail(an: personen, konto: modell.alle.last?.mail.konto) } label: { Label("Mail schreiben", systemImage: "square.and.pencil") }
                .disabled(zentrale.absender.isEmpty).help("Neue Mail an \(titel)")
        }
    }
}
