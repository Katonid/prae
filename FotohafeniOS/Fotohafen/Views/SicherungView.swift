import Photos
import PhotosUI
import SwiftUI

struct SicherungView: View {
    @EnvironmentObject private var ablage: Einstellungsablage
    @EnvironmentObject private var anzeige: Anzeige
    @State private var auswahl: [PhotosPickerItem] = []
    @State private var recht = PHPhotoLibrary.authorizationStatus(for: .readWrite)

    var body: some View {
        NavigationStack {
            List {
                if ![.authorized, .limited].contains(recht) { rechtFehlt } else {
                    Section { stand }
                    if recht == .limited {
                        Section {
                            Label("Fotohafen sieht nur die Bilder, die du freigegeben hast.", systemImage: "eye.slash")
                            systemeinstellungen
                        }
                    }
                }
                Section {
                    Toggle("Automatisch sichern", isOn: $ablage.werte.automatisch)
                    PhotosPicker(selection: $auswahl, matching: .any(of: [.images, .videos]), photoLibrary: .shared()) {
                        Label("Einzelne Bilder auswählen und sichern", systemImage: "photo.badge.plus")
                    }
                } footer: {
                    Text("Einzeln Ausgewähltes geht unabhängig vom Zeitraum auf die DiskStation.")
                }
                if !anzeige.unterwegs.isEmpty {
                    Section("Wird übertragen") {
                        ForEach(anzeige.unterwegs) { u in
                            VStack(alignment: .leading) {
                                Text(u.name).font(.callout)
                                ProgressView(value: u.anteil)
                            }
                        }
                    }
                }
                if !anzeige.fehler.isEmpty {
                    Section("Nicht gesichert") {
                        ForEach(anzeige.fehler) { f in
                            HStack {
                                Mediathekbild(kennung: f.id).frame(width: 44, height: 44).clipShape(.rect(cornerRadius: 6))
                                Text(f.text).font(.callout)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Fotohafen")
            .onChange(of: auswahl) { _, neu in
                let kennungen = neu.compactMap(\.itemIdentifier)
                guard !kennungen.isEmpty else { return }
                auswahl = []
                Buch.geteilt.wuenschen(kennungen)
                Task {
                    Sicherung.angehalten = false
                    await Sicherung.geteilt.starten()
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
                recht = PHPhotoLibrary.authorizationStatus(for: .readWrite)
            }
        }
    }

    private var stand: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle().stroke(.quaternary, lineWidth: 12)
                Circle().trim(from: 0, to: anteil)
                    .stroke(.tint, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.default, value: anteil)
                VStack {
                    Text(anzeige.gesichert, format: .number).font(.largeTitle.bold()).monospacedDigit()
                    Text("von \(anzeige.gesamt.formatted())").foregroundStyle(.secondary)
                }
            }
            .frame(width: 180, height: 180)
            .accessibilityElement(children: .combine)

            Text(satz).multilineTextAlignment(.center)
            Text(zeitraum).font(.footnote).foregroundStyle(.secondary)
            if let letzte = anzeige.letzte {
                Text("Zuletzt übertragen: \(letzte.formatted(date: .abbreviated, time: .shortened))")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if anzeige.laeuft {
                Button("Anhalten", systemImage: "pause.fill") { Task { await Sicherung.geteilt.anhalten() } }
                    .buttonStyle(.bordered)
            } else {
                Button("Jetzt sichern", systemImage: "arrow.up") {
                    Task {
                        await Sicherung.geteilt.starten(vonHand: true)
                        Hintergrund.weiterlaufenLassen()
                    }
                }
                .buttonStyle(.borderedProminent)
                // In einer Liste bekäme das Symbol sonst die Farbe des Knopfs.
                .labelStyle(WeissesSymbol())
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }

    private var anteil: Double { anzeige.gesamt == 0 ? 0 : Double(anzeige.gesichert) / Double(anzeige.gesamt) }

    private var satz: String {
        if let taetigkeit = anzeige.taetigkeit { return taetigkeit }
        if let meldung = anzeige.meldung { return meldung }
        if anzeige.wartend > 0 { return "Noch \(anzeige.wartend) Dateien im Ausgang" }
        if anzeige.laeuft { return "Bilder werden verglichen …" }
        if anzeige.gesamt == 0 { return "In diesem Zeitraum gibt es keine Bilder." }
        return anzeige.offen == 0 ? "Alles auf der DiskStation" : "\(anzeige.offen.formatted()) noch nicht gesichert"
    }

    private var zeitraum: String {
        let ab = ablage.werte.abDatum?.formatted(date: .abbreviated, time: .omitted)
        let bis = ablage.werte.bisDatum?.formatted(date: .abbreviated, time: .omitted)
        switch (ab, bis) {
        case (let ab?, let bis?): return "Aufnahmen vom \(ab) bis \(bis)"
        case (let ab?, nil): return "Aufnahmen ab \(ab)"
        case (nil, let bis?): return "Aufnahmen bis \(bis)"
        default: return "Ganze Mediathek"
        }
    }

    private var rechtFehlt: some View {
        Section {
            Label("Fotohafen darf deine Fotos noch nicht lesen.", systemImage: "photo.badge.exclamationmark")
            if recht == .notDetermined {
                Button("Zugriff erlauben") {
                    Task {
                        recht = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
                        await Sicherung.geteilt.neuAnsetzen(verwerfen: false)
                    }
                }
            } else { systemeinstellungen }
        }
    }

    private var systemeinstellungen: some View {
        Button("In den Systemeinstellungen ändern") {
            if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
        }
    }
}

private struct WeissesSymbol: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack { configuration.icon; configuration.title }.foregroundStyle(.white)
    }
}

/// Kleines Bild aus der Mediathek.
struct Mediathekbild: View {
    var kennung: String
    @State private var bild: UIImage?
    var body: some View {
        ZStack {
            Color(.secondarySystemFill)
            if let bild { Image(uiImage: bild).resizable().scaledToFill() }
        }
        .task(id: kennung) {
            guard let asset = Bestand.bilder(kennungen: [kennung]).first else { return }
            PHImageManager.default().requestImage(for: asset, targetSize: CGSize(width: 132, height: 132), contentMode: .aspectFill, options: nil) { fund, _ in
                if let fund { bild = fund }
            }
        }
    }
}
