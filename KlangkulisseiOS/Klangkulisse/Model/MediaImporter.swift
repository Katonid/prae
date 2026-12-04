import AVFoundation
import Foundation
import UIKit

/// Holt Audiodateien aus der Dateien-App (iCloud Drive, „Auf meinem iPad“ …)
/// in die App und liest dabei Titel, Interpret und Titelbild aus.
///
/// Alles hier läuft abseits des Main-Threads: Dateien aus iCloud Drive
/// müssen unter Umständen erst heruntergeladen werden, und das kann dauern.
enum MediaImporter {

    /// Ergebnis des Einlesens einer einzelnen Datei.
    struct Imported: Sendable {
        var fileName: String
        var relativePath: String
        var title: String
        var artist: String
        var album: String
        var duration: TimeInterval
        var artworkPath: String?
    }

    // MARK: - Dateien finden

    /// Ermittelt aus den gewählten Einträgen die Audiodateien. Ordner werden
    /// (eine Ebene tief und alle Unterordner) durchsucht und nach Namen sortiert,
    /// wie die Dateien-App sie zeigt („2 …“ vor „10 …“).
    ///
    /// Achtung iCloud: Noch nicht geladene Dateien erscheinen in einem Ordner
    /// je nach iOS-Fassung als versteckter Platzhalter „.Name.mp3.icloud“.
    /// Daraus wird hier wieder der echte Name, den das koordinierte Lesen
    /// beim Kopieren dann herunterlädt.
    static func collectAudioFiles(in urls: [URL]) -> [URL] {
        var result: [URL] = []
        for url in urls {
            if isDirectory(url) {
                result.append(contentsOf: audioFiles(inDirectory: url))
            } else if isAudio(url) {
                result.append(url)
            }
        }
        return result
    }

    private static func audioFiles(inDirectory directory: URL) -> [URL] {
        let listing = listDirectory(directory)
        var files = listing.files.map { directory.appendingPathComponent($0) }
        for sub in listing.folders {
            files.append(contentsOf: audioFiles(inDirectory: directory.appendingPathComponent(sub)))
        }
        return files
    }

    /// Inhalt eines Ordners eine Ebene tief: Unterordner und Audiodateien,
    /// beide nach Namen sortiert wie in der Dateien-App.
    static func listDirectory(_ directory: URL) -> (folders: [String], files: [String]) {
        // Ordner koordiniert lesen, damit iCloud den Inhalt bereitstellt.
        var names: [String] = []
        var coordError: NSError?
        NSFileCoordinator().coordinate(readingItemAt: directory, options: [], error: &coordError) { dir in
            names = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
        }
        if names.isEmpty {
            names = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        }

        var files: [String] = []
        var folders: [String] = []
        var seen = Set<String>()
        for rawName in names {
            var name = rawName
            if name.hasPrefix(".") {
                // iCloud-Platzhalter „.Lied.mp3.icloud“ → „Lied.mp3“
                guard name.hasSuffix(".icloud") else { continue }
                name = String(name.dropFirst().dropLast(".icloud".count))
            }
            guard !name.isEmpty, !seen.contains(name) else { continue }
            seen.insert(name)
            let url = directory.appendingPathComponent(name)
            if isAudio(url) {
                files.append(name)
            } else if rawName == name, isDirectory(url) {
                folders.append(name)
            }
        }
        let order: (String, String) -> Bool = { $0.localizedStandardCompare($1) == .orderedAscending }
        return (folders.sorted(by: order), files.sorted(by: order))
    }

    static func isAudio(_ url: URL) -> Bool {
        Defaults.audioExtensions.contains(url.pathExtension.lowercased())
    }

    static func isDirectoryURL(_ url: URL) -> Bool { isDirectory(url) }

    /// Alle Audiodateien unter einem Ordner als Pfade relativ zu ihm
    /// („Akt 1/03 Spannung.mp3“), Unterordner eingeschlossen, sortiert wie
    /// die Dateien-App. iCloud-Platzhalter zählen mit.
    static func audioPaths(under root: URL, prefix: String = "", depth: Int = 0) -> [String] {
        guard depth < 8 else { return [] }
        let listing = listDirectory(root)
        var paths = listing.files.map { prefix + $0 }
        for folder in listing.folders {
            paths += audioPaths(under: root.appendingPathComponent(folder, isDirectory: true),
                                prefix: prefix + folder + "/", depth: depth + 1)
        }
        return paths
    }

    private static func isDirectory(_ url: URL) -> Bool {
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) {
            return isDir.boolValue
        }
        return (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
    }

    // MARK: - Kopieren

    /// Kopiert eine Datei koordiniert an ihr Ziel. Liegt die Datei nur in
    /// iCloud, lädt das koordinierte Lesen sie vorher herunter.
    static func copyCoordinated(from source: URL, to target: URL) throws {
        try? FileManager.default.startDownloadingUbiquitousItem(at: source)
        var coordError: NSError?
        var copyError: Error?
        NSFileCoordinator().coordinate(readingItemAt: source, options: [], error: &coordError) { readURL in
            do {
                if FileManager.default.fileExists(atPath: target.path) {
                    try FileManager.default.removeItem(at: target)
                }
                try FileManager.default.copyItem(at: readURL, to: target)
            } catch {
                copyError = error
            }
        }
        if let coordError { throw coordError }
        if let copyError { throw copyError }
    }

    /// Liest eine (kleine) Datei koordiniert – lädt sie aus iCloud, falls nötig.
    static func readCoordinated(_ url: URL) -> Data? {
        try? FileManager.default.startDownloadingUbiquitousItem(at: url)
        var data: Data?
        var coordError: NSError?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordError) { readURL in
            data = try? Data(contentsOf: readURL)
        }
        return data
    }

    /// Schreibt eine Datei koordiniert (ersetzt den alten Inhalt).
    @discardableResult
    static func writeCoordinated(_ data: Data, to url: URL) -> Bool {
        var ok = false
        var coordError: NSError?
        NSFileCoordinator().coordinate(writingItemAt: url, options: .forReplacing, error: &coordError) { writeURL in
            ok = (try? data.write(to: writeURL, options: .atomic)) != nil
        }
        return ok && coordError == nil
    }

    /// Änderungsdatum einer Datei (nil, wenn unbekannt oder nicht vorhanden).
    static func modificationDate(_ url: URL) -> Date? {
        (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
    }

    /// Schreibt das eingebettete Titelbild einer (lokalen) Musikdatei unter
    /// dem vorgegebenen Namen – für Geräte, die den Titel über den
    /// gemeinsamen Ordner bekommen haben.
    static func writeArtwork(of musicFile: URL, to target: URL) async {
        let meta = await readMetadata(of: musicFile)
        if let data = meta.artwork, let jpeg = downscaledJPEG(from: data, maxDimension: 900) {
            try? jpeg.write(to: target, options: .atomic)
        }
    }

    /// Übernimmt eine Musikdatei: kopieren, Metadaten und Titelbild lesen.
    static func importTrack(from source: URL, musicDir: URL, artworkDir: URL) async -> Imported? {
        let ext = source.pathExtension.isEmpty ? "m4a" : source.pathExtension.lowercased()
        let relativePath = UUID().uuidString + "." + ext
        let target = musicDir.appendingPathComponent(relativePath)
        do {
            try copyCoordinated(from: source, to: target)
        } catch {
            return nil
        }

        let meta = await readMetadata(of: target)
        var artworkPath: String?
        if let data = meta.artwork, let jpeg = downscaledJPEG(from: data, maxDimension: 900) {
            let name = UUID().uuidString + ".jpg"
            if (try? jpeg.write(to: artworkDir.appendingPathComponent(name), options: .atomic)) != nil {
                artworkPath = name
            }
        }
        return Imported(
            fileName: source.lastPathComponent,
            relativePath: relativePath,
            title: meta.title,
            artist: meta.artist,
            album: meta.album,
            duration: meta.duration,
            artworkPath: artworkPath
        )
    }

    /// Übernimmt eine Geräuschdatei (nur kopieren).
    static func importSound(from source: URL, soundDir: URL) -> (fileName: String, relativePath: String)? {
        let ext = source.pathExtension.isEmpty ? "m4a" : source.pathExtension.lowercased()
        let relativePath = UUID().uuidString + "." + ext
        do {
            try copyCoordinated(from: source, to: soundDir.appendingPathComponent(relativePath))
            return (source.lastPathComponent, relativePath)
        } catch {
            return nil
        }
    }

    // MARK: - Metadaten

    struct Metadata {
        var title = ""
        var artist = ""
        var album = ""
        var duration: TimeInterval = 0
        var artwork: Data?
    }

    /// Liest Titel, Interpret, Album, Länge und das eingebettete Titelbild
    /// (ID3-„APIC“ bei MP3, „covr“ bei M4A) aus einer Audiodatei.
    static func readMetadata(of url: URL) async -> Metadata {
        var meta = Metadata()
        let asset = AVURLAsset(url: url)

        if let duration = try? await asset.load(.duration), duration.isNumeric {
            meta.duration = max(0, duration.seconds)
        }

        let common = (try? await asset.load(.commonMetadata)) ?? []
        meta.title = await string(in: common, .commonIdentifierTitle)
        meta.artist = await string(in: common, .commonIdentifierArtist)
        meta.album = await string(in: common, .commonIdentifierAlbumName)
        if let item = AVMetadataItem.metadataItems(from: common, filteredByIdentifier: .commonIdentifierArtwork).first {
            meta.artwork = try? await item.load(.dataValue)
        }

        // Nicht jedes Format ordnet sein Bild dem gemeinsamen Schlüssel zu –
        // dann direkt in den formatbezogenen Metadaten suchen.
        if meta.artwork == nil || meta.title.isEmpty {
            let all = (try? await asset.load(.metadata)) ?? []
            if meta.artwork == nil {
                for item in all where item.identifier == .id3MetadataAttachedPicture
                    || item.identifier == .iTunesMetadataCoverArt
                    || item.identifier == .commonIdentifierArtwork {
                    if let data = try? await item.load(.dataValue), !data.isEmpty {
                        meta.artwork = data
                        break
                    }
                }
            }
            if meta.title.isEmpty {
                for item in all where item.identifier == .id3MetadataTitleDescription
                    || item.identifier == .iTunesMetadataSongName {
                    if let text = try? await item.load(.stringValue), !text.isEmpty {
                        meta.title = text
                        break
                    }
                }
            }
        }

        // Ohne Länge aus dem Container: den Player fragen.
        if meta.duration <= 0, let player = try? AVAudioPlayer(contentsOf: url) {
            meta.duration = player.duration
        }
        return meta
    }

    private static func string(in items: [AVMetadataItem], _ identifier: AVMetadataIdentifier) async -> String {
        guard let item = AVMetadataItem.metadataItems(from: items, filteredByIdentifier: identifier).first,
              let value = try? await item.load(.stringValue) else { return "" }
        return value.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Bilder

    static func downscaledJPEG(from data: Data, maxDimension: CGFloat) -> Data? {
        guard let image = UIImage(data: data) else { return nil }
        return downscaled(image, maxDimension: maxDimension).jpegData(compressionQuality: 0.85)
    }

    static func downscaled(_ image: UIImage, maxDimension: CGFloat) -> UIImage {
        let largest = max(image.size.width, image.size.height)
        guard largest > maxDimension, largest > 0 else { return image }
        let scale = maxDimension / largest
        let newSize = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        return UIGraphicsImageRenderer(size: newSize, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: newSize))
        }
    }
}
