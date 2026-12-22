import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// Nach dem Scannen: Druckvorschau mit Bild- und Lageeinstellungen,
/// dann Drucken — und danach die Frage, ob abgelegt werden soll.
struct BearbeitenView: View {
    @Bindable var sitzung: Sitzung
    /// Gleich mit der Seitenübersicht beginnen („Seiten ordnen" eines
    /// abgelegten Dokuments).
    var seitenZuerst = false
    var schliessen: () -> Void

    @Environment(Ablage.self) private var ablage
    @AppStorage("farbig") private var farbig = false
    @AppStorage("nachDruckFragen") private var nachDruckFragen = true

    enum Reiter: String, CaseIterable, Identifiable {
        case lage, bild
        var id: String { rawValue }
        var titel: String { self == .lage ? "Größe & Lage" : "Bild" }
    }

    @State private var reiter: Reiter = .lage
    @State private var druckt = false
    @State private var nachDruck = false
    @State private var ablegenOffen = false
    @State private var verwerfenFragen = false
    @State private var scannerOffen = false
    @State private var fotoAuswahl: [PhotosPickerItem] = []
    @State private var eckenSeite: Scanseite?
    @State private var seitenOffen = false
    @State private var seitenErgebnis: SeitenView.Ergebnis?
    @State private var uebersichtGezeigt = false
    @State private var gezogen: Scanseite?

    var body: some View {
        NavigationStack {
            GeometryReader { geo in
                let breit = geo.size.width > geo.size.height * 1.15 && geo.size.width > 700
                if let seite = sitzung.aktuelle {
                    if breit {
                        HStack(spacing: 0) {
                            VStack(spacing: 0) {
                                vorschau(seite)
                                seitenleiste
                            }
                            Divider()
                            einstellungen(seite)
                                .frame(width: 380)
                        }
                    } else {
                        VStack(spacing: 0) {
                            vorschau(seite)
                                .frame(minHeight: geo.size.height * 0.45)
                            seitenleiste
                            einstellungen(seite)
                                .frame(height: min(320, geo.size.height * 0.42))
                        }
                    }
                } else {
                    ContentUnavailableView("Keine Seiten", systemImage: "doc",
                                           description: Text("Scanne eine Seite oder wähle ein Foto."))
                }
            }
            .navigationTitle(titel)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { leiste }
            .task(id: sitzung.aktuelle?.einstellung) {
                // Kurz warten: Beim Ziehen eines Reglers kommt sonst jede
                // Zwischenstellung einzeln an die Reihe.
                try? await Task.sleep(for: .milliseconds(80))
                guard !Task.isCancelled else { return }
                await sitzung.aktuelle?.anzeigeErneuern()
            }
            .overlay {
                if druckt {
                    ProgressView("Druck wird vorbereitet …")
                        .padding(20)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
                }
            }
            .confirmationDialog("Als Dokument ablegen?", isPresented: $nachDruck, titleVisibility: .visible) {
                Button("Ablegen mit Texterkennung …") { ablegenOffen = true }
                Button("Nicht ablegen – fertig") { schliessen() }
                Button("Weiter bearbeiten", role: .cancel) {}
            } message: {
                Text("Die Seiten werden als PDF gespeichert, in dem der Text erkannt ist – markierbar, kopierbar und durchsuchbar.")
            }
            .confirmationDialog("Scan verwerfen?", isPresented: $verwerfenFragen, titleVisibility: .visible) {
                Button("Verwerfen", role: .destructive) { schliessen() }
            } message: {
                Text("Die gescannten Seiten werden nicht gespeichert.")
            }
            // Bildschirmfüllend (Rückmeldung des Nutzers 1.0.6: als Blatt
            // auf dem iPad zu klein, viel Platz verschenkt).
            .fullScreenCover(isPresented: $seitenOffen, onDismiss: nachUebersicht) {
                SeitenView(sitzung: sitzung) { e in
                    seitenErgebnis = e
                    seitenOffen = false
                }
            }
            .onAppear {
                if seitenZuerst, !uebersichtGezeigt {
                    uebersichtGezeigt = true
                    seitenOffen = true
                }
            }
            .fullScreenCover(item: $eckenSeite) { s in
                EckenView(seite: s, bogen: sitzung.bogen) { eckenSeite = nil }
            }
            .sheet(isPresented: $ablegenOffen) {
                AblegenView(sitzung: sitzung) { schliessen() }
                    .environment(ablage)
            }
            .fullScreenCover(isPresented: $scannerOffen) {
                ScanAnsicht { seiten in
                    scannerOffen = false
                    Task { await sitzung.hinzufuegen(eingang: seiten) }
                } abbruch: {
                    scannerOffen = false
                }
            }
            .onChange(of: fotoAuswahl) { _, auswahl in
                guard !auswahl.isEmpty else { return }
                Task {
                    let bilder = await Fotoleser.bilder(auswahl)
                    fotoAuswahl = []
                    await sitzung.hinzufuegen(eingang: bilder)
                }
            }
        }
    }

    /// Was nach dem Schließen der Seitenübersicht geschehen soll.
    private func nachUebersicht() {
        defer { seitenErgebnis = nil }
        switch seitenErgebnis {
        case let .zeigen(s):
            sitzung.auswahl = s.id
        case let .ecken(s):
            sitzung.auswahl = s.id
            eckenSeite = s
        case .ablegen:
            ablegenOffen = true
        case .schliessen, nil:
            break
        }
    }

    /// Die Druckvorschau mit dem Knopf „Ecken" oben rechts.
    private func vorschau(_ seite: Scanseite) -> some View {
        Bogenvorschau(seite: seite, bogen: sitzung.bogen)
            .overlay(alignment: .topTrailing) {
                Button {
                    eckenSeite = seite
                } label: {
                    Label("Ecken", systemImage: "crop")
                        .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.glass)
                .disabled(!seite.bereit)
                .padding(12)
                .accessibilityHint("Die Ecken des Blattes nachträglich verschieben und neu gerade ziehen")
            }
    }

    private var titel: String {
        guard let i = sitzung.aktuellerIndex else { return "Vorschau" }
        return sitzung.seiten.count > 1 ? "Seite \(i + 1) von \(sitzung.seiten.count)" : "Druckvorschau"
    }

    @ToolbarContentBuilder
    private var leiste: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button("Abbrechen") { verwerfenFragen = true }
        }
        ToolbarItem(placement: .primaryAction) {
            Button("Ablegen", systemImage: "tray.and.arrow.down") { ablegenOffen = true }
                .disabled(sitzung.seiten.isEmpty || !sitzung.alleBereit)
        }
        ToolbarItem(placement: .confirmationAction) {
            Button {
                Task { await drucken() }
            } label: {
                Label("Drucken", systemImage: "printer")
            }
            .buttonStyle(.glassProminent)
            .disabled(sitzung.seiten.isEmpty || !sitzung.alleBereit || druckt)
        }
    }

    // MARK: Seitenleiste

    private var seitenleiste: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                Button {
                    seitenOffen = true
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: "square.grid.2x2")
                            .font(.title3)
                        Text("Seiten")
                            .font(.caption2.weight(.medium))
                    }
                    .frame(width: 56, height: 66)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 6))
                }
                .buttonStyle(.plain)
                .accessibilityHint("Reihenfolge ändern, Seiten löschen oder hinzufügen")

                ForEach(Array(sitzung.seiten.enumerated()), id: \.element.id) { i, s in
                    Button {
                        sitzung.auswahl = s.id
                    } label: {
                        Image(uiImage: s.anzeige)
                            .resizable()
                            .scaledToFit()
                            .frame(height: 66)
                            .frame(minWidth: 36)
                            .opacity(gezogen?.id == s.id ? 0.35 : 1)
                            .overlay(alignment: .bottomTrailing) {
                                Text("\(i + 1)")
                                    .font(.caption2.bold())
                                    .padding(.horizontal, 4)
                                    .background(.thinMaterial, in: Capsule())
                                    .padding(2)
                            }
                            .overlay(RoundedRectangle(cornerRadius: 3)
                                .stroke(s.id == sitzung.aktuelle?.id ? Color.accentColor : Color.gray.opacity(0.3),
                                        lineWidth: s.id == sitzung.aktuelle?.id ? 2.5 : 1))
                    }
                    .buttonStyle(.plain)
                    // Gedrückt halten und ziehen: Reihenfolge direkt in der
                    // Leiste ändern (Wunsch des Nutzers, 1.0.6).
                    .onDrag {
                        gezogen = s
                        return NSItemProvider(object: s.id.uuidString as NSString)
                    } preview: {
                        Image(uiImage: s.anzeige).resizable().scaledToFit().frame(height: 110)
                    }
                    .onDrop(of: [.text], delegate: Umsortieren(ziel: s, sitzung: sitzung, gezogen: $gezogen))
                    .contextMenu {
                        Button("Nach vorn", systemImage: "arrow.left") { sitzung.verschieben(s, um: -1) }
                            .disabled(i == 0)
                        Button("Nach hinten", systemImage: "arrow.right") { sitzung.verschieben(s, um: 1) }
                            .disabled(i == sitzung.seiten.count - 1)
                        Button("Ecken anpassen", systemImage: "crop") {
                            sitzung.auswahl = s.id
                            eckenSeite = s
                        }
                        Divider()
                        Button("Seite entfernen", systemImage: "trash", role: .destructive) { sitzung.entfernen(s) }
                    }
                }

                Menu {
                    Button("Weitere Seite scannen", systemImage: "doc.viewfinder") { scannerOffen = true }
                        .disabled(!ScanAnsicht.verfuegbar)
                    PhotosPicker(selection: $fotoAuswahl, maxSelectionCount: 20, matching: .images) {
                        Label("Aus Fotos", systemImage: "photo.on.rectangle")
                    }
                } label: {
                    Image(systemName: "plus")
                        .font(.title3)
                        .frame(width: 44, height: 66)
                        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 6))
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .animation(.snappy, value: sitzung.seiten.map(\.id))
        }
        // Losgelassen neben den Seiten: Ziehen beenden.
        .onDrop(of: [.text], isTargeted: nil) { _ in
            gezogen = nil
            return true
        }
        .background(Color(.systemGroupedBackground))
    }

    // MARK: Einstellungen

    private func einstellungen(_ seite: Scanseite) -> some View {
        VStack(spacing: 0) {
            Picker("Bereich", selection: $reiter) {
                ForEach(Reiter.allCases) { Text($0.titel).tag($0) }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)

            ScrollView {
                Group {
                    switch reiter {
                    case .lage: LagePanel(seite: seite, sitzung: sitzung, farbig: $farbig)
                    case .bild: BildPanel(seite: seite, sitzung: sitzung) { eckenSeite = seite }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 16)
            }
        }
        .background(Color(.secondarySystemGroupedBackground))
    }

    // MARK: Drucken

    private func drucken() async {
        druckt = true
        var teile: [(bild: UIImage, lage: Lage)] = []
        for s in sitzung.seiten {
            teile.append((bild: await s.fertigesBild(), lage: s.lage))
        }
        let pdf = Druckwerk.boegen(teile, bogen: sitzung.bogen)
        druckt = false
        let gedruckt = await Druckwerk.drucken(pdf, name: sitzung.namensvorschlag, bogen: sitzung.bogen, farbig: farbig)
        if gedruckt && nachDruckFragen {
            // Der Druckdialog muss erst ganz weg sein.
            try? await Task.sleep(for: .milliseconds(400))
            nachDruck = true
        }
    }
}

// MARK: - Größe & Lage

private struct LagePanel: View {
    @Bindable var seite: Scanseite
    @Bindable var sitzung: Sitzung
    @Binding var farbig: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Originalgröße
            VStack(alignment: .leading, spacing: 8) {
                Text("Originalgröße des Belegs").font(.subheadline.weight(.semibold))
                Menu {
                    Section("Belege") {
                        ForEach(Papierformat.allCases.filter { $0 != .eigen && !$0.istFoto }) { f in
                            formatKnopf(f)
                        }
                    }
                    Section("Fotoabzüge") {
                        ForEach(Papierformat.allCases.filter(\.istFoto)) { f in
                            formatKnopf(f)
                        }
                    }
                } label: {
                    HStack {
                        Image(systemName: "ruler")
                        VStack(alignment: .leading, spacing: 1) {
                            Text(seite.format.titel).fontWeight(.medium)
                            Text("\(Int(seite.originalBreite.rounded())) × \(Int(seite.originalHoehe.rounded())) mm")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.up.chevron.down").font(.caption)
                    }
                    .padding(10)
                    .background(Color(.tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)

                if let s = seite.schaetzung, s.format == seite.format {
                    Label(s.grund, systemImage: s.sicher ? "checkmark.seal" : "questionmark.circle")
                        .font(.caption)
                        .foregroundStyle(s.sicher ? Color.secondary : Color.orange)
                }

                Stepper(value: Binding(
                    get: { seite.originalBreite },
                    set: { seite.originalBreiteSetzen($0, bogen: sitzung.bogen) }
                ), in: 20...600, step: 1) {
                    Text("Breite \(Int(seite.originalBreite.rounded())) mm")
                        .monospacedDigit()
                }
                .font(.subheadline)
            }

            Divider()

            // Auf dem Blatt
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Auf dem Blatt").font(.subheadline.weight(.semibold))
                    Spacer()
                    Text("\(seite.massstab) %")
                        .monospacedDigit()
                        .foregroundStyle(seite.massstab == 100 ? Color.green : Color.orange)
                }
                Slider(value: Binding(
                    get: { Double(seite.massstab) },
                    set: { p in
                        seite.lage = Seitenlage.mitBreite(seite.lage, breite: seite.originalBreite * p / 100, auf: sitzung.bogen)
                    }
                ), in: 20...200, step: 1) {
                    Text("Maßstab")
                } minimumValueLabel: {
                    Image(systemName: "minus.magnifyingglass")
                } maximumValueLabel: {
                    Image(systemName: "plus.magnifyingglass")
                }

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    knopf("Originalgröße", "1.magnifyingglass") { seite.originalgroesse(bogen: sitzung.bogen) }
                    knopf("Einpassen", "arrow.down.right.and.arrow.up.left") {
                        seite.lage = Seitenlage.eingepasst(breite: seite.lage.breite, hoehe: seite.lage.hoehe,
                                                           auf: sitzung.bogen, rand: Seitenlage.druckrand)
                    }
                    knopf("Mittig", "align.horizontal.center") {
                        seite.lage = Seitenlage.zentriert(breite: seite.lage.breite, hoehe: seite.lage.hoehe, auf: sitzung.bogen)
                    }
                    knopf("Oben links", "arrow.up.left") {
                        seite.lage.x = Seitenlage.druckrand
                        seite.lage.y = Seitenlage.druckrand
                    }
                }

                if Seitenlage.angeschnitten(seite.lage, auf: sitzung.bogen) {
                    Label("Ein Teil liegt im Druckrand (rund 4 mm) oder neben dem Blatt und fehlt im Ausdruck. „Einpassen“ verkleinert die Seite gerade so weit, dass alles gedruckt wird.",
                          systemImage: "exclamationmark.triangle")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }

                Text("Ziehen verschiebt die Seite, zwei Finger ändern die Größe, Doppeltipp setzt sie mittig.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Divider()

            // Papier und Druck
            VStack(alignment: .leading, spacing: 8) {
                Text("Papier im Drucker").font(.subheadline.weight(.semibold))
                Picker("Papier", selection: Binding(get: { sitzung.bogen }, set: { sitzung.bogenSetzen($0) })) {
                    ForEach(Bogen.allCases) { Text($0.titel).tag($0) }
                }
                .pickerStyle(.segmented)
                Toggle("Farbig drucken", isOn: $farbig)
                    .font(.subheadline)
                if sitzung.seiten.count > 1 {
                    Text("Jede gescannte Seite kommt auf ein eigenes Blatt. Größe und Lage stellst du je Seite ein.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.top, 4)
    }

    private func formatKnopf(_ f: Papierformat) -> some View {
        Button {
            seite.formatSetzen(f, bogen: sitzung.bogen)
        } label: {
            Text(f.titel)
            Text(f.hinweis)
        }
    }

    private func knopf(_ titel: String, _ symbol: String, aktion: @escaping () -> Void) -> some View {
        Button {
            withAnimation(.snappy) { aktion() }
        } label: {
            Label(titel, systemImage: symbol)
                .font(.subheadline)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
    }
}

// MARK: - Bild

private struct BildPanel: View {
    @Bindable var seite: Scanseite
    @Bindable var sitzung: Sitzung
    var eckenAnpassen: () -> Void
    @State private var gemerkt = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Button(action: eckenAnpassen) {
                Label("Ecken anpassen und neu gerade ziehen", systemImage: "crop")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .disabled(!seite.bereit)
            if seite.vonFoto {
                Button {
                    Task { await seite.fassungWechseln(bogen: sitzung.bogen) }
                } label: {
                    Label(seite.istGeradeGezogen ? "Ganzes Foto zeigen" : "Blatt gerade ziehen",
                          systemImage: seite.istGeradeGezogen ? "photo" : "doc.viewfinder")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .disabled(!seite.bereit)
                Text(seite.istGeradeGezogen
                     ? "Auf dem Foto wurde ein Blatt erkannt und gerade gezogen."
                     : "Das ganze Foto, ohne Zuschnitt.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Bildstil.allCases) { stil in
                        Button {
                            seite.einstellung.stil = stil
                        } label: {
                            VStack(spacing: 4) {
                                Image(systemName: stil.symbol).font(.title3)
                                Text(stil.titel).font(.caption)
                            }
                            .frame(width: 84, height: 58)
                            .background(seite.einstellung.stil == stil ? Color.accentColor.opacity(0.18) : Color(.tertiarySystemGroupedBackground),
                                        in: RoundedRectangle(cornerRadius: 10))
                            .overlay(RoundedRectangle(cornerRadius: 10)
                                .stroke(seite.einstellung.stil == stil ? Color.accentColor : .clear, lineWidth: 1.5))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            Text(seite.einstellung.stil.erklaerung)
                .font(.caption)
                .foregroundStyle(.secondary)

            regler("Helligkeit", "sun.max", $seite.einstellung.helligkeit, Bildeinstellung.helligkeitBereich) {
                String(format: "%+.0f", $0 * 100)
            }
            regler("Kontrast", "circle.righthalf.filled", $seite.einstellung.kontrast, Bildeinstellung.kontrastBereich) {
                String(format: "%.0f %%", $0 * 100)
            }
            regler("Schärfe", "camera.aperture", $seite.einstellung.schaerfe, Bildeinstellung.schaerfeBereich) {
                String(format: "%.0f", $0 * 100)
            }

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                Button {
                    seite.einstellung = Bildeinstellung(stil: seite.einstellung.stil)
                } label: {
                    Label("Regler zurück", systemImage: "arrow.uturn.backward").frame(maxWidth: .infinity)
                }
                .disabled(!seite.einstellung.feinVerstellt)

                Button {
                    seite.drehen(bogen: sitzung.bogen)
                } label: {
                    Label("Drehen", systemImage: "rotate.right").frame(maxWidth: .infinity)
                }

                if sitzung.seiten.count > 1 {
                    Button {
                        let e = seite.einstellung
                        for s in sitzung.seiten where s.id != seite.id {
                            s.einstellung = e
                            Task { await s.anzeigeErneuern() }
                        }
                    } label: {
                        Label("Für alle Seiten", systemImage: "square.on.square").frame(maxWidth: .infinity)
                    }
                }

                Button {
                    Einstellungen.bild = seite.einstellung
                    gemerkt = true
                } label: {
                    Label(gemerkt ? "Gemerkt" : "Als Standard", systemImage: gemerkt ? "checkmark" : "star")
                        .frame(maxWidth: .infinity)
                }
            }
            .buttonStyle(.bordered)
            .font(.subheadline)
        }
        .padding(.top, 4)
        .onChange(of: seite.einstellung) { gemerkt = false }
    }

    private func regler(_ titel: String, _ symbol: String, _ wert: Binding<Double>, _ bereich: ClosedRange<Double>,
                        anzeige: @escaping (Double) -> String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Label(titel, systemImage: symbol).font(.subheadline)
                Spacer()
                Text(anzeige(wert.wrappedValue))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Slider(value: wert, in: bereich)
        }
    }
}
