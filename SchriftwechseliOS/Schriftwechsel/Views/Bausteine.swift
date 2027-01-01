import SwiftUI
import UniformTypeIdentifiers

extension Date {
    /// Heute die Uhrzeit, sonst das Datum.
    var kurz: String {
        if Calendar.current.isDateInToday(self) { return formatted(date: .omitted, time: .shortened) }
        return formatted(.dateTime.day(.twoDigits).month(.twoDigits).year(.twoDigits))
    }
}

/// Text mit hervorgehobenen Fundstellen.
func markiert(_ text: String, _ marken: [String]) -> AttributedString {
    var a = AttributedString(text)
    for m in marken where !m.isEmpty {
        var ab = text.startIndex, n = 0
        while n < 300, let r = text.range(of: m, options: [.caseInsensitive, .diacriticInsensitive], range: ab..<text.endIndex) {
            if let s = Range(r, in: a) { a[s].backgroundColor = .yellow.opacity(0.45) }
            ab = r.isEmpty ? text.index(after: r.lowerBound) : r.upperBound
            n += 1
            if ab >= text.endIndex { break }
        }
    }
    return a
}

/// Zum Sichern eines Anhangs an einen gewählten Ort.
struct Datei: FileDocument {
    static let readableContentTypes: [UTType] = [.data]
    var daten: Data
    init(_ d: Data) { daten = d }
    init(configuration: ReadConfiguration) throws { daten = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: daten) }
}

/// Kacheln, die in die nächste Zeile umbrechen.
struct Umbruch: Layout {
    var abstand: CGFloat = 6
    private func plaetze(_ breite: CGFloat, _ s: Subviews) -> ([CGRect], CGSize) {
        var r: [CGRect] = [], x: CGFloat = 0, y: CGFloat = 0, hoch: CGFloat = 0, weit: CGFloat = 0
        for v in s {
            var g = v.sizeThatFits(.unspecified)
            if g.width > breite { g = v.sizeThatFits(.init(width: breite, height: nil)) }
            if x > 0, x + g.width > breite { x = 0; y += hoch + abstand; hoch = 0 }
            r.append(CGRect(origin: .init(x: x, y: y), size: g))
            x += g.width + abstand; hoch = max(hoch, g.height); weit = max(weit, x - abstand)
        }
        return (r, CGSize(width: weit, height: y + hoch))
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { plaetze(proposal.width ?? .infinity, subviews).1 }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (v, r) in zip(subviews, plaetze(b.width, subviews).0) { v.place(at: .init(x: b.minX + r.minX, y: b.minY + r.minY), proposal: .init(r.size)) }
    }
}
