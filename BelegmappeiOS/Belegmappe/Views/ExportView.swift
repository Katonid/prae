import QuickLook
import SwiftUI

/// Welche Rechnungen in die Tabelle kommen.
enum Exportbestand: String, CaseIterable, Identifiable {
    case alle, offen, archiv
    var id: String { rawValue }

    var titel: String {
        switch self {
        case .alle: return "Alle"
        case .offen: return "Offen"
        case .archiv: return "Archiv"
        }
    }

    /// Für Kopfzeile der Tabelle.
    var lang: String {
        switch self {
        case .alle: return "Alle Rechnungen"
        case .offen: return "Offene Rechnungen"
        case .archiv: return "Archiv"
        }
    }
}

/// Exportiert Rechnungen als Excel-Arbeitsmappe — alle oder eine Auswahl
/// (offen/Archiv, Person, Jahr). Erzeugt wird sie in `Tabellenexport`.
struct ExportView: View {
    @Environment(Belegwerk.self) private var werk
    @Environment(\.dismiss) private var dismiss

    @State private var bestand: Exportbestand = .alle
    @State private var personID: UUID?
    @State private var jahr: Int?
    @State private var imOrdner = true
    @State private var datei: URL?
    @State private var abgelegt = false
    @State private var vorschau: URL?
    @State private var arbeitet = false
    @State private var fehler: String?

    init(personID: UUID?) {
        _personID = State(initialValue: personID)
    }

    // MARK: Auswahl

    private func jahrVon(_ r: Rechnung) -> Int { (r.rechnungsdatum ?? Kalendertag(r.erfasstAm)).jahr }

    private func passt(_ r: Rechnung) -> Bool {
        if let personID, r.personID != personID { return false }
        if let jahr, jahrVon(r) != jahr { return false }
        switch bestand {
        case .alle: return true
        case .offen: return !r.imArchiv(werk.person(r.personID))
        case .archiv: return r.imArchiv(werk.person(r.personID))
        }
    }

    private var liste: [Rechnung] {
        werk.rechnungen.filter(passt).sorted { a, b in
            let x = a.rechnungsdatum ?? Kalendertag(a.erfasstAm)
            let y = b.rechnungsdatum ?? Kalendertag(b.erfasstAm)
            return x < y
        }
    }

    private var jahre: [Int] {
        let alle = werk.rechnungen.filter { personID == nil || $0.personID == personID }.map(jahrVon)
        return Array(Set(alle)).sorted(by: >)
    }

    private var personName: String? { werk.person(personID)?.name }

    private var beschreibung: String {
        [bestand.lang, personName ?? "Alle Personen", jahr.map(String.init) ?? "alle Jahre"].joined(separator: " · ")
    }

    // MARK: Oberfläche

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    kopf
                    abschnitt("Welche Rechnungen?", symbol: "tray.full.fill") {
                        Picker("Bestand", selection: $bestand.animation(.spring(duration: 0.35))) {
                            ForEach(Exportbestand.allCases) { Text($0.titel).tag($0) }
                        }
                        .pickerStyle(.segmented)
                    }
                    if werk.personen.count > 1 {
                        abschnitt("Für wen?", symbol: "person.2.fill") { personenwahl }
                    }
                    abschnitt("Zeitraum", symbol: "calendar") {
                        HStack {
                            Text("Rechnungsjahr").foregroundStyle(.secondary)
                            Spacer()
                            Picker("Rechnungsjahr", selection: $jahr.animation(.spring(duration: 0.35))) {
                                Text("Alle Jahre").tag(Int?.none)
                                ForEach(jahre, id: \.self) { j in Text(String(j)).tag(Int?(j)) }
                            }
                            .pickerStyle(.menu)
                            .tint(Stil.petrol)
                        }
                    }
                    vorschauKarte
                    if let ablage = werk.ablage {
                        Toggle(isOn: $imOrdner) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(ablage.inWolke ? "Auch in iCloud Drive ablegen" : "Auch im Ordner der App ablegen")
                                    .font(.subheadline.weight(.semibold))
                                Text("Arztrechnungen → Tabellen").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .tint(Stil.petrol)
                        .padding(16)
                        .karte()
                    }
                    Spacer(minLength: 130)
                }
                .padding(.horizontal)
            }
            .background(alignment: .top) {
                Aurora(dunkel: false, tempo: 0.12)
                    .frame(height: 340)
                    .mask(LinearGradient(colors: [.black, .black.opacity(0)], startPoint: .top, endPoint: .bottom))
                    .ignoresSafeArea()
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Exportieren")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fertig") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) { knopfleiste }
        }
        .quickLookPreview($vorschau)
        .onChange(of: bestand) { _, _ in datei = nil }
        .onChange(of: personID) { _, _ in
            datei = nil
            if let jahr, !jahre.contains(jahr) { self.jahr = nil }
        }
        .onChange(of: jahr) { _, _ in datei = nil }
        .sensoryFeedback(.success, trigger: datei) { _, neu in neu != nil }
        .alert("Export fehlgeschlagen", isPresented: Binding(get: { fehler != nil }, set: { if !$0 { fehler = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(fehler ?? "")
        }
    }

    private var kopf: some View {
        VStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .fill(Stil.marke)
                    .frame(width: 84, height: 84)
                    .shadow(color: Stil.petrol.opacity(0.35), radius: 16, y: 8)
                Image(systemName: "tablecells.fill")
                    .font(.system(size: 36, weight: .semibold))
                    .foregroundStyle(.white)
                    .symbolEffect(.bounce, value: datei)
            }
            Text("Als Tabelle exportieren")
                .font(.title2.weight(.bold))
            Text("Excel-Datei mit zwei Blättern: alle Rechnungen und eine Übersicht nach Jahr und Person. Öffnet in Numbers, Excel und Google Tabellen.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 12)
        }
        .padding(.top, 8)
    }

    private func abschnitt<Inhalt: View>(_ titel: String, symbol: String,
                                         @ViewBuilder inhalt: () -> Inhalt) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(titel, systemImage: symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Stil.petrol)
            inhalt()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .karte()
    }

    private var personenwahl: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                chip(id: nil, titel: "Alle", person: nil)
                ForEach(werk.personen) { p in chip(id: p.id, titel: p.vorname, person: p) }
            }
            .padding(.vertical, 2)
        }
        .scrollClipDisabled()
    }

    private func chip(id: UUID?, titel: String, person: Person?) -> some View {
        let gewaehlt = personID == id
        return Button {
            withAnimation(.spring(duration: 0.35)) { personID = id }
        } label: {
            HStack(spacing: 8) {
                Avatar(person: person, groesse: 26)
                Text(titel).font(.subheadline.weight(.semibold))
            }
            .padding(.leading, 5)
            .padding(.trailing, 14)
            .padding(.vertical, 5)
            .background(Capsule().fill(gewaehlt ? Stil.petrol.opacity(0.14) : Color(.tertiarySystemFill)))
            .overlay(Capsule().strokeBorder(gewaehlt ? Stil.petrol : .clear, lineWidth: 1.5))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(gewaehlt ? .isSelected : [])
    }

    // MARK: Vorschau

    private var vorschauKarte: some View {
        let rechnungen = liste
        let summe = rechnungen.reduce(0) { $0 + ($1.betragCent ?? 0) }
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Label("Vorschau", systemImage: "eye.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Stil.petrol)
                Spacer()
                Text(rechnungen.count == 1 ? "1 Rechnung" : "\(rechnungen.count) Rechnungen")
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }
            if rechnungen.isEmpty {
                Text("In dieser Auswahl gibt es keine Rechnungen.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 20)
            } else {
                miniTabelle(rechnungen, summe: summe)
            }
        }
        .padding(16)
        .karte()
    }

    private func miniTabelle(_ rechnungen: [Rechnung], summe: Int) -> some View {
        let gezeigt = Array(rechnungen.prefix(4))
        return VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text("Arzt")
                Spacer()
                Text("Betrag").frame(width: 82, alignment: .trailing)
                Text("Stand").frame(width: 96)
            }
            .font(.caption2.weight(.bold))
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Stil.petrol)

            ForEach(Array(gezeigt.enumerated()), id: \.element.id) { i, r in
                let zustand = stand(r)
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(r.titel).lineLimit(1)
                        Text(r.rechnungsdatum?.text ?? "–").font(.caption2).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 4)
                    Text(r.betragCent.map { Geld.text($0) } ?? "–")
                        .fontWeight(.semibold)
                        .monospacedDigit()
                        .frame(width: 82, alignment: .trailing)
                    Text(zustand.text)
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(zustand.farbe)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(zustand.farbe.opacity(0.14)))
                        .frame(width: 96)
                }
                .font(.caption)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(i % 2 == 1 ? Stil.petrol.opacity(0.06) : Color.clear)
                .transition(.opacity)
            }

            if rechnungen.count > gezeigt.count {
                Text("und \(rechnungen.count - gezeigt.count) weitere")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 6)
            }

            HStack {
                Text("Summe").fontWeight(.bold)
                Spacer()
                Text(Geld.text(summe))
                    .fontWeight(.bold)
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }
            .font(.caption)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(Stil.petrol.opacity(0.13))
        }
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Stil.petrol.opacity(0.25)))
        .animation(.spring(duration: 0.4), value: rechnungen.map(\.id))
    }

    private func stand(_ r: Rechnung) -> (text: String, farbe: Color) {
        let (text, stil) = Tabellenexport.stand(r, werk.person(r.personID),
                                                vorlauf: werk.einstellungen.vorlaufTage, heute: .heute)
        switch stil {
        case .standRot: return (text, Stil.rot)
        case .standBernstein: return (text, Stil.bernstein)
        case .standMinze: return (text, Stil.minze)
        default: return (text, Stil.violett)
        }
    }

    // MARK: Knöpfe

    private var knopfleiste: some View {
        VStack(spacing: 10) {
            if let datei {
                if abgelegt {
                    Label("Auch in „Arztrechnungen → Tabellen\u{201C} abgelegt", systemImage: "checkmark.circle.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Stil.minze)
                }
                HStack(spacing: 10) {
                    Button {
                        vorschau = datei
                    } label: {
                        Label("Ansehen", systemImage: "eye").frame(maxWidth: .infinity)
                    }
                    ShareLink(item: datei) {
                        Label("Teilen oder sichern", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity)
                    }
                }
                .buttonStyle(.glass)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            Button {
                erstellen()
            } label: {
                HStack(spacing: 10) {
                    if arbeitet {
                        ProgressView().tint(.white)
                    } else {
                        Image(systemName: "tablecells")
                    }
                    Text(datei == nil ? "Tabelle erstellen" : "Neu erstellen")
                }
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            }
            .buttonStyle(.glassProminent)
            .tint(Stil.petrol)
            .disabled(liste.isEmpty || arbeitet)
        }
        .padding(.horizontal)
        .padding(.bottom, 8)
        .animation(.spring(duration: 0.45), value: datei)
    }

    private func erstellen() {
        arbeitet = true
        let rechnungen = liste
        let personen = werk.personen
        let text = beschreibung
        let vorlauf = werk.einstellungen.vorlaufTage
        let name = Tabellenexport.dateiname(teile: [bestand.titel, personName ?? "Alle Personen",
                                                    jahr.map(String.init) ?? ""])
        let ablage = imOrdner ? werk.ablage : nil
        Task {
            let ergebnis = await Task.detached(priority: .userInitiated) { () -> Result<(URL, Bool), Error> in
                let mappe = Tabellenexport.arbeitsmappe(rechnungen: rechnungen, personen: personen,
                                                        auswahl: text, vorlauf: vorlauf)
                do {
                    let ordner = FileManager.default.temporaryDirectory
                        .appendingPathComponent("Tabellen", isDirectory: true)
                    try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
                    let url = ordner.appendingPathComponent(name)
                    try mappe.daten.write(to: url, options: .atomic)
                    var imOrdner = false
                    if let ablage { imOrdner = (try? ablage.tabelleAblegen(mappe.daten, name: name)) != nil }
                    return .success((url, imOrdner))
                } catch {
                    return .failure(error)
                }
            }.value
            arbeitet = false
            switch ergebnis {
            case .success(let (url, imOrdner)):
                abgelegt = imOrdner
                datei = url
                // Gleich zeigen — die Vorschau hat selbst einen Teilen-Knopf.
                try? await Task.sleep(for: .milliseconds(350))
                vorschau = url
            case .failure(let e):
                fehler = e.localizedDescription
            }
        }
    }
}
