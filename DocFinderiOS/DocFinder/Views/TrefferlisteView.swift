import SwiftUI

struct TrefferlisteView: View {
    @Environment(Zentrale.self) private var zentrale
    @Environment(Suchmodell.self) private var suche
    @Binding var auswahl: String?
    var zuQuellen: () -> Void
    @State private var filter = false
    @State private var maske = false
    @State private var speichern = false
    @State private var name = ""
    @FocusState private var tippt: Bool

    var body: some View {
        @Bindable var suche = suche
        VStack(spacing: 0) {
            suchfeld($suche.anfrage.text)
            leiste
            Divider()
            liste
        }
        .navigationTitle("Suche")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem {
                Button("Suche speichern", systemImage: "bookmark") { name = suche.anfrage.text; speichern = true }.disabled(suche.leer)
            }
        }
        .alert("Suche speichern", isPresented: $speichern) {
            TextField("Name", text: $name)
            Button("Speichern") { suche.speichern(als: name.isEmpty ? suche.anfrage.text : name) }
            Button("Abbrechen", role: .cancel) {}
        } message: { Text("Suchwörter, Filter und Sortierung werden gemerkt.") }
        .sheet(isPresented: $maske) { SuchmaskeView().environment(suche) }
        .onChange(of: auswahl) { if auswahl != nil { suche.inVerlauf() } }
        .onAppear { tippt = suche.leer && !zentrale.quellen.isEmpty }
    }

    private func suchfeld(_ text: Binding<String>) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Wort oder „genaue Wortfolge“", text: text)
                .textFieldStyle(.plain)
                .font(.title3)
                .focused($tippt)
                .autocorrectionDisabled()
                #if os(iOS)
                .textInputAutocapitalization(.never)
                #endif
                .submitLabel(.search)
                .onSubmit { suche.inVerlauf(); suche.suchen(sofort: true) }
            if suche.laeuft { ProgressView().controlSize(.small) }
            else if !suche.leer {
                Button("Eingabe löschen", systemImage: "xmark.circle.fill") { suche.anfrage.text = ""; tippt = true }
                    .labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .background(.quaternary.opacity(0.6), in: .rect(cornerRadius: 12))
        .padding([.horizontal, .top], 12).padding(.bottom, 8)
    }

    private var leiste: some View {
        @Bindable var suche = suche
        let n = suche.anfrage.filter.anzahl
        return ScrollView(.horizontal) {
            HStack(spacing: 8) {
                Button { filter = true } label: {
                    Label(n > 0 ? "Filter (\(n))" : "Filter", systemImage: "line.3.horizontal.decrease")
                }
                .buttonStyle(.bordered).tint(n > 0 ? .accentColor : nil)
                .popover(isPresented: $filter) { FilterView().environment(suche).environment(zentrale) }
                Button("Verknüpfen", systemImage: "plus.forwardslash.minus") { maske = true }
                    .buttonStyle(.bordered)
                    .labelStyle(.titleAndIcon)
                    .help("Alle Wörter, Wortfolge, eines von mehreren, ohne ein Wort")
                Picker("Bereich", selection: $suche.anfrage.filter.bereich) {
                    Text("Name und Inhalt").tag(Suchfilter.Bereich.alles)
                    Text("Nur Dateiname").tag(Suchfilter.Bereich.name)
                    Text("Nur Inhalt").tag(Suchfilter.Bereich.inhalt)
                }
                Picker("Sortierung", selection: $suche.anfrage.sortierung) {
                    Text("Relevanz").tag(Sortierung.relevanz)
                    Text("Neueste zuerst").tag(Sortierung.datum)
                    Text("Dateiname").tag(Sortierung.name)
                    Text("Speicherort").tag(Sortierung.ort)
                }
                Menu("Genauigkeit", systemImage: "textformat.abc") {
                    Picker("Wortvergleich", selection: $suche.anfrage.vergleich) {
                        Text("Auch mitten im Wort").tag(Wortvergleich.teilwort)
                        Text("Wortanfang").tag(Wortvergleich.wortanfang)
                        Text("Nur ganze Wörter").tag(Wortvergleich.ganzesWort)
                    }
                    .pickerStyle(.inline)
                    Toggle("Schreibfehler tolerieren", isOn: $suche.anfrage.unscharf)
                    Toggle("Groß-/Kleinschreibung beachten", isOn: $suche.anfrage.grossKlein)
                }
            }
            .labelsHidden()
            .controlSize(.small)
            .fixedSize()
            .padding(.horizontal, 12)
        }
        // „.never“: Mit angeschlossener Maus zeigt macOS die Leiste bei „.hidden“ trotzdem — quer über den Knöpfen.
        .scrollIndicators(.never)
        .padding(.bottom, 8)
    }

    @ViewBuilder private var liste: some View {
        List(selection: $auswahl) {
            if !suche.leer, suche.gesamt > 0 {
                Section {
                    ForEach(suche.treffer) { t in
                        Trefferzeile(treffer: t).tag(t.id)
                            .onAppear { if t.id == suche.treffer.last?.id { suche.mehrLaden() } }
                    }
                } header: {
                    HStack {
                        Text(suche.gesamt == 1 ? "1 Dokument" : "\(suche.gesamt) Dokumente")
                        if suche.unvollstaendig {
                            Text("· Suchwort zu allgemein, nicht alle Wortformen erfasst").foregroundStyle(.orange)
                        }
                    }
                    .font(.caption)
                }
            }
        }
        .listStyle(.plain)
        .direktOeffnen(suche.treffer)
        .overlay { leeranzeige }
    }

    @ViewBuilder private var leeranzeige: some View {
        if zentrale.quellen.isEmpty {
            ContentUnavailableView {
                Label("Noch keine Quellen", systemImage: "externaldrive.badge.plus")
            } description: {
                Text(zentrale.cloudBereit == nil ? "Einen Moment …"
                     : "Binde einen Ordner oder ein OneDrive-Konto ein. Vom Mac freigegebene Quellen erscheinen hier von selbst.")
            } actions: { Button("Quelle hinzufügen", action: zuQuellen).buttonStyle(.borderedProminent) }
        } else if let f = suche.fehler {
            ContentUnavailableView("Die Suche ist gescheitert", systemImage: "exclamationmark.triangle", description: Text(f))
        } else if suche.leer {
            ContentUnavailableView {
                Label("Wonach suchst du?", systemImage: "text.magnifyingglass")
            } description: {
                Text("Mehrere Wörter müssen alle vorkommen.\n„Genaue Wortfolge“ · Miete ODER Pacht · Rechnung -Telekom")
            }
        } else if suche.gesamt == 0, !suche.laeuft {
            ContentUnavailableView {
                Label("Nichts gefunden", systemImage: "magnifyingglass")
            } description: {
                let offen = zentrale.statistik.values.reduce(0) { $0 + $1.ausstehend }
                if offen > 0 { Text("\(offen) Dokumente sind noch nicht gelesen.") }
                if suche.anfrage.filter.anzahl > 0 { Text("Es sind Filter gesetzt.") }
            } actions: {
                if !suche.anfrage.unscharf { Button("Schreibfehler tolerieren") { suche.anfrage.unscharf = true } }
                if suche.anfrage.filter.anzahl > 0 { Button("Filter zurücksetzen") { suche.anfrage.filter = Suchfilter() } }
            }
        }
    }
}

extension View {
    /// Doppelklick oder Eingabetaste öffnet das Original (Mac); überall gibt
    /// es den Eintrag im Kontextmenü. KEIN `primaryAction` auf dem iPhone:
    /// Dort löst ihn schon das einfache Tippen aus, und die Vorschau mit den
    /// Fundstellen wäre nicht mehr erreichbar.
    func direktOeffnen(_ treffer: [Treffer]) -> some View { modifier(DirektOeffnen(treffer: treffer)) }
}

private struct DirektOeffnen: ViewModifier {
    @Environment(Zentrale.self) private var zentrale
    var treffer: [Treffer]

    func body(content: Content) -> some View {
        #if os(macOS)
        content.contextMenu(forSelectionType: String.self) { menue($0) } primaryAction: { oeffnen($0) }
        #else
        content.contextMenu(forSelectionType: String.self) { menue($0) }
        #endif
    }

    @ViewBuilder private func menue(_ ids: Set<String>) -> some View {
        if !ids.isEmpty { Button("Öffnen", systemImage: "arrow.up.forward.app") { oeffnen(ids) } }
    }

    private func oeffnen(_ ids: Set<String>) {
        if let t = treffer.first(where: { ids.contains($0.id) }) { zentrale.oeffnen(t) }
    }
}

struct Trefferzeile: View {
    @Environment(Zentrale.self) private var zentrale
    var treffer: Treffer

    var body: some View {
        HStack(spacing: 6) {
            angaben.frame(maxWidth: .infinity, alignment: .leading)
            Button { zentrale.oeffnen(treffer) } label: {
                Group {
                    if zentrale.oeffnend == treffer.id { ProgressView().controlSize(.small) }
                    else { Image(systemName: "arrow.up.forward.app").font(.title3) }
                }
                .frame(width: 40, height: 44)
                .contentShape(.rect)
            }
            .buttonStyle(.borderless)
            .help("Datei öffnen")
            .accessibilityLabel("Datei öffnen")
        }
    }

    private var angaben: some View {
        let d = treffer.dokument
        return HStack(alignment: .top, spacing: 10) {
            Formatsymbol(endung: d.endung)
            VStack(alignment: .leading, spacing: 3) {
                Hervorgehoben(schnipsel: treffer.name).font(.headline).lineLimit(2)
                if let q = zentrale.quelle(d.quelle) {
                    Label { Text([q.name, Anzeige.ordner(d.pfad)].filter { !$0.isEmpty }.joined(separator: " › ")).lineLimit(1).truncationMode(.middle) }
                        icon: { Image(systemName: q.art.symbol) }
                        .font(.caption).foregroundStyle(.secondary)
                }
                if let f = treffer.fundstelle {
                    Hervorgehoben(schnipsel: f.schnipsel).font(.subheadline).foregroundStyle(.secondary).lineLimit(3)
                }
                HStack(spacing: 8) {
                    if let f = treffer.fundstelle, !f.bezeichnung.isEmpty {
                        Text(f.bezeichnung) + Text(treffer.seitenzahl > 1 ? " +\(treffer.seitenzahl - 1)" : "")
                    }
                    if treffer.fundstelle?.ocr == true { Label("Texterkennung", systemImage: "text.viewfinder") }
                    Text(Anzeige.datum(d.geaendert))
                    Text(Anzeige.groesse(d.groesse))
                }
                .font(.caption2).foregroundStyle(.tertiary).lineLimit(1)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

struct FilterView: View {
    @Environment(Suchmodell.self) private var suche
    @Environment(\.dismiss) private var schliessen

    var body: some View {
        @Bindable var suche = suche
        NavigationStack {
            Form {
                Section("Format") {
                    ForEach(Formatgruppe.allCases, id: \.self) { g in
                        Toggle(isOn: Binding {
                            suche.anfrage.filter.gruppen.contains(g)
                        } set: { an in
                            if an { suche.anfrage.filter.gruppen.insert(g) } else { suche.anfrage.filter.gruppen.remove(g) }
                        }) { Label(g.name, systemImage: g.symbol) }
                    }
                }
                Section("Ordner") {
                    TextField("z. B. Steuer/2024", text: $suche.anfrage.filter.ordner).autocorrectionDisabled()
                }
                Section("Geändert") {
                    Tagesfeld(titel: "Von", datum: $suche.anfrage.filter.geaendertVon)
                    Tagesfeld(titel: "Bis", datum: $suche.anfrage.filter.geaendertBis, tagesende: true)
                }
                Section("Erstellt") {
                    Tagesfeld(titel: "Von", datum: $suche.anfrage.filter.erstelltVon)
                    Tagesfeld(titel: "Bis", datum: $suche.anfrage.filter.erstelltBis, tagesende: true)
                }
                Section("Dateigröße") {
                    groesse("Mindestens", $suche.anfrage.filter.mindestensBytes)
                    groesse("Höchstens", $suche.anfrage.filter.hoechstensBytes)
                }
                Section { Toggle("Nur Dokumente mit Texterkennung", isOn: $suche.anfrage.filter.nurOCR) }
            }
            .formStyle(.grouped)
            .navigationTitle("Filter")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Zurücksetzen") {
                        // Die Quellenwahl der Seitenleiste bleibt bestehen.
                        suche.anfrage.filter = Suchfilter(quellen: suche.anfrage.filter.quellen)
                    }
                }
                ToolbarItem(placement: .confirmationAction) { Button("Fertig") { schliessen() } }
            }
        }
        .frame(minWidth: 340, idealWidth: 380, minHeight: 480, idealHeight: 620)
    }

    private func groesse(_ titel: LocalizedStringKey, _ wert: Binding<Int64?>) -> some View {
        Picker(titel, selection: wert) {
            Text("Beliebig").tag(Int64?.none)
            ForEach([100_000, 1_000_000, 5_000_000, 10_000_000, 50_000_000, 100_000_000] as [Int64], id: \.self) {
                Text(Anzeige.groesse($0)).tag(Int64?.some($0))
            }
        }
    }
}

private struct Tagesfeld: View {
    var titel: LocalizedStringKey
    @Binding var datum: Date?
    /// „Bis 12. März“ schließt den 12. ein: Gemerkt wird der Beginn des Folgetags.
    var tagesende = false

    var body: some View {
        let versatz = tagesende ? 1 : 0
        Toggle(titel, isOn: Binding { datum != nil } set: { datum = $0 ? tag(Date(), versatz) : nil })
        if let d = datum {
            DatePicker(titel, selection: Binding { tag(d, -versatz) } set: { datum = tag($0, versatz) }, displayedComponents: .date)
        }
    }

    private func tag(_ d: Date, _ plus: Int) -> Date {
        let k = Calendar.current
        return k.date(byAdding: .day, value: plus, to: k.startOfDay(for: d)) ?? d
    }
}
