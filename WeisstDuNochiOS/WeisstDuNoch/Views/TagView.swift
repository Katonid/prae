import SwiftUI

/// Was die große Ansicht zeigen soll.
struct Schau: Identifiable {
    let id = UUID()
    let aufnahmen: [Aufnahme]
    let start: Int
    let laeuft: Bool
}

struct TagView: View {
    /// Gesetzt, wenn der Verteiler die Vorschau ansieht.
    var schliessen: (() -> Void)?
    /// Beim Antippen des Widgets: gleich dieses Foto groß zeigen.
    var startfoto: String?
    @Environment(Empfang.self) private var empfang
    @State private var licht: UIImage?
    @State private var schau: Schau?
    @State private var gesprungen = false

    var body: some View {
        GeometryReader { geo in
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    kopf
                    inhalt(breite: min(geo.size.width, 900) - 32, hoehe: geo.size.height)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
                .frame(maxWidth: 900)
                .frame(maxWidth: .infinity)
            }
            .refreshable { empfang.aktualisiere() }
            .environment(\.filmeRuhen, schau != nil)
            .id(empfang.tag)      // neuer Tag: von oben, Auftakt von vorn
        }
        .task(id: gesprungen ? -1 : empfang.stand) {
            guard let startfoto, !gesprungen else { return }
            let alle = (empfang.blaetter[empfang.tag]?.gruppen ?? []).flatMap(\.aufnahmen)
            guard let i = alle.firstIndex(where: { $0.id == startfoto }) else { return }
            try? await Task.sleep(for: .milliseconds(700))     // erst muss diese Seite selbst stehen
            guard !Task.isCancelled else { return }
            gesprungen = true
            if schau == nil { schau = Schau(aufnahmen: alle, start: i, laeuft: false) }
        }
        .background(Licht(bild: licht))
        .safeAreaInset(edge: .bottom) { leiste }
        .fullScreenCover(item: $schau) { s in
            // Eine eigene Ebene über der Tagesseite, also auch eigener Schutz. Die Vorschau
            // des Verteilers zeigt eigene Fotos und bleibt frei.
            let gross = GrosseAnsicht(schau: s, zu: { schau = nil }).environment(empfang)
            if schliessen == nil { Aufnahmeschutz { gross }.preferredColorScheme(.dark) } else { gross }
        }
    }

    private var kopf: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text(empfang.person.map { "Weißt du noch, \($0.name)?" } ?? "Weißt du noch?")
                    .font(.system(.headline, design: .rounded)).foregroundStyle(.schimmer)
                Text(empfang.tag.text("d. MMMM"))
                    .font(.system(.largeTitle, design: .rounded, weight: .heavy))
                    .accessibilityAddTraits(.isHeader)
            }
            Spacer()
            if let schliessen {
                Button(action: schliessen) {
                    Image(systemName: "xmark").font(.headline).foregroundStyle(.white)
                        .frame(width: 44, height: 44).background(.white.opacity(0.14), in: Circle())
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.cancelAction)
                .accessibilityLabel("Vorschau schließen")
            }
        }
        .padding(.top, 8)
    }

    @ViewBuilder
    private func inhalt(breite: CGFloat, hoehe: CGFloat) -> some View {
        let blatt = empfang.blaetter[empfang.tag]
        let gruppen = blatt?.gruppen ?? []
        if let erste = gruppen.first {
            let reihenfolge = gruppen.flatMap(\.aufnahmen)
            let oeffne = { (a: Aufnahme) in
                schau = Schau(aufnahmen: reihenfolge, start: reihenfolge.firstIndex(of: a) ?? 0, laeuft: false)
            }
            Auftakt(gruppe: erste, vonJahr: empfang.tag.jahr, abstand: blatt?.abstand ?? 0, breite: breite, hoehe: hoehe,
                    licht: $licht, oeffne: oeffne,
                    abspielen: reihenfolge.count > 1 ? { schau = Schau(aufnahmen: reihenfolge, start: 0, laeuft: true) } : nil)
            ForEach(gruppen.dropFirst()) { g in
                WeiteresJahr(gruppe: g, breite: breite, licht: $licht, oeffne: oeffne)
            }
        } else {
            switch empfang.zustand {
            case .laedt: ProgressView("Fotos werden geholt …").frame(maxWidth: .infinity).padding(.top, 120)
            case .bereit: meldung("Für diesen Tag ist nichts da.")
            case .keineEinladung:
                meldung("Es gibt gerade keine Einladung für dich. Tippe auf den Link in der Nachricht, die du bekommen hast.")
            case .fehler(let text):
                meldung(text)
                Button("Noch einmal versuchen") { empfang.aktualisiere() }.buttonStyle(Hauptknopf()).frame(maxWidth: .infinity)
            }
        }
    }

    private func meldung(_ text: String) -> some View {
        Text(text).font(.system(.title3, design: .rounded)).multilineTextAlignment(.center)
            .foregroundStyle(Color.leise).frame(maxWidth: .infinity).padding(.top, 100)
    }

    private var leiste: some View {
        HStack(spacing: 6) {
            Button { empfang.gehe(um: -1) } label: { Image(systemName: "chevron.left").frame(width: 52, height: 46).contentShape(Rectangle()) }
                .accessibilityLabel("Tag davor")
                .keyboardShortcut(.leftArrow, modifiers: [])
                .disabled(!empfang.kannZurueck)
            Button { empfang.geheZuHeute() } label: { Text("Heute").frame(minWidth: 70, minHeight: 46).contentShape(Rectangle()) }
                .disabled(empfang.istHeute)
            Button { empfang.gehe(um: 1) } label: { Image(systemName: "chevron.right").frame(width: 52, height: 46).contentShape(Rectangle()) }
                .accessibilityLabel("Tag danach")
                .keyboardShortcut(.rightArrow, modifiers: [])
                .disabled(empfang.istHeute)
        }
        .font(.system(.headline, design: .rounded))
        .buttonStyle(Leistenknopf())
        .background(Color.grund.opacity(0.65), in: Capsule())
        .background(.ultraThinMaterial, in: Capsule())
        .padding(.bottom, 6)
    }
}

private struct Leistenknopf: ButtonStyle {
    @Environment(\.isEnabled) private var an
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.foregroundStyle(.white.opacity(an ? (configuration.isPressed ? 0.6 : 1) : 0.3))
    }
}

/// Das erste Foto öffnet sich wie eine Blende, die Jahreszahl zählt zurück.
private struct Auftakt: View {
    let gruppe: Gruppe
    let vonJahr: Int
    let abstand: Int
    let breite: CGFloat
    let hoehe: CGFloat
    @Binding var licht: UIImage?
    let oeffne: (Aufnahme) -> Void
    let abspielen: (() -> Void)?

    @Environment(\.accessibilityReduceMotion) private var ruhig
    @State private var offen = false
    @State private var blendeSteht = false
    @State private var winzig: UIImage?

    var body: some View {
        let held = gruppe.aufnahmen[0]
        VStack(alignment: .leading, spacing: 18) {
            Button { oeffne(held) } label: {
                Foto(aufnahme: held, kante: 2000, beiBild: { bild in
                    winzig = Licht.winzig(bild)
                    licht = winzig
                    oeffneBlende()
                }, bewegt: blendeSteht)
                .frame(width: breite, height: min(breite / max(held.form, 0.6), hoehe * 0.66))
                .overlay {
                    LinearGradient(stops: [.init(color: .clear, location: 0.3), .init(color: .black.opacity(0.8), location: 1)],
                                   startPoint: .top, endPoint: .bottom)
                }
                .overlay(alignment: .topTrailing) { Marke(aufnahme: held) }
                .overlay(alignment: .bottomLeading) { titel.padding(18) }
                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                .mask { Blende(offen: offen || ruhig ? 1 : 0.02) }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(gruppe.ueberschrift), \(held.istVideo ? "Video" : "Foto") öffnen")
            .shadow(color: .black.opacity(0.5), radius: 24, y: 14)
            .onScrollVisibilityChange(threshold: 0.4) { if $0, let winzig { licht = winzig } }

            if abstand > 0 {
                Text("Von diesem Tag gibt es keine Aufnahme. Das hier ist die letzte Erinnerung davor.")
                    .font(.system(.subheadline, design: .rounded)).foregroundStyle(Color.leise)
            }
            if let text = held.text { Notiz(text: text) }
            if let abspielen {
                Button(action: abspielen) { Label("Rückblick abspielen", systemImage: "play.fill") }
                    .buttonStyle(Hauptknopf())
            }
            Bilderreihen(aufnahmen: Array(gruppe.aufnahmen.dropFirst()), breite: breite, oeffne: oeffne)
        }
        // Bild nicht ladbar: Text trotzdem zeigen.
        .task {
            try? await Task.sleep(for: .seconds(5))
            oeffneBlende()
        }
    }

    private var titel: some View {
        VStack(alignment: .leading, spacing: 0) {
            Jahreszahl(wert: Double(offen || ruhig ? gruppe.aufnahmen[0].tag.jahr : vonJahr))
            Text(gruppe.ueberschrift).font(.system(.title2, design: .rounded, weight: .bold))
            Text(gruppe.aufnahmen[0].tag.text("EEEE, d. MMMM yyyy")).font(.system(.subheadline, design: .rounded))
        }
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(0.6), radius: 6)
        .multilineTextAlignment(.leading)
    }

    private func oeffneBlende() {
        guard !offen else { return }
        withAnimation(ruhig ? nil : .easeOut(duration: 1.4)) { offen = true } completion: { blendeSteht = true }
    }
}

private struct WeiteresJahr: View {
    let gruppe: Gruppe
    let breite: CGFloat
    @Binding var licht: UIImage?
    let oeffne: (Aufnahme) -> Void
    @Environment(Empfang.self) private var empfang
    @State private var fuellung: UIImage?
    @State private var winzig: UIImage?

    var body: some View {
        let erste = gruppe.aufnahmen[0]
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 0) {
                // Die Jahreszahl ist mit dem Foto dieses Jahres gefüllt; der helle Schleier
                // hält sie auch bei dunklen Fotos lesbar.
                Jahreszahl(wert: Double(erste.tag.jahr))
                    .foregroundStyle(.white.opacity(fuellung == nil ? 1 : 0))
                    .overlay {
                        if let fuellung {
                            Color.clear.overlay { Image(uiImage: fuellung).resizable().scaledToFill() }
                                .overlay(.white.opacity(0.45))
                                .clipped()
                                .mask { Jahreszahl(wert: Double(erste.tag.jahr)) }
                        }
                    }
                Text(gruppe.ueberschrift).font(.system(.title2, design: .rounded, weight: .bold))
                Text(erste.tag.text("EEEE, d. MMMM yyyy"))
                    .font(.system(.subheadline, design: .rounded)).foregroundStyle(Color.leise)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            Bilderreihen(aufnahmen: gruppe.aufnahmen, breite: breite, oeffne: oeffne)
        }
        .padding(.top, 26)
        .task(id: fuellung == nil ? empfang.stand : -1) {
            guard fuellung == nil, let bild = await Bildquelle.lies(empfang.ablage.bild(erste.id), kante: 600) else { return }
            fuellung = bild
            winzig = Licht.winzig(bild)
        }
        .onScrollVisibilityChange(threshold: 0.35) { if $0, let winzig { licht = winzig } }
    }
}

/// Zeilen gleicher Höhe, in denen jedes Bild seine Form behält. Aufnahmen mit Text
/// bekommen eine eigene Zeile, der Text steht wie handgeschrieben darunter.
private struct Bilderreihen: View {
    let aufnahmen: [Aufnahme]
    let breite: CGFloat
    let oeffne: (Aufnahme) -> Void
    private let luecke: CGFloat = 8

    private func form(_ a: Aufnahme) -> CGFloat { min(max(a.form, 0.6), 2.2) }

    private var zeilen: [[Aufnahme]] {
        let voll = max(1.6, breite / 230)
        var aus: [[Aufnahme]] = [], jetzt: [Aufnahme] = [], summe: CGFloat = 0
        func ab() { if !jetzt.isEmpty { aus.append(jetzt); jetzt = []; summe = 0 } }
        for a in aufnahmen {
            if a.text != nil { ab(); aus.append([a]); continue }
            jetzt.append(a)
            summe += form(a)
            if summe >= voll { ab() }
        }
        ab()
        return aus
    }

    var body: some View {
        LazyVStack(alignment: .leading, spacing: luecke) {
            ForEach(zeilen, id: \.first!.id) { zeile in
                let summe = zeile.reduce(0) { $0 + form($1) }
                let hoehe = min((breite - luecke * CGFloat(zeile.count - 1)) / summe, 420)
                HStack(spacing: luecke) {
                    ForEach(zeile) { a in
                        Button { oeffne(a) } label: {
                            Foto(aufnahme: a, kante: 1000)
                                .frame(width: hoehe * form(a), height: hoehe)
                                .overlay(alignment: .topTrailing) { Marke(aufnahme: a) }
                                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(a.istVideo ? "Video" : "Foto") von \(a.uhrzeit) Uhr öffnen")
                    }
                }
                if let text = zeile[0].text { Notiz(text: text).padding(.vertical, 8) }
            }
        }
    }
}

private struct Marke: View {
    let aufnahme: Aufnahme
    var body: some View {
        if aufnahme.istVideo || aufnahme.istLive {
            Image(systemName: aufnahme.istVideo ? "play.fill" : "livephoto")
                .font(.footnote.bold()).foregroundStyle(.white)
                .padding(8).background(.black.opacity(0.45), in: Circle()).padding(10)
        }
    }
}
