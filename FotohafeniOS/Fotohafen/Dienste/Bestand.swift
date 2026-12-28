import CryptoKit
import Foundation
import Photos
import UniformTypeIdentifiers

/// Liest die Fotos-Mediathek: welche Bilder gemeint sind und aus welchen
/// Dateien eines davon besteht.
enum Bestand {
    static var darfLesen: Bool {
        [.authorized, .limited].contains(PHPhotoLibrary.authorizationStatus(for: .readWrite))
    }

    /// Alle Bilder, die nach den Einstellungen gesichert werden, neueste zuerst.
    static func bilder(_ werte: Einstellungen) -> [PHAsset] {
        let wahl = PHFetchOptions()
        var bedingungen: [NSPredicate] = []
        let arten: [Int] = (werte.fotos ? [PHAssetMediaType.image.rawValue] : []) + (werte.videos ? [PHAssetMediaType.video.rawValue] : [])
        guard !arten.isEmpty else { return [] }
        bedingungen.append(NSPredicate(format: "mediaType IN %@", arten as NSArray))
        if let ab = werte.abDatum { bedingungen.append(NSPredicate(format: "creationDate >= %@", ab as NSDate)) }
        if let bis = werte.bisDatum, let danach = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: bis)) {
            bedingungen.append(NSPredicate(format: "creationDate < %@", danach as NSDate))
        }
        wahl.predicate = NSCompoundPredicate(andPredicateWithSubpredicates: bedingungen)
        wahl.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]

        var gesehen = Set<String>()
        var ergebnis: [PHAsset] = []
        func dazu(_ fund: PHFetchResult<PHAsset>) {
            fund.enumerateObjects { bild, _, _ in
                if gesehen.insert(bild.localIdentifier).inserted { ergebnis.append(bild) }
            }
        }
        if werte.alben.isEmpty {
            dazu(PHAsset.fetchAssets(with: wahl))
        } else {
            PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: werte.alben, options: nil)
                .enumerateObjects { album, _, _ in dazu(PHAsset.fetchAssets(in: album, options: wahl)) }
        }
        return ergebnis
    }

    static func bilder(kennungen: [String]) -> [PHAsset] {
        var ergebnis: [PHAsset] = []
        PHAsset.fetchAssets(withLocalIdentifiers: kennungen, options: nil).enumerateObjects { bild, _, _ in ergebnis.append(bild) }
        return ergebnis
    }

    static func alben() -> [(kennung: String, name: String)] {
        var liste: [(String, String)] = []
        let auswahl: [(PHAssetCollectionType, PHAssetCollectionSubtype)] = [
            (.smartAlbum, .smartAlbumFavorites), (.smartAlbum, .smartAlbumLivePhotos), (.album, .albumRegular)]
        for (art, unterart) in auswahl {
            PHAssetCollection.fetchAssetCollections(with: art, subtype: unterart, options: nil).enumerateObjects { album, _, _ in
                liste.append((album.localIdentifier, album.localizedTitle ?? "Album"))
            }
        }
        return liste
    }

    /// Eine Datei, aus der ein Bild besteht.
    struct Teil {
        var kennung: String
        var ressource: PHAssetResource
        /// „.HEIC“ oder „_bearbeitet.JPG“
        var anhang: String
        /// Eigens gemerkt: `(".HEIC" as NSString).pathExtension` ist LEER, denn
        /// ein Punkt am Anfang gilt als versteckte Datei. Daran scheiterte
        /// das Erkennen vorhandener Bilder im ersten Probelauf.
        var endung: String
        var bearbeitet: Bool
    }

    /// Zerlegt ein Bild in die Dateien, die auf die DiskStation sollen — bei
    /// einem Live Photo also Standbild UND Video, beide mit demselben Namen.
    static func teile(_ bild: PHAsset, _ werte: Einstellungen) -> (basis: String, teile: [Teil]) {
        let alle = PHAssetResource.assetResources(for: bild)
        func finde(_ art: PHAssetResourceType) -> PHAssetResource? { alle.first { $0.type == art } }
        let haupt = finde(.photo) ?? finde(.video) ?? finde(.fullSizePhoto) ?? finde(.fullSizeVideo)
        let basis = Ziel.sauber(((haupt?.originalFilename ?? "Bild") as NSString).deletingPathExtension)

        let bearbeitet = finde(.fullSizePhoto) != nil || finde(.fullSizeVideo) != nil
        // Fehlt ausnahmsweise das Original, zählt die bearbeitete Fassung.
        let original = werte.bearbeitete != .bearbeitet || !bearbeitet
        let fertige = bearbeitet && (werte.bearbeitete != .original || (finde(.photo) == nil && finde(.video) == nil))

        var teile: [Teil] = []
        func dazu(_ kennung: String, _ art: PHAssetResourceType, bearbeitet: Bool = false) {
            guard let r = finde(art) else { return }
            var endung = (r.originalFilename as NSString).pathExtension
            if endung.isEmpty { endung = UTType(r.uniformTypeIdentifier)?.preferredFilenameExtension ?? "dat" }
            teile.append(Teil(kennung: kennung, ressource: r, anhang: (bearbeitet ? "_bearbeitet." : ".") + endung, endung: endung, bearbeitet: bearbeitet))
        }
        if original {
            dazu("foto", .photo)
            dazu("raw", .alternatePhoto)
            dazu("video", .video)
            if werte.liveVideo { dazu("live", .pairedVideo) }
        }
        if fertige {
            dazu("foto-b", .fullSizePhoto, bearbeitet: true)
            dazu("video-b", .fullSizeVideo, bearbeitet: true)
            if werte.liveVideo { dazu("live-b", .fullSizePairedVideo, bearbeitet: true) }
        }
        return (basis, teile)
    }

    /// Die Größe einer Datei. PhotoKit kennt sie, hat dafür aber keine
    /// eigene Eigenschaft; ist sie nicht zu bekommen, wird durchgelesen.
    static func groesse(_ ressource: PHAssetResource) async throws -> Int64 {
        if ressource.responds(to: NSSelectorFromString("fileSize")),
           let wert = ressource.value(forKey: "fileSize") as? NSNumber, wert.int64Value > 0 { return wert.int64Value }
        return try await lesen(ressource) { _ in }
    }

    static func md5(_ ressource: PHAssetResource) async throws -> String {
        final class Rechner: @unchecked Sendable { var wert = Insecure.MD5() }
        let rechner = Rechner()
        _ = try await lesen(ressource) { rechner.wert.update(data: $0) }
        return rechner.wert.finalize().map { String(format: "%02x", $0) }.joined()
    }

    /// Schreibt Kopf, Datei und Fuß in EINE Datei — eine Übertragung im
    /// Hintergrund kann nur eine fertige Datei schicken. Direkt aus der
    /// Mediathek heraus, damit ein großes Video nicht doppelt Platz braucht.
    static func vorbereiten(_ ressource: PHAssetResource, kopf: Data, fuss: Data, nach ziel: URL) async throws -> Int64 {
        try kopf.write(to: ziel)
        let datei = try FileHandle(forWritingTo: ziel)
        defer { try? datei.close() }
        try datei.seekToEnd()
        let menge = try await lesen(ressource) { try datei.write(contentsOf: $0) }
        try datei.write(contentsOf: fuss)
        return menge
    }

    private final class Lauf: @unchecked Sendable {
        var menge: Int64 = 0
        var fehler: Error?
    }

    private static func lesen(_ ressource: PHAssetResource, _ stueck: @escaping (Data) throws -> Void) async throws -> Int64 {
        let wahl = PHAssetResourceRequestOptions()
        // „iPhone-Speicher optimieren“: das Original erst aus iCloud holen.
        wahl.isNetworkAccessAllowed = true
        let lauf = Lauf()
        return try await withCheckedThrowingContinuation { weiter in
            PHAssetResourceManager.default().requestData(for: ressource, options: wahl) { daten in
                guard lauf.fehler == nil else { return }
                do { try stueck(daten); lauf.menge += Int64(daten.count) } catch { lauf.fehler = error }
            } completionHandler: { fehler in
                if let f = lauf.fehler ?? fehler { weiter.resume(throwing: f) } else { weiter.resume(returning: lauf.menge) }
            }
        }
    }
}
