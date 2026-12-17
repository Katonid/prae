import SwiftUI

/// Farben und Formen der App an EINER Stelle.
enum Stil {
    static let petrol = Color(red: 0.03, green: 0.50, blue: 0.52)
    static let tinte = Color(red: 0.09, green: 0.11, blue: 0.27)
    static let violett = Color(red: 0.36, green: 0.27, blue: 0.80)
    static let koralle = Color(red: 0.98, green: 0.44, blue: 0.31)
    static let bernstein = Color(red: 0.97, green: 0.66, blue: 0.16)
    static let minze = Color(red: 0.16, green: 0.74, blue: 0.56)
    static let rot = Color(red: 0.92, green: 0.26, blue: 0.30)

    static let personenfarben: [Color] = [
        Color(red: 0.03, green: 0.55, blue: 0.58),
        Color(red: 0.38, green: 0.32, blue: 0.86),
        Color(red: 0.95, green: 0.42, blue: 0.33),
        Color(red: 0.85, green: 0.30, blue: 0.58),
        Color(red: 0.95, green: 0.62, blue: 0.10),
        Color(red: 0.16, green: 0.56, blue: 0.92),
        Color(red: 0.20, green: 0.68, blue: 0.40),
        Color(red: 0.55, green: 0.42, blue: 0.32),
    ]

    static func person(_ index: Int) -> Color {
        personenfarben[((index % personenfarben.count) + personenfarben.count) % personenfarben.count]
    }

    static func verlauf(_ index: Int) -> LinearGradient {
        let a = person(index)
        return LinearGradient(colors: [a.opacity(0.95), a.mix(with: .black, by: 0.25)],
                              startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    static let marke = LinearGradient(colors: [petrol, violett], startPoint: .topLeading, endPoint: .bottomTrailing)

    static func farbe(_ d: Rechnung.Dringlichkeit) -> Color {
        switch d {
        case .ueberfaellig: return rot
        case .heute: return koralle
        case .bald: return bernstein
        case .offen: return petrol
        case .ohneZiel: return .secondary
        case .bezahlt: return minze
        }
    }
}

// MARK: - Hintergrund

/// Ein langsam fließender Farbverlauf — die Bühne für Start, Sperre und
/// Personenwahl. `TimelineView` zeichnet ihn neu; die Punkte wandern auf
/// Kreisbahnen, damit nichts springt.
struct Aurora: View {
    var dunkel = true
    var tempo: Double = 0.18

    var body: some View {
        TimelineView(.animation) { zeit in
            let t = zeit.date.timeIntervalSinceReferenceDate * tempo
            MeshGradient(
                width: 3, height: 3,
                points: [
                    [0, 0], [0.5, 0], [1, 0],
                    [0, 0.5], [Float(0.5 + 0.18 * sin(t)), Float(0.5 + 0.15 * cos(t * 1.3))], [1, 0.5],
                    [0, 1], [Float(0.5 + 0.12 * cos(t * 0.8)), 1], [1, 1],
                ],
                colors: dunkel ? [
                    Stil.tinte, Stil.violett.mix(with: Stil.tinte, by: 0.35), Stil.tinte,
                    Stil.petrol.mix(with: Stil.tinte, by: 0.3), Stil.petrol, Stil.violett.mix(with: .black, by: 0.2),
                    Color(red: 0.04, green: 0.06, blue: 0.16), Stil.petrol.mix(with: .black, by: 0.45), Stil.tinte,
                ] : [
                    Stil.petrol.opacity(0.55), Stil.violett.opacity(0.45), Stil.koralle.opacity(0.30),
                    Stil.petrol.opacity(0.30), Stil.violett.opacity(0.25), Stil.petrol.opacity(0.35),
                    Color.clear, Color.clear, Color.clear,
                ]
            )
        }
        .ignoresSafeArea()
    }
}

// MARK: - Markenzeichen

/// Das Zeichen der App: drei aufgefächerte Blätter, über das vordere läuft
/// ein Scanstrahl, unten rechts sitzt ein Häkchen. Es wird beim Start
/// AUFGEBAUT — erst die Blätter, dann der Strahl, dann das Häkchen.
struct Markenzeichen: View {
    var groesse: CGFloat = 120
    var gefaechert = true
    var strahl: CGFloat = -1      // -1 = aus, 0…1 = Lage des Scanstrahls
    var haekchen = true

    var body: some View {
        let b = groesse * 0.62
        let h = groesse * 0.80
        ZStack {
            blatt.fill(Stil.violett.opacity(0.55)).frame(width: b, height: h)
                .rotationEffect(.degrees(gefaechert ? -14 : 0), anchor: .bottom)
                .offset(x: gefaechert ? -groesse * 0.10 : 0)
            blatt.fill(Stil.petrol.opacity(0.75)).frame(width: b, height: h)
                .rotationEffect(.degrees(gefaechert ? 9 : 0), anchor: .bottom)
                .offset(x: gefaechert ? groesse * 0.08 : 0)
            ZStack(alignment: .topLeading) {
                blatt.fill(.white).frame(width: b, height: h)
                    .shadow(color: .black.opacity(0.25), radius: groesse * 0.06, y: groesse * 0.03)
                VStack(alignment: .leading, spacing: groesse * 0.055) {
                    Capsule().fill(Stil.petrol).frame(width: b * 0.48, height: groesse * 0.05)
                    ForEach(0..<4, id: \.self) { i in
                        Capsule().fill(Stil.tinte.opacity(0.16))
                            .frame(width: b * (i == 3 ? 0.42 : 0.68), height: groesse * 0.035)
                    }
                    Spacer(minLength: 0)
                    HStack {
                        Spacer()
                        Capsule().fill(Stil.koralle.opacity(0.85)).frame(width: b * 0.30, height: groesse * 0.045)
                    }
                }
                .padding(groesse * 0.085)
                .frame(width: b, height: h, alignment: .topLeading)
                if strahl >= 0 {
                    LinearGradient(colors: [.clear, Stil.minze.opacity(0.75), .clear],
                                   startPoint: .top, endPoint: .bottom)
                        .frame(width: b, height: groesse * 0.16)
                        .offset(y: strahl * h - groesse * 0.08)
                        .frame(width: b, height: h, alignment: .topLeading)
                        .clipShape(blatt)
                    Rectangle().fill(Stil.minze)
                        .frame(width: b, height: 2)
                        .offset(y: strahl * h)
                        .shadow(color: Stil.minze, radius: 6)
                }
            }
            .frame(width: b, height: h)
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: groesse * 0.30, weight: .bold))
                .symbolRenderingMode(.palette)
                .foregroundStyle(.white, Stil.minze)
                .shadow(color: .black.opacity(0.25), radius: 4, y: 2)
                .offset(x: b * 0.45, y: h * 0.38)
                .scaleEffect(haekchen ? 1 : 0.01)
                .opacity(haekchen ? 1 : 0)
        }
        .frame(width: groesse, height: groesse)
    }

    private var blatt: RoundedRectangle {
        RoundedRectangle(cornerRadius: groesse * 0.08, style: .continuous)
    }
}

// MARK: - Avatar

struct Avatar: View {
    var person: Person?
    var groesse: CGFloat = 44

    var body: some View {
        ZStack {
            if let person {
                Circle().fill(Stil.verlauf(person.farbe))
                Text(person.initialen)
                    .font(.system(size: groesse * 0.38, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
            } else {
                Circle().fill(Stil.marke)
                Image(systemName: "person.2.fill")
                    .font(.system(size: groesse * 0.36, weight: .semibold))
                    .foregroundStyle(.white)
            }
        }
        .frame(width: groesse, height: groesse)
        .overlay(Circle().strokeBorder(.white.opacity(0.35), lineWidth: max(1, groesse * 0.03)))
    }
}

// MARK: - Fortschrittsring

struct Fortschrittsring: View {
    var erledigt: Int
    var gesamt: Int
    var farbe: Color = Stil.minze
    var groesse: CGFloat = 34

    var body: some View {
        let anteil = gesamt > 0 ? Double(erledigt) / Double(gesamt) : 0
        ZStack {
            Circle().stroke(farbe.opacity(0.18), lineWidth: groesse * 0.12)
            Circle().trim(from: 0, to: anteil)
                .stroke(farbe, style: StrokeStyle(lineWidth: groesse * 0.12, lineCap: .round))
                .rotationEffect(.degrees(-90))
            if erledigt >= gesamt && gesamt > 0 {
                Image(systemName: "checkmark")
                    .font(.system(size: groesse * 0.38, weight: .heavy))
                    .foregroundStyle(farbe)
            } else {
                Text("\(erledigt)/\(gesamt)")
                    .font(.system(size: groesse * 0.27, weight: .bold, design: .rounded))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: groesse, height: groesse)
        .animation(.spring(duration: 0.5), value: erledigt)
    }
}

// MARK: - Plakette

struct Plakette: View {
    var text: String
    var symbol: String?
    var farbe: Color

    var body: some View {
        HStack(spacing: 4) {
            if let symbol { Image(systemName: symbol) }
            Text(text)
        }
        .font(.caption.weight(.semibold))
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .foregroundStyle(farbe)
        .background(farbe.opacity(0.14), in: Capsule())
    }
}

// MARK: - Meldung (Toast)

struct MeldungsBand: View {
    var meldung: Belegwerk.Meldung

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: meldung.symbol)
                .font(.title3)
                .foregroundStyle(meldung.feier ? Stil.minze : Stil.petrol)
                .symbolEffect(.bounce, value: meldung.id)
            Text(meldung.text).font(.subheadline.weight(.semibold))
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .glassEffect(.regular, in: Capsule())
        .overlay {
            if meldung.feier { Feuerwerk().allowsHitTesting(false) }
        }
    }
}

/// Ein kurzer Funkenregen — wenn eine Rechnung vollständig erstattet ist.
struct Feuerwerk: View {
    @State private var los = false

    var body: some View {
        ZStack {
            ForEach(0..<18, id: \.self) { i in
                let winkel = Double(i) / 18 * 2 * .pi
                Circle()
                    .fill([Stil.minze, Stil.bernstein, Stil.koralle, Stil.violett, Stil.petrol][i % 5])
                    .frame(width: 7, height: 7)
                    .offset(x: los ? cos(winkel) * 90 : 0, y: los ? sin(winkel) * 60 : 0)
                    .opacity(los ? 0 : 1)
                    .scaleEffect(los ? 0.4 : 1)
            }
        }
        .onAppear {
            withAnimation(.easeOut(duration: 1.1)) { los = true }
        }
    }
}

// MARK: - Karten

extension View {
    /// Eine Karte auf hellem Grund — weiß mit weichem Schatten, im Dunkeln
    /// ein angehobenes Grau.
    func karte(radius: CGFloat = 22) -> some View {
        self
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .shadow(color: .black.opacity(0.06), radius: 12, y: 4)
    }
}
