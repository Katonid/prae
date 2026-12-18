import PDFKit
import Photos
import SwiftUI

/// Einreichen: den Scan an eine andere App geben, statt ihn dort ein
/// zweites Mal zu scannen (Ansage des Nutzers, 12/2026 — er reicht über die
/// Beihilfe NRW App und die App seiner Krankenkasse ein).
///
/// Eine App kann einer anderen nichts direkt hineinlegen. Drei Wege gibt es:
/// 1. **Teilen-Blatt** — nimmt die Ziel-App PDFs an, steht sie dort.
/// 2. **Aus der Ziel-App holen** — die Beihilfe NRW App hat „PDF-Belege
///    hochladen" und öffnet dafür die Dateien-App; das PDF liegt schon gut
///    benannt im Ordner „Arztrechnungen".
/// 3. **Als Fotos** — für Apps, die nur Bilder aus der Mediathek nehmen.
struct WeitergebenView: View {
    @Environment(Belegwerk.self) private var werk
    @Environment(\.dismiss) private var schliessen
    @Environment(\.openURL) private var oeffnen
    let id: UUID
    let scan: URL
    let teilen: URL?

    @State private var fotosMeldung: String?
    @State private var sichert = false
    @State private var druckt = false

    var body: some View {
        NavigationStack {
            if let r = werk.rechnung(id) {
                inhalt(r, werk.person(r.personID))
            }
        }
    }

    private func inhalt(_ r: Rechnung, _ p: Person?) -> some View {
        Form {
            Section {
                ShareLink(item: teilen ?? scan) {
                    Label("PDF teilen", systemImage: "square.and.arrow.up")
                        .font(.body.weight(.semibold))
                }
            } header: {
                Text("Als PDF an eine App")
            } footer: {
                Text("Im Teilen-Blatt stehen alle Apps, die ein PDF annehmen – dazu Mail, Nachrichten und „In Dateien sichern\u{201C}. Fehlt die Beihilfe- oder Kassen-App dort, das PDF aus der App heraus holen (nächster Abschnitt).")
            }

            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Beihilfe NRW App").font(.subheadline.weight(.semibold))
                    Text("„Belege einreichen\u{201C} → „PDF-Belege hochladen\u{201C} → im Dateiwähler:")
                        .font(.footnote).foregroundStyle(.secondary)
                    ordnerpfad(r, p)
                }
                .padding(.vertical, 4)
                VStack(alignment: .leading, spacing: 8) {
                    Text("App der Krankenkasse").font(.subheadline.weight(.semibold))
                    Text("Beim Hochladen „Datei\u{201C} oder „Dokument\u{201C} wählen und denselben Ordner öffnen. Bietet sie nur Kamera und Fotos an: unten die Seiten als Fotos sichern.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
                if let link = werk.ablage?.dateienLink {
                    Button {
                        oeffnen(link)
                    } label: {
                        Label("Ordner in „Dateien\u{201C} ansehen", systemImage: "folder")
                    }
                }
            } header: {
                Text("Aus der anderen App heraus holen")
            }

            Section {
                Button {
                    Task { await alsFotosSichern(r) }
                } label: {
                    HStack {
                        Label(r.seiten > 1 ? "\(r.seiten) Seiten als Fotos sichern" : "Als Foto sichern",
                              systemImage: "photo.on.rectangle.angled")
                        if sichert { Spacer(); ProgressView() }
                    }
                }
                .disabled(sichert)
                if let fotosMeldung {
                    Text(fotosMeldung).font(.footnote).foregroundStyle(.secondary)
                }
            } header: {
                Text("Als Fotos")
            } footer: {
                Text("Landen im Album „Zuletzt\u{201C}. Nach dem Einreichen dort wieder löschen – das Original bleibt hier.")
            }

            Section {
                PapierWahl(anzahl: r.papierExemplare) { werk.papierSetzen($0, fuer: r.id) }
                let fehlt = werk.fehlend(r)
                let n = max(1, fehlt)
                Button {
                    Task { await drucken(r, exemplare: n) }
                } label: {
                    HStack {
                        Label(fehlt == 0 ? "Eine weitere Ausfertigung drucken"
                                        : (fehlt == 1 ? "Fehlende Ausfertigung drucken" : "\(fehlt) fehlende Ausfertigungen drucken"),
                              systemImage: "printer")
                        if druckt { Spacer(); ProgressView() }
                    }
                }
                .disabled(druckt)
            } header: {
                Text("Auf Papier")
            } footer: {
                Text(benoetigtFuss(r))
            }

            Section {
                if r.kasseDirekt(p) {
                    Label("\(r.versicherung.kasse): direkt abgerechnet", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(Stil.petrol)
                }
                if r.hatKasse(p) {
                    schritt(r, \.kasseEingereichtAm, "Bei der \(r.versicherung.kasse) eingereicht", Stil.petrol, p?.kasse)
                }
                if r.hatBeihilfe(p) {
                    schritt(r, \.beihilfeEingereichtAm, "Bei der Beihilfe eingereicht", Stil.violett, p?.beihilfestelle)
                }
            } header: {
                Text("Erledigt?")
            }
        }
        .navigationTitle("Einreichen")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) { Button("Fertig") { schliessen() } }
        }
    }

    private func ordnerpfad(_ r: Rechnung, _ p: Person?) -> some View {
        let pfad = r.ordnerpfad ?? Ablage.belegpfad(r, person: p)
        let teile = (pfad as NSString).pathComponents
        let ort = werk.ablage?.inWolke == true ? "iCloud Drive" : "Auf meinem iPhone"
        return VStack(alignment: .leading, spacing: 4) {
            Label((([ort, "Arztrechnungen"] + teile.dropLast()).joined(separator: " › ")), systemImage: "folder.fill")
                .font(.footnote.weight(.medium))
                .foregroundStyle(Stil.petrol)
            Label(teile.last ?? "", systemImage: "doc.fill")
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
    }

    private func schritt(_ r: Rechnung, _ pfad: WritableKeyPath<Rechnung, Date?>, _ titel: String,
                         _ farbe: Color, _ wo: String?) -> some View {
        HaltenSchalter(titel: titel, untertitel: wo?.isEmpty == false ? wo : nil, symbol: "paperplane",
                       farbe: farbe, gesetztAm: r[keyPath: pfad]) {
            werk.schritt(pfad, an: r.id, gesetzt: true)
        } zuruecknehmen: {
            werk.schritt(pfad, an: r.id, gesetzt: false)
        } datumAendern: { datum in
            werk.schrittDatum(pfad, an: r.id, datum: datum)
        }
        .padding(.vertical, 4)
    }

    private func benoetigtFuss(_ r: Rechnung) -> String {
        let n = werk.benoetigt(r)
        let quelle = werk.person(r.personID)?.ausfertigungen != nil
            ? "Die Zahl ist bei der Person eingestellt."
            : "Die Zahl stellst du beim Sammeldruck über das Druckersymbol ein, oder je Person in den Einstellungen."
        return "Benötigt: \(n) \(n == 1 ? "Ausfertigung" : "Ausfertigungen") – vorhanden \(r.vorhanden) (\(r.vorhandenText)). " + quelle
    }

    private func drucken(_ r: Rechnung, exemplare: Int) async {
        guard let daten = try? Data(contentsOf: scan) else { return }
        druckt = true
        await werk.drucken([(r, daten, exemplare)], name: r.titel)
        druckt = false
    }

    private func alsFotosSichern(_ r: Rechnung) async {
        sichert = true
        defer { sichert = false }
        let stand = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard stand == .authorized || stand == .limited else {
            fotosMeldung = "Kein Zugriff auf Fotos. Erlauben unter Einstellungen → Apps → Arztrechnungen → Fotos."
            return
        }
        let url = scan
        let bilder = await Task.detached(priority: .userInitiated) { () -> [UIImage] in
            guard let d = PDFDocument(url: url) else { return [] }
            return (0..<d.pageCount).compactMap { i in
                d.page(at: i).flatMap { PDFWerk.bild(von: $0, breite: 2000) }
            }
        }.value
        do {
            try await PHPhotoLibrary.shared().performChanges {
                for b in bilder { PHAssetChangeRequest.creationRequestForAsset(from: b) }
            }
            fotosMeldung = bilder.count == 1 ? "1 Foto gesichert." : "\(bilder.count) Fotos gesichert."
        } catch {
            fotosMeldung = "Sichern fehlgeschlagen: \(error.localizedDescription)"
        }
    }
}
