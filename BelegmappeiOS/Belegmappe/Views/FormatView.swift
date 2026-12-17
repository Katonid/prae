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

/// Das Papierformat einer gesicherten Rechnung ändern. Das PDF wird dabei
/// auf die echte Größe gesetzt (verlustfrei), der Ordner nachgezogen.
struct FormatView: View {
    let rechnungID: UUID
    let scan: URL
    var vorschlag: Papierformat?

    @Environment(Belegwerk.self) private var werk
    @Environment(\.dismiss) private var schliessen
    @State private var wahl: Papierformat?
    @State private var breiteMM = Papierformat.eigeneVorgabeMM
    @State private var seite: CGSize?
    @State private var bild: UIImage?
    @State private var arbeitet = false
    @State private var geladen = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(alignment: .top, spacing: 18) {
                        BlattSkizze(belegMM: zielMM, bild: bild, breite: 110)
                        VStack(alignment: .leading, spacing: 6) {
                            Text(Formattext.titel(wahl)).font(.headline)
                            Text(zielMM.map { Formattext.mass($0) } ?? "")
                                .font(.subheadline.monospacedDigit())
                                .foregroundStyle(.secondary)
                            Text("So kommt der Beleg aufs A4-Blatt: in echter Größe, kleine Belege oben links mit Schnittlinie.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 6)
                }
                Section {
                    if aktuell == nil {
                        zeile(nil, titel: "Wie die Datei", hinweis: dateiHinweis, symbol: "doc.badge.ellipsis")
                    }
                    ForEach(Papierformat.allCases) { f in
                        zeile(f, titel: f.titel, hinweis: f.hinweis, symbol: f.symbol)
                    }
                    if wahl == .eigen {
                        Stepper(value: $breiteMM, in: 30...300, step: 5) {
                            Text("Breite: \(breiteMM) mm").monospacedDigit()
                        }
                    }
                } header: {
                    Text("Papierformat")
                } footer: {
                    Text("Ob ein Blatt A4 oder A5 ist, lässt sich am Scan nicht erkennen – beide haben dieselbe Form. Was nicht A4 ist, hier einstellen.")
                }
            }
            .navigationTitle("Papierformat")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { schliessen() } }
                ToolbarItem(placement: .confirmationAction) {
                    if arbeitet {
                        ProgressView()
                    } else {
                        Button("Übernehmen") { Task { await uebernehmen() } }
                            .disabled(!geaendert)
                    }
                }
            }
            .task { await laden() }
        }
    }

    private var aktuell: Papierformat? { werk.rechnung(rechnungID)?.format }

    private var geaendert: Bool {
        guard let r = werk.rechnung(rechnungID) else { return false }
        if wahl != r.format { return true }
        return wahl == .eigen && breiteMM != (r.formatBreiteMM ?? Papierformat.eigeneVorgabeMM)
    }

    private var dateiHinweis: String {
        guard let s = seite else { return "unverändert" }
        let m = (breite: Papierformat.millimeter(Double(s.width)), hoehe: Papierformat.millimeter(Double(s.height)))
        return "zurzeit " + Formattext.mass(m)
    }

    /// Größe der ersten Seite nach der Wahl, in mm.
    private var zielMM: (breite: Double, hoehe: Double)? {
        guard let s = seite else { return nil }
        guard let wahl else {
            return (Papierformat.millimeter(Double(s.width)), Papierformat.millimeter(Double(s.height)))
        }
        return wahl.seite(breite: Double(s.width), hoehe: Double(s.height), eigeneBreiteMM: breiteMM)
    }

    private func zeile(_ f: Papierformat?, titel: String, hinweis: String, symbol: String) -> some View {
        Button {
            withAnimation(.spring(duration: 0.35)) { wahl = f }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .frame(width: 26)
                    .foregroundStyle(Stil.petrol)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(titel).foregroundStyle(.primary)
                        if f != nil && f == vorschlag && f != aktuell {
                            Text("erkannt")
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background(Stil.petrol.opacity(0.15), in: Capsule())
                                .foregroundStyle(Stil.petrol)
                        }
                    }
                    Text(hinweis).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if wahl == f {
                    Image(systemName: "checkmark").font(.body.weight(.semibold)).foregroundStyle(Stil.petrol)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func laden() async {
        guard !geladen else { return }
        geladen = true
        let r = werk.rechnung(rechnungID)
        wahl = r?.format ?? vorschlag
        breiteMM = r?.formatBreiteMM ?? Papierformat.eigeneVorgabeMM
        if let d = try? Data(contentsOf: scan) { seite = PDFWerk.ersteSeite(d) }
        bild = await Vorschaubilder.shared.laden(url: scan, schluessel: rechnungID.uuidString, breite: 300)
    }

    private func uebernehmen() async {
        guard var r = werk.rechnung(rechnungID), let daten = try? Data(contentsOf: scan) else { return }
        guard let f = wahl else {
            schliessen()
            return
        }
        arbeitet = true
        let breite = breiteMM
        let neu = await Task.detached(priority: .userInitiated) {
            PDFWerk.formatieren(daten, format: f, eigeneBreiteMM: f == .eigen ? breite : nil)
        }.value
        r.format = f
        r.formatBreiteMM = f == .eigen ? breite : nil
        werk.scanErsetzen(neu, seiten: PDFWerk.seitenzahl(neu), rechnung: r)
        werk.meldung = .init(text: "Papierformat: \(f.titel)", symbol: "ruler")
        arbeitet = false
        schliessen()
    }
}
