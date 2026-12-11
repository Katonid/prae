import Foundation

/// Wiedergabe-Protokoll (1.0.15): Was hat die App wann gemacht? Der Nutzer
/// hörte „nach einiger Zeit“ Störgeräusche und konnte nicht sagen, wobei –
/// hier steht es mit Uhrzeit (Titelwechsel, Ausgabegerät, Unterbrechungen,
/// Dekodierfehler, Kopieren, Messen, Abgleich). Hält die letzten 400
/// Einträge, auch über einen Neustart der App hinweg.
final class PlaybackLog: @unchecked Sendable {
    static let shared = PlaybackLog()

    struct Entry: Codable, Identifiable {
        var id = UUID()
        var date: Date
        var text: String
    }

    private let lock = NSLock()
    private var entries: [Entry] = []
    private var dirty = false
    private static let limit = 400

    private static var fileURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("wiedergabe-protokoll.json")
    }

    private init() {
        if let data = try? Data(contentsOf: Self.fileURL),
           let saved = try? JSONDecoder().decode([Entry].self, from: data) {
            entries = saved
        }
    }

    func add(_ text: String) {
        lock.lock()
        entries.append(Entry(date: Date(), text: text))
        if entries.count > Self.limit { entries.removeFirst(entries.count - Self.limit) }
        let first = !dirty
        dirty = true
        lock.unlock()
        // Gebündelt speichern – höchstens alle paar Sekunden ein Schreibzugriff.
        if first {
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 5) { [weak self] in
                self?.save()
            }
        }
    }

    func save() {
        lock.lock()
        let copy = entries
        dirty = false
        lock.unlock()
        if let data = try? JSONEncoder().encode(copy) {
            try? data.write(to: Self.fileURL, options: .atomic)
        }
    }

    var all: [Entry] {
        lock.lock(); defer { lock.unlock() }
        return entries
    }

    func clear() {
        lock.lock()
        entries.removeAll()
        lock.unlock()
        save()
    }

    /// Als Text zum Kopieren/Teilen, neueste zuerst.
    var text: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "dd.MM. HH:mm:ss"
        return all.reversed().map { "\(formatter.string(from: $0.date))  \($0.text)" }.joined(separator: "\n")
    }
}
