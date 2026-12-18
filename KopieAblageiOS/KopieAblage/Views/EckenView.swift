import SwiftUI

/// Nachträglich gerade ziehen: das ungeschnittene Ausgangsbild mit vier
/// Griffen auf den Ecken des Blattes. Beim Ziehen zeigt eine Lupe die
/// Ecke vergrößert — der Finger verdeckt sie sonst. „Übernehmen" zieht
/// aus dem Ausgangsbild neu gerade (nie aus dem schon beschnittenen).
struct EckenView: View {
    let seite: Scanseite
    let bogen: Bogen
    var fertig: () -> Void

    @State private var ecken: Viereck
    @State private var anfang: Viereck
    @State private var bild: UIImage?
    @State private var aktiv: Int?
    @State private var griffStart: Eckpunkt?
    @State private var sucht = false
    @State private var nichtGefunden = false
    @State private var rechnet = false

    init(seite: Scanseite, bogen: Bogen, fertig: @escaping () -> Void) {
        self.seite = seite
        self.bogen = bogen
        self.fertig = fertig
        _ecken = State(initialValue: seite.ecken)
        _anfang = State(initialValue: seite.ecken)
    }

    var body: some View {
        NavigationStack {
            GeometryReader { geo in
                let rahmen = bildRahmen(in: geo.size)
                ZStack(alignment: .topLeading) {
                    if let bild {
                        Image(uiImage: bild)
                            .resizable()
                            .frame(width: rahmen.width, height: rahmen.height)
                            .offset(x: rahmen.minX, y: rahmen.minY)

                        // Alles außerhalb des Blattes abgedunkelt.
                        Path { p in
                            p.addRect(rahmen)
                            p.addPath(umriss(in: rahmen))
                        }
                        .fill(Color.black.opacity(0.5), style: FillStyle(eoFill: true))
                        .allowsHitTesting(false)

                        umriss(in: rahmen)
                            .stroke(Farbe.minze, style: StrokeStyle(lineWidth: 2.5, lineJoin: .round))
                            .shadow(color: Farbe.minze.opacity(0.7), radius: 6)
                            .allowsHitTesting(false)

                        ForEach(0..<4, id: \.self) { i in
                            griff(i, in: rahmen)
                        }

                        if let i = aktiv {
                            lupe(bild: bild, ecke: ecken[i], rahmen: rahmen, flaeche: geo.size)
                        }
                    } else {
                        ProgressView().tint(.white)
                            .frame(width: geo.size.width, height: geo.size.height)
                    }
                }
                .coordinateSpace(name: "ecken")
            }
            .padding(.horizontal, 8)
            .background(Farbe.tinte.ignoresSafeArea())
            .safeAreaInset(edge: .bottom) { leiste }
            .overlay {
                if rechnet {
                    ProgressView("Wird gerade gezogen …")
                        .padding(20)
                        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
            }
            .navigationTitle("Ecken anpassen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { fertig() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Übernehmen") { Task { await uebernehmen() } }
                        .buttonStyle(.glassProminent)
                        .disabled(ecken == anfang || rechnet)
                }
            }
            .sensoryFeedback(.selection, trigger: aktiv)
            .task {
                // Kleiner für den Bildschirm — die Ecken sind relativ, das
                // Geradeziehen rechnet am vollen Ausgangsbild.
                let q = seite.quelle
                bild = await Task.detached(priority: .userInitiated) { Bildwerk.verkleinert(q, kante: 1800) }.value
            }
        }
        .preferredColorScheme(.dark)
    }

    // MARK: Bild und Griffe

    /// Wo das Bild liegt: eingepasst, mit Platz rundum für die Griffe.
    private func bildRahmen(in groesse: CGSize) -> CGRect {
        let q = seite.quelle.size
        let platz = CGSize(width: max(groesse.width - 48, 10), height: max(groesse.height - 48, 10))
        let k = min(platz.width / max(q.width, 1), platz.height / max(q.height, 1))
        let b = q.width * k, h = q.height * k
        return CGRect(x: (groesse.width - b) / 2, y: (groesse.height - h) / 2, width: b, height: h)
    }

    private func ort(_ p: Eckpunkt, in r: CGRect) -> CGPoint {
        CGPoint(x: r.minX + CGFloat(p.x) * r.width, y: r.minY + CGFloat(p.y) * r.height)
    }

    private func umriss(in r: CGRect) -> Path {
        Path { p in
            let punkte = ecken.punkte.map { ort($0, in: r) }
            p.move(to: punkte[0])
            for q in punkte.dropFirst() { p.addLine(to: q) }
            p.closeSubpath()
        }
    }

    private func griff(_ i: Int, in r: CGRect) -> some View {
        let mitte = ort(ecken[i], in: r)
        let gross = aktiv == i
        return Circle()
            .fill(Farbe.minze.opacity(gross ? 0.35 : 0.2))
            .overlay(Circle().strokeBorder(.white, lineWidth: 2.5))
            .overlay(Circle().fill(.white).frame(width: 6, height: 6))
            .frame(width: gross ? 40 : 30, height: gross ? 40 : 30)
            .shadow(color: .black.opacity(0.4), radius: 4)
            // Großzügige Trefferfläche — ein Finger ist breiter als der Griff.
            .frame(width: 56, height: 56)
            .contentShape(Circle())
            .position(mitte)
            .animation(.snappy(duration: 0.18), value: gross)
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .named("ecken"))
                    .onChanged { g in
                        if aktiv != i {
                            aktiv = i
                            griffStart = ecken[i]
                        }
                        guard let start = griffStart else { return }
                        // Relativ zum Anfang der Geste: Die Ecke springt
                        // nicht unter den Finger, wenn man daneben greift.
                        let ziel = Eckpunkt(x: start.x + Double(g.translation.width / r.width),
                                            y: start.y + Double(g.translation.height / r.height))
                        ecken = ecken.mitEcke(i, auf: ziel)
                    }
                    .onEnded { _ in
                        aktiv = nil
                        griffStart = nil
                    }
            )
            .accessibilityLabel(["Ecke oben links", "Ecke oben rechts", "Ecke unten rechts", "Ecke unten links"][i])
    }

    /// Vergrößerte Ecke, in der dem Finger gegenüberliegenden oberen Ecke.
    private func lupe(bild: UIImage, ecke: Eckpunkt, rahmen r: CGRect, flaeche: CGSize) -> some View {
        let d: CGFloat = 120
        let zoom: CGFloat = 3
        let links = ecke.x > 0.5
        let mitte = CGPoint(x: links ? d / 2 + 8 : flaeche.width - d / 2 - 8, y: d / 2 + 8)
        let riesig = CGSize(width: r.width * zoom, height: r.height * zoom)
        return ZStack {
            Image(uiImage: bild)
                .resizable()
                .frame(width: riesig.width, height: riesig.height)
                .offset(x: d / 2 - CGFloat(ecke.x) * riesig.width,
                        y: d / 2 - CGFloat(ecke.y) * riesig.height)
                .frame(width: d, height: d, alignment: .topLeading)
            Image(systemName: "plus")
                .font(.system(size: 22, weight: .light))
                .foregroundStyle(Farbe.minze)
        }
        .frame(width: d, height: d)
        .background(Color.black)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(.white, lineWidth: 3))
        .shadow(color: .black.opacity(0.5), radius: 10)
        .position(mitte)
        .allowsHitTesting(false)
        .transition(.scale.combined(with: .opacity))
    }

    // MARK: Leiste

    private var leiste: some View {
        VStack(spacing: 10) {
            Text(nichtGefunden ? "Kein Blatt gefunden – zieh die Ecken von Hand."
                               : "Zieh die vier Punkte auf die Ecken des Blattes.")
                .font(.footnote)
                .foregroundStyle(nichtGefunden ? Farbe.honig : .white.opacity(0.75))
            HStack(spacing: 10) {
                Button {
                    Task { await erkennen() }
                } label: {
                    Label(sucht ? "Sucht …" : "Erkennen", systemImage: "viewfinder")
                        .frame(maxWidth: .infinity)
                }
                .disabled(sucht)
                Button {
                    withAnimation(.snappy) { ecken = .ganz }
                } label: {
                    Label("Ganzes Bild", systemImage: "arrow.up.left.and.arrow.down.right")
                        .frame(maxWidth: .infinity)
                }
                .disabled(ecken.istGanz)
                Button {
                    withAnimation(.snappy) { ecken = anfang }
                } label: {
                    Label("Zurück", systemImage: "arrow.uturn.backward")
                        .frame(maxWidth: .infinity)
                }
                .disabled(ecken == anfang)
            }
            .buttonStyle(.glass)
            .labelStyle(.titleAndIcon)
            .font(.subheadline)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 6)
    }

    // MARK: Aktionen

    private func erkennen() async {
        sucht = true
        nichtGefunden = false
        let gefunden = await Bildwerk.ecken(in: seite.quelle)
        sucht = false
        if let gefunden {
            withAnimation(.spring(response: 0.45, dampingFraction: 0.75)) { ecken = gefunden }
        } else {
            nichtGefunden = true
            // Griffe vom Rand lösen, damit man sie fassen kann.
            if ecken.istGanz { withAnimation(.snappy) { ecken = .eingerueckt(0.08) } }
        }
    }

    /// Schließt sofort; das Geradeziehen und die neue Größenschätzung
    /// laufen weiter — die Vorschau zeigt solange den Scanstrahl.
    private func uebernehmen() async {
        rechnet = true
        let neu = ecken, s = seite, b = bogen
        Task { await s.eckenSetzen(neu, bogen: b) }
        try? await Task.sleep(for: .milliseconds(150))
        fertig()
    }
}
