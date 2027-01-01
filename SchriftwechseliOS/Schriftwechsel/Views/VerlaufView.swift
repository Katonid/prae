import SwiftUI
import UniformTypeIdentifiers

/// Der durchgehende Schriftwechsel mit einer oder mehreren Personen.
struct VerlaufView: View {
    var personen: [Person]
    var zentrale: Zentrale
    @State private var modell: Verlaufsmodell
    @State private var offen: Set<Int64> = []
    @State private var hervor: String?
    @AppStorage("kompakt") private var kompakt = false
    /// Auswahl fürs Sichern als PDF; nil = nicht im Auswahlmodus.
    @State private var wahl: Set<Int64>?
    @State private var ordnerwahl = false
    @AppStorage("mitAnhaengen") private var mitAnhaengen = true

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
                            waehlbar(e, MailKarte(eintrag: e, marken: modell.suchwoerter, kompakt: kompakt && !offen.contains(e.id), hervor: hervor == e.mail.kennung,
                                      offen: .init(get: { offen.contains(e.id) }, set: { if $0 { offen.insert(e.id) } else { offen.remove(e.id) } }),
                                      auswaehlen: { ganz in wahl = ganz ? Set(modell.alle.lazy.filter { $0.mail.gespraech == e.mail.gespraech }.map(\.id)) : [e.id] }))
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
        .safeAreaInset(edge: .bottom, spacing: 0) { auswahlleiste }
        .fileImporter(isPresented: $ordnerwahl, allowedContentTypes: [.folder]) { e in
            if case .success(let ordner) = e { zentrale.alsPDF(gewaehlt, mitAnhaengen: mitAnhaengen, in: ordner); wahl = nil }
            else if case .failure(let f) = e { zentrale.hinweis = f.localizedDescription }
        }
        .searchable(text: $modell.suche, prompt: "In diesem Verlauf suchen")
        .navigationTitle(titel)
        #if os(macOS)
        .navigationSubtitle(untertitel)
        #else
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar { werkzeuge }
        .task(id: [adressen.sorted().joined(separator: ","), "\(zentrale.fassung)"]) { await modell.zeigen(adressen) }
        .onChange(of: adressen) { offen = []; hervor = nil; wahl = nil }
    }

    private var gewaehlt: [Mailzeile] { modell.alle.filter { wahl?.contains($0.id) == true }.map(\.mail) }

    @ViewBuilder private func waehlbar(_ e: Eintrag, _ karte: MailKarte) -> some View {
        if let wahl {
            let an = wahl.contains(e.id)
            Button { if an { self.wahl?.remove(e.id) } else { self.wahl?.insert(e.id) } } label: {
                HStack(spacing: 10) {
                    Image(systemName: an ? "checkmark.circle.fill" : "circle").font(.title3).foregroundStyle(an ? Color.accentColor : .secondary)
                    karte.allowsHitTesting(false)
                }.contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(e.mail.imPapierkorb ? "Im Papierkorb: " : "")\(e.mail.titel), \(e.mail.von.anzeige), \(e.mail.datum.formatted(date: .long, time: .shortened))")
            .accessibilityAddTraits(an ? [.isButton, .isSelected] : .isButton)
        } else { karte }
    }

    @ViewBuilder private var auswahlleiste: some View {
        if let x = zentrale.export {
            HStack(spacing: 12) {
                ProgressView(value: Double(x.fertig), total: Double(x.gesamt))
                Text("\(x.druck ? "Druck" : "PDF") \(x.fertig.formatted()) von \(x.gesamt.formatted())").monospacedDigit().font(.callout)
                Button("Abbrechen") { zentrale.exportAbbrechen() }
            }.padding(.horizontal).padding(.vertical, 10).background(.bar)
        } else if let wahl {
            let sichtbar = modell.sichtbar.flatMap(\.mails).map(\.id), alle = !sichtbar.isEmpty && wahl.isSuperset(of: sichtbar)
            HStack(spacing: 12) {
                #if os(iOS)
                Button { self.wahl = nil } label: { Label("Auswahl beenden", systemImage: "xmark").labelStyle(.iconOnly) }
                #else
                Button("Abbrechen") { self.wahl = nil }
                #endif
                Button(alle ? "Keine" : "Alle") { self.wahl = alle ? [] : wahl.union(sichtbar) }.fixedSize()
                Spacer(minLength: 0)
                Text("\(wahl.count.formatted()) gewählt").font(.callout).foregroundStyle(.secondary).lineLimit(1)
                Button { zentrale.drucken(gewaehlt); self.wahl = nil } label: { Label("Drucken", systemImage: "printer").labelStyle(.iconOnly) }
                    .buttonStyle(.bordered).disabled(wahl.isEmpty).help("Ausgewählte Mails drucken")
                Button("Sichern …") { ordnerwahl = true }.fixedSize().buttonStyle(.borderedProminent).disabled(wahl.isEmpty).help("Jede Mail als eigenes PDF in einen Ordner")
            }.padding(.horizontal).padding(.vertical, 10).background(.bar)
        }
    }

    private var untertitel: String {
        let n = modell.alle.count
        return modell.treffer == n ? "\(n.formatted()) Mails" : "\(modell.treffer.formatted()) von \(n.formatted()) Mails"
    }

    private func springen(_ leser: ScrollViewProxy) {
        guard modell.geladen, let k = zentrale.sprung, let e = modell.alle.first(where: { $0.mail.kennung == k }) else { return }
        zentrale.sprung = nil
        modell.suche = ""; modell.richtung = .alle; modell.konto = nil; modell.nurAnhang = false; modell.nurPapierkorb = false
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
        let korb = modell.imPapierkorb
        if korb > 0 || zurueck || modell.ausstehend > 0 || modell.fehler != nil || zeigeZahl {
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
                if korb > 0, !modell.nurPapierkorb {
                    Button("\(korb.formatted()) im Papierkorb", systemImage: "trash") { modell.nurPapierkorb = true }.foregroundStyle(Color.papierkorb)
                        .help("Nur die gelöschten Mails zeigen")
                }
                Spacer(minLength: 0)
                if zeigeZahl { Text("\(modell.treffer.formatted()) von \(modell.alle.count.formatted()) Mails") }
                if modell.gefiltert { Button("Filter aus") { modell.richtung = .alle; modell.konto = nil; modell.nurAnhang = false; modell.nurPapierkorb = false } }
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
                    Toggle("Nur im Papierkorb", isOn: $modell.nurPapierkorb)
                    Toggle("Auch in Zitaten suchen", isOn: $modell.inZitaten)
                }
            } label: { Label("Ansicht", systemImage: modell.gefiltert ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle") }
                .pickerStyle(.inline)
        }
        ToolbarItem {
            Menu {
                Button("Alle \(modell.treffer.formatted()) angezeigten Mails …", systemImage: "checkmark.circle") { wahl = Set(modell.sichtbar.flatMap(\.mails).map(\.id)) }
                Button("Mails auswählen …", systemImage: "circle") { wahl = [] }
                Divider()
                Toggle("Anhänge mitsichern", isOn: $mitAnhaengen)
            } label: { Label("Sichern oder drucken", systemImage: "arrow.down.doc") }
                .disabled(modell.treffer == 0 || zentrale.export != nil).help("Mails einzeln als PDF sichern oder drucken")
        }
        ToolbarItem {
            Button { zentrale.neueMail(an: personen, konto: modell.alle.last?.mail.konto) } label: { Label("Mail schreiben", systemImage: "square.and.pencil") }
                .disabled(zentrale.absender.isEmpty).help("Neue Mail an \(titel)")
        }
    }
}
