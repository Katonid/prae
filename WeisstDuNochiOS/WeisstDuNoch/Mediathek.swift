// Die Seite des Verteilers: Alben lesen und Aufnahmen fertig zum Verschicken machen.
import AVFoundation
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

    // MARK: Verpacken

    struct Paket { let bild: URL, film: URL? }

    enum Packfehler: LocalizedError {
        case nichtLadbar
        var errorDescription: String? { "Eine Aufnahme ließ sich nicht aus der Mediathek laden." }
    }

    /// Verkleinert und ohne Ortsangaben.
    static func packe(_ id: String, live: Bool, in ordner: URL) async throws -> Paket {
        guard let asset = PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject else { throw Packfehler.nichtLadbar }
        let bild = ordner.appending(path: "bild.jpg")
        guard let daten = await standbild(asset)?.jpegData(compressionQuality: 0.86) else { throw Packfehler.nichtLadbar }
        try daten.write(to: bild)
        var film: URL?
        if asset.mediaType == .video {
            guard let quelle = await video(asset) else { throw Packfehler.nichtLadbar }
            film = try await wandle(quelle, in: ordner)
        } else if live, let teil = PHAssetResource.assetResources(for: asset)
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

    private static func standbild(_ asset: PHAsset) async -> UIImage? {
        let wahl = PHImageRequestOptions()
        wahl.isNetworkAccessAllowed = true
        wahl.deliveryMode = .highQualityFormat      // genau eine Antwort
        wahl.resizeMode = .exact
        return await withCheckedContinuation { weiter in
            PHImageManager.default().requestImage(for: asset, targetSize: CGSize(width: 2600, height: 2600),
                                                  contentMode: .aspectFit, options: wahl) { b, _ in weiter.resume(returning: b) }
        }
    }

    private static func video(_ asset: PHAsset) async -> AVAsset? {
        let wahl = PHVideoRequestOptions()
        wahl.isNetworkAccessAllowed = true
        wahl.deliveryMode = .highQualityFormat
        return await withCheckedContinuation { weiter in
            PHImageManager.default().requestAVAsset(forVideo: asset, options: wahl) { a, _, _ in weiter.resume(returning: a) }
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
