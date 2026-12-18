import SwiftUI

// MARK: - Farben

/// Die Farben der App — dieselben wie im Symbol: tiefes Blau, Papierweiß,
/// die Bernstein-Schublade.
enum Farbe {
    static let tinte = Color(red: 0.05, green: 0.09, blue: 0.24)
    static let nacht = Color(red: 0.09, green: 0.17, blue: 0.42)
    static let blau = Color(red: 0.18, green: 0.40, blue: 0.86)
    static let himmel = Color(red: 0.42, green: 0.66, blue: 1.0)
    static let bernstein = Color(red: 1.0, green: 0.67, blue: 0.24)
    static let honig = Color(red: 1.0, green: 0.80, blue: 0.46)
    static let griff = Color(red: 0.80, green: 0.45, blue: 0.08)
    static let minze = Color(red: 0.33, green: 0.86, blue: 0.66)
    static let papier = Color(red: 0.995, green: 0.99, blue: 0.975)
}

// MARK: - Bühne

/// Ein langsam fließender Farbverlauf in den Farben des Symbols — oben
/// tiefblau, unten glimmt die Bernstein-Schublade. Die Punkte wandern auf
/// Kreisbahnen, damit nichts springt.
struct Buehne: View {
    var tempo: Double = 0.16

    var body: some View {
        TimelineView(.animation) { zeit in
            let t = zeit.date.timeIntervalSinceReferenceDate * tempo
            MeshGradient(
                width: 3, height: 3,
                points: [
                    [0, 0], [Float(0.5 + 0.10 * sin(t * 0.7)), 0], [1, 0],
                    [0, Float(0.55 + 0.08 * cos(t))],
                    [Float(0.52 + 0.20 * sin(t)), Float(0.48 + 0.14 * cos(t * 1.3))],
                    [1, Float(0.45 + 0.08 * sin(t * 0.9))],
                    [0, 1], [Float(0.5 + 0.16 * cos(t * 0.8)), 1], [1, 1],
                ],
                colors: [
                    Farbe.tinte, Farbe.nacht, Farbe.tinte,
                    Farbe.blau.mix(with: Farbe.tinte, by: 0.25), Farbe.blau, Farbe.nacht,
                    Farbe.nacht, Farbe.bernstein.mix(with: Farbe.nacht, by: 0.55), Farbe.blau.mix(with: Farbe.tinte, by: 0.4),
                ]
            )
        }
    }
}

// MARK: - Markenzeichen

/// Das Zeichen der App wie im Symbol: hinten das Original, davor die
/// Kopie, darunter die Ablageschublade. `fallen` (0…1) lässt die Blätter
/// von oben in die Schublade sinken; `schweben` wiegt sie sacht.
struct Markenzeichen: View {
    var groesse: CGFloat = 120
    var fallen: CGFloat = 1
    var schweben = false
    var strahl: CGFloat = -1

    @State private var wippen = false

    var body: some View {
        let g = groesse
        let blattB = g * 0.42, blattH = g * 0.54
        ZStack {
            // Original
            blatt(b: blattB, h: blattH, farbe: Color(red: 0.84, green: 0.89, blue: 0.98), zeilen: false)
                .offset(x: -g * 0.07, y: -g * 0.15 - (1 - fallen) * g * 0.55 + (wippen ? -g * 0.015 : 0))
                .rotationEffect(.degrees(Double(1 - fallen) * -8))
            // Kopie
            blatt(b: blattB, h: blattH, farbe: Farbe.papier, zeilen: true)
                .offset(x: g * 0.05, y: -g * 0.08 - (1 - fallen) * g * 0.85 + (wippen ? -g * 0.03 : 0))
                .rotationEffect(.degrees(Double(1 - fallen) * 10))
            // Schublade
            ZStack(alignment: .top) {
                RoundedRectangle(cornerRadius: g * 0.09, style: .continuous)
                    .fill(LinearGradient(colors: [Farbe.bernstein, Farbe.bernstein.mix(with: Farbe.griff, by: 0.25)],
                                         startPoint: .top, endPoint: .bottom))
                RoundedRectangle(cornerRadius: g * 0.07, style: .continuous)
                    .fill(Farbe.honig)
                    .frame(height: g * 0.075)
                Capsule()
                    .fill(Farbe.griff)
                    .frame(width: g * 0.20, height: g * 0.04)
                    .offset(y: g * 0.13)
            }
            .frame(width: g * 0.62, height: g * 0.27)
            .shadow(color: .black.opacity(0.28), radius: g * 0.05, y: g * 0.03)
            .offset(y: g * 0.24)
        }
        .frame(width: g, height: g)
        .onAppear {
            guard schweben else { return }
            withAnimation(.easeInOut(duration: 2.4).repeatForever(autoreverses: true)) { wippen = true }
        }
    }

    private func blatt(b: CGFloat, h: CGFloat, farbe: Color, zeilen: Bool) -> some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: groesse * 0.045, style: .continuous)
                .fill(farbe)
                .shadow(color: .black.opacity(0.22), radius: groesse * 0.04, y: groesse * 0.02)
            if zeilen {
                VStack(alignment: .leading, spacing: groesse * 0.042) {
                    Capsule().fill(Farbe.nacht.opacity(0.85)).frame(width: b * 0.5, height: groesse * 0.035)
                    ForEach(0..<4, id: \.self) { i in
                        Capsule().fill(Farbe.nacht.opacity(0.18))
                            .frame(width: b * (i == 3 ? 0.4 : 0.7), height: groesse * 0.022)
                    }
                }
                .padding(groesse * 0.06)
                if strahl >= 0 {
                    Rectangle()
                        .fill(Farbe.minze)
                        .frame(width: b, height: 2)
                        .shadow(color: Farbe.minze, radius: 5)
                        .offset(y: strahl * h)
                }
            }
        }
        .frame(width: b, height: h)
        .clipShape(RoundedRectangle(cornerRadius: groesse * 0.045, style: .continuous))
    }
}

// MARK: - Papierkarte

/// Ein Dokument als Blatt Papier: weiß, mit weichem Schatten und einem
/// Hauch von Wölbung — so liegt es in der Ablage.
struct Papierblatt<Inhalt: View>: View {
    var seitenverhaeltnis: CGFloat = 1.414
    var stapel = false
    @ViewBuilder var inhalt: () -> Inhalt

    var body: some View {
        ZStack {
            if stapel {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.white.opacity(0.9))
                    .rotationEffect(.degrees(3))
                    .offset(x: 4, y: 3)
                    .shadow(color: .black.opacity(0.10), radius: 4, y: 2)
            }
            ZStack {
                Color.white
                inhalt()
                LinearGradient(colors: [.white.opacity(0.0), .black.opacity(0.035)], startPoint: .top, endPoint: .bottom)
                    .allowsHitTesting(false)
            }
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).stroke(.black.opacity(0.06), lineWidth: 0.5))
            .shadow(color: .black.opacity(0.16), radius: 8, y: 4)
        }
        .aspectRatio(1 / seitenverhaeltnis, contentMode: .fit)
    }
}

// MARK: - Scanstrahl

/// Ein grüner Strahl, der über ein Blatt läuft — solange die App liest
/// oder schätzt.
struct Scanstrahl: View {
    @State private var unten = false

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .top) {
                LinearGradient(colors: [.clear, Farbe.minze.opacity(0.35)], startPoint: .top, endPoint: .bottom)
                    .frame(height: 70)
                    .offset(y: -70)
                Rectangle()
                    .fill(Farbe.minze)
                    .frame(height: 2.5)
                    .shadow(color: Farbe.minze, radius: 8)
            }
            .frame(width: geo.size.width)
            .offset(y: unten ? geo.size.height : 0)
            .onAppear {
                withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) { unten = true }
            }
        }
        .clipped()
        .allowsHitTesting(false)
    }
}

// MARK: - Funkenregen

/// Ein kurzer Funkenregen — wenn etwas abgelegt ist.
struct Funkenregen: View {
    @State private var los = false

    var body: some View {
        ZStack {
            ForEach(0..<22, id: \.self) { i in
                let winkel = Double(i) / 22 * 2 * .pi
                let weite = 70 + Double(i % 4) * 22
                RoundedRectangle(cornerRadius: 1.5)
                    .fill([Farbe.bernstein, Farbe.himmel, Farbe.minze, Farbe.blau, Farbe.honig][i % 5])
                    .frame(width: 6, height: i % 2 == 0 ? 6 : 10)
                    .rotationEffect(.degrees(los ? Double(i) * 40 : 0))
                    .offset(x: los ? cos(winkel) * weite : 0, y: los ? sin(winkel) * weite * 0.8 + 30 : 0)
                    .opacity(los ? 0 : 1)
            }
        }
        .onAppear { withAnimation(.easeOut(duration: 1.3)) { los = true } }
        .allowsHitTesting(false)
    }
}

// MARK: - Glas-Kachel

/// Eine Aktion als Glaskachel auf der Bühne.
struct Kachel: View {
    var titel: String
    var untertitel: String
    var symbol: String
    var gross = false
    var laedt = false

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(gross ? AnyShapeStyle(Farbe.bernstein.gradient) : AnyShapeStyle(.white.opacity(0.16)))
                if laedt {
                    ProgressView().tint(.white)
                } else {
                    Image(systemName: symbol)
                        .font(.system(size: gross ? 24 : 19, weight: .semibold))
                        .foregroundStyle(gross ? Farbe.tinte : .white)
                }
            }
            .frame(width: gross ? 54 : 44, height: gross ? 54 : 44)

            VStack(alignment: .leading, spacing: 2) {
                Text(titel)
                    .font(gross ? .title3.weight(.bold) : .headline)
                    .foregroundStyle(.white)
                Text(untertitel)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.78))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            Spacer(minLength: 0)
            if gross {
                Image(systemName: "chevron.right")
                    .font(.headline)
                    .foregroundStyle(.white.opacity(0.7))
            }
        }
        .padding(gross ? 18 : 14)
        .frame(maxWidth: .infinity, minHeight: gross ? 92 : 76, alignment: .leading)
        .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .glassEffect(.regular.tint(Farbe.blau.opacity(gross ? 0.35 : 0.18)).interactive(),
                     in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

// MARK: - Tageszeit

enum Gruss {
    static func jetzt(_ datum: Date = Date()) -> String {
        switch Calendar.current.component(.hour, from: datum) {
        case 5..<11: return "Guten Morgen"
        case 11..<14: return "Mahlzeit"
        case 14..<18: return "Guten Tag"
        case 18..<23: return "Guten Abend"
        default: return "Noch wach?"
        }
    }
}
