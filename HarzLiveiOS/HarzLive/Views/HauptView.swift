import SwiftUI

struct HauptView: View {
    let buehne: Buehne
    @Binding var einstellungen: Bool
    let liste: Kameraliste
    @Environment(\.scenePhase) private var phase

    private var ruht: Bool { buehne.offen || phase == .background }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                kopf
                gruppe("Livevideo", liste.kameras.filter { !$0.istFoto })
                gruppe("Aktuelle Fotos", liste.kameras.filter(\.istFoto))
                anbieter
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
            .frame(maxWidth: 1700)
            .frame(maxWidth: .infinity)
        }
        .background { Himmel().ignoresSafeArea() }
        .foregroundStyle(.white)
    }

    private var kopf: some View {
        HStack(spacing: 12) {
            (Text("Harz ").bold() + Text("live").foregroundStyle(Color.kupfer))
                .font(.largeTitle)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Button { einstellungen = true } label: {
                Image(systemName: "gearshape.fill").frame(width: 46, height: 46)
                    .background(.ultraThinMaterial, in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Einstellungen")
            .help("Einstellungen")
            Button { buehne.starteShow(aus: liste.kameras) } label: {
                Label("Fotoshow", systemImage: "play.fill")
                    .font(.headline)
                    .lineLimit(1)
                    .fixedSize()
                    .foregroundStyle(Color(hex: "#2b1508"))
                    .padding(.horizontal, 18)
                    .frame(height: 46)
                    .background(Color.kupfer, in: Capsule())
                    .shadow(color: .kupfer.opacity(0.4), radius: 12, y: 4)
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
        }
    }

    private func gruppe(_ name: String, _ kameras: [Kamera]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(name).font(.title2.weight(.semibold)).accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 300, maximum: 560), spacing: 18)], spacing: 18) {
                ForEach(kameras) { k in
                    Kachel(kamera: k, ruht: ruht) { buehne.zeige(k, aus: liste.kameras) }
                        .id(k)
                }
            }
        }
    }

    private var anbieter: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Nur beim Anbieter").font(.headline)
            ForEach(liste.extern, id: \.self) { a in
                VStack(alignment: .leading, spacing: 1) {
                    Link(a.ort, destination: a.seite).tint(.kupfer)
                    Text(a.blick).font(.callout).foregroundStyle(.white.opacity(0.75))
                }
            }
            Text("Die Bilder kommen direkt von den Servern der Betreiber. Fassung \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")")
                .font(.footnote).foregroundStyle(.white.opacity(0.7)).padding(.top, 8)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20))
    }
}

/// Lädt nur, solange sie zu sehen ist.
private struct Kachel: View {
    let kamera: Kamera
    let ruht: Bool
    let oeffne: () -> Void
    @State private var quelle: Quelle
    @State private var zuSehen = false
    @State private var drueber = false

    init(kamera: Kamera, ruht: Bool, oeffne: @escaping () -> Void) {
        self.kamera = kamera
        self.ruht = ruht
        self.oeffne = oeffne
        _quelle = State(initialValue: Quelle(kamera, klein: true))
    }

    private var laeuft: Bool { zuSehen && !ruht && kamera.art != .web }

    var body: some View {
        Button(action: oeffne) {
            QuelleView(quelle: quelle)
                .aspectRatio(16 / 9, contentMode: .fit)
                .overlay {
                    if kamera.art == .web {
                        Label(kamera.stoerung == nil ? "Zum Ansehen öffnen" : "Zurzeit ohne Bild",
                              systemImage: kamera.stoerung == nil ? "play.circle" : "video.slash")
                            .font(.headline)
                    } else if quelle.zustand == .ausgefallen {
                        Label("Gerade kein Bild", systemImage: "video.slash")
                    } else if quelle.zustand == .laedt {
                        ProgressView().tint(.white)
                    }
                }
                .overlay(alignment: .bottom) { schild }
                .clipShape(RoundedRectangle(cornerRadius: 18))
                .overlay { RoundedRectangle(cornerRadius: 18).strokeBorder(.white.opacity(0.14)) }
                .shadow(color: .black.opacity(0.45), radius: drueber ? 24 : 14, y: drueber ? 14 : 8)
                .offset(y: drueber ? -4 : 0)
                .contentShape(RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(.plain)
        .onHover { drueber = $0 }
        .animation(.spring(duration: 0.35), value: drueber)
        .onScrollVisibilityChange(threshold: 0.01) { zuSehen = $0 }
        .onChange(of: laeuft, initial: true) { _, an in if an { quelle.start() } else { quelle.stopp() } }
        .onDisappear { quelle.stopp() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(kamera.ort), \(kamera.blick)")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { oeffne() }
    }

    private var schild: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 1) {
                Text(kamera.ort).font(.headline).lineLimit(1)
                Text(kamera.blick).font(.caption).lineLimit(1).opacity(0.9)
            }
            Spacer(minLength: 8)
            Stand(quelle: quelle).font(.caption).opacity(0.9).lineLimit(1).fixedSize()
        }
        .shadow(color: .black.opacity(0.7), radius: 4)
        .padding(.horizontal, 14)
        .padding(.bottom, 11)
        .padding(.top, 34)
        .background(LinearGradient(colors: [.clear, .black.opacity(0.7)], startPoint: .top, endPoint: .bottom))
    }
}

/// Dämmerung über dem Harz, wie auf der Webseite.
private struct Himmel: View {
    var body: some View {
        ZStack(alignment: .bottom) {
            LinearGradient(colors: [Color(hex: "#2b3566"), Color(hex: "#4b3b66"), .nacht], startPoint: .top, endPoint: .bottom)
            GeometryReader { g in
                ZStack(alignment: .bottom) {
                    Berge(hoehen: [0.5, 0.67, 0.83, 0.86, 0.76, 0.59, 0.52]).fill(Color(hex: "#11162e").opacity(0.45))
                    Berge(hoehen: [0.36, 0.46, 0.41, 0.51, 0.40, 0.51, 0.43]).fill(Color(hex: "#0e1227").opacity(0.7))
                    Berge(hoehen: [0.18, 0.24, 0.20, 0.27, 0.21, 0.19, 0.26]).fill(Color(hex: "#0a0d1e"))
                }
                .frame(height: g.size.height * 0.45)
                .frame(maxHeight: .infinity, alignment: .bottom)
            }
        }
        .accessibilityHidden(true)
    }
}

private struct Berge: Shape {
    let hoehen: [CGFloat]
    func path(in r: CGRect) -> Path {
        let schritt = r.width / CGFloat(hoehen.count - 1)
        let p = hoehen.enumerated().map { CGPoint(x: r.minX + CGFloat($0.offset) * schritt, y: r.maxY - $0.element * r.height) }
        var w = Path()
        w.move(to: CGPoint(x: r.minX, y: r.maxY))
        w.addLine(to: p[0])
        for i in 1..<p.count {
            let mitte = (p[i - 1].x + p[i].x) / 2
            w.addCurve(to: p[i], control1: CGPoint(x: mitte, y: p[i - 1].y), control2: CGPoint(x: mitte, y: p[i].y))
        }
        w.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        w.closeSubpath()
        return w
    }
}
