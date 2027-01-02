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
    /// Ausgewählte Mails; nil = nicht im Auswahlmodus. Bleibt nach Sichern und
    /// Drucken bestehen, damit beides mit derselben Auswahl geht.
    @State private var wahl: Set<Int64>?
    @State private var ordnerwahl = false
    /// Was nach der Ordnerwahl zu sichern ist; mit Titel als ein Verlauf.
    @State private var zuSichern: (mails: [Mailzeile], verlauf: Verlaufstitel?) = ([], nil)
    /// Mails, für die gerade ein neuer Thread benannt wird.
    @State private var fuerNeuen: Set<String>?
    @State private var umbenennen: Thema?
    @State private var aufloesen: Thema?
    @State private var name = ""
    @State private var threadhilfe = false
    @State private var melden: Meldeauftrag?

    private struct Meldeauftrag: Identifiable { let id = UUID(); var thema: Thema? }
    @AppStorage("mitAnhaengen") private var mitAnhaengen = true

    init(personen: [Person], zentrale: Zentrale) {
        self.personen = personen; self.zentrale = zentrale
        _modell = State(initialValue: Verlaufsmodell(zentrale))
    }

    private var adressen: [String] { personen.flatMap(\.adressen) }
    private var titel: String { personen.count == 1 ? personen[0].anzeige : "\(personen.count) Personen" }

    var body: some View {
        liste
            .alert("Neuer Thread", isPresented: .init(get: { fuerNeuen != nil }, set: { if !$0 { fuerNeuen = nil } }), presenting: fuerNeuen) { k in
                TextField("Name", text: $name)
                Button("Anlegen") { modell.thema = zentrale.themaAnlegen(sauber ?? "Thread", k); wahl = nil }
                Button("Abbrechen", role: .cancel) {}
            } message: { k in Text(k.count == 1 ? "Mit einer Mail. Weitere kannst du jederzeit hinzufügen." : "Mit \(k.count.formatted()) Mails. Weitere kannst du jederzeit hinzufügen.") }
            .alert("Thread umbenennen", isPresented: .init(get: { umbenennen != nil }, set: { if !$0 { umbenennen = nil } }), presenting: umbenennen) { t in
                TextField("Name", text: $name)
                Button("Umbenennen") { if let n = sauber { zentrale.themaAendern(t.id) { $0.name = n } } }
                Button("Abbrechen", role: .cancel) {}
            }
            .confirmationDialog("Thread „\(aufloesen?.name ?? "")“ auflösen?", isPresented: .init(get: { aufloesen != nil }, set: { if !$0 { aufloesen = nil } }), titleVisibility: .visible, presenting: aufloesen) { t in
                Button("Auflösen", role: .destructive) { zentrale.themaAendern(t.id) { $0.kennungen = [] } }
            } message: { _ in Text("Nur die Zusammenstellung verschwindet. Die Mails bleiben.") }
            .sheet(item: $melden) { MeldungView(name: titel, adressen: adressen, thema: $0.thema) }
            .onChange(of: zentrale.themen) { modell.themenGeaendert() }
    }

    private var sauber: String? { let n = name.trimmingCharacters(in: .whitespacesAndNewlines); return n.isEmpty ? nil : n }

    private var liste: some View {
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
                                      auswaehlen: { ganz in wahl = ganz ? Set(modell.alle.lazy.filter { $0.mail.gespraech == e.mail.gespraech }.map(\.id)) : [e.id] },
                                      themen: zentrale.themenJe[e.mail.kennung] ?? [], themenHier: modell.themen, zeigeThema: { modell.thema = $0.id },
                                      zuThema: { t in
                                          if let t { zentrale.themaAendern(t.id) { $0.kennungen.formSymmetricDifference([e.mail.kennung]) } } else { neuerThread([e.mail]) }
                                      }))
                                .id(e.mail.kennung)
                        }
                    }
                }
                .padding(.horizontal).padding(.bottom, 16)
                .frame(maxWidth: 860).frame(maxWidth: .infinity)
            }
            // Beim Umsortieren und beim Personenwechsel neu beginnen — dort,
            // wo die neuesten Mails stehen.
            .id("\(modell.neuesteZuerst)\(adressen)\(modell.thema ?? "")")
            .defaultScrollAnchor(modell.neuesteZuerst ? .top : .bottom)
            .onChange(of: modell.geladen ? zentrale.sprung : nil, initial: true) { springen(leser) }
            .onChange(of: modell.alle.count) { springen(leser) }
        }
        .overlay {
            if !modell.geladen { ProgressView() }
            else if modell.sichtbar.isEmpty {
                ContentUnavailableView(modell.suche.isEmpty && !modell.gefiltert && modell.thema == nil ? "Keine Mails" : "Keine passenden Mails", systemImage: "magnifyingglass")
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            VStack(spacing: 0) {
                let themen = modell.themen
                if !themen.isEmpty { ThreadLeiste(themen: themen, vorhanden: modell.kennungen, gewaehlt: $modell.thema, gesperrt: zentrale.export != nil, befehl: threadBefehl) }
                hinweiszeile
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { auswahlleiste }
        .fileImporter(isPresented: $ordnerwahl, allowedContentTypes: [.folder]) { e in
            if case .success(let ordner) = e {
                if let t = zuSichern.verlauf { zentrale.verlaufSichern(zuSichern.mails, t, mitAnhaengen: mitAnhaengen, in: ordner) }
                else { zentrale.alsPDF(zuSichern.mails, mitAnhaengen: mitAnhaengen, in: ordner) }
            }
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
        .onChange(of: wahl == nil) { if wahl == nil { threadhilfe = false } }
        .onChange(of: adressen) { offen = []; hervor = nil; wahl = nil }
    }

    private var angezeigt: [Mailzeile] { modell.sichtbar.flatMap(\.mails).map(\.mail).sorted { $0.datum < $1.datum } }
    private var gewaehlt: [Mailzeile] { modell.alle.filter { wahl?.contains($0.id) == true }.map(\.mail) }

    private func sichern(_ mails: [Mailzeile], verlauf: Verlaufstitel?) { zuSichern = (mails, verlauf); ordnerwahl = true }

    private var verlaufstitel: Verlaufstitel {
        let mit = personen.map(\.anzeige).joined(separator: ", ")
        return Verlaufstitel(titel: modell.themen.first { $0.id == modell.thema }?.name ?? "Verlauf mit \(mit)", mit: mit)
    }

    private func neuerThread(_ mails: [Mailzeile]) {
        name = mails.first?.betreffKern ?? ""
        fuerNeuen = Set(mails.map(\.kennung))
    }

    private func threadBefehl(_ b: ThreadLeiste.Befehl, _ t: Thema) {
        let mails = modell.alle.map(\.mail).filter { t.kennungen.contains($0.kennung) }
        switch b {
        case .verlaufSichern: sichern(mails, verlauf: verlaufstitel)
        case .verlaufDrucken: zentrale.drucken(mails, verlauf: verlaufstitel)
        case .einzelnSichern: sichern(mails, verlauf: nil)
        case .melden: melden = Meldeauftrag(thema: t)
        case .umbenennen: name = t.name; umbenennen = t
        case .loeschen: aufloesen = t
        }
    }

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
            VStack(spacing: 8) {
            if threadhilfe {
                HStack {
                    Text("Tippe die Mails an, die zusammengehören.").font(.callout).foregroundStyle(.secondary)
                    Spacer(minLength: 8)
                    Button("Weiter") { neuerThread(gewaehlt) }.buttonStyle(.borderedProminent).disabled(wahl.isEmpty)
                }
            }
            HStack(spacing: 12) {
                #if os(iOS)
                Button { self.wahl = nil } label: { Label("Auswahl beenden", systemImage: "xmark").labelStyle(.iconOnly) }
                #else
                Button("Fertig") { self.wahl = nil }
                #endif
                Button(alle ? "Keine" : "Alle") { self.wahl = alle ? [] : wahl.union(sichtbar) }.fixedSize()
                Spacer(minLength: 0)
                Text("\(wahl.count.formatted()) gewählt").font(.callout).foregroundStyle(.secondary).lineLimit(1)
                Group {
                    Menu {
                        Button("Neuer Thread …", systemImage: "plus") { neuerThread(gewaehlt) }
                        let themen = modell.themen, k = Set(gewaehlt.map(\.kennung))
                        if !themen.isEmpty {
                            Section("Hinzufügen zu") { ForEach(themen.filter { !$0.kennungen.isSuperset(of: k) }) { t in Button(t.name) { zentrale.themaAendern(t.id) { $0.kennungen.formUnion(k) }; self.wahl = nil } } }
                            Section("Entfernen aus") { ForEach(themen.filter { !$0.kennungen.isDisjoint(with: k) }) { t in Button(t.name) { zentrale.themaAendern(t.id) { $0.kennungen.subtract(k) }; self.wahl = nil } } }
                        }
                    } label: { Label("Thread", systemImage: "tray.full").labelStyle(.iconOnly) }.help("Auswahl zu einem Thread zusammenstellen")
                    Menu {
                        Button("Jede Mail einzeln …") { zentrale.drucken(gewaehlt) }
                        Button("Als ein Verlauf …") { zentrale.drucken(gewaehlt, verlauf: verlaufstitel) }
                    } label: { Label("Drucken", systemImage: "printer").labelStyle(.iconOnly) }.help("Ausgewählte Mails drucken")
                    Menu {
                        Button("Jede Mail einzeln …") { sichern(gewaehlt, verlauf: nil) }
                        Button("Als ein Verlauf …") { sichern(gewaehlt, verlauf: verlaufstitel) }
                        Divider()
                        Toggle("Anhänge mitsichern", isOn: $mitAnhaengen)
                    } label: { Label("Sichern", systemImage: "arrow.down.doc").labelStyle(.iconOnly) }.help("Ausgewählte Mails als PDF sichern")
                }.menuStyle(.button).buttonStyle(.bordered).fixedSize().disabled(wahl.isEmpty)
            }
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
        modell.suche = ""; modell.thema = nil; modell.richtung = .alle; modell.konto = nil; modell.nurAnhang = false; modell.nurPapierkorb = false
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
                Button("Benachrichtigen …", systemImage: zentrale.meldung(adressen) == nil ? "bell" : "bell.fill") { melden = Meldeauftrag() }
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
            } label: { Label("Ansicht und Meldungen", systemImage: modell.gefiltert ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle") }
                .pickerStyle(.inline)
        }
        ToolbarItem {
            Menu {
                Button("Alle \(modell.treffer.formatted()) auswählen", systemImage: "checkmark.circle") { wahl = Set(modell.sichtbar.flatMap(\.mails).map(\.id)) }
                Button("Mails auswählen …", systemImage: "circle") { wahl = [] }
                Button("Neuer Thread …", systemImage: "tray.full") { wahl = []; threadhilfe = true }
                Divider()
                Button("Verlauf sichern …", systemImage: "arrow.down.doc") { sichern(angezeigt, verlauf: verlaufstitel) }
                Button("Verlauf drucken …", systemImage: "printer") { zentrale.drucken(angezeigt, verlauf: verlaufstitel) }
                Divider()
                Toggle("Anhänge mitsichern", isOn: $mitAnhaengen)
            } label: { Label("Auswählen, sichern, drucken", systemImage: "checklist") }
                .disabled(modell.treffer == 0 || zentrale.export != nil).help("Threads zusammenstellen, als PDF sichern oder drucken")
        }
        ToolbarItem {
            Button { zentrale.neueMail(an: personen, konto: modell.alle.last?.mail.konto) } label: { Label("Mail schreiben", systemImage: "square.and.pencil") }
                .disabled(zentrale.absender.isEmpty).help("Neue Mail an \(titel)")
        }
    }
}
