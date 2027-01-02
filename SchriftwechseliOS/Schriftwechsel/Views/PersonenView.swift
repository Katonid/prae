import SwiftUI

struct PersonenView: View {
    enum Ordnung: String, CaseIterable { case zuletzt = "Letzte Mail", name = "Name", anzahl = "Anzahl der Mails" }
    enum Kreis: String, CaseIterable { case beidseitig = "Hin und her", alle = "Alle", favoriten = "Favoriten" }

    @Environment(Zentrale.self) private var zentrale
    @AppStorage("ordnung") private var ordnung = Ordnung.zuletzt
    @AppStorage("kreis") private var kreis = Kreis.beidseitig
    @State private var suche = ""
    @State private var konten = false
    @State private var zusammen: Person?
    @State private var melden: Person?

    private var liste: [Person] {
        let w = Verlaufsmodell.woerter(suche)
        let passend = zentrale.personen.filter { p in
            // Wer tippt, sucht unter allen — sonst bliebe jemand verborgen.
            guard w.isEmpty else { return w.allSatisfy { s in p.name.localizedStandardContains(s) || p.adressen.contains { $0.localizedStandardContains(s) } } }
            switch kreis {
            case .alle: return true
            case .beidseitig: return p.beidseitig || p.favorit
            case .favoriten: return p.favorit
            }
        }
        return passend.sorted { a, b in
            if a.favorit != b.favorit { return a.favorit }
            switch ordnung {
            case .zuletzt: return a.zuletzt == b.zuletzt ? a.id < b.id : a.zuletzt > b.zuletzt
            case .name:
                let v = a.anzeige.localizedStandardCompare(b.anzeige)
                return v == .orderedSame ? a.id < b.id : v == .orderedAscending
            case .anzahl:
                let (x, y) = (a.empfangen + a.gesendet, b.empfangen + b.gesendet)
                return x == y ? a.id < b.id : x > y
            }
        }
    }

    var body: some View {
        @Bindable var zentrale = zentrale
        let liste = liste
        List(selection: wahl) {
            Label("Alle Mails durchsuchen", systemImage: "text.magnifyingglass").tag(Zentrale.suchbereich)
                .accessibilityIdentifier("suchbereich")
            if !suche.trimmingCharacters(in: .whitespaces).isEmpty {
                Button { zentrale.sucheOeffnen(suche) } label: { Label("„\(suche)“ in allen Mails suchen", systemImage: "arrow.turn.down.right") }
                    .buttonStyle(.borderless)
            }
            Section {
                ForEach(liste) { p in
                    PersonZeile(person: p, nachAnzahl: ordnung == .anzahl, meldet: zentrale.meldung(p.adressen) != nil).tag(p.id)
                        .contextMenu { menue(p) }
                        .swipeActions(edge: .leading) {
                            Button { zentrale.favorit(p) } label: { Label("Favorit", systemImage: p.favorit ? "star.slash" : "star") }.tint(.orange)
                        }
                }
            } header: { if !liste.isEmpty { Text("\(liste.count.formatted()) Personen") } }
        }
        .overlay {
            if liste.isEmpty, zentrale.ersteListeDa, !zentrale.konten.isEmpty {
                if zentrale.laeuft && zentrale.personen.isEmpty { ProgressView("Mails werden geholt …") }
                else if !suche.isEmpty { Text("Niemand mit diesem Namen").foregroundStyle(.secondary) }
                else { Text(kreis == .favoriten ? "Noch keine Favoriten" : "Niemand in dieser Auswahl").foregroundStyle(.secondary) }
            }
        }
        .searchable(text: $suche, placement: .sidebar, prompt: "Name oder Adresse")
        .onSubmit(of: .search) { if liste.count == 1 { zentrale.auswahl = [liste[0].id] } else if liste.isEmpty { zentrale.sucheOeffnen(suche) } }
        .autocorrectionDisabled()
        .refreshable { zentrale.abgleichen() }
        .navigationTitle("Schriftwechsel")
        .safeAreaInset(edge: .bottom) { if !zentrale.konten.isEmpty { Standzeile(konten: $konten) } }
        .toolbar {
            ToolbarItem {
                Menu {
                    Picker("Zeigen", selection: $kreis) { ForEach(Kreis.allCases, id: \.self) { Text($0.rawValue) } }
                    Picker("Sortieren nach", selection: $ordnung) { ForEach(Ordnung.allCases, id: \.self) { Text($0.rawValue) } }
                } label: { Label("Auswahl und Sortierung", systemImage: "line.3.horizontal.decrease.circle") }
                    .pickerStyle(.inline)
            }
            ToolbarItem {
                Button { zentrale.neueMail(an: []) } label: { Label("Neue Mail", systemImage: "square.and.pencil") }.disabled(zentrale.absender.isEmpty)
            }
            #if os(iOS)
            ToolbarItem(placement: .topBarLeading) { Button { konten = true } label: { Label("Konten", systemImage: "gearshape") } }
            #endif
        }
        .sheet(isPresented: $konten) { KontenView() }
        .sheet(item: $zusammen) { p in ZusammenfassenView(person: p) }
        .sheet(item: $melden) { p in MeldungView(name: p.anzeige, adressen: p.adressen) }
    }

    #if os(macOS)
    private var wahl: Binding<Set<String>> {
        .init(get: { zentrale.auswahl }, set: { neu in
            // Die Suche und Personen schließen einander aus.
            let s = Zentrale.suchbereich
            zentrale.auswahl = neu.count > 1 && neu.contains(s) ? (zentrale.auswahl.contains(s) ? neu.subtracting([s]) : [s]) : neu
        })
    }
    #else
    private var wahl: Binding<String?> { .init(get: { zentrale.auswahl.first }, set: { zentrale.auswahl = $0.map { [$0] } ?? [] }) }
    #endif

    @ViewBuilder private func menue(_ p: Person) -> some View {
        Button(p.favorit ? "Kein Favorit mehr" : "Als Favorit", systemImage: p.favorit ? "star.slash" : "star") { zentrale.favorit(p) }
        Button("Neue Mail an \(p.anzeige)", systemImage: "square.and.pencil") { zentrale.neueMail(an: [p]) }.disabled(zentrale.absender.isEmpty)
        Button("Benachrichtigen …", systemImage: zentrale.meldung(p.adressen) == nil ? "bell" : "bell.fill") { melden = p }
        Divider()
        Button("Mit weiterer Adresse zusammenfassen …", systemImage: "person.2") { zusammen = p }
        if p.gruppiert { Button("Adressen wieder trennen", systemImage: "person.2.slash") { zentrale.trennen(p) } }
    }
}

private struct PersonZeile: View {
    var person: Person
    var nachAnzahl: Bool
    var meldet: Bool
    var body: some View {
        HStack(spacing: 10) {
            Kuerzel(person: person)
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline) {
                    Text(person.anzeige).fontWeight(.medium).lineLimit(1)
                    if person.favorit { Image(systemName: "star.fill").font(.caption2).foregroundStyle(.orange).accessibilityLabel("Favorit") }
                    if meldet { Image(systemName: "bell.fill").font(.caption2).foregroundStyle(.secondary).accessibilityLabel("Meldet neue Nachrichten") }
                    Spacer(minLength: 4)
                    Text(person.zuletzt.kurz).font(.caption).foregroundStyle(.secondary)
                }
                HStack(spacing: 8) {
                    Text(person.adressen.count > 1 ? "\(person.adressen.count) Adressen" : person.adressen[0]).lineLimit(1).truncationMode(.middle)
                    Spacer(minLength: 4)
                    Label(person.empfangen.formatted(), systemImage: "arrow.down.left").accessibilityLabel("\(person.empfangen) erhalten")
                    Label(person.gesendet.formatted(), systemImage: "arrow.up.right").accessibilityLabel("\(person.gesendet) gesendet")
                }
                .labelStyle(EngesLabel()).font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}

private struct EngesLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 2) { configuration.icon.imageScale(.small); configuration.title.monospacedDigit() }.fixedSize()
    }
}

private struct Kuerzel: View {
    var person: Person
    var body: some View {
        let teile = person.anzeige.split { !$0.isLetter }.filter { !$0.isEmpty }
        let k = (teile.first.map { String($0.prefix(1)) } ?? "?") + (teile.count > 1 && !person.name.isEmpty ? String(teile.last!.prefix(1)) : "")
        // Feste Farbe je Person; `hashValue` wechselte bei jedem Start.
        let ton = Double(person.id.utf8.reduce(5381) { ($0 &* 33 &+ Int($1)) & 0xFFFF } % 360) / 360
        Text(k.uppercased()).font(.caption.bold()).foregroundStyle(.white)
            .frame(width: 32, height: 32).background(Color(hue: ton, saturation: 0.5, brightness: 0.62), in: .circle)
            .accessibilityHidden(true)
    }
}

/// Unten links: was die App gerade tut und ob etwas klemmt.
private struct Standzeile: View {
    @Environment(Zentrale.self) private var zentrale
    @Binding var konten: Bool
    var body: some View {
        let fehler = zentrale.konten.filter { if case .fehler = zentrale.stand[$0.id] { true } else { false } }
        let laufend = zentrale.konten.compactMap { k -> String? in if case .laeuft(let s) = zentrale.stand[k.id] { "\(k.titel) – \(s)" } else { nil } }.first
        let offen = zentrale.textstand.alle - zentrale.textstand.mit
        HStack(spacing: 8) {
            if let f = fehler.first {
                #if os(macOS)
                SettingsLink { Label("\(f.titel): Abruf gescheitert", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red) }.buttonStyle(.plain)
                #else
                Button { konten = true } label: { Label("\(f.titel): Abruf gescheitert", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red) }
                #endif
            } else if let laufend {
                ProgressView().controlSize(.mini); Text(laufend)
            } else if offen > 0, zentrale.alleTexte {
                Text(zentrale.wartetAufWLAN ? "\(offen.formatted()) Texte folgen im WLAN" : "Texte für die Suche: noch \(offen.formatted())")
            } else { Text("\(zentrale.textstand.alle.formatted()) Mails") }
            Spacer(minLength: 0)
            Button { zentrale.abgleichen() } label: { Image(systemName: "arrow.clockwise") }.buttonStyle(.borderless)
                .disabled(zentrale.laeuft).accessibilityLabel("Neue Mails abrufen").help("Neue Mails abrufen")
        }
        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
        .padding(.horizontal, 14).padding(.vertical, 8).background(.bar)
    }
}

private struct ZusammenfassenView: View {
    @Environment(Zentrale.self) private var zentrale
    @Environment(\.dismiss) private var schliessen
    var person: Person
    @State private var suche = ""

    private var andere: [Person] {
        let w = Verlaufsmodell.woerter(suche)
        // Ohne Eingabe: Vorschläge mit gleichem Nachnamen.
        let nach = person.name.split { !$0.isLetter }.last { $0.count > 2 }.map(String.init)
        return zentrale.personen.filter { p in
            guard p.id != person.id else { return false }
            if w.isEmpty { return nach.map { n in p.name.localizedStandardContains(n) || p.adressen.contains { $0.localizedStandardContains(n) } } ?? false }
            return w.allSatisfy { s in p.name.localizedStandardContains(s) || p.adressen.contains { $0.localizedStandardContains(s) } }
        }.sorted { $0.zuletzt > $1.zuletzt }.prefix(100).map { $0 }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    TextField("Name oder Adresse suchen", text: $suche).autocorrectionDisabled()
                } footer: { Text("Die gewählte Adresse gehört danach zu \(person.anzeige). Beide erscheinen in einem gemeinsamen Verlauf. An den Mails ändert sich nichts.") }
                Section(suche.isEmpty ? "Vorschläge" : "Gefunden") {
                    ForEach(andere) { p in
                        Button { zentrale.zusammenfassen(person, p); schliessen() } label: {
                            VStack(alignment: .leading) { Text(p.anzeige); Text(p.adressen.joined(separator: ", ")).font(.caption).foregroundStyle(.secondary) }
                                .frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
                        }.buttonStyle(.plain)
                    }
                    if andere.isEmpty { Text("Nichts gefunden").foregroundStyle(.secondary) }
                }
            }
            .navigationTitle("Zusammenfassen")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { schliessen() } } }
        }
        #if os(macOS)
        .frame(width: 440, height: 480)
        #endif
    }
}
