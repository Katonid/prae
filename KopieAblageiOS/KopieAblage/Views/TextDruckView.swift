import PDFKit
import SwiftUI

/// Text drucken — etwa eine Antwort aus einem KI-Chat: einfügen, ergänzen,
/// Schrift und Größe wählen, Seiten ansehen, drucken oder ablegen.
struct TextDruckView: View {
    var schliessen: () -> Void

    @Environment(Ablage.self) private var ablage
    @AppStorage("textEntwurf") private var text = ""
    @AppStorage("bogen") private var bogen: Bogen = .a4
    @AppStorage("farbig") private var farbig = false
    @State private var g = TextEinstellungen.gestaltung

    enum Reiter: String, CaseIterable, Identifiable {
        case text, gestaltung, vorschau
        var id: String { rawValue }
        var titel: String {
            switch self {
            case .text: return "Text"
            case .gestaltung: return "Schrift"
            case .vorschau: return "Vorschau"
            }
        }
    }

    @State private var reiter: Reiter = .text
    @State private var seiten: [UIImage] = []
    @State private var pdf: Data?
    @State private var teilen: URL?
    @State private var druckt = false
    @State private var meldung: String?
    @State private var leerenFragen = false
    @FocusState private var schreibt: Bool

    /// Alles, was die Seiten verändert — für die Neuberechnung.
    private struct Stand: Equatable {
        var text: String
        var g: Textgestaltung
        var bogen: Bogen
    }

    var body: some View {
        NavigationStack {
            GeometryReader { geo in
                if geo.size.width > 760 {
                    HStack(spacing: 0) {
                        VStack(spacing: 0) {
                            Picker("Bereich", selection: $reiter) {
                                Text("Text").tag(Reiter.text)
                                Text("Schrift").tag(Reiter.gestaltung)
                            }
                            .pickerStyle(.segmented)
                            .padding(12)
                            if reiter == .gestaltung { gestaltung } else { editor }
                        }
                        .frame(width: min(460, geo.size.width * 0.48))
                        Divider()
                        vorschau
                    }
                    .onAppear { if reiter == .vorschau { reiter = .text } }
                } else {
                    VStack(spacing: 0) {
                        Picker("Bereich", selection: $reiter) {
                            ForEach(Reiter.allCases) { Text($0.titel).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        .padding(12)
                        switch reiter {
                        case .text: editor
                        case .gestaltung: gestaltung
                        case .vorschau: vorschau
                        }
                    }
                }
            }
            .navigationTitle("Text drucken")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Schließen") { schliessen() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Menu("Mehr", systemImage: "ellipsis.circle") {
                        Button("Als PDF ablegen", systemImage: "tray.and.arrow.down") { ablegen() }
                        if let teilen {
                            Button("PDF teilen", systemImage: "square.and.arrow.up") { Teilen.datei(teilen, anker: .obenRechts) }
                        }
                    }
                    .disabled(leer)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        Task { await drucken() }
                    } label: {
                        Label("Drucken", systemImage: "printer")
                    }
                    .buttonStyle(.glassProminent)
                    .disabled(leer || druckt)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Fertig") { schreibt = false }
                }
            }
            .overlay(alignment: .bottom) {
                if let meldung {
                    Label(meldung, systemImage: "checkmark.circle.fill")
                        .font(.subheadline.weight(.medium))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(.regularMaterial, in: Capsule())
                        .padding(.bottom, 20)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .task(id: Stand(text: text, g: g, bogen: bogen)) {
                try? await Task.sleep(for: .milliseconds(350))
                guard !Task.isCancelled else { return }
                neuSetzen()
            }
            .onChange(of: g) { _, neu in TextEinstellungen.gestaltung = neu }
            .confirmationDialog("Text leeren?", isPresented: $leerenFragen, titleVisibility: .visible) {
                Button("Leeren", role: .destructive) {
                    text = ""
                    g.ueberschrift = ""
                }
            }
        }
    }

    private var leer: Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && g.ueberschrift.trimmingCharacters(in: .whitespaces).isEmpty
    }

    // MARK: Text

    private var editor: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                PasteButton(payloadType: String.self) { eingefuegt in
                    guard let neu = eingefuegt.first else { return }
                    Task { @MainActor in
                        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            text = neu
                        } else {
                            text += (text.hasSuffix("\n") ? "\n" : "\n\n") + neu
                        }
                    }
                }
                .labelStyle(.titleAndIcon)
                .buttonBorderShape(.capsule)

                Spacer()

                Text("\(text.split(whereSeparator: \.isWhitespace).count) Wörter")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()

                Button("Leeren", systemImage: "trash") { leerenFragen = true }
                    .labelStyle(.iconOnly)
                    .disabled(text.isEmpty)
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 8)

            TextField("Überschrift (frei lassen, wenn keine)", text: $g.ueberschrift)
                .font(.headline)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(Color(.secondarySystemGroupedBackground))

            Divider()

            ZStack(alignment: .topLeading) {
                TextEditor(text: $text)
                    .font(.body)
                    .focused($schreibt)
                    .scrollContentBackground(.hidden)
                    .padding(.horizontal, 11)
                if text.isEmpty {
                    Text("Text hier einfügen oder schreiben.\n\nAus einem KI-Chat: Antwort kopieren und oben auf „Einsetzen“ tippen. Zeichen wie **fett**, # Überschrift oder - Aufzählung werden beim Drucken umgesetzt.")
                        .foregroundStyle(.tertiary)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .allowsHitTesting(false)
                }
            }
            .background(Color(.secondarySystemGroupedBackground))
        }
        .background(Color(.systemGroupedBackground))
    }

    // MARK: Gestaltung

    private var gestaltung: some View {
        Form {
            Section("Schrift") {
                Picker("Schriftart", selection: $g.schrift) {
                    ForEach(Schriftwahl.allCases) { s in
                        Text(s.titel)
                            .font(Font(Textdruck.schrift(s, groesse: 17)))
                            .tag(s)
                    }
                }
                .pickerStyle(.navigationLink)

                VStack(alignment: .leading, spacing: 6) {
                    Stepper(value: $g.groesse, in: Textgestaltung.groesseBereich, step: 1) {
                        Text("Größe \(Int(g.groesse)) pt").monospacedDigit()
                    }
                    Slider(value: $g.groesse, in: Textgestaltung.groesseBereich, step: 1)
                    Text("Beispiel: So groß steht der Text auf dem Papier.")
                        .font(Font(Textdruck.schrift(g.schrift, groesse: CGFloat(g.groesse))))
                        .lineLimit(2)
                }

                Picker("Zeilenabstand", selection: $g.zeilenabstand) {
                    Text("eng").tag(1.0)
                    Text("normal").tag(1.2)
                    Text("weit").tag(1.5)
                    Text("doppelt").tag(2.0)
                }
                Toggle("Blocksatz", isOn: $g.blocksatz)
            }

            Section {
                Toggle("Datum unter die Überschrift", isOn: $g.datum)
                Toggle("Seitenzahlen", isOn: $g.seitenzahlen)
                Toggle("Markdown umsetzen", isOn: $g.markdown)
            } header: {
                Text("Inhalt")
            } footer: {
                Text("„Markdown umsetzen“ macht aus **fett** fetten Text, aus # Titel eine Überschrift und aus - Punkt eine Aufzählung – so, wie KI-Chats ihre Antworten schreiben. Aus: Der Text wird Zeichen für Zeichen gedruckt.")
            }

            Section("Seite") {
                Picker("Rand", selection: $g.rand) {
                    Text("schmal").tag(12.0)
                    Text("normal").tag(20.0)
                    Text("breit").tag(25.0)
                    Text("sehr breit").tag(30.0)
                }
                Picker("Papier", selection: $bogen) {
                    ForEach(Bogen.allCases) { Text($0.titel).tag($0) }
                }
                Toggle("Farbig drucken", isOn: $farbig)
            }

            Section {
                Button("Auf Standard zurücksetzen") {
                    let titel = g.ueberschrift
                    g = Textgestaltung()
                    g.ueberschrift = titel
                }
            }
        }
    }

    // MARK: Vorschau

    private var vorschau: some View {
        ScrollView {
            LazyVStack(spacing: 18) {
                if leer {
                    ContentUnavailableView("Noch kein Text", systemImage: "text.alignleft",
                                           description: Text("Füge oben einen Text ein."))
                        .padding(.top, 40)
                } else {
                    ForEach(Array(seiten.enumerated()), id: \.offset) { i, bild in
                        VStack(spacing: 4) {
                            Image(uiImage: bild)
                                .resizable()
                                .scaledToFit()
                                .background(.white)
                                .shadow(color: .black.opacity(0.2), radius: 6, y: 2)
                            Text("Seite \(i + 1) von \(seiten.count)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: 520)
                    }
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity)
        }
        .background(Color(.systemGroupedBackground))
    }

    // MARK: Arbeit

    private var titel: String {
        let t = g.ueberschrift.trimmingCharacters(in: .whitespaces)
        return t.isEmpty ? Textsatz.titelvorschlag(text) : t
    }

    private func neuSetzen() {
        guard !leer else {
            seiten = []
            pdf = nil
            teilen = nil
            return
        }
        let daten = Textdruck.pdf(text, g, bogen: bogen)
        pdf = daten
        if let d = PDFDocument(data: daten) {
            seiten = (0..<d.pageCount).compactMap { i in
                guard let s = d.page(at: i) else { return nil }
                let r = s.bounds(for: .mediaBox)
                return s.thumbnail(of: CGSize(width: 900, height: 900 * r.height / max(r.width, 1)), for: .mediaBox)
            }
        }
        // Für „Teilen" eine Datei mit gutem Namen.
        let name = Textwerkzeuge.bereinigt(titel).isEmpty ? "Text" : Textwerkzeuge.bereinigt(titel)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name).appendingPathExtension("pdf")
        if (try? daten.write(to: url, options: .atomic)) != nil { teilen = url }
    }

    private func drucken() async {
        schreibt = false
        if pdf == nil { neuSetzen() }
        guard let pdf else { return }
        druckt = true
        _ = await Druckwerk.drucken(pdf, name: titel, bogen: bogen, farbig: farbig)
        druckt = false
    }

    private func ablegen() {
        if pdf == nil { neuSetzen() }
        guard let pdf else { return }
        let name = Textwerkzeuge.dateiname(name: titel, datum: UserDefaults.standard.object(forKey: "datumVoran") as? Bool ?? true ? Date() : nil)
        if (try? ablage.sichern(pdf, name: name)) != nil {
            withAnimation { meldung = "In der Ablage" }
            Task {
                try? await Task.sleep(for: .seconds(1.8))
                withAnimation { meldung = nil }
            }
        }
    }
}

/// Gemerkte Textgestaltung (je Gerät).
enum TextEinstellungen {
    static var gestaltung: Textgestaltung {
        get {
            guard let d = UserDefaults.standard.data(forKey: "textGestaltung"),
                  let g = try? JSONDecoder().decode(Textgestaltung.self, from: d) else { return Textgestaltung() }
            return g
        }
        set { UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: "textGestaltung") }
    }
}
