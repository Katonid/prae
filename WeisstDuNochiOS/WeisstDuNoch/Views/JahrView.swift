import MapKit
import Photos
import SwiftUI

/// Welche Tage des Jahres im Album Fotos haben und welche noch fehlen.
struct JahrView: View {
    let e: Verteiler.Empfaenger
    @State private var jahr: Jahresuebersicht?
    @State private var fehlt = false
    @State private var nurFehlende = false

    var body: some View {
        ScrollView {
            if let jahr {
                VStack(alignment: .leading, spacing: 24) {
                    let leer = jahr.fehlende.count
                    VStack(alignment: .leading, spacing: 4) {
                        Text("An \(366 - leer) von 366 Tagen gibt es Fotos.").font(.system(.title3, design: .rounded, weight: .bold))
                        Text(leer == 0 ? "Kein Tag ist leer." : "\(leer == 1 ? "Ein Tag ist" : "\(leer) Tage sind") noch leer. Dort bleibt das Foto vom letzten Tag davor stehen.")
                            .font(.subheadline).foregroundStyle(Color.leise)
                    }
                    Picker("Ansicht", selection: $nurFehlende) {
                        Text("Alle Tage").tag(false)
                        Text("Fehlende Tage").tag(true)
                    }
                    .pickerStyle(.segmented)
                    if nurFehlende { luecken(jahr) } else { ForEach(1...12, id: \.self) { monat($0, jahr) } }
                }
                .padding(16).frame(maxWidth: 900).frame(maxWidth: .infinity)
            } else if fehlt {
                Text("Das Album gibt es auf diesem Gerät nicht.").foregroundStyle(Color.leise).padding(.top, 100)
            } else {
                ProgressView("Album wird gelesen …").padding(.top, 100)
            }
        }
        .background(Licht(bild: nil))
        .navigationTitle("Jahresübersicht")
        .navigationBarTitleDisplayMode(.inline)
        // Bei jeder Rückkehr neu: Vielleicht kam gerade etwas dazu.
        .task {
            guard let id = Verteiler.shared.albumHier(e) else { fehlt = true; return }
            jahr = await Task.detached { Mediathek.album(id).map { Jahresuebersicht(Mediathek.aufnahmen(in: $0)) } }.value
            fehlt = jahr == nil
        }
    }

    private func monat(_ m: Int, _ jahr: Jahresuebersicht) -> some View {
        let tage = Jahrestag.alle.filter { $0.monat == m }
        let fotos = tage.reduce(0) { $0 + (jahr.tage[$1]?.count ?? 0) }
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(tage[0].text("LLLL")).font(.system(.title2, design: .rounded, weight: .bold))
                Spacer()
                Text(fotos == 1 ? "1 Foto" : "\(fotos) Fotos").font(.subheadline).foregroundStyle(Color.leise)
            }
            .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 6)], spacing: 6) {
                ForEach(tage) { t in
                    let n = jahr.tage[t]?.count ?? 0
                    NavigationLink { TagfotosView(tag: t, jahr: jahr) } label: {
                        VStack(spacing: 0) {
                            Text("\(t.tag)").font(.system(.headline, design: .rounded))
                            Text(n == 0 ? "–" : "\(n)").font(.caption2).opacity(0.85)
                        }
                        .foregroundStyle(n == 0 ? Color.rosa : .white)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background(n == 0 ? Color.clear : Color.violett.opacity(min(0.35 + Double(n) * 0.06, 0.95)), in: RoundedRectangle(cornerRadius: 10))
                        .overlay { if n == 0 { RoundedRectangle(cornerRadius: 10).strokeBorder(Color.rosa.opacity(0.6), style: StrokeStyle(lineWidth: 1, dash: [4, 3])) } }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(t.text()), \(n == 0 ? "kein Foto" : n == 1 ? "ein Foto" : "\(n) Fotos")")
                }
            }
        }
    }

    private func luecken(_ jahr: Jahresuebersicht) -> some View {
        LazyVStack(spacing: 8) {
            ForEach(jahr.luecken) { l in
                HStack {
                    Text(l.text).font(.system(.body, design: .rounded, weight: .semibold))
                    Spacer()
                    Text(l.anzahl == 1 ? "1 Tag" : "\(l.anzahl) Tage").foregroundStyle(Color.rosa)
                }
                .padding(14).background(Color.flaeche.opacity(0.7), in: RoundedRectangle(cornerRadius: 12))
                .accessibilityElement(children: .combine)
            }
        }
    }
}

private struct TagfotosView: View {
    let tag: Jahrestag
    let jahr: Jahresuebersicht
    @State private var info: Fotokennung?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                let fotos = jahr.tage[tag] ?? []
                if fotos.isEmpty {
                    Text("Für diesen Tag ist noch nichts im Album." + (jahr.ersatz(fuer: tag).map { " Zu sehen ist dann weiter das Foto vom \($0.text())." } ?? ""))
                        .foregroundStyle(Color.leise)
                }
                ForEach(Array(Set(fotos.map(\.tag.jahr))).sorted(by: >), id: \.self) { j in
                    Text(verbatim: "\(j)").font(.system(.title2, design: .rounded, weight: .bold)).accessibilityAddTraits(.isHeader)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 8)], spacing: 8) {
                        ForEach(fotos.filter { $0.tag.jahr == j }) { a in
                            Button { info = Fotokennung(id: a.id) } label: {
                                Mediathekbild(id: a.id, kante: 400).aspectRatio(1, contentMode: .fill)
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                                    .overlay(alignment: .bottomLeading) {
                                        Label(a.uhrzeit, systemImage: a.istVideo ? "video.fill" : a.istLive ? "livephoto" : "photo")
                                            .font(.caption2.bold()).padding(6).shadow(color: .black, radius: 3)
                                    }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("\(a.istVideo ? "Video" : "Foto") von \(a.uhrzeit) Uhr")
                        }
                    }
                }
            }
            .padding(16).frame(maxWidth: 900, alignment: .leading).frame(maxWidth: .infinity)
        }
        .background(Licht(bild: nil))
        .navigationTitle(tag.text())
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $info) { FotoinfoView(id: $0.id) }
    }
}

struct Fotokennung: Identifiable { let id: String }

/// Verkleinertes Bild geradewegs aus der Mediathek.
struct Mediathekbild: View {
    let id: String
    let kante: CGFloat
    var ganz = false
    @State private var bild: UIImage?
    @State private var fehlt = false

    var body: some View {
        Color.flaeche.opacity(ganz ? 0 : 1)
            .overlay {
                if let bild {
                    if ganz { Image(uiImage: bild).resizable().scaledToFit() } else { Image(uiImage: bild).resizable().scaledToFill() }
                } else if fehlt { Image(systemName: "photo.badge.exclamationmark").font(.title2).foregroundStyle(Color.leise) } else { ProgressView() }
            }
            .clipped()
            .contentShape(Rectangle())
            .task {
                bild = await Mediathek.schnellbild(id)
                if let b = await Mediathek.kleinbild(id, kante: kante) { bild = b }
                fehlt = bild == nil
            }
    }
}

/// Welches Foto ist das? Alles, womit man es in „Fotos" wiederfindet.
struct FotoinfoView: View {
    /// Örtliche Kennung in der Mediathek.
    let id: String
    @State private var info: Mediathek.Fotoinfo?
    @State private var fehlt = false
    @Environment(\.dismiss) private var zu

    var body: some View {
        NavigationStack {
            Form { Group {
                if let info {
                    Section { Mediathekbild(id: id, kante: 1200, ganz: true).frame(height: 280) }
                    Section {
                        LabeledContent("Aufgenommen", value: info.datum)
                        LabeledContent("Dateiname", value: info.dateiname).textSelection(.enabled)
                        LabeledContent("Art", value: info.art)
                        if let text = info.text { LabeledContent("Bildtext", value: text) }
                        LabeledContent("Alben", value: info.alben.isEmpty ? "Keins" : info.alben.joined(separator: ", "))
                    } footer: {
                        Text("Mit dem Dateinamen oder dem Datum findest du es in der App „Fotos“ über die Suche.")
                    }
                    if let ort = info.ort {
                        Section("Ort") {
                            Map(initialPosition: .region(MKCoordinateRegion(center: ort, latitudinalMeters: 4000, longitudinalMeters: 4000))) {
                                Marker("Aufnahmeort", coordinate: ort)
                            }
                            .frame(height: 220).listRowInsets(EdgeInsets())
                        }
                    }
                } else if fehlt {
                    Text("Dieses Foto liegt nicht in der Mediathek dieses Geräts.")
                } else { ProgressView() }
            }.listRowBackground(Color.flaeche.opacity(0.7)) }
            .scrollContentBackground(.hidden)
            .background(Licht(bild: nil))
            .navigationTitle("Welches Foto ist das?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Fertig") { zu() } }
        }
        .preferredColorScheme(.dark)
        .task {
            info = await Task.detached { [id] in Mediathek.info(id) }.value
            fehlt = info == nil
        }
    }
}

/// Findet zu einer verteilten Aufnahme das Foto in der Mediathek.
struct Fotosuche: Equatable {
    /// Bereich der Person, aus deren Album die Aufnahme stammt.
    let person: String
    @MainActor func finde(_ id: String) async -> String? {
        guard let e = Verteiler.shared.finde(person) else { return nil }
        return await Verteiler.shared.ortlicheKennung(id, e)
    }
}

extension EnvironmentValues {
    /// Nur in der Vorschau des Verteilers gesetzt.
    @Entry var fotosuche: Fotosuche?
}
