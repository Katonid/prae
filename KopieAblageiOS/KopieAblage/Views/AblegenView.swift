import SwiftUI
import UniformTypeIdentifiers

/// Zweiter Schritt: die Seiten als durchsuchbares PDF ablegen.
struct AblegenView: View {
    let sitzung: Sitzung
    var fertig: () -> Void

    @Environment(Ablage.self) private var ablage
    @Environment(\.dismiss) private var dismiss
    @AppStorage("datumVoran") private var datumVoran = true

    @State private var name = ""
    @State private var schritt: Int?
    @State private var ergebnis: URL?
    @State private var fehler: String?
    @State private var exportieren = false
    @State private var gelandet = false
    @State private var ersetzen = true
    @State private var zielordner = ""
    @State private var vorschlag: Ordnervorschlag.Vorschlag?
    @State private var vonHand = false
    @State private var ordnerWaehlen = false
    /// Datum vorn im Namen: aus dem Dokument erkannt, sonst heute.
    @State private var datum = Date()
    @State private var datumErkannt = false
    @State private var datumVonHand = false

    /// Nachbearbeitet und ersetzt: Der alte Name trägt sein Datum schon.
    private var ersetzt: Ablagedokument? { ersetzen ? sitzung.ersetzt : nil }

    private var dateiname: String {
        if ersetzt != nil { return Textwerkzeuge.dateiname(name: name, datum: nil) }
        return Textwerkzeuge.dateiname(name: name, datum: datumVoran ? datum : nil)
    }

    var body: some View {
        NavigationStack {
            Form {
                if let ergebnis {
                    erledigt(ergebnis)
                } else {
                    Section {
                        TextField("Name", text: $name, prompt: Text("z. B. Quittung Baumarkt"))
                            .textInputAutocapitalization(.sentences)
                            .submitLabel(.done)
                        if let alt = sitzung.ersetzt {
                            Toggle(isOn: $ersetzen) {
                                Label("„\(alt.name)“ ersetzen", systemImage: "arrow.triangle.2.circlepath")
                            }
                        }
                        if ersetzt == nil {
                            Toggle("Datum voranstellen", isOn: $datumVoran)
                            if datumVoran {
                                DatePicker(selection: Binding(get: { datum }, set: { datum = $0; datumVonHand = true }),
                                           in: ...Date().addingTimeInterval(7 * 86_400), displayedComponents: .date) {
                                    Label {
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text("Datum")
                                            Text(datumHinweis)
                                                .font(.caption)
                                                .foregroundStyle(ausDokument ? Farbe.griff : Color.secondary)
                                        }
                                    } icon: {
                                        Image(systemName: ausDokument ? "text.viewfinder" : "calendar")
                                    }
                                }
                            }
                        }
                    } header: {
                        Text("Name")
                    } footer: {
                        Text("Datei: \(dateiname).pdf")
                    }

                    if ersetzt == nil {
                        ordnerBereich
                    }

                    Section {
                        ForEach(Array(sitzung.seiten.enumerated()), id: \.element.id) { i, s in
                            HStack(spacing: 12) {
                                Image(uiImage: s.anzeige)
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: 34, height: 44)
                                VStack(alignment: .leading) {
                                    Text("Seite \(i + 1)")
                                    Text("\(s.format == .eigen ? "Eigene Größe" : s.format.titel) · \(Int(s.originalBreite.rounded())) × \(Int(s.originalHoehe.rounded())) mm")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                if let schritt {
                                    if schritt > i {
                                        Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                                    } else if schritt == i {
                                        ProgressView()
                                    }
                                }
                            }
                        }
                    } header: {
                        Text("Seiten")
                    } footer: {
                        Text("Der Text wird auf dem Gerät erkannt und unsichtbar über das Bild gelegt: Im PDF lässt er sich markieren, kopieren und durchsuchen – auch in der Dateien-App. Jede Seite behält ihre Originalgröße.")
                    }

                    if let fehler {
                        Section {
                            Label(fehler, systemImage: "exclamationmark.triangle").foregroundStyle(.red)
                        }
                    }
                }
            }
            .navigationTitle(ergebnis == nil ? "Ablegen" : "Abgelegt")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if ergebnis == nil {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Abbrechen") { dismiss() }
                            .disabled(schritt != nil)
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Ablegen") { Task { await ablegen() } }
                            .disabled(schritt != nil)
                    }
                }
            }
            .interactiveDismissDisabled(schritt != nil)
            .fileExporter(isPresented: $exportieren,
                          document: ergebnis.flatMap { try? PDFDatei(url: $0) },
                          contentType: .pdf,
                          defaultFilename: dateiname) { _ in }
        }
        .onAppear {
            if name.isEmpty { name = sitzung.ersetzt?.name ?? sitzung.namensvorschlag }
            vorschlagen()
            datumLesen()
        }
        // Der schnelle Text kommt evtl. erst nach dem Öffnen.
        .onChange(of: sitzung.seiten.map(\.schnelltext.count)) { _, _ in datumLesen() }
        // Die Texte der Ablage werden nach und nach gelesen — der Vorschlag
        // kann also noch kommen, solange man nicht selbst gewählt hat.
        .onChange(of: ablage.texte.count) { _, _ in vorschlagen() }
        .sheet(isPresented: $ordnerWaehlen) {
            OrdnerWahl(titel: "Ablegen in", aktuell: zielordner, aktuellWaehlbar: true) { o in
                vonHand = true
                withAnimation { zielordner = o }
            }
            .environment(ablage)
        }
    }

    private var ordnerBereich: some View {
        Section {
            Button {
                ordnerWaehlen = true
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: zielordner.isEmpty ? "tray.full.fill" : "folder.fill")
                        .foregroundStyle(zielordner.isEmpty ? Farbe.blau : Farbe.bernstein)
                    Text(Ordnerpfad.anzeige(zielordner))
                        .foregroundStyle(.primary)
                    Spacer()
                    if let vorschlag, vorschlag.ordner == zielordner {
                        Text("Vorschlag")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Farbe.griff)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Farbe.bernstein.opacity(0.18), in: Capsule())
                    }
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
            }
        } header: {
            Text("Ordner")
        } footer: {
            if let vorschlag, vorschlag.ordner == zielordner, !vorschlag.woerter.isEmpty {
                Text("Wie andere Belege mit \(Self.zitiert(vorschlag.woerter)) in diesem Ordner.")
            } else if ablage.ordnerListe.isEmpty {
                Text("Ordner legst du hier beim Wählen an – oder auf der Startseite mit dem Ordner-Knopf. Sie erscheinen genau so in iCloud Drive.")
            }
        }
    }

    private var ausDokument: Bool { datumErkannt && !datumVonHand }

    private var datumHinweis: String {
        if ausDokument { return "aus dem Dokument gelesen" }
        return datumVonHand ? "selbst gewählt" : "heute – im Dokument keins gefunden"
    }

    /// Das Datum des Schreibens übernehmen (Wunsch des Nutzers, 1.0.8),
    /// solange man es nicht selbst geändert hat.
    private func datumLesen() {
        guard !datumVonHand, sitzung.ersetzt == nil else { return }
        if let d = sitzung.belegdatum {
            datum = d
            datumErkannt = true
        }
    }

    /// „a“, „b“ — deutsche Anführungszeichen um jedes Wort.
    private static func zitiert(_ woerter: [String]) -> String {
        woerter.map { "\u{201E}" + $0 + "\u{201C}" }.joined(separator: ", ")
    }

    /// Lernt aus der Ablage: Wo liegen Belege mit denselben seltenen Wörtern
    /// (Absender, Kundennummer …)? Nur ein klarer Fall wird vorgeschlagen.
    private func vorschlagen() {
        guard !vonHand, sitzung.ersetzt == nil else { return }
        let text = ([name] + sitzung.seiten.flatMap { $0.schnelltext.map(\.text) }).joined(separator: " ")
        let neu = ablage.ordnervorschlag(fuer: text)
        guard neu != vorschlag else { return }
        vorschlag = neu
        withAnimation { zielordner = neu?.ordner ?? "" }
    }

    @ViewBuilder
    private func erledigt(_ url: URL) -> some View {
        Section {
            VStack(spacing: 12) {
                ZStack {
                    Funkenregen()
                    Markenzeichen(groesse: 120, fallen: gelandet ? 1 : 0)
                }
                .frame(height: 140)
                .onAppear {
                    withAnimation(.spring(response: 0.7, dampingFraction: 0.6)) { gelandet = true }
                }
                Text("Abgelegt")
                    .font(.title2.bold())
                Text(url.deletingPathExtension().lastPathComponent)
                    .font(.headline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Label(ablage.inWolke ? "In iCloud Drive › Kopie & Ablage\(ordnerZusatz) – auf all deinen Geräten."
                                     : "In der Dateien-App unter „Auf meinem iPhone › Kopie & Ablage\(ordnerZusatz)“.",
                      systemImage: ablage.inWolke ? "checkmark.icloud" : "iphone")
                    .font(.caption)
                    .foregroundStyle(ablage.inWolke ? Farbe.blau : .secondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
        }
        .sensoryFeedback(.success, trigger: gelandet)
        Section {
            Button {
                Task { await Teilen.pdf(url, name: url.deletingPathExtension().lastPathComponent) }
            } label: {
                Label("Teilen oder senden", systemImage: "square.and.arrow.up")
            }
            Button {
                exportieren = true
            } label: {
                Label("Zusätzlich in Dateien sichern …", systemImage: "folder")
            }
        } footer: {
            Text("Etwa auf einem Netzlaufwerk oder in einem anderen Ordner.")
        }
        Section {
            Button {
                // Schließt auch die Vorschau darunter — zurück zur Startseite.
                fertig()
            } label: {
                Text("Fertig").frame(maxWidth: .infinity).fontWeight(.semibold)
            }
        }
    }

    private var ordnerZusatz: String {
        guard let ergebnis, let d = ablage.dokumente.first(where: { $0.url == ergebnis }), !d.ordner.isEmpty else { return "" }
        return " › " + Ordnerpfad.anzeige(d.ordner)
    }

    private func ablegen() async {
        fehler = nil
        var seiten: [Ablageseite] = []
        for (i, s) in sitzung.seiten.enumerated() {
            schritt = i
            let bild = await s.fertigesBild()
            // Gelesen wird am UNGEFILTERTEN Bild — ein harter
            // Schwarzweiß-Filter kann dünne Schrift verschlucken. Die Lage
            // der Wörter ist dieselbe.
            let zeilen = await Texterkennung.erkennen(s.original, genau: true)
            seiten.append(Ablageseite(bild: bild, breiteMM: s.originalBreite, hoeheMM: s.originalHoehe, zeilen: zeilen))
        }
        schritt = seiten.count
        let titel = dateiname
        let kennung = (ersetzt != nil ? sitzung.ersetztKennung : nil) ?? UUID().uuidString
        let daten = await Task.detached(priority: .userInitiated) {
            PDFBau.durchsuchbar(seiten, titel: titel, kennung: kennung)
        }.value
        // Die ganzen, ungefilterten Fotos dazu — für späteres vollständiges
        // Nachbearbeiten. Scheitert das, ist das PDF trotzdem abgelegt.
        let originale = sitzung.seiten.map { s in
            (foto: s.quelle, angaben: Originalangaben(ecken: s.ecken, einstellung: s.einstellung,
                                                      breiteMM: s.originalBreite, hoeheMM: s.originalHoehe))
        }
        let basis = ablage.originaleOrdner
        do {
            if let alt = ersetzt {
                ergebnis = try ablage.ersetzen(alt, mit: daten, name: titel)
            } else {
                ergebnis = try ablage.sichern(daten, name: titel, in: zielordner)
            }
            sitzung.abgelegt = ergebnis
            try? await Originale.sichern(originale, kennung: kennung, basis: basis)
        } catch {
            fehler = "Konnte nicht gespeichert werden: \(error.localizedDescription)"
        }
        schritt = nil
    }
}

/// Ein PDF für „In Dateien sichern".
struct PDFDatei: FileDocument {
    static var readableContentTypes: [UTType] { [.pdf] }
    var daten: Data

    init(url: URL) throws { daten = try Data(contentsOf: url) }

    init(configuration: ReadConfiguration) throws {
        daten = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: daten)
    }
}
