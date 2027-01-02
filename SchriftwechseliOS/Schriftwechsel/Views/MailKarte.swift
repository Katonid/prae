import QuickLook
import SwiftUI

struct MailKarte: View {
    @Environment(Zentrale.self) private var zentrale
    @Environment(\.openURL) private var oeffnen
    var eintrag: Eintrag
    var marken: [String] = []
    var kompakt = false
    var hervor = false
    @Binding var offen: Bool
    /// Öffnet die Auswahl fürs Sichern als PDF.
    var auswaehlen: (_ ganzesGespraech: Bool) -> Void = { _ in }
    /// Threads dieser Mail und alle, die es im Verlauf gibt.
    var themen: [Thema] = []
    var themenHier: [Thema] = []
    var zeigeThema: (Thema) -> Void = { _ in }
    /// Nimmt die Mail in den Thread auf oder heraus; nil = neuer Thread.
    /// Selbst nil, wo es keinen Verlauf gibt (einzeln geöffnete Mail).
    var zuThema: ((Thema?) -> Void)?
    @State private var zitat = false
    @State private var original = false
    @State private var vorschau: URL?
    @State private var laedt: String?
    @State private var sichern: (Datei, String)?
    @State private var fehler: String?

    private var m: Mailzeile { eintrag.mail }
    private static let kurzform = 900
    private var gekuerzt: Bool { eintrag.neu.count > Self.kurzform || eintrag.neu.utf8.lazy.filter { $0 == 10 }.count > 14 }

    var body: some View {
        Group { if kompakt { zeile } else { karte } }
            .background(m.imPapierkorb ? Color.papierkorb.opacity(0.16) : m.vonMir ? Color.accentColor.opacity(0.13) : Color.secondary.opacity(0.10), in: .rect(cornerRadius: 12))
            .overlay { if m.imPapierkorb { RoundedRectangle(cornerRadius: 12).strokeBorder(Color.papierkorb.opacity(0.7), style: StrokeStyle(lineWidth: 1, dash: [5, 3])) } }
            .overlay { if hervor { RoundedRectangle(cornerRadius: 12).stroke(Color.accentColor, lineWidth: 2.5) } }
            .padding(m.vonMir ? .leading : .trailing, kompakt ? 0 : 44)
            .contextMenu { befehle }
            .sheet(isPresented: $original) { OriginalView(mail: m) }
            .quickLookPreview($vorschau)
            .fileExporter(isPresented: .init(get: { sichern != nil }, set: { if !$0 { sichern = nil } }), document: sichern?.0, contentType: .data, defaultFilename: sichern?.1) { _ in }
            .alert("Das hat nicht geklappt", isPresented: .init(get: { fehler != nil }, set: { if !$0 { fehler = nil } })) {} message: { Text(fehler ?? "") }
    }

    private var pfeil: some View {
        Image(systemName: m.vonMir ? "arrow.up.right" : "arrow.down.left").font(.caption.bold())
            .foregroundStyle(m.vonMir ? Color.accentColor : .secondary).accessibilityLabel(m.vonMir ? "Von mir" : "Erhalten")
    }

    private var zeile: some View {
        Button { offen = true } label: {
            HStack(spacing: 10) {
                pfeil
                if m.imPapierkorb { Image(systemName: "trash").font(.caption).foregroundStyle(Color.papierkorb).accessibilityLabel("Im Papierkorb") }
                Text(m.datum.formatted(date: .omitted, time: .shortened)).font(.caption).monospacedDigit().foregroundStyle(.secondary)
                Text(markiert(m.titel, marken)).fontWeight(.medium).lineLimit(1).layoutPriority(1)
                Text(eintrag.neu.prefix(160).split(whereSeparator: \.isNewline).joined(separator: " ")).font(.callout).foregroundStyle(.secondary).lineLimit(1)
                Spacer(minLength: 0)
                ForEach(themen) { t in Circle().fill(t.farbe).frame(width: 8, height: 8).accessibilityLabel("Thread \(t.name)").help(t.name) }
                if !m.aufbau.anhaenge.isEmpty { Image(systemName: "paperclip").font(.caption).foregroundStyle(.secondary).accessibilityLabel("Mit Anhang") }
            }
            .padding(.horizontal, 12).padding(.vertical, 7).contentShape(.rect)
        }.buttonStyle(.plain)
    }

    private var karte: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                pfeil
                Text(m.vonMir ? "Ich an \(m.an.isEmpty ? "–" : m.an.map(\.anzeige).joined(separator: ", "))" : m.von.anzeige).fontWeight(.semibold)
                    .lineLimit(offen ? nil : 1).help(m.vonMir ? m.an.map(\.voll).joined(separator: "\n") : m.von.voll)
                Spacer(minLength: 8)
                Text(m.datum.formatted(date: .omitted, time: .shortened)).monospacedDigit().help(m.datum.formatted(date: .complete, time: .shortened))
                Menu { befehle } label: { Image(systemName: "ellipsis.circle") }.menuStyle(.button).buttonStyle(.borderless).menuIndicator(.hidden).fixedSize()
                    .accessibilityLabel("Aktionen")
            }
            .font(.caption).foregroundStyle(.secondary)
            if m.imPapierkorb {
                HStack(spacing: 10) {
                    Label("Im Papierkorb", systemImage: "trash").fontWeight(.semibold).foregroundStyle(Color.papierkorb)
                    Spacer(minLength: 0)
                    if zentrale.kommtZurueck.contains(m.kennung) { ProgressView().controlSize(.mini); Text("wird zurückgelegt …").foregroundStyle(.secondary) }
                    else { Button("Wiederherstellen", systemImage: "arrow.uturn.backward") { zentrale.wiederherstellen(m) }.buttonStyle(.bordered).controlSize(.small).tint(Color.papierkorb).help(wohin) }
                }.font(.caption)
            }
            if !themen.isEmpty {
                Umbruch {
                    ForEach(themen) { t in
                        Button { zeigeThema(t) } label: {
                            HStack(spacing: 5) { Circle().fill(t.farbe).frame(width: 7, height: 7); Text(t.name).lineLimit(1) }
                                .font(.caption.weight(.medium)).padding(.horizontal, 8).padding(.vertical, 3).background(t.farbe.opacity(0.2), in: .capsule).contentShape(.capsule)
                        }.buttonStyle(.plain).help("Nur diesen Thread zeigen").accessibilityLabel("Thread \(t.name)")
                    }
                }
            }
            if !m.kopie.isEmpty { Text("Kopie: " + m.kopie.map(\.anzeige).joined(separator: ", ")).font(.caption).foregroundStyle(.secondary).lineLimit(offen ? nil : 1) }
            Text(markiert(m.titel, marken)).font(.headline).textSelection(.enabled)
            if m.text == nil { Text("Text wird geladen …").foregroundStyle(.secondary) }
            else if eintrag.neu.isEmpty { Text("(kein Text)").foregroundStyle(.secondary) }
            else {
                Text(markiert(offen || !gekuerzt ? eintrag.neu : kurz, marken)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
            }
            if zitat { Text(markiert(eintrag.zitat, marken)).font(.callout).foregroundStyle(.secondary).textSelection(.enabled).padding(.leading, 10)
                .overlay(alignment: .leading) { Rectangle().fill(.tertiary).frame(width: 2) } }
            if gekuerzt || !eintrag.zitat.isEmpty {
                HStack(spacing: 16) {
                    if gekuerzt { Button(offen ? "Weniger" : "Ganzen Text zeigen") { offen.toggle() } }
                    if !eintrag.zitat.isEmpty { Button(zitat ? "Zitat ausblenden" : "Zitat zeigen") { zitat.toggle() } }
                }.buttonStyle(.borderless).font(.caption)
            }
            if !m.aufbau.anhaenge.isEmpty {
                Umbruch { ForEach(m.aufbau.anhaenge, id: \.pfad) { anhang($0) } }
            }
        }
        .padding(12)
    }

    private var wohin: String { m.vonMir ? "Zurück zu den gesendeten Mails" : "Zurück in den Posteingang" }

    private var kurz: String {
        let zeilen = eintrag.neu.prefix(Self.kurzform).split(separator: "\n", omittingEmptySubsequences: false).prefix(14).joined(separator: "\n")
        return zeilen.trimmingCharacters(in: .whitespacesAndNewlines) + " …"
    }

    private func anhang(_ t: Mailteil) -> some View {
        Button { hole(t) { vorschau = $0 } } label: {
            HStack(spacing: 5) {
                if laedt == t.pfad { ProgressView().controlSize(.mini) } else { Image(systemName: "paperclip") }
                Text(markiert(t.titel, marken)).lineLimit(1).truncationMode(.middle)
                // base64 ist ein Drittel größer als die Datei.
                Text(Int64(t.kodierung.lowercased() == "base64" ? t.groesse * 3 / 4 : t.groesse).formatted(.byteCount(style: .file))).foregroundStyle(.secondary)
            }
            .font(.caption).padding(.horizontal, 9).padding(.vertical, 5).background(.background.opacity(0.7), in: .capsule).contentShape(.capsule)
        }
        .buttonStyle(.plain).disabled(laedt != nil).help("Öffnen; zum Sichern Rechtsklick oder lange drücken")
        .contextMenu {
            Button("Öffnen", systemImage: "eye") { hole(t) { vorschau = $0 } }
            Button("Sichern unter …", systemImage: "square.and.arrow.down") { hole(t) { u in sichern = (try? Data(contentsOf: u)).map { (Datei($0), t.titel) } } }
        }
    }

    private func hole(_ t: Mailteil, _ dann: @escaping (URL) -> Void) {
        laedt = t.pfad
        Task {
            do { dann(try await zentrale.anhang(m, t)) } catch { fehler = error.localizedDescription }
            laedt = nil
        }
    }

    @ViewBuilder private var befehle: some View {
        if m.imPapierkorb {
            Button("Wiederherstellen", systemImage: "arrow.uturn.backward") { zentrale.wiederherstellen(m) }.disabled(zentrale.kommtZurueck.contains(m.kennung))
            Divider()
        }
        if !zentrale.absender.isEmpty {
            Button(m.vonMir ? "Noch einmal anschreiben" : "Antworten", systemImage: "arrowshape.turn.up.left") { zentrale.antworten(m, allen: false) }.disabled(m.text == nil)
            if m.an.count + m.kopie.count > 1 { Button("Allen antworten", systemImage: "arrowshape.turn.up.left.2") { zentrale.antworten(m, allen: true) }.disabled(m.text == nil) }
            Divider()
        }
        if m.aufbau.hatHTML { Button("Original ansehen", systemImage: "doc.richtext") { original = true } }
        if m.kennung.hasPrefix("<"), let u = m.appleMail { Button("In Apple Mail öffnen", systemImage: "envelope") { oeffnen(u) } }
        if let zuThema {
            Menu {
                ForEach(themenHier) { t in
                    let drin = t.kennungen.contains(m.kennung)
                    Button(t.name, systemImage: drin ? "checkmark" : "circle") { zuThema(t) }.accessibilityLabel(drin ? "Aus \(t.name) entfernen" : "Zu \(t.name) hinzufügen")
                }
                if !themenHier.isEmpty { Divider() }
                Button("Neuer Thread …", systemImage: "plus") { zuThema(nil) }
            } label: { Label("Thread", systemImage: "tray.full") }
        }
        Divider()
        Button("Drucken …", systemImage: "printer") { zentrale.drucken([m]) }
        Button("Auswählen und sichern …", systemImage: "checkmark.circle") { auswaehlen(false) }
        Button("Alle Mails zu diesem Betreff auswählen", systemImage: "doc.on.doc") { auswaehlen(true) }
        Divider()
        Button("Text kopieren", systemImage: "document.on.clipboard") { kopieren("\(m.titel)\n\(m.von.voll), \(m.datum.formatted(date: .long, time: .shortened))\n\n\(m.text ?? "")") }
    }

    private func kopieren(_ s: String) {
        #if os(macOS)
        NSPasteboard.general.clearContents(); NSPasteboard.general.setString(s, forType: .string)
        #else
        UIPasteboard.general.string = s
        #endif
    }
}

extension Color { static let papierkorb = Color.orange.mix(with: .primary, by: 0.3) }

extension Mailzeile {
    /// Apple Mail öffnet eine Mail über ihre Kennung.
    var appleMail: URL? {
        kennung.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(.init(charactersIn: "-._~@"))).flatMap { URL(string: "message://" + $0) }
    }
}
