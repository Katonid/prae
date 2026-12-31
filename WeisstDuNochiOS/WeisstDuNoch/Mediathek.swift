// Die Seite des Verteilers: Alben lesen und Aufnahmen fertig zum Verschicken machen.
import AVFoundation
import CoreLocation
import CryptoKit
import Photos
import UIKit

struct Album: Identifiable, Hashable, Sendable {
    let id: String
    let titel: String
    let anzahl: Int
}

enum Mediathek {
    static var erlaubt: Bool { PHPhotoLibrary.authorizationStatus(for: .readWrite) == .authorized }

    static func alben() -> [Album] {
        var aus: [Album] = []
        PHAssetCollection.fetchAssetCollections(with: .album, subtype: .any, options: nil).enumerateObjects { a, _, _ in
            aus.append(Album(id: a.localIdentifier, titel: a.localizedTitle ?? "Ohne Namen",
                             anzahl: PHAsset.fetchAssets(in: a, options: nil).count))
        }
        return aus.sorted { $0.titel.localizedStandardCompare($1.titel) == .orderedAscending }
    }

    // Das Album heißt auf jedem Gerät anders; nur die iCloud-Kennung ist überall gleich.
    static func wolkenkennung(album id: String) -> String {
        let id = [id]
        if case .success(let k)? = PHPhotoLibrary.shared().cloudIdentifierMappings(forLocalIdentifiers: id)[id[0]] { return k.stringValue }
        return ""
    }

    static func sucheAlbum(kennung: String, titel: String) -> String? {
        if !kennung.isEmpty {
            let k = PHCloudIdentifier(stringValue: kennung)
            if case .success(let id)? = PHPhotoLibrary.shared().localIdentifierMappings(for: [k])[k], album(id) != nil { return id }
        }
        let gleiche = alben().filter { $0.titel == titel }
        return gleiche.count == 1 ? gleiche[0].id : nil
    }

    static func album(_ id: String) -> PHAssetCollection? {
        PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: [id], options: nil).firstObject
    }

    /// `id` ist hier noch die örtliche Kennung; `mitFesterKennung` tauscht sie aus.
    static func aufnahmen(in album: PHAssetCollection) -> [Aufnahme] {
        let wahl = PHFetchOptions()
        // GitHub baut noch mit Xcode 26 und kennt diese Schnittstellen nicht.
        #if compiler(>=6.4)
        if #available(iOS 27, *) { wahl.prefetchAssetExtendedMetadata = true }
        #endif
        var aus: [Aufnahme] = []
        var kalender = Calendar(identifier: .gregorian)
        PHAsset.fetchAssets(in: album, options: wahl).enumerateObjects { a, _, _ in
            autoreleasepool {
                guard let datum = a.creationDate, a.mediaType == .image || a.mediaType == .video else { return }
                var text: String? = nil
                // Zeitzone des Aufnahmeorts: Ein Abend in Kanada ist hier schon der nächste Tag.
                kalender.timeZone = .current
                #if compiler(>=6.4)
                if #available(iOS 27, *) {
                    text = a.extendedMetadata.caption?.trimmingCharacters(in: .whitespacesAndNewlines)
                    if #available(iOS 27.3, *), let zone = a.extendedMetadata.timeZone { kalender.timeZone = zone }
                }
                #endif
                let t = kalender.dateComponents([.year, .month, .day, .hour, .minute], from: datum)
                aus.append(Aufnahme(
                    id: a.localIdentifier, tag: Kalendertag(t.year!, t.month!, t.day!),
                    uhrzeit: String(format: "%02d:%02d", t.hour!, t.minute!),
                    istVideo: a.mediaType == .video, istLive: a.mediaSubtypes.contains(.photoLive),
                    form: a.pixelHeight > 0 ? Double(a.pixelWidth) / Double(a.pixelHeight) : 1,
                    text: text?.isEmpty == false ? text : nil))
            }
        }
        return aus
    }

    /// Örtliche Kennung → kurze Kennung, die auf Mac und iPhone dieselbe ist.
    static func festeKennungen(_ ids: [String]) -> [String: String] {
        let wolken = PHPhotoLibrary.shared().cloudIdentifierMappings(forLocalIdentifiers: ids)
        return Dictionary(uniqueKeysWithValues: Set(ids).map { id in
            var quelle = Einstellungen.geraet + id      // ohne iCloud-Fotos nur für dieses Gerät
            if case .success(let k)? = wolken[id] { quelle = k.stringValue }
            return (id, SHA256.hash(data: Data(quelle.utf8)).prefix(16).map { String(format: "%02x", $0) }.joined())
        })
    }

    static func fuegeHinzu(_ ids: [String], zu album: PHAssetCollection) async throws {
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetCollectionChangeRequest(for: album)?.addAssets(PHAsset.fetchAssets(withLocalIdentifiers: ids, options: nil))
        }
    }

    /// Nur aus dem Album; in der Mediathek bleibt die Aufnahme.
    static func nimmHeraus(_ id: String, aus album: PHAssetCollection) async throws {
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetCollectionChangeRequest(for: album)?.removeAssets(PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil))
        }
    }

    static func legeAlbumAn(_ titel: String) async throws -> Album {
        let id = Merker()
        try await PHPhotoLibrary.shared().performChanges {
            id.wert = PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: titel).placeholderForCreatedAssetCollection.localIdentifier
        }
        return Album(id: id.wert, titel: titel, anzahl: 0)
    }
    private final class Merker: @unchecked Sendable { var wert = "" }

    // MARK: Wiederfinden

    struct Fotoinfo: Sendable {
        var datum: String, dateiname: String, art: String, text: String?, alben: [String], ort: CLLocationCoordinate2D?
    }

    static func info(_ id: String) -> Fotoinfo? {
        let wahl = PHFetchOptions()
        #if compiler(>=6.4)
        if #available(iOS 27, *) { wahl.prefetchAssetExtendedMetadata = true }
        #endif
        guard let a = PHAsset.fetchAssets(withLocalIdentifiers: [id], options: wahl).firstObject else { return nil }
        let f = DateFormatter()
        f.locale = Locale(identifier: "de_DE")
        f.dateFormat = "EEEE, d. MMMM yyyy, HH:mm 'Uhr'"
        var text: String?
        #if compiler(>=6.4)
        if #available(iOS 27, *) {
            text = a.extendedMetadata.caption
            if #available(iOS 27.3, *), let zone = a.extendedMetadata.timeZone { f.timeZone = zone }
        }
        #endif
        var alben: [String] = []
        PHAssetCollection.fetchAssetCollectionsContaining(a, with: .album, options: nil).enumerateObjects { c, _, _ in
            if let t = c.localizedTitle { alben.append(t) }
        }
        let teile = PHAssetResource.assetResources(for: a)
        return Fotoinfo(datum: a.creationDate.map(f.string) ?? "Unbekannt",
                        dateiname: (teile.first { $0.type == .photo || $0.type == .video } ?? teile.first)?.originalFilename ?? "Unbekannt",
                        art: a.mediaType == .video ? "Video" : a.mediaSubtypes.contains(.photoLive) ? "Live-Foto" : "Foto",
                        text: text?.isEmpty == false ? text : nil, alben: alben.sorted(), ort: a.location?.coordinate)
    }

    /// Was gerade auf dem Gerät liegt, auch wenn das Original fehlt oder beschädigt ist.
    static func schnellbild(_ id: String) async -> UIImage? {
        guard let a = PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject else { return nil }
        let wahl = PHImageRequestOptions()
        wahl.deliveryMode = .fastFormat      // genau eine Antwort
        return await withCheckedContinuation { weiter in
            PHImageManager.default().requestImage(for: a, targetSize: CGSize(width: 400, height: 400),
                                                  contentMode: .aspectFit, options: wahl) { b, _ in weiter.resume(returning: b) }
        }
    }

    static func kleinbild(_ id: String, kante: CGFloat) async -> UIImage? {
        guard let a = PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject else { return nil }
        return try? await standbild(a, kante: kante)
    }

    // MARK: Verpacken

    struct Paket { let bild: URL, film: URL? }

    enum Packfehler: LocalizedError {
        case nichtLadbar, nichtHier, keinBild, keinVideo
        var errorDescription: String? {
            switch self {
            case .nichtLadbar: "Eine Aufnahme ließ sich nicht aus der Mediathek laden."
            case .nichtHier: "Diese Aufnahme gibt es auf diesem Gerät nicht."
            case .keinBild: "„Fotos“ gibt das Bild nicht heraus. Vielleicht ist die Datei beschädigt oder noch nicht aus iCloud geladen."
            case .keinVideo: "„Fotos“ gibt das Video nicht heraus. Vielleicht ist die Datei beschädigt oder noch nicht aus iCloud geladen."
            }
        }
    }

    /// Verkleinert und ohne Ortsangaben.
    static func packe(_ id: String, film mitFilm: Bool = true, kante: CGFloat = 2600, in ordner: URL) async throws -> Paket {
        guard let asset = PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject else { throw Packfehler.nichtLadbar }
        #if DEBUG
        // Zum Ausprobieren: `-stoere live.jpg` lässt genau diese Aufnahme scheitern.
        if let n = UserDefaults.standard.string(forKey: "stoere"),
           PHAssetResource.assetResources(for: asset).contains(where: { $0.originalFilename == n }) { throw Packfehler.keinBild }
        #endif
        let bild = ordner.appending(path: "bild.jpg")
        guard let daten = try await standbild(asset, kante: kante).jpegData(compressionQuality: 0.86) else { throw Packfehler.keinBild }
        try daten.write(to: bild)
        var film: URL?
        if !mitFilm { return Paket(bild: bild, film: nil) }
        if asset.mediaType == .video {
            film = try await wandle(try await video(asset), in: ordner)
        } else if asset.mediaSubtypes.contains(.photoLive), let teil = PHAssetResource.assetResources(for: asset)
            .filter({ $0.type == .fullSizePairedVideo || $0.type == .pairedVideo })
            .max(by: { ($0.type == .fullSizePairedVideo ? 1 : 0) < ($1.type == .fullSizePairedVideo ? 1 : 0) }) {
            let roh = ordner.appending(path: "live.mov")
            let wahl = PHAssetResourceRequestOptions()
            wahl.isNetworkAccessAllowed = true
            try await PHAssetResourceManager.default().writeData(for: teil, toFile: roh, options: wahl)
            film = try await wandle(AVURLAsset(url: roh), in: ordner)
        }
        return Paket(bild: bild, film: film)
    }

    private static func standbild(_ asset: PHAsset, kante: CGFloat) async throws -> UIImage {
        let wahl = PHImageRequestOptions()
        wahl.isNetworkAccessAllowed = true
        wahl.deliveryMode = .highQualityFormat      // genau eine Antwort
        wahl.resizeMode = .exact
        return try await withCheckedThrowingContinuation { weiter in
            PHImageManager.default().requestImage(for: asset, targetSize: CGSize(width: kante, height: kante),
                                                  contentMode: .aspectFit, options: wahl) { b, info in
                if let b { weiter.resume(returning: b) } else { weiter.resume(throwing: info?[PHImageErrorKey] as? Error ?? Packfehler.keinBild) }
            }
        }
    }

    private static func video(_ asset: PHAsset) async throws -> AVAsset {
        let wahl = PHVideoRequestOptions()
        wahl.isNetworkAccessAllowed = true
        wahl.deliveryMode = .highQualityFormat
        return try await withCheckedThrowingContinuation { weiter in
            PHImageManager.default().requestAVAsset(forVideo: asset, options: wahl) { a, _, info in
                if let a { weiter.resume(returning: a) } else { weiter.resume(throwing: info?[PHImageErrorKey] as? Error ?? Packfehler.keinVideo) }
            }
        }
    }

    private static func wandle(_ quelle: AVAsset, in ordner: URL) async throws -> URL {
        guard let s = AVAssetExportSession(asset: quelle, presetName: AVAssetExportPreset1920x1080) else { throw Packfehler.nichtLadbar }
        s.metadataItemFilter = .forSharing()
        s.shouldOptimizeForNetworkUse = true
        let ziel = ordner.appending(path: "film.mp4")
        try await s.export(to: ziel, as: .mp4)
        return ziel
    }
}

final class Fotobeobachter: NSObject, PHPhotoLibraryChangeObserver {
    private let melde: @Sendable () -> Void
    init(_ melde: @escaping @Sendable () -> Void) {
        self.melde = melde
        super.init()
        PHPhotoLibrary.shared().register(self)
    }
    func photoLibraryDidChange(_ aenderung: PHChange) { melde() }
}
