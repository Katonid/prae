import SwiftUI

/// Suche über alle Mails aller Konten.
struct SucheView: View {
    @Environment(Zentrale.self) private var zentrale
    @State private var ergebnis: Suchergebnis?
    @State private var hoechstens = 300
    @State private var laeuft = false
    @State private var fehler: String?
    @State private var einzeln: Mailzeile?
    @AppStorage("letzteSuchen") private var letzteRoh = ""
    #if os(macOS)
    @AppStorage("filterOffen") private var filterOffen = true
    #else
    @AppStorage("filterOffen") private var filterOffen = false
    #endif
    @FocusState private var imFeld: Bool

    private struct Auftrag: Equatable { var anfrage: Suchanfrage; var hoechstens: Int; var fassung: Int }
    private var letzte: [String] { letzteRoh.split(separator: "\n").map(String.init) }

    var body: some View {
        @Bindable var zentrale = zentrale
        List {
            Section { maske($zentrale.anfrage) }
            if zentrale.anfrage.leer { hilfe } else { treffer }
        }
        #if os(iOS)
        .listStyle(.insetGrouped).scrollDismissesKeyboard(.immediately)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .navigationTitle("Alle Mails durchsuchen")
        .task(id: Auftrag(anfrage: zentrale.anfrage, hoechstens: hoechstens, fassung: zentrale.fassung)) { await suchen() }
        .onChange(of: zentrale.anfrage) { hoechstens = 300 }
        .onAppear { zentrale.ausSuche = nil; if zentrale.anfrage.leer { imFeld = true } }
        .sheet(item: $einzeln) { m in EinzelView(mail: m) }
    }

    private func suchen() async {
        let a = zentrale.anfrage
        guard !a.leer, let speicher = zentrale.speicher else { ergebnis = nil; return }
        try? await Task.sleep(for: .milliseconds(250))
        if Task.isCancelled { return }
        laeuft = true
        let n = hoechstens
        let e = await Task.detached { Result { try speicher.suchen(a, hoechstens: n) } }.value
        if Task.isCancelled { return }
        laeuft = false
        switch e {
        case .success(let r): ergebnis = r; fehler = nil
        case .failure(let f): ergebnis = nil; fehler = f.localizedDescription
        }
    }

    private func merken() {
        let t = zentrale.anfrage.text.trimmingCharacters(in: .whitespaces)
        if !t.isEmpty { letzteRoh = ([t] + letzte.filter { $0 != t }).prefix(8).joined(separator: "\n") }
    }

    @ViewBuilder private func maske(_ a: Binding<Suchanfrage>) -> some View {
        HStack {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Suchwörter", text: a.text, prompt: Text("Suchwörter")).textFieldStyle(.plain).font(.title3)
                .focused($imFeld).onSubmit(merken).autocorrectionDisabled()
                #if os(iOS)
                .textInputAutocapitalization(.never).submitLabel(.search)
                #endif
            if laeuft { ProgressView().controlSize(.small) }
            if !a.wrappedValue.leer { Button { a.wrappedValue = Suchanfrage(); imFeld = true } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }.buttonStyle(.borderless).accessibilityLabel("Suche zurücksetzen").help("Suche und Filter zurücksetzen") }
        }
        Picker("Suchen in", selection: a.bereich) {
            Text("Überall").tag(Suchanfrage.Bereich.ueberall)
            Text("Betreff").tag(Suchanfrage.Bereich.betreff)
            Text("Text").tag(Suchanfrage.Bereich.text)
            Text("Anhänge").tag(Suchanfrage.Bereich.anhang)
        }.pickerStyle(.segmented)
        DisclosureGroup(isExpanded: $filterOffen) { filter(a) } label: {
            let n = a.wrappedValue.filterzahl
            Text(n == 0 ? "Filter" : "Filter (\(n) aktiv)").foregroundStyle(n == 0 ? Color.primary : .accentColor)
        }
    }

    @ViewBuilder private func filter(_ a: Binding<Suchanfrage>) -> some View {
        LabeledContent("Person") {
            TextField("Person", text: a.person, prompt: Text("Name oder Adresse")).labelsHidden().autocorrectionDisabled().multilineTextAlignment(.trailing)
                #if os(iOS)
                .textInputAutocapitalization(.never)
                #else
                .textFieldStyle(.roundedBorder).frame(maxWidth: 280)
                #endif
        }
        Picker("Richtung", selection: a.vonMir) {
            Text("Beide").tag(Bool?.none); Text("Erhalten").tag(Bool?.some(false)); Text("Von mir").tag(Bool?.some(true))
        }
        if zentrale.konten.count > 1 {
            Picker("Konto", selection: a.konto) {
                Text("Alle Konten").tag(String?.none)
                ForEach(zentrale.konten) { Text($0.titel).tag(String?.some($0.id)) }
            }
        }
        Tagwahl(titel: "Ab", tag: a.ab, vorgabe: Calendar.current.date(byAdding: .year, value: -1, to: Date())!)
        Tagwahl(titel: "Bis", tag: a.bis, vorgabe: Date())
        Toggle("Nur mit Anhang", isOn: a.nurAnhang)
        Toggle("Nur im Papierkorb", isOn: a.nurPapierkorb)
        Picker("Reihenfolge", selection: a.aeltesteZuerst) { Text("Neueste oben").tag(false); Text("Älteste oben").tag(true) }
    }

    @ViewBuilder private var hilfe: some View {
        if !letzte.isEmpty {
            Section("Zuletzt gesucht") {
                ForEach(letzte, id: \.self) { t in Button { zentrale.anfrage.text = t } label: { Label(t, systemImage: "clock") }.buttonStyle(.borderless) }
                Button("Liste leeren", role: .destructive) { letzteRoh = "" }.buttonStyle(.borderless)
            }
        }
        Section("So lässt sich suchen") {
            LabeledContent("waldhaus vertrag", value: "beide Wörter kommen vor")
            LabeledContent("\"bis Freitag\"", value: "genau diese Wortfolge")
            LabeledContent("vertrag -entwurf", value: "ohne das zweite Wort")
            LabeledContent("vertrag ODER angebot", value: "eines von beiden")
            Text("Wortteile werden mitgefunden: „kuchen“ findet auch „Apfelkuchen“. Groß- und Kleinschreibung sowie Umlautpunkte spielen keine Rolle.").font(.callout).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private var treffer: some View {
        let marken = zentrale.anfrage.marken
        Section {
            if let fehler { Text(fehler).foregroundStyle(.red) }
            if let e = ergebnis {
                if zentrale.textstand.mit < zentrale.textstand.alle {
                    Label("Von \(zentrale.textstand.alle.formatted()) Mails sind erst \(zentrale.textstand.mit.formatted()) mit Text durchsuchbar, vom Rest nur Betreff und Personen.", systemImage: "hourglass")
                        .font(.callout).foregroundStyle(.secondary)
                }
                if !e.nurAnfang.isEmpty {
                    Label("\(e.nurAnfang.map { "„\($0)“" }.joined(separator: ", ")) ist sehr kurz oder häufig und wird nur am Wortanfang gefunden.", systemImage: "info.circle").font(.callout).foregroundStyle(.secondary)
                }
                ForEach(e.mails) { m in
                    Button { merken(); if !zentrale.zeigeImVerlauf(m) { einzeln = m } } label: { Trefferzeile(mail: m, marken: marken) }.buttonStyle(.plain)
                        .contextMenu { Button("Nur diese Mail ansehen", systemImage: "envelope.open") { einzeln = m } }
                }
                if e.gesamt > e.mails.count { Button("Weitere zeigen (noch \((e.gesamt - e.mails.count).formatted()))") { hoechstens += 500 }.buttonStyle(.borderless) }
                if e.mails.isEmpty { Text("Nichts gefunden").foregroundStyle(.secondary) }
            }
        } header: { if let e = ergebnis { Text("\(e.gesamt.formatted()) Treffer") } }
    }
}

private struct Tagwahl: View {
    var titel: String
    @Binding var tag: Date?
    var vorgabe: Date
    var body: some View {
        LabeledContent(titel) {
            HStack {
                if tag != nil {
                    DatePicker(titel, selection: .init(get: { tag ?? vorgabe }, set: { tag = $0 }), displayedComponents: .date).labelsHidden()
                    Button { tag = nil } label: { Image(systemName: "xmark.circle.fill") }.buttonStyle(.borderless).accessibilityLabel("\(titel)-Datum entfernen")
                } else { Button("Datum wählen") { tag = vorgabe }.buttonStyle(.borderless) }
            }
        }
    }
}

private struct Trefferzeile: View {
    var mail: Mailzeile
    var marken: [String]
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Image(systemName: mail.vonMir ? "arrow.up.right" : "arrow.down.left").foregroundStyle(mail.vonMir ? Color.accentColor : .secondary).accessibilityLabel(mail.vonMir ? "Von mir" : "Erhalten")
                if mail.imPapierkorb { Label("Papierkorb", systemImage: "trash").foregroundStyle(Color.papierkorb).fontWeight(.semibold) }
                Text(markiert(mail.vonMir ? "Ich an " + mail.an.map(\.anzeige).joined(separator: ", ") : mail.von.anzeige, marken)).lineLimit(1)
                Spacer(minLength: 6)
                if !mail.aufbau.anhaenge.isEmpty { Image(systemName: "paperclip").accessibilityLabel("Mit Anhang") }
                Text(mail.datum.formatted(date: .abbreviated, time: .shortened))
            }.font(.caption).foregroundStyle(.secondary)
            Text(markiert(mail.titel, marken)).fontWeight(.medium).lineLimit(2)
            if let t = mail.text, !t.isEmpty { Text(markiert(Ausschnitt.bilden(t, marken), marken)).font(.callout).foregroundStyle(.secondary).lineLimit(3) }
            let a = mail.aufbau.anhaenge.map(\.titel).filter { n in marken.contains { n.localizedStandardContains($0) } }
            if !a.isEmpty { Label { Text(markiert(a.joined(separator: ", "), marken)) } icon: { Image(systemName: "paperclip") }.font(.caption).foregroundStyle(.secondary) }
        }
        .padding(.vertical, 3).frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
    }
}

/// Eine einzelne Mail, ohne Verlauf.
private struct EinzelView: View {
    @Environment(\.dismiss) private var schliessen
    var mail: Mailzeile
    @State private var offen = true
    var body: some View {
        NavigationStack {
            ScrollView { MailKarte(eintrag: Eintrag(mail), offen: $offen).padding() }
                .navigationTitle(mail.datum.formatted(date: .long, time: .shortened))
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { schliessen() } } }
        }
        #if os(macOS)
        .frame(width: 640, height: 520)
        #endif
    }
}
