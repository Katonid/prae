import Foundation

/// Eine Datei oder ein Ordner auf der DiskStation.
struct Eintrag: Equatable, Hashable, Identifiable {
    var name: String
    var pfad: String
    var ordner: Bool
    var groesse: Int64
    var geaendert: Date?
    var id: String { pfad }

    var endung: String { name.contains(".") ? (name.split(separator: ".").last.map { $0.lowercased() } ?? "") : "" }
    var stamm: String { ordner || !name.contains(".") ? name : String(name[..<name.lastIndex(of: ".")!]) }

    static let bildendungen: Set<String> = ["jpg", "jpeg", "heic", "heif", "png", "gif", "tif", "tiff", "dng", "webp", "bmp"]
    static let videoendungen: Set<String> = ["mov", "mp4", "m4v"]
    var istBild: Bool { !ordner && Self.bildendungen.contains(endung) }
    var istVideo: Bool { !ordner && Self.videoendungen.contains(endung) }

    init(name: String, pfad: String, ordner: Bool, groesse: Int64 = 0, geaendert: Date? = nil) {
        (self.name, self.pfad, self.ordner, self.groesse, self.geaendert) = (name, pfad, ordner, groesse, geaendert)
    }

    init?(json: [String: Any]) {
        guard let name = json["name"] as? String, let pfad = json["path"] as? String else { return nil }
        let zusatz = json["additional"] as? [String: Any]
        let zeit = (zusatz?["time"] as? [String: Any])?["mtime"] as? NSNumber
        self.init(name: name, pfad: pfad, ordner: json["isdir"] as? Bool ?? false,
                  groesse: (zusatz?["size"] as? NSNumber)?.int64Value ?? 0,
                  geaendert: zeit.map { Date(timeIntervalSince1970: $0.doubleValue) })
    }
}

/// Was in der Übersicht als EIN Bild erscheint: ein Foto, ein Video oder ein
/// Live Photo aus Standbild und gleichnamigem Video.
struct Kachel: Identifiable, Hashable {
    var haupt: Eintrag
    var bewegt: Eintrag?
    var id: String { haupt.pfad }

    static func bilden(_ eintraege: [Eintrag]) -> [Kachel] {
        var videos: [String: Eintrag] = [:]
        for video in eintraege where video.endung == "mov" { videos[video.stamm.lowercased()] = video }
        var vergeben = Set<String>()
        var kacheln: [Kachel] = []
        for bild in eintraege where bild.istBild {
            // Zu einem RAW neben dem HEIC gehört das Video nicht noch einmal.
            let partner = bild.endung == "dng" ? nil : videos[bild.stamm.lowercased()].flatMap { vergeben.contains($0.pfad) ? nil : $0 }
            if let partner { vergeben.insert(partner.pfad) }
            kacheln.append(Kachel(haupt: bild, bewegt: partner))
        }
        for video in eintraege where video.istVideo && !vergeben.contains(video.pfad) {
            kacheln.append(Kachel(haupt: video, bewegt: nil))
        }
        return kacheln.sorted {
            let (a, b) = ($0.haupt.geaendert ?? .distantPast, $1.haupt.geaendert ?? .distantPast)
            return a == b ? $0.haupt.name < $1.haupt.name : a > b
        }
    }
}
