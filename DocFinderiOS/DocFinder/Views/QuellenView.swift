import AuthenticationServices
import SwiftUI

struct QuellenView: View {
    @Environment(Zentrale.self) private var zentrale
    @Binding var auswahl: String?
    @State private var ordnerwahl = false
    @State private var neu: NeuerOrdner?
    @State private var onedrive = false

    struct NeuerOrdner: Identifiable { var url: URL; var id: String { url.path } }

    var body: some View {
        List(selection: $auswahl) {
            ForEach(zentrale.quellen) { q in Quellenzeile(quelle: q).tag(q.id) }
            if zentrale.ausgeblendete > 0 {
                Button("Entfernte Quellen anderer Geräte wieder zeigen") { zentrale.ausgeblendeteZeigen() }.font(.footnote)
            }
        }
        .overlay {
            if zentrale.quellen.isEmpty {
                ContentUnavailableView {
                    Label("Keine Quellen", systemImage: "externaldrive.badge.plus")
                } description: {
                    Text("Ordner aus iCloud Drive, OneDrive, vom NAS oder von einer Festplatte — oder ein OneDrive-Konto direkt.")
                } actions: {
                    Button("Ordner hinzufügen") { ordnerwahl = true }.buttonStyle(.borderedProminent)
                    Button("OneDrive-Konto hinzufügen") { onedrive = true }
                }
            }
        }
        .navigationTitle("Quellen")
        .toolbar {
            ToolbarItem { Button("Alle aktualisieren", systemImage: "arrow.clockwise") { zentrale.alleIndizieren() }.disabled(zentrale.quellen.isEmpty) }
            ToolbarItem {
                Menu("Hinzufügen", systemImage: "plus") {
                    Button("Ordner …", systemImage: "folder") { ordnerwahl = true }
                    Button("OneDrive-Konto …", systemImage: "cloud") { onedrive = true }
                }
            }
        }
        .fileImporter(isPresented: $ordnerwahl, allowedContentTypes: [.folder]) {
            switch $0 {
            case .success(let u): neu = NeuerOrdner(url: u)
            case .failure(let f): zentrale.hinweis = f.localizedDescription
            }
        }
        .sheet(item: $neu) { n in NeueQuelle(vorschlag: n.url.lastPathComponent == "com~apple~CloudDocs" ? "iCloud Drive" : n.url.lastPathComponent, ort: Lesezeichen.ortsname(n.url)) {
            zentrale.ordnerHinzufuegen(n.url, name: $0, abgleich: $1)
        } }
        .sheet(isPresented: $onedrive) { OneDriveView() }
    }
}

private struct Quellenzeile: View {
    @Environment(Zentrale.self) private var zentrale
    var quelle: Quelle

    var body: some View {
        let s = zentrale.statistik[quelle.id]
        HStack(spacing: 12) {
            Image(systemName: quelle.art.symbol).font(.title3).foregroundStyle(quelle.aktiv ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary)).frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(quelle.name).font(.headline)
                Text(status(s)).font(.caption).foregroundStyle(.secondary).monospacedDigit()
            }
            Spacer()
            if zentrale.laufend == quelle.id { ProgressView().controlSize(.small) }
            else if zentrale.beschaedigt.contains(quelle.id) || zentrale.fortschritt[quelle.id]?.phase == .fehler {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange).accessibilityLabel("Problem")
            }
        }
        .padding(.vertical, 4)
    }

    private func status(_ s: Indexstatistik?) -> LocalizedStringKey {
        if !quelle.aktiv { return "Ausgeschaltet" }
        if zentrale.warteschlange.contains(quelle.id) { return "Wartet" }
        if quelle.rolle == .uebernommen { return "\(s?.gefunden ?? 0) Dateien · von anderem Gerät" }
        if let s, s.ausstehend > 0 { return "\(s.gefunden) Dateien · \(s.ausstehend) ausstehend" }
        return "\(s?.gefunden ?? 0) Dateien"
    }
}

/// Name und — ausdrücklich — die Freigabe für iCloud.
struct NeueQuelle: View {
    @Environment(\.dismiss) private var schliessen
    var vorschlag: String
    var ort: String
    var fertig: (String, Bool) -> Void
    @State private var name = ""
    @State private var abgleich = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $name)
                    LabeledContent("Ort", value: ort)
                }
                Abgleichwahl(an: $abgleich)
            }
            .formStyle(.grouped)
            .navigationTitle("Neue Quelle")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { schliessen() } }
                ToolbarItem(placement: .confirmationAction) { Button("Hinzufügen") { fertig(name.isEmpty ? vorschlag : name, abgleich); schliessen() } }
            }
        }
        .frame(minWidth: 420, minHeight: 330)
        .onAppear { name = vorschlag }
    }
}

struct Abgleichwahl: View {
    @Binding var an: Bool

    var body: some View {
        Section {
            Toggle("Index auf meine anderen Geräte übertragen", isOn: $an)
        } footer: {
            Text("Der Index enthält den Text deiner Dokumente. Eingeschaltet liegt eine Kopie in deiner privaten iCloud, und iPhone und iPad können darin suchen, ohne selbst zu lesen. Für dienstliche oder schulische Daten ausgeschaltet lassen: Dann bleibt alles auf diesem Gerät.")
        }
    }
}

struct OneDriveView: View {
    @Environment(Zentrale.self) private var zentrale
    @Environment(\.dismiss) private var schliessen
    @AppStorage(MicrosoftEinstellung.schluessel) private var app = ""
    @State private var konto: Konto?
    @State private var name = "OneDrive"
    @State private var unterordner = ""
    @State private var abgleich = false

    var body: some View {
        NavigationStack {
            Form {
                if !MicrosoftEinstellung.eingerichtet {
                    Section {
                        TextField("Anwendungs-ID", text: $app, prompt: Text(verbatim: "00000000-0000-0000-0000-000000000000")).autocorrectionDisabled()
                    } header: { Text("Einmalige Einrichtung") } footer: {
                        Text("Microsoft verlangt, dass jede App angemeldet ist. Lege unter entra.microsoft.com → App-Registrierungen eine an (kostenlos, Umleitungs-URI docfinder://anmeldung) und trage hier ihre Anwendungs-ID ein. Die Schritte stehen in der README. Oder binde stattdessen den Ordner der OneDrive-App ein — das geht ohne Einrichtung.")
                    }
                }
                Section("Konto") {
                    ForEach(zentrale.konten) { k in
                        Button { konto = k } label: {
                            HStack { Label(k.name, systemImage: "person.crop.circle"); Spacer(); if konto == k { Image(systemName: "checkmark").foregroundStyle(.tint) } }
                                .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                    }
                    Anmeldeknopf(titel: "Bei Microsoft anmelden …") { konto = $0 }
                }
                Section {
                    TextField("Name", text: $name)
                    TextField("Nur dieser Ordner (leer = alles)", text: $unterordner, prompt: Text("Schule/Klasse 7")).autocorrectionDisabled()
                }
                Abgleichwahl(an: $abgleich)
            }
            .formStyle(.grouped)
            .navigationTitle("OneDrive-Konto")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { schliessen() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Hinzufügen") {
                        if let konto { zentrale.onedriveHinzufuegen(konto, name: name, unterordner: unterordner, abgleich: abgleich) }
                        schliessen()
                    }
                    .disabled(konto == nil || name.isEmpty)
                }
            }
        }
        .frame(minWidth: 460, minHeight: 520)
    }
}

/// Anmeldung auf Microsofts eigener Seite; die App bekommt nur ein Token.
struct Anmeldeknopf: View {
    @Environment(Zentrale.self) private var zentrale
    @Environment(\.webAuthenticationSession) private var websitzung
    @AppStorage(MicrosoftEinstellung.schluessel) private var app = ""
    var titel: LocalizedStringKey
    var fertig: (Konto) -> Void
    @State private var laeuft = false
    @State private var fehler: String?

    var body: some View {
        Button { Task { await anmelden() } } label: {
            if laeuft { ProgressView().controlSize(.small) } else { Label(titel, systemImage: "person.badge.plus") }
        }
        .disabled(laeuft || UUID(uuidString: app.trimmingCharacters(in: .whitespacesAndNewlines)) == nil)
        if let fehler { Text(fehler).font(.footnote).foregroundStyle(.red) }
    }

    private func anmelden() async {
        laeuft = true
        fehler = nil
        defer { laeuft = false }
        let wort = MicrosoftOAuth.zufall(), zustand = MicrosoftOAuth.zufall()
        do {
            let rueckruf = try await websitzung.authenticate(
                using: MicrosoftOAuth.anmeldeseite(app: MicrosoftEinstellung.app, pruefwort: wort, zustand: zustand),
                callbackURLScheme: "docfinder", preferredBrowserSession: nil)
            fertig(try await zentrale.anmeldungAbschliessen(rueckruf, pruefwort: wort, zustand: zustand))
        } catch let e as ASWebAuthenticationSessionError where e.code == .canceledLogin {
        } catch { fehler = error.localizedDescription }
    }
}
