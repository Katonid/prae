// Nur für den Durchlauf im Simulator (`probe.sh` kopiert die Datei in die
// App). Gehört NICHT in die ausgelieferte Fassung.
import AVFoundation
import ImageIO
import Photos
import UIKit
import UniformTypeIdentifiers

enum Selbstlauf {
    static let vorgaben = UserDefaults.standard

    static func beginnen() {
        setvbuf(stdout, nil, _IOLBF, 0)
        print("SELBSTLAUF Recht", PHPhotoLibrary.authorizationStatus(for: .readWrite).rawValue)
        guard let schritt = vorgaben.string(forKey: "schritt") else { return }
        Task {
            do {
                switch schritt {
                case "eins": try await eins()
                case "nochmal": await Sicherung.geteilt.neuAbgleichen()
                case "zwei": try await zwei()
                case "stumm":
                    await MainActor.run { Einstellungsablage.geteilt.werte.adresseHeim = "https://127.0.0.1:5444" }
                    await Sicherung.geteilt.neuAnsetzen(verwerfen: false)
                default: break
                }
                print("SELBSTLAUF ok", schritt)
            } catch { print("SELBSTLAUF Fehler", schritt, error) }
            for _ in 0..<60 {
                let a = await MainActor.run { let a = Anzeige.geteilt; return "gesamt \(a.gesamt) offen \(a.offen) wartend \(a.wartend) laeuft \(a.laeuft) meldung \(a.meldung ?? "-") fehler \(a.fehler.map(\.text))" }
                print("STAND", a)
                let g = Bestand.bilder(Einstellungen.laden()).count; print("STAND sichtbar", g)
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    static func jpeg(_ nr: Int, marke: String? = nil, groesse: Int = 900) -> Data {
        let bild = UIGraphicsImageRenderer(size: CGSize(width: groesse, height: groesse * 3 / 4)).image { k in
            UIColor(hue: CGFloat(nr % 17) / 17, saturation: 0.6, brightness: 0.8, alpha: 1).setFill()
            k.fill(CGRect(x: 0, y: 0, width: groesse, height: groesse))
            ("Bild \(nr)" as NSString).draw(at: CGPoint(x: 80, y: 80), withAttributes: [.font: UIFont.boldSystemFont(ofSize: 160), .foregroundColor: UIColor.white])
        }
        let daten = NSMutableData()
        let ziel = CGImageDestinationCreateWithData(daten, UTType.jpeg.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(ziel, bild.cgImage!, marke.map { [kCGImagePropertyMakerAppleDictionary: ["17": $0]] as CFDictionary })
        CGImageDestinationFinalize(ziel)
        return daten as Data
    }

    static func film(marke: String) async throws -> URL {
        let ort = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".MOV")
        let schreiber = try AVAssetWriter(url: ort, fileType: .mov)
        let id = AVMutableMetadataItem()
        id.keySpace = .quickTimeMetadata
        id.key = "com.apple.quicktime.content.identifier" as NSString
        id.value = marke as NSString
        id.dataType = "com.apple.metadata.datatype.UTF-8"
        schreiber.metadata = [id]
        let bild = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 640, AVVideoHeightKey: 480])
        let puffer = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: bild, sourcePixelBufferAttributes: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: 640, kCVPixelBufferHeightKey as String: 480])
        let art: [String: Any] = [kCMMetadataFormatDescriptionMetadataSpecificationKey_Identifier as String: "mdta/com.apple.quicktime.still-image-time",
                                  kCMMetadataFormatDescriptionMetadataSpecificationKey_DataType as String: "com.apple.metadata.datatype.int8"]
        var form: CMFormatDescription?
        CMMetadataFormatDescriptionCreateWithMetadataSpecifications(allocator: nil, metadataType: kCMMetadataFormatType_Boxed, metadataSpecifications: [art] as CFArray, formatDescriptionOut: &form)
        let zeit = AVAssetWriterInput(mediaType: .metadata, outputSettings: nil, sourceFormatHint: form)
        let zeitgeber = AVAssetWriterInputMetadataAdaptor(assetWriterInput: zeit)
        schreiber.add(bild); schreiber.add(zeit)
        schreiber.startWriting(); schreiber.startSession(atSourceTime: .zero)
        let still = AVMutableMetadataItem()
        still.keySpace = .quickTimeMetadata
        still.key = "com.apple.quicktime.still-image-time" as NSString
        still.value = 0 as NSNumber
        still.dataType = "com.apple.metadata.datatype.int8"
        zeitgeber.append(AVTimedMetadataGroup(items: [still], timeRange: CMTimeRange(start: CMTime(value: 1, timescale: 2), duration: CMTime(value: 1, timescale: 100))))
        for i in 0..<30 {
            while !bild.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(5)) }
            var p: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, puffer.pixelBufferPool!, &p)
            CVPixelBufferLockBaseAddress(p!, [])
            memset(CVPixelBufferGetBaseAddress(p!), Int32(i * 8), CVPixelBufferGetDataSize(p!))
            CVPixelBufferUnlockBaseAddress(p!, [])
            puffer.append(p!, withPresentationTime: CMTime(value: CMTimeValue(i), timescale: 30))
        }
        bild.markAsFinished(); zeit.markAsFinished()
        await schreiber.finishWriting()
        return ort
    }

    static func anlegen(_ name: String, _ daten: Data, _ datum: Date, film: URL? = nil) async throws {
        try await PHPhotoLibrary.shared().performChanges {
            let neu = PHAssetCreationRequest.forAsset()
            let wahl = PHAssetResourceCreationOptions()
            wahl.originalFilename = name + ".JPG"
            neu.addResource(with: .photo, data: daten, options: wahl)
            if let film {
                let w = PHAssetResourceCreationOptions()
                w.originalFilename = name + ".MOV"
                neu.addResource(with: .pairedVideo, fileURL: film, options: w)
            }
            neu.creationDate = datum
        }
    }

    static func ablegen(_ pfad: String, _ daten: Data, _ zeit: Date) throws {
        let ort = URL(fileURLWithPath: vorgaben.string(forKey: "platte")! + pfad)
        try FileManager.default.createDirectory(at: ort.deletingLastPathComponent(), withIntermediateDirectories: true)
        try daten.write(to: ort)
        try FileManager.default.setAttributes([.modificationDate: zeit], ofItemAtPath: ort.path)
    }

    static func tag(_ j: Int, _ m: Int, _ t: Int, _ s: Int = 0) -> Date {
        Calendar.current.date(from: DateComponents(year: j, month: m, day: t, hour: 12, second: s))!
    }

    static func eins() async throws {
        for nr in 1...10 { try await anlegen(String(format: "IMG_%04d", nr), jpeg(nr), tag(2026, 11, nr)) }
        let marke = UUID().uuidString
        try await anlegen("IMG_0100", jpeg(100, marke: marke), tag(2026, 12, 1), film: try await film(marke: marke))
        // Zwanzig Jahre alt: darf nicht mit.
        try await anlegen("IMG_0999", jpeg(999), tag(2006, 7, 1))
        // Von einer anderen App gesichert, umbenannt, falsche Dateizeit → Prüfsumme.
        try await anlegen("IMG_0200", jpeg(200), tag(2026, 11, 20))
        // Die Mediathek schreibt beim Anlegen das Datum in die Datei; die andere
        // App hätte also DIESE Fassung gesichert, nicht unsere Vorlage.
        var fund: PHAsset?
        PHAsset.fetchAssets(with: .image, options: nil).enumerateObjects { a, _, _ in
            if PHAssetResource.assetResources(for: a).first?.originalFilename == "IMG_0200.JPG" { fund = a }
        }
        let kopie = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        _ = try await Bestand.vorbereiten(PHAssetResource.assetResources(for: fund!)[0], kopf: Data(), fuss: Data(), nach: kopie)
        try ablegen("/photo/Andere App/Sommer/irgendwas.jpg", try Data(contentsOf: kopie), tag(2020, 1, 1))
        // Von einer anderen App verkleinert, Name und Aufnahmezeit gleich.
        try await anlegen("IMG_0201", jpeg(201), tag(2026, 11, 21))
        try ablegen("/photo/Andere App/IMG_0201.JPG", jpeg(201, groesse: 300), tag(2026, 11, 21))
        // Gleicher Name, anderes Bild im Zielordner: ausweichen, nicht überschreiben.
        try ablegen("/home/Photos/Fotohafen/Probe/2026/11/IMG_0003.JPG", jpeg(777, groesse: 400), tag(2019, 1, 1))

        var werte = Einstellungen()
        werte.adresseHeim = "https://127.0.0.1:" + vorgaben.string(forKey: "port")!
        werte.benutzer = "probe"
        do { try await DiskStation.geteilt.neuAnmelden(werte, kennwort: "ge&heim+1", code: nil) } catch let Verbindungsfehler.zertifikat(z) {
            print("SELBSTLAUF Zertifikat erst abgelehnt:", z.name)
            Vertrauen.geteilt.vertrauen(z)
            try await DiskStation.geteilt.neuAnmelden(werte, kennwort: "ge&heim+1", code: nil)
        }
        werte.ziel = "/home/Photos/Fotohafen/Probe"
        werte.vergleichsordner = ["/home/Photos", "/photo"]
        werte.abDatum = tag(2026, 1, 1)
        werte.automatisch = true
        let fertig = werte
        await MainActor.run { Einstellungsablage.geteilt.werte = fertig }
    }

    /// Neue Bilder bei laufender App; gleich danach geht sie in den Hintergrund.
    static func zwei() async throws {
        for nr in 300..<306 { try await anlegen("IMG_0\(nr)", jpeg(nr, groesse: 3000), tag(2026, 12, 5, nr - 300)) }
    }
}
