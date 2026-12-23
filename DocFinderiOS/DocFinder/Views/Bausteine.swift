import SwiftUI

extension Quellenart {
    var symbol: String {
        switch self {
        case .icloud: return "icloud"
        case .ordner: return "folder"
        case .netzwerk: return "externaldrive.connected.to.line.below"
        case .onedriveOrdner, .onedriveKonto: return "cloud"
        }
    }
    var bezeichnung: LocalizedStringKey {
        switch self {
        case .icloud: return "iCloud Drive"
        case .ordner: return "Ordner"
        case .netzwerk: return "Netzwerk"
        case .onedriveOrdner: return "OneDrive-Ordner"
        case .onedriveKonto: return "OneDrive-Konto"
        }
    }
}

extension Formatgruppe {
    var symbol: String {
        switch self {
        case .pdf: return "doc.richtext"
        case .text: return "doc.text"
        case .tabelle: return "tablecells"
        case .praesentation: return "rectangle.on.rectangle"
        case .ebuch: return "book"
        case .bild: return "photo"
        case .mail: return "envelope"
        case .web: return "chevron.left.forwardslash.chevron.right"
        }
    }
    var farbe: Color {
        switch self {
        case .pdf: return .red
        case .text: return .blue
        case .tabelle: return .green
        case .praesentation: return .orange
        case .ebuch: return .brown
        case .bild: return .purple
        case .mail: return .teal
        case .web: return .gray
        }
    }
    var name: LocalizedStringKey {
        switch self {
        case .pdf: return "PDF"
        case .text: return "Textdokumente"
        case .tabelle: return "Tabellen"
        case .praesentation: return "Präsentationen"
        case .ebuch: return "E-Books"
        case .bild: return "Bilder"
        case .mail: return "E-Mails"
        case .web: return "Web und Daten"
        }
    }
    static func zu(_ endung: String) -> Formatgruppe? { allCases.first { $0.endungen.contains(endung) } }
}

struct Formatsymbol: View {
    var endung: String
    var groesse: CGFloat = 34

    var body: some View {
        let g = Formatgruppe.zu(endung)
        Image(systemName: g?.symbol ?? "doc")
            .font(.system(size: groesse * 0.48, weight: .medium))
            .foregroundStyle(g?.farbe ?? .secondary)
            .frame(width: groesse, height: groesse)
            .background((g?.farbe ?? .secondary).opacity(0.14), in: .rect(cornerRadius: groesse * 0.25))
            .accessibilityHidden(true)
    }
}

/// Text mit hervorgehobenen Suchwörtern.
struct Hervorgehoben: View {
    var schnipsel: [Schnipsel]

    var body: some View { Text(Self.text(schnipsel)) }

    static func text(_ s: [Schnipsel]) -> AttributedString {
        s.reduce(into: AttributedString()) { ganz, teil in
            var t = AttributedString(teil.text)
            if teil.treffer {
                t.inlinePresentationIntent = .stronglyEmphasized
                t.backgroundColor = Color.yellow.opacity(0.38)
                t.foregroundColor = .primary
            }
            ganz += t
        }
    }
}

enum Anzeige {
    static func datum(_ sekunden: Double) -> String {
        sekunden > 0 ? Date(timeIntervalSince1970: sekunden).formatted(date: .abbreviated, time: .omitted) : "–"
    }
    static func groesse(_ b: Int64) -> String { b.formatted(.byteCount(style: .file)) }
    static func ordner(_ pfad: String) -> String { Pfad.ordner(pfad).replacingOccurrences(of: "/", with: " › ") }
    static func dauer(_ s: TimeInterval) -> String {
        let einheiten: Set<Duration.UnitsFormatStyle.Unit> = s < 60 ? [.seconds] : [.days, .hours, .minutes]
        return Duration.seconds(s).formatted(.units(allowed: einheiten, width: .abbreviated, maximumUnitCount: 2))
    }
    static func kopieren(_ text: String) {
        #if os(macOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #else
        UIPasteboard.general.string = text
        #endif
    }
}

extension View {
    /// Karte im Inhaltsbereich.
    func karte() -> some View {
        padding(14).frame(maxWidth: .infinity, alignment: .leading)
            .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 14))
    }
}
