import PDFKit
import PhotosUI
import SwiftUI

/// Startseite: oben die Bühne mit den drei Wegen (Scannen, Foto, Text),
/// darunter die Ablage als Blätter, nach Monaten — mit Suche im Text.
struct StartView: View {
    @Environment(Ablage.self) private var ablage

    @State private var vollbild = false
    @State private var sitzung: Sitzung?
    @State private var fotoAuswahl: [PhotosPickerItem] = []
    @State private var fotosLaden = false
    @State private var suche = ""
    @State private var einstellungenOffen = false
    @State private var keinScanner = false
    @State private var loeschen: Ablagedokument?
    @State private var textOffen = false
    @State private var eingangLaeuft = false
    @State private var eingangLeer = false
    @State private var textDanach = false
    @State private var auftritt = false
    @AppStorage("textEntwurf") private var textEntwurf = ""
    @AppStorage("ablageAlsListe") private var alsListe = false

    private var treffer: [Ablagedokument] {
        ablage.dokumente.filter { ablage.passt($0, zu: suche) }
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
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    kopf
                    ablageBereich
                }
            }
            .background(alignment: .top) {
                Buehne()
                    .frame(height: 620)
                    .mask(LinearGradient(stops: [.init(color: .black, location: 0),
                                                 .init(color: .black, location: 0.62),
                                                 .init(color: .clear, location: 0.95)],
                                         startPoint: .top, endPoint: .bottom))
                    .ignoresSafeArea()
            }
            .background(Color(.systemGroupedBackground))
            .scrollIndicators(.hidden)
            .navigationDestination(for: Ablagedokument.self) { DokumentView(dokument: $0) }
            .searchable(text: $suche, prompt: "Name oder Text im Dokument")
            .refreshable { ablage.neuLaden() }
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Einstellungen", systemImage: "gearshape") { einstellungenOffen = true }
                }
            }
            .sheet(isPresented: $einstellungenOffen) { EinstellungenView().environment(ablage) }
            .fullScreenCover(isPresented: $textOffen) {
                TextDruckView { textOffen = false }
                    .environment(ablage)
            }
            .alert("Nichts zum Drucken gefunden", isPresented: $eingangLeer) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Die Datei ist kein Bild, kein PDF und kein Text – oder sie ließ sich nicht lesen.")
            }
            .alert("Kein Scanner verfügbar", isPresented: $keinScanner) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Dieses Gerät hat keine passende Kamera. Wähle stattdessen ein Foto aus der Mediathek.")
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
        }
        .fullScreenCover(isPresented: $vollbild, onDismiss: {
            sitzung = nil
            if textDanach { textDanach = false; textOffen = true }
        }) {
            if let sitzung {
                BearbeitenView(sitzung: sitzung) { vollbild = false }
                    .environment(ablage)
            } else {
                ScanAnsicht { seiten in
                    let s = Sitzung()
                    sitzung = s
                    Task { await s.hinzufuegen(eingang: seiten) }
                } abbruch: {
                    vollbild = false
                }
            }
        }
        .onChange(of: fotoAuswahl) { _, auswahl in
            guard !auswahl.isEmpty else { return }
            fotosLaden = true
            Task {
                let bilder = await Fotoleser.bilder(auswahl)
                fotoAuswahl = []
                fotosLaden = false
                guard !bilder.isEmpty else { return }
                let s = Sitzung()
                sitzung = s
                vollbild = true
                await s.hinzufuegen(eingang: bilder)
            }
        }
        .onAppear {
            ablage.neuLaden()
            withAnimation(.spring(response: 0.9, dampingFraction: 0.62).delay(0.15)) { auftritt = true }
        }
        // Von anderen Apps gesendet (Teilen, „Öffnen in", Dateien).
        .onOpenURL { url in
            eingangLaeuft = true
            Task {
                let ergebnis = await Eingangsleser.lesen(url)
                eingangLaeuft = false
                switch ergebnis {
                case let .seiten(seiten):
                    annehmen(seiten)
                case let .text(t):
                    textEntwurf = textEntwurf.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        ? t : textEntwurf + "\n\n" + t
                    // Eine offene Vorschau nicht verwerfen — der Text
                    // wartet, bis sie geschlossen ist.
                    if vollbild { textDanach = true } else { textOffen = true }
                case .nichts:
                    eingangLeer = true
                }
            }
        }
    }

    // MARK: Kopf

    private var kopf: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(Gruss.jetzt())
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Farbe.honig)
                    Text("Kopie & Ablage")
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .minimumScaleFactor(0.7)
                        .lineLimit(1)
                    wolkenzeile
                }
                Spacer(minLength: 0)
                Markenzeichen(groesse: 104, fallen: auftritt ? 1 : 0, schweben: true)
                    .opacity(auftritt ? 1 : 0)
            }

            Button(action: scannen) {
                Kachel(titel: "Scannen", untertitel: "Ecken finden · gerade ziehen · in Originalgröße drucken",
                       symbol: "doc.viewfinder", gross: true)
            }
            .buttonStyle(.plain)
            .sensoryFeedback(.impact(weight: .light), trigger: vollbild)

            HStack(spacing: 12) {
                PhotosPicker(selection: $fotoAuswahl, maxSelectionCount: 20, matching: .images) {
                    Kachel(titel: "Foto", untertitel: "aus der Mediathek", symbol: "photo.on.rectangle",
                           laedt: fotosLaden || eingangLaeuft)
                }
                .buttonStyle(.plain)
                .disabled(fotosLaden || eingangLaeuft)

                Button { textOffen = true } label: {
                    Kachel(titel: "Text", untertitel: "einfügen und drucken", symbol: "text.alignleft")
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 4)
        .padding(.bottom, 30)
        .frame(maxWidth: 720)
        .frame(maxWidth: .infinity)
    }

    private var wolkenzeile: some View {
        HStack(spacing: 6) {
            switch ablage.ort {
            case .suche:
                ProgressView().controlSize(.mini).tint(.white)
                Text("Verbinde mit iCloud …")
            case .wolke:
                Image(systemName: ablage.ausstehend > 0 ? "icloud.and.arrow.down" : "checkmark.icloud")
                    .symbolEffect(.pulse, isActive: ablage.ausstehend > 0)
                Text(ablage.ausstehend > 0
                     ? "Lädt \(ablage.ausstehend) aus iCloud"
                     : "\(anzahl) · in iCloud abgeglichen")
            case .geraet:
                Image(systemName: "iphone")
                Text("\(anzahl) · nur auf diesem Gerät")
            }
        }
        .font(.caption.weight(.medium))
        .foregroundStyle(.white.opacity(0.82))
        .contentTransition(.opacity)
        .animation(.default, value: ablage.ort)
    }

    private var anzahl: String {
        let n = ablage.dokumente.count
        return n == 1 ? "1 Dokument" : "\(n) Dokumente"
    }

    // MARK: Ablage

    private var ablageBereich: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .firstTextBaseline) {
                Text("Ablage")
                    .font(.title2.bold())
                Spacer()
                if !ablage.dokumente.isEmpty {
                    Picker("Ansicht", selection: $alsListe) {
                        Image(systemName: "square.grid.2x2").tag(false)
                        Image(systemName: "list.bullet").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 96)
                }
            }

            if ablage.dokumente.isEmpty {
                leer
            } else if treffer.isEmpty {
                ContentUnavailableView.search(text: suche)
                    .frame(maxWidth: .infinity)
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
                                        DokumentZeile(dokument: d, fundstelle: ablage.fundstelle(d, suche: suche))
                                            .padding(.horizontal, 14)
                                            .padding(.vertical, 10)
                                    }
                                    .buttonStyle(.plain)
                                    .contextMenu { menue(d) }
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
                                        DokumentKarte(dokument: d, fundstelle: ablage.fundstelle(d, suche: suche))
                                    }
                                    .buttonStyle(.plain)
                                    .contextMenu { menue(d) }
                                }
                            }
                        }
                    }
                }
            }
        }
        .padding(20)
        .padding(.bottom, 30)
        .frame(maxWidth: 1000)
        .frame(maxWidth: .infinity, minHeight: 420, alignment: .top)
        .background(Color(.systemGroupedBackground),
                    in: UnevenRoundedRectangle(topLeadingRadius: 30, topTrailingRadius: 30, style: .continuous))
        .animation(.snappy, value: ablage.dokumente)
        .animation(.snappy, value: alsListe)
    }

    @ViewBuilder
    private func menue(_ d: Ablagedokument) -> some View {
        ShareLink(item: TeilbaresPDF(url: d.url, name: d.name), preview: SharePreview(d.name)) { Label("Teilen", systemImage: "square.and.arrow.up") }
            .disabled(!d.geladen)
        Button("Löschen", systemImage: "trash", role: .destructive) { loeschen = d }
    }

    private var leer: some View {
        VStack(spacing: 14) {
            Markenzeichen(groesse: 110, fallen: auftritt ? 1 : 0)
                .padding(.top, 10)
            Text("Deine Ablage ist noch leer")
                .font(.headline)
            Text("Nach dem Drucken fragt die App, ob die Seiten abgelegt werden sollen. Dann wird der Text erkannt – im PDF lässt er sich markieren, kopieren und durchsuchen.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            if ablage.inWolke {
                Label("Liegt in iCloud Drive › Kopie & Ablage", systemImage: "icloud")
                    .font(.caption)
                    .foregroundStyle(Farbe.blau)
            }
        }
        .padding(28)
        .frame(maxWidth: .infinity)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    // MARK: Aktionen

    /// Gesendete Seiten: in die offene Vorschau dazu — oder eine neue.
    private func annehmen(_ seiten: [Eingangsbild]) {
        textOffen = false
        if let s = sitzung, vollbild {
            Task { await s.hinzufuegen(eingang: seiten) }
            return
        }
        let s = Sitzung()
        sitzung = s
        vollbild = true
        Task { await s.hinzufuegen(eingang: seiten) }
    }

    private func scannen() {
        guard ScanAnsicht.verfuegbar else { keinScanner = true; return }
        sitzung = nil
        vollbild = true
    }
}

// MARK: - Karte und Zeile

private struct Monatsgruppe {
    var titel: String
    var dokumente: [Ablagedokument]
}

/// Vorschau, Seitenzahl und Seitenverhältnis eines abgelegten PDFs —
/// einmal gelesen, im Hintergrund.
private struct Vorschauinfo {
    var bild: UIImage?
    var seiten = 0
    var verhaeltnis: CGFloat = 1.414

    static func laden(_ url: URL) async -> Vorschauinfo {
        await Task.detached(priority: .utility) { () -> Vorschauinfo in
            guard let d = PDFDocument(url: url), let s = d.page(at: 0) else { return Vorschauinfo() }
            let r = s.bounds(for: .mediaBox)
            let v = r.width > 0 ? r.height / r.width : 1.414
            return Vorschauinfo(bild: s.thumbnail(of: CGSize(width: 300, height: 300 * v), for: .mediaBox),
                                seiten: d.pageCount, verhaeltnis: min(max(v, 0.55), 2.2))
        }.value
    }
}

/// Ein Dokument als Blatt im Raster.
struct DokumentKarte: View {
    let dokument: Ablagedokument
    var fundstelle: String?
    @State private var info = Vorschauinfo()

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Papierblatt(seitenverhaeltnis: info.verhaeltnis, stapel: info.seiten > 1) {
                if let bild = info.bild {
                    Image(uiImage: bild).resizable().scaledToFill()
                } else if !dokument.geladen {
                    VStack(spacing: 6) {
                        Image(systemName: "icloud.and.arrow.down")
                            .font(.title2)
                            .symbolEffect(.pulse)
                        Text("wird geladen").font(.caption2)
                    }
                    .foregroundStyle(Farbe.blau)
                } else {
                    ProgressView()
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if info.seiten > 1 {
                    Text("\(info.seiten)")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Farbe.nacht.opacity(0.85), in: Capsule())
                        .padding(6)
                }
            }
            .frame(maxHeight: 230)
            .frame(maxWidth: .infinity)

            VStack(alignment: .leading, spacing: 2) {
                Text(dokument.name)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Text(unterzeile)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if let fundstelle {
                    Text(fundstelle)
                        .font(.caption2)
                        .italic()
                        .foregroundStyle(Farbe.blau)
                        .lineLimit(3)
                }
            }
        }
        .contentShape(Rectangle())
        .task(id: "\(dokument.url.path)|\(dokument.geladen)") {
            guard dokument.geladen else { return }
            let neu = await Vorschauinfo.laden(dokument.url)
            withAnimation(.easeOut(duration: 0.25)) { info = neu }
        }
    }

    private var unterzeile: String {
        guard dokument.datum != .distantPast else { return "aus iCloud" }
        var t = dokument.datum.formatted(.dateTime.day().month(.abbreviated))
        if info.seiten > 1 { t += " · \(info.seiten) Seiten" }
        return t
    }
}

/// Eine Zeile der Ablage (Listenansicht).
struct DokumentZeile: View {
    let dokument: Ablagedokument
    var fundstelle: String?
    @State private var info = Vorschauinfo()

    var body: some View {
        HStack(spacing: 14) {
            Papierblatt(seitenverhaeltnis: info.verhaeltnis) {
                if let bild = info.bild {
                    Image(uiImage: bild).resizable().scaledToFill()
                } else {
                    Image(systemName: dokument.geladen ? "doc.text" : "icloud.and.arrow.down")
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: 44, height: 58)

            VStack(alignment: .leading, spacing: 3) {
                Text(dokument.name)
                    .font(.body.weight(.medium))
                    .lineLimit(2)
                Text(unterzeile)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if let fundstelle {
                    Text(fundstelle)
                        .font(.caption)
                        .foregroundStyle(Farbe.blau)
                        .lineLimit(2)
                        .italic()
                }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .contentShape(Rectangle())
        .task(id: "\(dokument.url.path)|\(dokument.geladen)") {
            guard dokument.geladen else { return }
            info = await Vorschauinfo.laden(dokument.url)
        }
    }

    private var unterzeile: String {
        guard dokument.geladen else { return "wird aus iCloud geladen …" }
        var teile = [dokument.datum.formatted(date: .abbreviated, time: .shortened)]
        if info.seiten > 0 { teile.append(info.seiten == 1 ? "1 Seite" : "\(info.seiten) Seiten") }
        teile.append(ByteCountFormatter.string(fromByteCount: Int64(dokument.bytes), countStyle: .file))
        return teile.joined(separator: " · ")
    }
}
