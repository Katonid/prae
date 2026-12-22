import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Alle Seiten auf einen Blick: Reihenfolge durch Ziehen ändern, Seiten
/// löschen, weitere scannen oder aus Fotos dazunehmen. Für frische Scans
/// wie für abgelegte Dokumente („Seiten ordnen" in der Dokumentansicht).
struct SeitenView: View {
    enum Ergebnis {
        case schliessen
        /// Diese Seite in der Vorschau zeigen.
        case zeigen(Scanseite)
        /// Ecken dieser Seite anpassen.
        case ecken(Scanseite)
        /// Gleich ablegen (bei einem abgelegten Dokument: ersetzen).
        case ablegen
    }

    @Bindable var sitzung: Sitzung
    var fertig: (Ergebnis) -> Void

    @State private var gezogen: Scanseite?
    @State private var scannerOffen = false
    @State private var fotoAuswahl: [PhotosPickerItem] = []
    @State private var laedt = false
    @State private var loeschen: Scanseite?
    @State private var gross: UUID?
    /// Breite einer Karte (pt) — mit „−/+" oder zwei Fingern verstellbar.
    /// Rückmeldung des Nutzers (1.0.6): Die Miniaturen waren zu klein, um
    /// eine Seite zu erkennen; es blieb Platz ungenutzt.
    @AppStorage("seitenKachel") private var kachel: Double = 260
    @State private var kachelBeimZoom: Double?

    static let kachelBereich: ClosedRange<Double> = 140...620

    private var spalten: [GridItem] {
        let breite = CGFloat(kachel)
        return [GridItem(.adaptive(minimum: breite, maximum: breite * 1.35), spacing: 18, alignment: .top)]
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(hinweis)
                        .font(.footnote)
                        .foregroundStyle(.secondary)

                    LazyVGrid(columns: spalten, spacing: 22) {
                        ForEach(Array(sitzung.seiten.enumerated()), id: \.element.id) { i, s in
                            ziehbar(s, nummer: i + 1)
                        }
                        hinzufuegenKarte
                    }
                    .animation(.snappy, value: sitzung.seiten.map(\.id))
                    // Losgelassen neben den Karten: Ziehen beenden.
                    .onDrop(of: [.text], isTargeted: nil) { _ in
                        gezogen = nil
                        return true
                    }
                }
                .padding(20)
            }
            // Zwei Finger: Karten größer oder kleiner.
            .simultaneousGesture(
                MagnifyGesture()
                    .onChanged { w in
                        let start = kachelBeimZoom ?? kachel
                        if kachelBeimZoom == nil { kachelBeimZoom = kachel }
                        let neu = start * Double(w.magnification)
                        kachel = min(max(neu, Self.kachelBereich.lowerBound), Self.kachelBereich.upperBound)
                    }
                    .onEnded { _ in kachelBeimZoom = nil }
            )
            .background(Color(.systemGroupedBackground))
            .navigationTitle(titel)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fertig") { fertig(.schliessen) }
                }
                ToolbarItemGroup(placement: .primaryAction) {
                    Button("Kleiner", systemImage: "minus.magnifyingglass") {
                        withAnimation(.snappy) { kachel = max(Self.kachelBereich.lowerBound, kachel / 1.3) }
                    }
                    .disabled(kachel <= Self.kachelBereich.lowerBound + 1)
                    Button("Größer", systemImage: "plus.magnifyingglass") {
                        withAnimation(.snappy) { kachel = min(Self.kachelBereich.upperBound, kachel * 1.3) }
                    }
                    .disabled(kachel >= Self.kachelBereich.upperBound - 1)
                }
                if sitzung.ersetzt != nil {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Sichern") { fertig(.ablegen) }
                            .buttonStyle(.glassProminent)
                            .disabled(sitzung.seiten.isEmpty || !sitzung.alleBereit || laedt)
                    }
                }
            }
            .overlay {
                if sitzung.seiten.isEmpty {
                    ContentUnavailableView("Keine Seiten mehr", systemImage: "doc",
                                           description: Text("Scanne eine Seite oder nimm eine aus den Fotos."))
                }
            }
            .confirmationDialog("Seite \(nummer(loeschen)) löschen?",
                                isPresented: Binding(get: { loeschen != nil }, set: { if !$0 { loeschen = nil } }),
                                titleVisibility: .visible) {
                Button("Löschen", role: .destructive) {
                    if let s = loeschen { withAnimation(.snappy) { sitzung.entfernen(s) } }
                    loeschen = nil
                }
            }
            .fullScreenCover(item: Binding(get: { gross.map { Grossauswahl(id: $0) } }, set: { gross = $0?.id })) { a in
                Grossansicht(sitzung: sitzung, auswahl: a.id) { ergebnis in
                    gross = nil
                    if let ergebnis {
                        // Erst nach dem Schließen weiter (Vollbild über Vollbild).
                        Task {
                            try? await Task.sleep(for: .milliseconds(450))
                            fertig(ergebnis)
                        }
                    }
                }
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
                laedt = true
                Task {
                    let bilder = await Fotoleser.bilder(auswahl)
                    fotoAuswahl = []
                    laedt = false
                    await sitzung.hinzufuegen(eingang: bilder)
                }
            }
            .sensoryFeedback(.selection, trigger: sitzung.seiten.map(\.id))
        }
    }

    private var titel: String {
        let n = sitzung.seiten.count
        return n == 1 ? "1 Seite" : "\(n) Seiten"
    }

    private var hinweis: String {
        var t = "Antippen zeigt die Seite groß (mit Zoom). Zum Umsortieren eine Seite gedrückt halten und an ihren neuen Platz ziehen. Die Größe der Karten stellst du oben mit der Lupe oder mit zwei Fingern ein."
        if let alt = sitzung.ersetzt {
            t += " „Sichern“ ersetzt „\(alt.name)“."
        }
        return t
    }

    private func nummer(_ s: Scanseite?) -> Int {
        guard let s, let i = sitzung.seiten.firstIndex(where: { $0.id == s.id }) else { return 0 }
        return i + 1
    }

    // MARK: Karten

    private var vorschauBreite: CGFloat { CGFloat(min(kachel, 220)) }
    private var kartenHoehe: CGFloat { CGFloat(kachel * 1.6) }

    /// Eine Karte, die sich zum Umsortieren ziehen lässt.
    private func ziehbar(_ s: Scanseite, nummer: Int) -> some View {
        karte(s, nummer: nummer)
            .onDrag {
                gezogen = s
                return NSItemProvider(object: s.id.uuidString as NSString)
            } preview: {
                Image(uiImage: s.anzeige)
                    .resizable()
                    .scaledToFit()
                    .frame(width: vorschauBreite)
            }
            .onDrop(of: [.text], delegate: Umsortieren(ziel: s, sitzung: sitzung, gezogen: $gezogen))
    }

    private func karte(_ s: Scanseite, nummer: Int) -> some View {
        let letzte = nummer == sitzung.seiten.count
        return VStack(spacing: 8) {
            Button {
                gross = s.id
            } label: {
                Papierblatt(seitenverhaeltnis: CGFloat(max(0.3, min(s.seitenverhaeltnis, 3)))) {
                    Image(uiImage: s.anzeige)
                        .resizable()
                        .scaledToFill()
                }
                .overlay {
                    if !s.bereit { Scanstrahl() }
                }
                .frame(maxHeight: kartenHoehe)
                .opacity(gezogen?.id == s.id ? 0.35 : 1)
                .scaleEffect(gezogen?.id == s.id ? 0.94 : 1)
            }
            .buttonStyle(.plain)

            HStack(spacing: 6) {
                Text("\(nummer)")
                    .font(.caption.bold())
                    .foregroundStyle(Farbe.tinte)
                    .frame(minWidth: 22, minHeight: 22)
                    .background(Farbe.bernstein, in: Circle())
                Text(s.bereit ? "\(Int(s.originalBreite.rounded())) × \(Int(s.originalHoehe.rounded())) mm" : "wird gelesen …")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer(minLength: 0)
                Menu {
                    Button("Nach vorn", systemImage: "arrow.left") { withAnimation(.snappy) { sitzung.verschieben(s, um: -1) } }
                        .disabled(nummer == 1)
                    Button("Nach hinten", systemImage: "arrow.right") { withAnimation(.snappy) { sitzung.verschieben(s, um: 1) } }
                        .disabled(letzte)
                    Button("An den Anfang", systemImage: "arrow.left.to.line") { withAnimation(.snappy) { sitzung.bewegen(s, an: 0) } }
                        .disabled(nummer == 1)
                    Button("Ans Ende", systemImage: "arrow.right.to.line") {
                        withAnimation(.snappy) { sitzung.bewegen(s, an: sitzung.seiten.count - 1) }
                    }
                    .disabled(letzte)
                    Divider()
                    Button("Groß ansehen", systemImage: "arrow.up.left.and.arrow.down.right") { gross = s.id }
                    Button("In der Vorschau bearbeiten", systemImage: "slider.horizontal.3") { fertig(.zeigen(s)) }
                    Button("Ecken anpassen", systemImage: "crop") { fertig(.ecken(s)) }
                        .disabled(!s.bereit)
                    Button("Drehen", systemImage: "rotate.right") { s.drehen(bogen: sitzung.bogen) }
                    Divider()
                    Button("Seite löschen", systemImage: "trash", role: .destructive) { loeschen = s }
                } label: {
                    Image(systemName: "ellipsis.circle.fill")
                        .font(.title3)
                        .symbolRenderingMode(.hierarchical)
                        .frame(width: 32, height: 32)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Seite \(nummer) bearbeiten")
            }
        }
        // Kein Kontextmenü: langes Drücken gehört allein dem Umsortieren
        // (beides auf derselben Geste machte das Ziehen unzuverlässig).
    }

    /// Die letzte Karte: weitere Seiten dazu.
    private var hinzufuegenKarte: some View {
        VStack(spacing: 10) {
            Button {
                scannerOffen = true
            } label: {
                Label("Scannen", systemImage: "doc.viewfinder")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .disabled(!ScanAnsicht.verfuegbar)

            PhotosPicker(selection: $fotoAuswahl, maxSelectionCount: 20, matching: .images) {
                Label(laedt ? "Lädt …" : "Aus Fotos", systemImage: "photo.on.rectangle")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glass)
            .disabled(laedt)
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 150)
        .background {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
                .foregroundStyle(.secondary.opacity(0.6))
        }
        .overlay(alignment: .top) {
            Image(systemName: "plus.circle.fill")
                .font(.title2)
                .foregroundStyle(Farbe.blau)
                .background(Circle().fill(Color(.systemGroupedBackground)))
                .offset(y: -14)
        }
    }
}

/// Umsortieren beim Ziehen: Schwebt die gezogene Seite über einer anderen,
/// rückt sie gleich an deren Platz — man sieht die neue Reihenfolge schon
/// vor dem Loslassen.
struct Umsortieren: DropDelegate {
    let ziel: Scanseite
    let sitzung: Sitzung
    @Binding var gezogen: Scanseite?

    func dropEntered(info: DropInfo) {
        guard let g = gezogen, g.id != ziel.id,
              let z = sitzung.seiten.firstIndex(where: { $0.id == ziel.id }) else { return }
        withAnimation(.snappy) { sitzung.bewegen(g, an: z) }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }

    func performDrop(info: DropInfo) -> Bool {
        gezogen = nil
        return true
    }

    func dropExited(info: DropInfo) {}
}

private struct Grossauswahl: Identifiable {
    let id: UUID
}

// MARK: - Großansicht

/// Eine Seite bildschirmgroß, mit Zoom (zwei Finger, Doppeltipp); Wischen
/// blättert. Hier erkennt man, welche Seite welche ist — und kann sie
/// gleich an ihren Platz rücken.
struct Grossansicht: View {
    @Bindable var sitzung: Sitzung
    @State var auswahl: UUID
    /// `nil` = nur schließen; sonst danach in der Vorschau weiter.
    var fertig: (SeitenView.Ergebnis?) -> Void

    @State private var loeschenFragen = false

    private var index: Int? { sitzung.seiten.firstIndex { $0.id == auswahl } }

    var body: some View {
        NavigationStack {
            TabView(selection: $auswahl) {
                ForEach(sitzung.seiten) { s in
                    ZoomBild(bild: s.anzeige)
                        .ignoresSafeArea(edges: .bottom)
                        .tag(s.id)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .background(Color.black)
            .navigationTitle(index.map { "Seite \($0 + 1) von \(sitzung.seiten.count)" } ?? "")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fertig") { fertig(nil) }
                }
                ToolbarItemGroup(placement: .primaryAction) {
                    Button("Nach vorn", systemImage: "arrow.left.to.line.compact") { ruecken(-1) }
                        .disabled((index ?? 0) == 0)
                    Button("Nach hinten", systemImage: "arrow.right.to.line.compact") { ruecken(1) }
                        .disabled((index ?? 0) >= sitzung.seiten.count - 1)
                    Menu("Mehr", systemImage: "ellipsis.circle") {
                        if let s = aktuelle {
                            Button("In der Vorschau bearbeiten", systemImage: "slider.horizontal.3") { fertig(.zeigen(s)) }
                            Button("Ecken anpassen", systemImage: "crop") { fertig(.ecken(s)) }
                                .disabled(!s.bereit)
                            Button("Drehen", systemImage: "rotate.right") { s.drehen(bogen: sitzung.bogen) }
                            Divider()
                            Button("Seite löschen", systemImage: "trash", role: .destructive) { loeschenFragen = true }
                        }
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                Text("Zwei Finger oder Doppeltipp zum Vergrößern · Wischen blättert · Pfeile rücken die Seite")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.7))
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity)
                    .background(.black.opacity(0.6))
            }
            .confirmationDialog("Diese Seite löschen?", isPresented: $loeschenFragen, titleVisibility: .visible) {
                Button("Löschen", role: .destructive) {
                    guard let s = aktuelle, let i = index else { return }
                    let rest = sitzung.seiten.filter { $0.id != s.id }
                    withAnimation { sitzung.entfernen(s) }
                    if rest.isEmpty { fertig(nil) } else { auswahl = rest[min(i, rest.count - 1)].id }
                }
            }
        }
        .sensoryFeedback(.selection, trigger: sitzung.seiten.map(\.id))
    }

    private var aktuelle: Scanseite? { sitzung.seiten.first { $0.id == auswahl } }

    private func ruecken(_ um: Int) {
        guard let s = aktuelle else { return }
        withAnimation(.snappy) { sitzung.verschieben(s, um: um) }
    }
}

/// Ein Bild mit echtem Zoom (UIScrollView): zwei Finger, Doppeltipp,
/// verschieben. Ungezoomt lässt es das Wischen der Seitenansicht durch.
struct ZoomBild: UIViewRepresentable {
    let bild: UIImage

    func makeUIView(context: Context) -> UIScrollView {
        let sv = UIScrollView()
        sv.delegate = context.coordinator
        sv.minimumZoomScale = 1
        sv.maximumZoomScale = 6
        sv.showsVerticalScrollIndicator = false
        sv.showsHorizontalScrollIndicator = false
        sv.contentInsetAdjustmentBehavior = .never
        sv.backgroundColor = .black
        let iv = UIImageView(image: bild)
        iv.contentMode = .scaleAspectFit
        iv.isUserInteractionEnabled = true
        sv.addSubview(iv)
        context.coordinator.bildansicht = iv
        let doppel = UITapGestureRecognizer(target: context.coordinator, action: #selector(Koordinator.doppeltipp(_:)))
        doppel.numberOfTapsRequired = 2
        sv.addGestureRecognizer(doppel)
        return sv
    }

    func updateUIView(_ sv: UIScrollView, context: Context) {
        let iv = context.coordinator.bildansicht
        if iv?.image !== bild { iv?.image = bild }
        DispatchQueue.main.async { context.coordinator.einpassen(sv) }
    }

    func makeCoordinator() -> Koordinator { Koordinator() }

    final class Koordinator: NSObject, UIScrollViewDelegate {
        weak var bildansicht: UIImageView?
        private var letzteGroesse: CGSize = .zero

        func viewForZooming(in scrollView: UIScrollView) -> UIView? { bildansicht }

        /// Bild in die Ansicht einpassen (nur bei neuer Größe, ungezoomt).
        func einpassen(_ sv: UIScrollView) {
            guard sv.bounds.size != letzteGroesse || sv.zoomScale == 1, sv.bounds.width > 0 else { return }
            letzteGroesse = sv.bounds.size
            if sv.zoomScale == 1 {
                bildansicht?.frame = CGRect(origin: .zero, size: sv.bounds.size)
                sv.contentSize = sv.bounds.size
            }
        }

        @objc func doppeltipp(_ g: UITapGestureRecognizer) {
            guard let sv = g.view as? UIScrollView else { return }
            if sv.zoomScale > 1.05 {
                sv.setZoomScale(1, animated: true)
            } else {
                let p = g.location(in: bildansicht)
                let massstab: CGFloat = 2.8
                let w = sv.bounds.width / massstab, h = sv.bounds.height / massstab
                sv.zoom(to: CGRect(x: p.x - w / 2, y: p.y - h / 2, width: w, height: h), animated: true)
            }
        }
    }
}
