import AVKit
import Photos
import SwiftUI

/// Die Bilder auf der DiskStation ansehen.
struct StationView: View {
    @EnvironmentObject private var ablage: Einstellungsablage
    @State private var weg: [Eintrag] = []

    var body: some View {
        NavigationStack(path: $weg) {
            StationOrdner(pfad: nil)
                .navigationDestination(for: Eintrag.self) { StationOrdner(pfad: $0.pfad) }
                .toolbar {
                    ToolbarItem(placement: .primaryAction) {
                        Button("Zum Sicherungsordner", systemImage: "arrow.up.folder") { zumZiel() }
                    }
                }
        }
    }

    private func zumZiel() {
        var pfad = ""
        weg = ablage.werte.ziel.split(separator: "/").map { teil in
            pfad += "/" + teil
            return Eintrag(name: String(teil), pfad: pfad, ordner: true)
        }
    }
}

private struct StationOrdner: View {
    var pfad: String?
    @State private var ordner: [Eintrag] = []
    @State private var kacheln: [Kachel] = []
    @State private var geladen = false
    @State private var fehler: String?
    @State private var offen: Kachel?

    var body: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 160), spacing: 10)], spacing: 10) {
                ForEach(ordner) { e in
                    NavigationLink(value: e) {
                        Label(e.name, systemImage: "folder.fill")
                            .lineLimit(1).truncationMode(.middle)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(12)
                            .background(Color(.secondarySystemBackground), in: .rect(cornerRadius: 10))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 2)], spacing: 2) {
                ForEach(kacheln) { kachel in
                    Button { offen = kachel } label: { KachelView(kachel: kachel) }
                        .buttonStyle(.plain)
                        .accessibilityLabel(kachel.haupt.name)
                }
            }
        }
        .overlay {
            if let fehler {
                ContentUnavailableView {
                    Label("Nicht erreichbar", systemImage: "wifi.exclamationmark")
                } description: { Text(fehler) } actions: { Button("Erneut versuchen") { Task { await laden() } } }
            } else if !geladen { ProgressView() } else if ordner.isEmpty, kacheln.isEmpty {
                ContentUnavailableView("Keine Bilder in diesem Ordner", systemImage: "photo.on.rectangle")
            }
        }
        .navigationTitle(pfad.map { ($0 as NSString).lastPathComponent } ?? "DiskStation")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await laden() }
        .task { if !geladen { await laden() } }
        .fullScreenCover(item: $offen) { BlaettererView(kacheln: kacheln, auswahl: $0) }
    }

    private func laden() async {
        do {
            let alles = try await pfad == nil ? DiskStation.geteilt.freigaben() : DiskStation.geteilt.inhalt(pfad!)
            ordner = alles.filter(\.ordner).sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            kacheln = Kachel.bilden(alles)
            (geladen, fehler) = (true, nil)
        } catch is CancellationError {} catch let f as URLError where f.code == .cancelled {} catch { fehler = fehlertext(error) }
    }
}

@MainActor
private enum Vorschauspeicher {
    static let klein: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>()
        c.countLimit = 600
        return c
    }()
}

private struct KachelView: View {
    var kachel: Kachel
    @State private var bild: UIImage?

    var body: some View {
        Color(.secondarySystemBackground)
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if let bild { Image(uiImage: bild).resizable().scaledToFill() } else {
                    VStack {
                        Image(systemName: kachel.haupt.istVideo ? "video" : "photo")
                        Text(kachel.haupt.name).font(.caption2).lineLimit(1)
                    }
                    .foregroundStyle(.secondary).padding(4)
                }
            }
            .clipped()
            .overlay(alignment: .bottomTrailing) {
                if kachel.bewegt != nil || kachel.haupt.istVideo {
                    Image(systemName: kachel.bewegt != nil ? "livephoto" : "play.fill")
                        .font(.caption).foregroundStyle(.white).shadow(radius: 2).padding(5)
                }
            }
            .contentShape(.rect)
            .task(id: kachel.id) {
                let schluessel = kachel.id as NSString
                if let da = Vorschauspeicher.klein.object(forKey: schluessel) { bild = da; return }
                guard let daten = try? await DiskStation.geteilt.vorschau(kachel.haupt.pfad, gross: false),
                      let neu = await UIImage(data: daten)?.byPreparingForDisplay() else { return }
                Vorschauspeicher.klein.setObject(neu, forKey: schluessel)
                bild = neu
            }
    }
}

/// Ein Bild groß, mit Wischen zum nächsten.
private struct BlaettererView: View {
    @Environment(\.dismiss) private var schliessen
    var kacheln: [Kachel]
    @State var auswahl: Kachel
    @State private var arbeitet = false
    @State private var meldung: String?
    @State private var teilen: Teilgut?

    struct Teilgut: Identifiable { let id = UUID(); var dateien: [URL] }

    var body: some View {
        NavigationStack {
            TabView(selection: $auswahl) {
                ForEach(kacheln) { GrossView(kachel: $0, aktiv: $0 == auswahl).tag($0) }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .background(.black)
            .navigationTitle(auswahl.haupt.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Schließen") { schliessen() } }
                ToolbarItemGroup(placement: .bottomBar) {
                    Button("In Fotos sichern", systemImage: "square.and.arrow.down") { hole { try await inFotos($0) } }
                    Spacer()
                    if arbeitet { ProgressView() }
                    Spacer()
                    Button("Teilen", systemImage: "square.and.arrow.up") { hole { teilen = Teilgut(dateien: $0) } }
                }
            }
            .disabled(arbeitet)
            .alert(meldung ?? "", isPresented: Binding(get: { meldung != nil }, set: { if !$0 { meldung = nil } })) { Button("OK") {} }
            .sheet(item: $teilen) { Teilen(dateien: $0.dateien) }
        }
        .preferredColorScheme(.dark)
    }

    private func hole(_ dann: @escaping ([URL]) async throws -> Void) {
        let kachel = auswahl
        arbeitet = true
        Task {
            defer { arbeitet = false }
            do {
                var dateien = [try await DiskStation.geteilt.herunterladen(kachel.haupt)]
                if let video = kachel.bewegt { dateien.append(try await DiskStation.geteilt.herunterladen(video)) }
                try await dann(dateien)
            } catch { meldung = fehlertext(error) }
        }
    }

    private func inFotos(_ dateien: [URL]) async throws {
        let video = auswahl.haupt.istVideo
        try await PHPhotoLibrary.shared().performChanges {
            let neu = PHAssetCreationRequest.forAsset()
            neu.addResource(with: video ? .video : .photo, fileURL: dateien[0], options: nil)
            // Beide zusammen ergeben wieder ein Live Photo.
            if dateien.count > 1 { neu.addResource(with: .pairedVideo, fileURL: dateien[1], options: nil) }
        }
        meldung = "In der Fotos-Mediathek gesichert."
    }
}

private struct GrossView: View {
    var kachel: Kachel
    var aktiv: Bool
    @State private var bild: UIImage?
    @State private var spieler: AVPlayer?
    @State private var laedt = false
    @State private var fehler: String?

    var body: some View {
        ZStack {
            if let bild { Image(uiImage: bild).resizable().scaledToFit() }
            if let spieler { VideoPlayer(player: spieler) }
            if bild == nil, spieler == nil, fehler == nil { ProgressView().tint(.white) }
            if let fehler { Text(fehler).foregroundStyle(.white).padding() }
        }
        .overlay(alignment: .topLeading) {
            if spieler == nil, let film = kachel.haupt.istVideo ? kachel.haupt : kachel.bewegt {
                Button { abspielen(film) } label: {
                    Label(kachel.bewegt != nil ? "Live abspielen" : "Abspielen", systemImage: kachel.bewegt != nil ? "livephoto" : "play.fill")
                }
                .buttonStyle(.bordered).tint(.white).disabled(laedt).padding()
            }
        }
        .task { await laden() }
        .onChange(of: aktiv) { _, neu in if !neu { spieler?.pause(); spieler = nil } }
    }

    private func laden() async {
        guard bild == nil else { return }
        if let daten = try? await DiskStation.geteilt.vorschau(kachel.haupt.pfad, gross: true), let neu = UIImage(data: daten) { bild = neu; return }
        // Ohne Vorschau der DiskStation (etwa HEIC ohne passendes Paket) das Original.
        guard kachel.haupt.istBild else { fehler = "Keine Vorschau vorhanden"; return }
        do {
            let datei = try await DiskStation.geteilt.herunterladen(kachel.haupt)
            defer { try? FileManager.default.removeItem(at: datei) }
            guard let neu = UIImage(contentsOfFile: datei.path) else { fehler = "Dieses Bild lässt sich nicht anzeigen."; return }
            bild = await neu.byPreparingForDisplay() ?? neu
        } catch is CancellationError {} catch { fehler = fehlertext(error) }
    }

    /// Erst laden, dann abspielen: Der Videospieler des Systems nimmt kein
    /// selbst ausgestelltes Zertifikat an und könnte nicht direkt streamen.
    private func abspielen(_ film: Eintrag) {
        laedt = true
        fehler = nil
        Task {
            defer { laedt = false }
            do {
                let neu = AVPlayer(url: try await DiskStation.geteilt.herunterladen(film))
                spieler = neu
                neu.play()
            } catch { fehler = fehlertext(error) }
        }
    }
}

private struct Teilen: UIViewControllerRepresentable {
    var dateien: [URL]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: dateien, applicationActivities: nil)
    }
    func updateUIViewController(_ c: UIActivityViewController, context: Context) {}
}
