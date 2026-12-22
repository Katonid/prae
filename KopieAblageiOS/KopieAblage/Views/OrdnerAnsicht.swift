import SwiftUI

/// Ziel der Navigation „in einen Ordner hinein".
struct Ablageordner: Hashable {
    var pfad: String
}

/// Inhalt eines Ordners der Ablage: oben die Unterordner als Mappen,
/// darunter die Dokumente nach Monaten. Gilt für die Startseite (Wurzel)
/// und für jeden Ordner gleich. Bei einer Suche: Treffer aus diesem Ordner
/// UND allen Unterordnern, mit Ordnerangabe.
struct AblageInhalt: View {
    let pfad: String
    var suche: String
    /// Auf der Startseite heißt der Bereich „Ablage" und hat eine Leeransicht
    /// mit dem Markenzeichen; in einem Ordner trägt die Leiste den Namen.
    var titel: String?
    var leer: AnyView?

    @Environment(Ablage.self) private var ablage
    @AppStorage("ablageAlsListe") private var alsListe = false

    @State private var loeschen: Ablagedokument?
    @State private var verschieben: Verschiebeauftrag?
    @State private var neuerOrdner = false
    @State private var ordnerName = ""
    @State private var umbenennen: String?
    @State private var dokumentUmbenennen: Ablagedokument?
    @State private var neuerName = ""
    @State private var aufloesen: String?
    @State private var fehler: String?
    @State private var ziel: String?

    private var sucht: Bool { !suche.trimmingCharacters(in: .whitespaces).isEmpty }

    private var unterordner: [String] {
        sucht ? [] : Ordnerpfad.kinder(von: pfad, in: ablage.ordnerListe)
    }

    private var treffer: [Ablagedokument] {
        if sucht {
            return ablage.dokumente.filter { Ordnerpfad.liegt($0.ordner, in: pfad) && ablage.passt($0, zu: suche) }
        }
        return ablage.inhalt(in: pfad)
    }

    /// Nach Monaten, jüngste zuerst.
    private var gruppen: [Monatsgruppe] {
        let kal = Calendar.current
        var reihen: [(schluessel: DateComponents, dokumente: [Ablagedokument])] = []
        for d in treffer {
            let k = d.datum == .distantPast ? DateComponents() : kal.dateComponents([.year, .month], from: d.datum)
            if let i = reihen.firstIndex(where: { $0.schluessel == k }) {
                reihen[i].dokumente.append(d)
            } else {
                reihen.append((k, [d]))
            }
        }
        return reihen.map { eintrag -> Monatsgruppe in
            guard eintrag.schluessel.year != nil, let datum = kal.date(from: eintrag.schluessel) else {
                return Monatsgruppe(titel: "Aus iCloud", dokumente: eintrag.dokumente)
            }
            let titel = kal.isDate(datum, equalTo: Date(), toGranularity: .month)
                ? "Diesen Monat" : datum.formatted(.dateTime.month(.wide).year())
            return Monatsgruppe(titel: titel, dokumente: eintrag.dokumente)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .firstTextBaseline) {
                if let titel {
                    Text(titel).font(.title2.bold())
                }
                Spacer()
                Button {
                    ordnerName = ""
                    neuerOrdner = true
                } label: {
                    Image(systemName: "folder.badge.plus")
                        .font(.title3)
                }
                .accessibilityLabel("Neuer Ordner")
                if !treffer.isEmpty {
                    Picker("Ansicht", selection: $alsListe) {
                        Image(systemName: "square.grid.2x2").tag(false)
                        Image(systemName: "list.bullet").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 96)
                }
            }

            if !unterordner.isEmpty {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150, maximum: 260), spacing: 14)], spacing: 14) {
                    ForEach(unterordner, id: \.self) { o in
                        NavigationLink(value: Ablageordner(pfad: o)) {
                            OrdnerKarte(pfad: o, anzahl: ablage.anzahl(in: o), markiert: ziel == o)
                        }
                        .buttonStyle(.plain)
                        .contextMenu { ordnerMenue(o) }
                        // Ein Dokument auf die Mappe ziehen = hineinlegen.
                        .dropDestination(for: String.self) { eintraege, _ in
                            hineinlegen(eintraege, in: o)
                        } isTargeted: { ja in
                            withAnimation(.snappy) { ziel = ja ? o : (ziel == o ? nil : ziel) }
                        }
                    }
                }
            }

            if treffer.isEmpty {
                if sucht {
                    ContentUnavailableView.search(text: suche)
                        .frame(maxWidth: .infinity)
                } else if unterordner.isEmpty {
                    if let leer, pfad.isEmpty, ablage.dokumente.isEmpty {
                        leer
                    } else {
                        ContentUnavailableView("Noch leer",
                                               systemImage: "folder",
                                               description: Text("Lege beim Ablegen diesen Ordner fest – oder halte ein Dokument gedrückt und wähle „Verschieben nach …“."))
                            .frame(maxWidth: .infinity)
                    }
                }
            } else {
                ForEach(gruppen, id: \.titel) { gruppe in
                    VStack(alignment: .leading, spacing: 12) {
                        Text(gruppe.titel.uppercased())
                            .font(.caption.weight(.semibold))
                            .tracking(0.8)
                            .foregroundStyle(.secondary)
                        if alsListe {
                            VStack(spacing: 0) {
                                ForEach(gruppe.dokumente) { d in
                                    NavigationLink(value: d) {
                                        DokumentZeile(dokument: d, fundstelle: ablage.fundstelle(d, suche: suche),
                                                      ordner: ordnerHinweis(d))
                                            .padding(.horizontal, 14)
                                            .padding(.vertical, 10)
                                    }
                                    .buttonStyle(.plain)
                                    .contextMenu { menue(d) }
                                    .draggable(d.url.absoluteString)
                                    if d.id != gruppe.dokumente.last?.id { Divider().padding(.leading, 70) }
                                }
                            }
                            .background(Color(.secondarySystemGroupedBackground),
                                        in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        } else {
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 148, maximum: 220), spacing: 18, alignment: .top)],
                                      spacing: 24) {
                                ForEach(gruppe.dokumente) { d in
                                    NavigationLink(value: d) {
                                        DokumentKarte(dokument: d, fundstelle: ablage.fundstelle(d, suche: suche),
                                                      ordner: ordnerHinweis(d))
                                    }
                                    .buttonStyle(.plain)
                                    .contextMenu { menue(d) }
                                    .draggable(d.url.absoluteString)
                                }
                            }
                        }
                    }
                }
            }
        }
        .animation(.snappy, value: ablage.dokumente)
        .animation(.snappy, value: ablage.ordnerListe)
        .animation(.snappy, value: alsListe)
        .alert("Neuer Ordner", isPresented: $neuerOrdner) {
            TextField("Name", text: $ordnerName)
            Button("Abbrechen", role: .cancel) {}
            Button("Anlegen") { tun { _ = try ablage.ordnerAnlegen(ordnerName, in: pfad) } }
        } message: {
            Text(pfad.isEmpty ? "In der Ablage" : "In „\(Ordnerpfad.name(pfad))“")
        }
        .alert("Ordner umbenennen", isPresented: Binding(get: { umbenennen != nil }, set: { if !$0 { umbenennen = nil } })) {
            TextField("Name", text: $ordnerName)
            Button("Abbrechen", role: .cancel) {}
            Button("Sichern") {
                if let o = umbenennen { tun { _ = try ablage.ordnerUmbenennen(o, in: ordnerName) } }
            }
        }
        .alert("Umbenennen", isPresented: Binding(get: { dokumentUmbenennen != nil },
                                                  set: { if !$0 { dokumentUmbenennen = nil } })) {
            TextField("Name", text: $neuerName)
            Button("Abbrechen", role: .cancel) {}
            Button("Sichern") {
                if let d = dokumentUmbenennen { tun { _ = try ablage.umbenennen(d, in: neuerName) } }
            }
        }
        .confirmationDialog("„\(aufloesenName)“ auflösen?",
                            isPresented: Binding(get: { aufloesen != nil }, set: { if !$0 { aufloesen = nil } }),
                            titleVisibility: .visible) {
            Button("Ordner auflösen", role: .destructive) {
                guard let o = aufloesen else { return }
                Task {
                    do { try await ablage.ordnerAufloesen(o) } catch { fehler = error.localizedDescription }
                }
            }
        } message: {
            Text("Der Ordner verschwindet. Was darin liegt, kommt nach „\(aufloesenZiel)“ – es wird nichts gelöscht.")
        }
        .confirmationDialog("„\(loeschen?.name ?? "")“ löschen?", isPresented: Binding(
            get: { loeschen != nil }, set: { if !$0 { loeschen = nil } }), titleVisibility: .visible) {
            Button("Löschen", role: .destructive) {
                if let d = loeschen { withAnimation { ablage.loeschen(d) } }
                loeschen = nil
            }
        } message: {
            Text(ablage.inWolke ? "Es verschwindet auch auf deinen anderen Geräten." : "Das lässt sich nicht rückgängig machen.")
        }
        .alert("Hat nicht geklappt", isPresented: Binding(get: { fehler != nil }, set: { if !$0 { fehler = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(fehler ?? "")
        }
        .sheet(item: $verschieben) { auftrag in
            OrdnerWahl(titel: auftrag.titel, aktuell: auftrag.aktuell, ausgeschlossen: auftrag.ordner) { ziel in
                tun {
                    switch auftrag.art {
                    case let .dokument(d): _ = try ablage.verschieben(d, nach: ziel)
                    case let .ordner(o): _ = try ablage.ordnerVerschieben(o, nach: ziel)
                    }
                }
            }
            .environment(ablage)
        }
    }

    private var aufloesenName: String { Ordnerpfad.name(aufloesen ?? Ordnerpfad.wurzel) }
    private var aufloesenZiel: String { Ordnerpfad.anzeige(Ordnerpfad.eltern(aufloesen ?? Ordnerpfad.wurzel)) }

    /// Bei der Suche über mehrere Ordner: wo das Dokument liegt.
    private func ordnerHinweis(_ d: Ablagedokument) -> String? {
        sucht && d.ordner != pfad ? Ordnerpfad.anzeige(d.ordner) : nil
    }

    @ViewBuilder
    private func menue(_ d: Ablagedokument) -> some View {
        // Wunsch des Nutzers (1.0.8): lange auf ein Dokument tippen → umbenennen.
        Button("Umbenennen", systemImage: "pencil") {
            neuerName = d.name
            dokumentUmbenennen = d
        }
        .disabled(!d.geladen)
        Button("Teilen", systemImage: "square.and.arrow.up") {
            Task { await Teilen.pdf(d.url, name: d.name) }
        }
        .disabled(!d.geladen)
        Button("Verschieben nach …", systemImage: "folder") {
            verschieben = Verschiebeauftrag(art: .dokument(d))
        }
        .disabled(!d.geladen)
        Button("Löschen", systemImage: "trash", role: .destructive) { loeschen = d }
    }

    @ViewBuilder
    private func ordnerMenue(_ o: String) -> some View {
        Button("Umbenennen", systemImage: "pencil") {
            ordnerName = Ordnerpfad.name(o)
            umbenennen = o
        }
        Button("Verschieben nach …", systemImage: "folder") {
            verschieben = Verschiebeauftrag(art: .ordner(o))
        }
        Button("Ordner auflösen", systemImage: "folder.badge.minus", role: .destructive) { aufloesen = o }
    }

    private func hineinlegen(_ eintraege: [String], in o: String) -> Bool {
        ziel = nil
        let urls = Set(eintraege.compactMap { URL(string: $0)?.standardizedFileURL })
        let dokumente = ablage.dokumente.filter { urls.contains($0.url.standardizedFileURL) && $0.geladen }
        guard !dokumente.isEmpty else { return false }
        tun { for d in dokumente { _ = try ablage.verschieben(d, nach: o) } }
        return true
    }

    private func tun(_ arbeit: () throws -> Void) {
        do { try withAnimation(.snappy) { try arbeit() } } catch { fehler = error.localizedDescription }
    }
}

/// Was verschoben werden soll — ein Dokument oder ein ganzer Ordner.
struct Verschiebeauftrag: Identifiable {
    enum Art {
        case dokument(Ablagedokument)
        case ordner(String)
    }
    var art: Art
    let id = UUID()

    var titel: String {
        switch art {
        case let .dokument(d): d.name
        case let .ordner(o): Ordnerpfad.name(o)
        }
    }

    /// Wo es jetzt liegt.
    var aktuell: String {
        switch art {
        case let .dokument(d): d.ordner
        case let .ordner(o): Ordnerpfad.eltern(o)
        }
    }

    /// Ein Ordner darf nicht in sich selbst.
    var ordner: String? {
        if case let .ordner(o) = art { return o }
        return nil
    }
}

struct Monatsgruppe {
    var titel: String
    var dokumente: [Ablagedokument]
}

// MARK: - Ordner als Bildschirm

/// Ein Ordner der Ablage als eigener Bildschirm (Navigation hinein).
struct OrdnerView: View {
    let pfad: String
    @Environment(Ablage.self) private var ablage
    @Environment(\.dismiss) private var dismiss
    @State private var suche = ""

    var body: some View {
        ScrollView {
            AblageInhalt(pfad: pfad, suche: suche)
                .padding(20)
                .frame(maxWidth: 1000)
                .frame(maxWidth: .infinity)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(Ordnerpfad.name(pfad))
        .navigationBarTitleDisplayMode(.large)
        .searchable(text: $suche, prompt: "In „\(Ordnerpfad.name(pfad))“ suchen")
        .refreshable { ablage.neuLaden() }
        .onChange(of: ablage.ordnerListe) { _, liste in
            // Umbenannt, verschoben oder aufgelöst (auch auf einem anderen
            // Gerät): Den Ordner gibt es hier nicht mehr.
            if !liste.contains(pfad) { dismiss() }
        }
    }
}

// MARK: - Mappe

/// Ein Ordner als Mappe im Raster.
struct OrdnerKarte: View {
    let pfad: String
    let anzahl: Int
    var markiert = false

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: markiert ? "folder.fill.badge.plus" : "folder.fill")
                .font(.title2)
                .foregroundStyle(Farbe.bernstein)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(Ordnerpfad.name(pfad))
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Text(anzahl == 0 ? "leer" : anzahl == 1 ? "1 Dokument" : "\(anzahl) Dokumente")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 66, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Farbe.bernstein, lineWidth: markiert ? 2.5 : 0)
        }
        .scaleEffect(markiert ? 1.04 : 1)
        .contentShape(Rectangle())
    }
}

// MARK: - Ordnerwahl

/// Sheet „Verschieben nach …" / „Ordner wählen": alle Ordner als Baum,
/// dazu „Neuer Ordner" an Ort und Stelle.
struct OrdnerWahl: View {
    let titel: String
    /// Wo es jetzt liegt (markiert, nicht wählbar beim Verschieben).
    let aktuell: String
    /// Ordner, der selbst verschoben wird: er und seine Unterordner fallen weg.
    var ausgeschlossen: String?
    /// Beim Ablegen ist auch der aktuelle Ordner wählbar.
    var aktuellWaehlbar = false
    var gewaehlt: (String) -> Void

    @Environment(Ablage.self) private var ablage
    @Environment(\.dismiss) private var dismiss
    @State private var neuIn: String?
    @State private var name = ""
    @State private var fehler: String?

    private var zeilen: [String] {
        let alle = [Ordnerpfad.wurzel] + ablage.ordnerListe
        guard let ausgeschlossen else { return alle }
        return alle.filter { $0.isEmpty || !Ordnerpfad.liegt($0, in: ausgeschlossen) }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(zeilen, id: \.self) { o in
                        let tiefe = o.isEmpty ? 0 : o.split(separator: "/").count
                        let hier = o == aktuell
                        Button {
                            gewaehlt(o)
                            dismiss()
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: o.isEmpty ? "tray.full.fill" : "folder.fill")
                                    .foregroundStyle(o.isEmpty ? Farbe.blau : Farbe.bernstein)
                                Text(Ordnerpfad.name(o))
                                    .foregroundStyle(.primary)
                                Spacer()
                                if hier {
                                    Text(aktuellWaehlbar ? "gewählt" : "liegt hier")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    if aktuellWaehlbar { Image(systemName: "checkmark").foregroundStyle(Farbe.blau) }
                                }
                            }
                            .padding(.leading, CGFloat(tiefe) * 20)
                        }
                        .disabled(hier && !aktuellWaehlbar)
                        .swipeActions {
                            Button("Neuer Ordner darin", systemImage: "folder.badge.plus") {
                                name = ""
                                neuIn = o
                            }
                            .tint(Farbe.blau)
                        }
                    }
                } footer: {
                    Text("Die Ordner liegen genau so in \(ablage.inWolke ? "iCloud Drive" : "der Dateien-App") › Kopie & Ablage. Nach links wischen legt einen Unterordner an.")
                }
            }
            .navigationTitle(titel)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("Neuer Ordner", systemImage: "folder.badge.plus") {
                        name = ""
                        neuIn = ""
                    }
                }
            }
            .alert("Neuer Ordner", isPresented: Binding(get: { neuIn != nil }, set: { if !$0 { neuIn = nil } })) {
                TextField("Name", text: $name)
                Button("Abbrechen", role: .cancel) {}
                Button("Anlegen und wählen") {
                    guard let eltern = neuIn else { return }
                    do {
                        let neu = try ablage.ordnerAnlegen(name, in: eltern)
                        gewaehlt(neu)
                        dismiss()
                    } catch {
                        fehler = error.localizedDescription
                    }
                }
            } message: {
                Text("In „\(Ordnerpfad.name(neuIn ?? Ordnerpfad.wurzel))“")
            }
            .alert("Hat nicht geklappt", isPresented: Binding(get: { fehler != nil }, set: { if !$0 { fehler = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(fehler ?? "")
            }
        }
        .presentationDetents([.medium, .large])
    }
}
