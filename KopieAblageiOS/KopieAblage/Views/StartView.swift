import PDFKit
import PhotosUI
import SwiftUI

/// Startseite: oben die Bühne mit den drei Wegen (Scannen, Foto, Text),
/// darunter die Ablage: Ordner als Mappen, Dokumente als Blätter nach
/// Monaten — mit Suche im Text über alle Ordner.
struct StartView: View {
    @Environment(Ablage.self) private var ablage

    @State private var vollbild = false
    @State private var sitzung: Sitzung?
    @State private var fotoAuswahl: [PhotosPickerItem] = []
    @State private var fotosLaden = false
    @State private var suche = ""
    @State private var einstellungenOffen = false
    @State private var keinScanner = false
    @State private var textOffen = false
    @State private var eingangLaeuft = false
    @State private var eingangLeer = false
    @State private var textDanach = false
    @State private var auftritt = false
    @State private var kiFrage: KIFrage?
    @AppStorage("textEntwurf") private var textEntwurf = ""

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
            .navigationDestination(for: Ablageordner.self) { OrdnerView(pfad: $0.pfad) }
            .searchable(text: $suche, prompt: "Name oder Text – in allen Ordnern")
            .refreshable { ablage.neuLaden() }
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Frag die Ablage", systemImage: "sparkle.magnifyingglass") { kiFrage = KIFrage(text: suche) }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Einstellungen", systemImage: "gearshape") { einstellungenOffen = true }
                }
            }
            .sheet(isPresented: $einstellungenOffen) { EinstellungenView().environment(ablage) }
            .sheet(item: $kiFrage) { f in
                KISucheView(frage: f.text).environment(ablage)
            }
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
                #if targetEnvironment(macCatalyst)
                Text("Scannen geht nur mit iPhone oder iPad. Auf dem Mac: ein Foto aus der Mediathek wählen oder ein PDF oder Bild im Finder mit „Kopie & Ablage“ öffnen.")
                #else
                Text("Dieses Gerät hat keine passende Kamera. Wähle stattdessen ein Foto aus der Mediathek.")
                #endif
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

    /// Sieht die Suche nach einer Frage aus (drei Wörter und mehr), bietet
    /// die App die Fragesuche an.
    private var frageAngebot: Bool {
        suche.split(whereSeparator: { $0 == " " }).count >= 3
    }

    private var ablageBereich: some View {
        VStack(spacing: 14) {
            if frageAngebot {
                Button {
                    kiFrage = KIFrage(text: suche)
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "sparkle.magnifyingglass")
                            .font(.title3)
                            .foregroundStyle(Farbe.bernstein)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Frag die Ablage")
                                .font(.subheadline.weight(.semibold))
                            Text("„\(suche)“ als Frage verstehen – mit Synonymen und Namen")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                    }
                    .padding(14)
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 20)
                .padding(.top, 20)
                .frame(maxWidth: 1000)
            }
            ablageInhalt
        }
    }

    private var ablageInhalt: some View {
        AblageInhalt(pfad: "", suche: suche, titel: "Ablage", leer: AnyView(leer))
            .padding(20)
            .padding(.bottom, 30)
            .frame(maxWidth: 1000)
            .frame(maxWidth: .infinity, minHeight: 420, alignment: .top)
            .background(Color(.systemGroupedBackground),
                        in: UnevenRoundedRectangle(topLeadingRadius: 30, topTrailingRadius: 30, style: .continuous))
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
    /// Bei der Suche über alle Ordner: wo es liegt.
    var ordner: String?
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
                if let ordner {
                    Label(ordner, systemImage: "folder")
                        .font(.caption2)
                        .foregroundStyle(Farbe.griff)
                        .lineLimit(1)
                }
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
    var ordner: String?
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
                if let ordner {
                    Label(ordner, systemImage: "folder")
                        .font(.caption)
                        .foregroundStyle(Farbe.griff)
                        .lineLimit(1)
                }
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
        var teile = [dokument.datum.formatted(date: .abbreviated, time: .omitted)]
        if info.seiten > 0 { teile.append(info.seiten == 1 ? "1 Seite" : "\(info.seiten) Seiten") }
        teile.append(ByteCountFormatter.string(fromByteCount: Int64(dokument.bytes), countStyle: .file))
        return teile.joined(separator: " · ")
    }
}

/// Eine Frage an die Ablage (Sheet-Auslöser).
struct KIFrage: Identifiable {
    let id = UUID()
    var text: String
}
