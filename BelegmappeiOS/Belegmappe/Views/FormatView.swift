import SwiftUI

/// Zeigt, wie ein Beleg auf dem A4-Blatt landet: ein Blatt im Kleinen, darin
/// der Beleg in seiner echten Größe — klein oben links mit Schnittlinie, groß
/// mittig (wie `Druckwerk.bogen` es setzt).
struct BlattSkizze: View {
    /// Größe des Belegs in mm; `nil` = noch unbekannt.
    var belegMM: (breite: Double, hoehe: Double)?
    var bild: UIImage?
    var breite: CGFloat = 120

    var body: some View {
        let faktor = breite / 210
        let hoehe = 297 * faktor
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 3)
                .fill(.white)
                .shadow(color: .black.opacity(0.18), radius: 5, y: 2)
            if let rahmen = lage(faktor: faktor) {
                Group {
                    if let bild {
                        Image(uiImage: bild).resizable().scaledToFill()
                    } else {
                        Color.gray.opacity(0.25)
                    }
                }
                .frame(width: rahmen.width, height: rahmen.height)
                .clipped()
                .overlay {
                    if klein {
                        Rectangle()
                            .stroke(style: StrokeStyle(lineWidth: 0.6, dash: [3, 2]))
                            .foregroundStyle(.gray)
                            .padding(-2)
                    }
                }
                .offset(x: rahmen.minX, y: rahmen.minY)
            }
        }
        .frame(width: breite, height: hoehe)
        .accessibilityLabel(beschreibung)
    }

    private var klein: Bool {
        guard let m = belegMM else { return false }
        return Papierformat.punkte(m.breite) <= 440 && Papierformat.punkte(m.hoehe) <= 440
    }

    private func lage(faktor: CGFloat) -> CGRect? {
        guard let m = belegMM else { return nil }
        var w = m.breite, h = m.hoehe
        // Größer als A4 wird verkleinert, nie vergrößert.
        let s = min(1, 210 / w, 297 / h)
        w *= s
        h *= s
        if klein {
            return CGRect(x: 10 * faktor, y: 10 * faktor, width: w * faktor, height: h * faktor)
        }
        return CGRect(x: (210 - w) / 2 * faktor, y: (297 - h) / 2 * faktor, width: w * faktor, height: h * faktor)
    }

    private var beschreibung: String {
        guard let m = belegMM else { return "Blatt" }
        return "Beleg \(Int(m.breite.rounded())) mal \(Int(m.hoehe.rounded())) Millimeter auf einem A4-Blatt"
    }
}

enum Formattext {
    static func mass(_ m: (breite: Double, hoehe: Double)?) -> String {
        guard let m else { return "" }
        return "\(Int(m.breite.rounded())) × \(Int(m.hoehe.rounded())) mm"
    }

    static func titel(_ f: Papierformat?) -> String {
        f?.titel ?? "Wie die Datei"
    }
}

/// Eine Seite: Skizze auf dem Blatt, Art und Format zum Umstellen.
/// Wer die Art ändert, bekommt das passende Format gleich mit.
struct BlattZeile: View {
    let nummer: Int
    let bild: UIImage?
    /// Form der Seite (Breite, Höhe in beliebiger Einheit).
    let form: CGSize?
    @Binding var blatt: Blatt
    var erkannt = false
    /// Größe der Datei in mm — für „Wie die Datei"; `nil` = Wahl nicht anbieten.
    var dateiMM: (breite: Double, hoehe: Double)?

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            BlattSkizze(belegMM: zielMM, bild: bild, breite: 50)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text("Seite \(nummer)").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    if erkannt { ErkanntMarke() }
                }
                Menu {
                    Picker("Art der Seite", selection: artBindung) {
                        ForEach(Seitenart.allCases) { a in
                            Label(a.titel, systemImage: a.symbol).tag(a)
                        }
                    }
                } label: {
                    Label(blatt.art.titel, systemImage: blatt.art.symbol)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Stil.petrol)
                }
                Menu {
                    Picker("Papierformat", selection: $blatt.format.animation(.spring)) {
                        if dateiMM != nil {
                            Text("Wie die Datei").tag(Papierformat?.none)
                        }
                        ForEach(Papierformat.allCases) { f in
                            Label(f.titel, systemImage: f.symbol).tag(Optional(f))
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(Formattext.titel(blatt.format))
                        Text(Formattext.mass(zielMM)).monospacedDigit().foregroundStyle(.secondary)
                        Image(systemName: "chevron.up.chevron.down").font(.caption2.weight(.bold))
                    }
                    .font(.caption)
                }
                if blatt.format == .eigen {
                    Stepper(value: breiteBindung, in: 30...300, step: 5) {
                        Text("Breite: \(breiteBindung.wrappedValue) mm").font(.caption).monospacedDigit()
                    }
                }
            }
            Spacer(minLength: 0)
        }
    }

    private var artBindung: Binding<Seitenart> {
        Binding(get: { blatt.art }, set: { neu in
            withAnimation(.spring) {
                blatt.art = neu
                if let f = form {
                    blatt.format = Papierformat.vorschlag(fuer: neu, breite: Double(f.width), hoehe: Double(f.height))
                }
            }
        })
    }

    private var breiteBindung: Binding<Int> {
        Binding(get: { blatt.breiteMM ?? Papierformat.eigeneVorgabeMM }, set: { blatt.breiteMM = $0 })
    }

    private var zielMM: (breite: Double, hoehe: Double)? {
        guard blatt.format != nil else { return dateiMM }
        guard let f = form else { return nil }
        return blatt.seite(breite: Double(f.width), hoehe: Double(f.height))
    }
}

/// Art und Papierformat JE SEITE einer gesicherten Rechnung ändern. Das PDF
/// wird dabei auf die echten Größen gesetzt (verlustfrei), der Ordner
/// nachgezogen.
struct FormatView: View {
    let rechnungID: UUID
    let scan: URL
    /// Erkannte Angaben für Rechnungen, die noch keine haben.
    var vorschlag: [Blatt]?

    @Environment(Belegwerk.self) private var werk
    @Environment(\.dismiss) private var schliessen
    @State private var blaetter: [Blatt] = []
    @State private var vorher: [Blatt] = []
    @State private var groessen: [CGSize] = []
    @State private var bilder: [UIImage] = []
    @State private var arbeitet = false
    @State private var geladen = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(blaetter.indices, id: \.self) { i in
                        BlattZeile(nummer: i + 1,
                                   bild: i < bilder.count ? bilder[i] : nil,
                                   form: i < groessen.count ? groessen[i] : nil,
                                   blatt: $blaetter[i],
                                   erkannt: vorschlag != nil && i < vorher.count && blaetter[i] != vorher[i],
                                   dateiMM: dateiMM(i))
                            .padding(.vertical, 4)
                    }
                    if blaetter.isEmpty { ProgressView().frame(maxWidth: .infinity) }
                } header: {
                    Text("Seiten")
                } footer: {
                    Text("Jede Seite kommt in ihrer echten Größe aufs A4-Blatt, kleine oben links mit Schnittlinie. Ob ein Blatt A4 oder A5 ist, lässt sich am Scan nicht erkennen – beide haben dieselbe Form.")
                }
            }
            .navigationTitle("Seiten und Formate")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { schliessen() } }
                ToolbarItem(placement: .confirmationAction) {
                    if arbeitet {
                        ProgressView()
                    } else {
                        Button("Übernehmen") { Task { await uebernehmen() } }
                            .disabled(blaetter.isEmpty || (blaetter == vorher && vorschlag == nil))
                    }
                }
            }
            .task { await laden() }
        }
    }

    private func dateiMM(_ i: Int) -> (breite: Double, hoehe: Double)? {
        guard i < groessen.count else { return nil }
        return (Papierformat.millimeter(Double(groessen[i].width)), Papierformat.millimeter(Double(groessen[i].height)))
    }

    private func laden() async {
        guard !geladen else { return }
        geladen = true
        guard let r = werk.rechnung(rechnungID), let d = try? Data(contentsOf: scan) else { return }
        groessen = PDFWerk.seitengroessen(d)
        let gespeichert = groessen.indices.map { r.blatt($0) }
        vorher = gespeichert
        if let vorschlag, vorschlag.count == groessen.count {
            blaetter = vorschlag
        } else {
            blaetter = gespeichert
        }
        bilder = await Task.detached(priority: .userInitiated) { PDFWerk.seitenbilder(d, breite: 240) }.value
    }

    private func uebernehmen() async {
        guard var r = werk.rechnung(rechnungID), let daten = try? Data(contentsOf: scan) else { return }
        arbeitet = true
        let angaben = blaetter
        let neu = await Task.detached(priority: .userInitiated) {
            PDFWerk.formatieren(daten, blaetter: angaben)
        }.value
        // Was jetzt in der Datei steht, ist die Größe — ab hier gelten die Seiten.
        r.blaetter = angaben
        r.format = nil
        r.formatBreiteMM = nil
        werk.scanErsetzen(neu, seiten: PDFWerk.seitenzahl(neu), rechnung: r)
        werk.meldung = .init(text: "Seiten gesichert: " + (Blattsumme.text(angaben)), symbol: "ruler")
        arbeitet = false
        schliessen()
    }
}

enum Blattsumme {
    /// „Rechnung + Verordnung (A5)" — kurz für Meldungen und Hinweise.
    static func text(_ blaetter: [Blatt]) -> String {
        var teile: [String] = []
        for b in blaetter {
            let t = b.art.titel + (b.format.map { $0 == .a4 ? "" : " (\($0.titel))" } ?? "")
            if !teile.contains(t) { teile.append(t) }
        }
        return teile.joined(separator: " + ")
    }
}
