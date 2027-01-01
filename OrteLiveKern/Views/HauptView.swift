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
                VStack(alignment: .leading, spacing: 16) {
                    ViewThatFits(in: .horizontal) {
                        kopf(schmal: false)
                        kopf(schmal: true)
                    }
                    if Ort.alle.count > 1 { Ortsleiste() }
                }
                ForEach(liste.abschnitte, id: \.name) { gruppe($0.name, $0.kameras) }
                anbieter
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
            .frame(maxWidth: 1700)
            .frame(maxWidth: .infinity)
        }
        // Ein anderer Ort beginnt wieder oben.
        .id(Ort.hier.id)
        .transition(.opacity)
        .background {
            Himmel(ort: Ort.hier, ruht: ruht || phase != .active)
                .id(Ort.hier.id)
                .transition(.opacity)
                .ignoresSafeArea()
        }
        .animation(.easeInOut(duration: 0.5), value: Ort.hier.id)
        #if os(tvOS)
        .onPlayPauseCommand { buehne.starteShow(aus: liste.kameras) }
        #endif
        .foregroundStyle(.white)
    }

    private func kopf(schmal: Bool) -> some View {
        HStack(spacing: Mass.knopfabstand) {
            VStack(alignment: .leading, spacing: 0) {
                // Ein langer Name hat auf dem iPhone nur ohne „live“ in einer Zeile Platz.
                (Text(Ort.hier.name).bold() + Text(schmal && Ort.hier.name.count > 18 ? "" : " live").foregroundStyle(Color.akzent))
                    .font(Mass.ortsname)
                    .lineLimit(1)
                    .minimumScaleFactor(schmal ? 0.5 : 1)
                    .fixedSize(horizontal: !schmal, vertical: false)
                    .accessibilityAddTraits(.isHeader)
                if let zone = Ort.hier.zeitzone { Ortszeit(zone: zone) }
            }
            Spacer(minLength: 0)
            Button { einstellungen = true } label: {
                Image(systemName: "gearshape.fill").frame(width: 46 * Mass.faktor, height: 46 * Mass.faktor)
                    .background(.ultraThinMaterial, in: Circle())
                    .contentShape(Circle())
            }
            .appKnopf()
            .accessibilityLabel("Einstellungen")
            .help("Einstellungen")
            Button { buehne.starteShow(aus: liste.kameras) } label: {
                Group {
                    if schmal { Image(systemName: "play.fill").frame(width: 46 * Mass.faktor) } else {
                        Label("Fotoshow", systemImage: "play.fill").lineLimit(1).fixedSize().padding(.horizontal, 18)
                    }
                }
                    .font(Mass.knopf)
                    .foregroundStyle(Ort.hier.aufAkzent)
                    .frame(height: 46 * Mass.faktor)
                    .background(Color.akzent, in: Capsule())
                    .shadow(color: .akzent.opacity(0.4), radius: 12, y: 4)
                    .contentShape(Capsule())
            }
            .appKnopf()
            .accessibilityLabel("Fotoshow")
        }
        #if os(tvOS)
        .focusSection()
        #endif
    }

    private func gruppe(_ name: String, _ kameras: [Kamera]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(name).font(Mass.gruppe).accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: Mass.kachelAb, maximum: Mass.kachelBis), spacing: Mass.abstand)], spacing: Mass.abstand) {
                ForEach(kameras) { k in
                    Kachel(kamera: k, ruht: ruht) { buehne.zeige(k, aus: liste.kameras) }
                        .id(k)
                }
            }
        }
    }

    private var anbieter: some View {
        VStack(alignment: .leading, spacing: 10) {
            #if !os(tvOS)
            if !liste.extern.isEmpty { Text("Nur beim Anbieter").font(.headline) }
            ForEach(liste.extern, id: \.self) { a in
                VStack(alignment: .leading, spacing: 1) {
                    Link(a.ort, destination: a.seite).tint(.akzent)
                    Text(a.blick).font(.callout).foregroundStyle(.white.opacity(0.75))
                }
            }
            #endif
            Text("Die Bilder kommen direkt von den Servern der Betreiber. Fassung \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")")
                .font(.footnote).foregroundStyle(.white.opacity(0.7)).padding(.top, 8)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20))
    }
}

private struct Ortszeit: View {
    let zone: TimeZone

    var body: some View {
        TimelineView(.everyMinute) { t in
            Text("Ortszeit \(t.date.formatted(Date.FormatStyle(locale: Locale(identifier: "de_DE"), timeZone: zone).hour().minute())) Uhr")
                .font(.subheadline).monospacedDigit().foregroundStyle(.white.opacity(0.8))
        }
    }
}

/// Umschalter zwischen den Orten; auf schmalen Bildschirmen seitlich verschiebbar.
private struct Ortsleiste: View {
    #if os(tvOS)
    @FocusState private var auswahl: String?
    #endif

    var body: some View {
        ScrollViewReader { leser in
            ScrollView(.horizontal) {
                HStack(spacing: Mass.knopfabstand) {
                    ForEach(Ort.alle) { ort in
                        let an = ort.id == Ort.hier.id
                        Button { Ortswahl.gemeinsam.waehle(ort) } label: {
                            Text(ort.name)
                                .font(Mass.knopf)
                                .foregroundStyle(an ? ort.aufAkzent : .white)
                                .padding(.horizontal, 16 * Mass.faktor)
                                .frame(height: 44 * Mass.faktor)
                                .background { if an { Capsule().fill(ort.akzent) } else { Capsule().fill(.ultraThinMaterial) } }
                                .overlay { Capsule().strokeBorder(.white.opacity(an ? 0 : 0.16)) }
                                .shadow(color: .black.opacity(0.35), radius: 8, y: 4)
                                .contentShape(Capsule())
                        }
                        .appKnopf()
                        .accessibilityAddTraits(an ? .isSelected : [])
                        #if os(tvOS)
                        .focused($auswahl, equals: ort.id)
                        #endif
                        .id(ort.id)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
            }
            .scrollIndicators(.hidden)
            .onAppear { leser.scrollTo(Ort.hier.id, anchor: .center) }
            #if os(tvOS)
            .scrollClipDisabled()
            .focusSection()
            // Nach einem Ortswechsel entsteht die Ansicht neu; die Auswahl bleibt hier.
            .defaultFocus($auswahl, Ort.hier.id)
            .onAppear { auswahl = Ort.hier.id }
            #endif
        }
        // Bis an den Fensterrand, damit Schatten und letzter Knopf nicht hart enden.
        .padding(.horizontal, -20)
        .padding(.vertical, -10)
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

    private var laeuft: Bool { zuSehen && !ruht && kamera.stoerung == nil }

    var body: some View {
        Button(action: oeffne) {
            QuelleView(quelle: quelle)
                .aspectRatio(16 / 9, contentMode: .fit)
                .overlay {
                    if kamera.stoerung != nil {
                        Label("Zurzeit ohne Bild", systemImage: "video.slash").font(.headline)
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
        .appKnopf(wuchs: 1.06, ecke: 22)
        #if !os(tvOS)
        .onHover { drueber = $0 }
        #endif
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
                Text(kamera.ort).font(Mass.kachelname).lineLimit(1)
                Text(kamera.blick).font(Mass.kachelblick).lineLimit(1).opacity(0.9)
            }
            Spacer(minLength: 8)
            Stand(quelle: quelle).font(Mass.kachelblick).opacity(0.9).lineLimit(1).fixedSize()
        }
        .shadow(color: .black.opacity(0.7), radius: 4)
        .padding(.horizontal, 14)
        .padding(.bottom, 11)
        .padding(.top, 34)
        .background(LinearGradient(colors: [.clear, .black.opacity(0.7)], startPoint: .top, endPoint: .bottom))
    }
}

private struct Himmel: View {
    let ort: Ort
    let ruht: Bool
    @Environment(\.accessibilityReduceMotion) private var ruhig

    var body: some View {
        LinearGradient(colors: ort.himmel + [ort.grund], startPoint: .top, endPoint: .bottom)
            .overlay { Canvas { c, g in ort.silhouette(&c, g) } }
            .overlay {
                if let bewegt = ort.bewegt {
                    TimelineView(.animation(minimumInterval: 1 / 20, paused: ruht || ruhig)) { t in
                        let zeit = t.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 36_000)
                        Canvas { c, g in bewegt(&c, g, zeit) }
                    }
                }
            }
            .accessibilityHidden(true)
    }
}
