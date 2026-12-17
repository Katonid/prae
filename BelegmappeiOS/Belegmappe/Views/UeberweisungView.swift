import SwiftUI

/// Überweisen, so weit es eine App kann: GiroCode für die Banking-App,
/// jedes Feld zum Kopieren, danach „bezahlt" bestätigen.
struct UeberweisungView: View {
    @Environment(Belegwerk.self) private var werk
    @Environment(\.dismiss) private var schliessen
    let id: UUID

    @State private var qr: UIImage?
    @State private var bearbeiten = false

    var body: some View {
        NavigationStack {
            if let r = werk.rechnung(id) {
                ScrollView {
                    VStack(spacing: 20) {
                        betrag(r)
                        code(r)
                        felder(r)
                        bezahlt(r)
                    }
                    .padding()
                }
                .background(Color(.systemGroupedBackground))
                .navigationTitle("Überweisen")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) { Button("Fertig") { schliessen() } }
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Bearbeiten") { bearbeiten = true }
                    }
                }
                .sheet(isPresented: $bearbeiten) { BearbeitenView(rechnung: r) }
                .task(id: r.geaendert) { qr = giroCode(r).flatMap { GiroCode.bild($0) } }
            }
        }
    }

    private func giroCode(_ r: Rechnung) -> String? {
        GiroCode.inhalt(name: r.empfaenger.isEmpty ? r.titel : r.empfaenger,
                        iban: r.iban, bic: r.bic, cent: r.betragCent, zweck: r.verwendungszweck)
    }

    private func betrag(_ r: Rechnung) -> some View {
        VStack(spacing: 6) {
            Text(r.betragCent.map { Geld.text($0) } ?? "Betrag fehlt")
                .font(.system(size: 44, weight: .heavy, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(Stil.marke)
            Text("an \(r.empfaenger.isEmpty ? r.titel : r.empfaenger)")
                .font(.subheadline).foregroundStyle(.secondary)
            if r.mahngebuehrenCent > 0 {
                Text("ohne Mahngebühren (\(Geld.text(r.mahngebuehrenCent)))")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if let f = r.zahlenBis {
                Plakette(text: "zu zahlen bis \(f.lang)", symbol: "calendar",
                         farbe: Stil.farbe(r.dringlichkeit(vorlauf: werk.einstellungen.vorlaufTage)))
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 6)
    }

    @ViewBuilder
    private func code(_ r: Rechnung) -> some View {
        VStack(spacing: 14) {
            if let qr {
                Image(uiImage: qr)
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: 250)
                    .padding(18)
                    .background(.white, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .shadow(color: .black.opacity(0.12), radius: 16, y: 6)
                Text("GiroCode – mit der Foto-Überweisung der Banking-App scannen, etwa auf einem zweiten Gerät. Manche Banking-Apps lesen ihn auch aus einem gesicherten Bild.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                ShareLink(item: Image(uiImage: qr), preview: SharePreview("GiroCode", image: Image(uiImage: qr))) {
                    Label("GiroCode teilen oder sichern", systemImage: "square.and.arrow.up")
                        .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.glass)
            } else {
                ContentUnavailableView {
                    Label("Kein GiroCode möglich", systemImage: "qrcode")
                } description: {
                    Text(Rechnungsleser.ibanGueltig(r.iban)
                         ? "Es fehlt der Name des Empfängers."
                         : "Die IBAN fehlt oder ist nicht gültig. Tippe auf „Bearbeiten\u{201C}, um sie zu ergänzen.")
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func felder(_ r: Rechnung) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            KopierZeile(titel: "Empfänger", wert: r.empfaenger.isEmpty ? r.titel : r.empfaenger, schrift: .body)
            Divider()
            KopierZeile(titel: "IBAN", wert: r.iban)
            if !r.bic.isEmpty {
                Divider()
                KopierZeile(titel: "BIC", wert: r.bic)
            }
            Divider()
            KopierZeile(titel: "Betrag", wert: r.betragCent.map { Geld.text($0, zeichen: false) } ?? "")
            Divider()
            KopierZeile(titel: "Verwendungszweck", wert: r.verwendungszweck, schrift: .body)
        }
        .padding(18)
        .karte()
    }

    private func bezahlt(_ r: Rechnung) -> some View {
        HaltenSchalter(titel: "Bezahlt", untertitel: "Nach der Überweisung gedrückt halten",
                       symbol: "eurosign.circle", farbe: Stil.minze, gesetztAm: r.bezahltAm) {
            werk.schritt(\.bezahltAm, an: r.id, gesetzt: true)
            Task {
                try? await Task.sleep(for: .milliseconds(700))
                schliessen()
            }
        } zuruecknehmen: {
            werk.schritt(\.bezahltAm, an: r.id, gesetzt: false)
        } datumAendern: { datum in
            werk.schrittDatum(\.bezahltAm, an: r.id, datum: datum)
        }
        .padding(18)
        .karte()
    }
}
