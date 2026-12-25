import AuthenticationServices
import SwiftUI

struct QuellenView: View {
    @Environment(Zentrale.self) private var zentrale
    @Binding var auswahl: String?
    @State private var ordnerwahl = false
    @State private var netzwahl = false
    @State private var blatt: Blatt?
    /// Was nach dem Schließen eines Blatts folgt — nie zwei Fenster zugleich.
    @State private var danachNetzwahl = false

    /// EIN Blatt für alles: Mehrere `.sheet` an derselben Ansicht stören sich.
    enum Blatt: Identifiable {
        case ordner(URL), onedrive, netzlaufwerk
        var id: String {
            switch self {
            case .ordner(let u): "ordner:" + u.path
            case .onedrive: "onedrive"
            case .netzlaufwerk: "netzlaufwerk"
            }
        }
    }

    var body: some View {
        List(selection: $auswahl) {
            ForEach(zentrale.quellen) { q in
                Quellenzeile(quelle: q).tag(q.id)
                    .contextMenu {
                        if q.rolle == .hauptgeraet, q.aktiv, zentrale.laufend != q.id {
                            Button("Jetzt zuerst einlesen", systemImage: "arrow.up.to.line") { zentrale.vorziehen(q.id) }
                        }
                    }
            }
            .onMove { zentrale.verschieben($0, nach: $1) }
            if zentrale.quellen.count(where: { $0.rolle == .hauptgeraet }) > 1 {
                Text("Eingelesen wird von oben nach unten, immer eine Quelle zur Zeit. Zum Ändern verschieben.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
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
                    // Untereinander: Nebeneinander schneidet der Mac die Knöpfe ab.
                    VStack(spacing: 10) {
                        Button("Ordner hinzufügen") { ordnerwahl = true }.buttonStyle(.borderedProminent)
                        Button("DiskStation oder NAS hinzufügen") { blatt = .netzlaufwerk }
                        Button("OneDrive-Konto hinzufügen") { blatt = .onedrive }
                    }
                }
            }
        }
        .navigationTitle("Quellen")
        .toolbar {
            ToolbarItem { Button("Alle aktualisieren", systemImage: "arrow.clockwise") { zentrale.alleIndizieren() }.disabled(zentrale.quellen.isEmpty) }
            ToolbarItem {
                Menu("Hinzufügen", systemImage: "plus") {
                    Button("Ordner …", systemImage: "folder") { ordnerwahl = true }
                    Button("DiskStation oder NAS …", systemImage: "network") { blatt = .netzlaufwerk }
                    Button("OneDrive-Konto …", systemImage: "cloud") { blatt = .onedrive }
                }
            }
        }
        .ordnerwahl($ordnerwahl, fertig: gewaehlt)
        .ordnerwahl($netzwahl, netz: true, fertig: gewaehlt)
        .sheet(item: $blatt) {
            if danachNetzwahl { danachNetzwahl = false; netzwahl = true }
        } content: { b in
            switch b {
            case .ordner(let u):
                NeueQuelle(vorschlag: u.lastPathComponent == "com~apple~CloudDocs" ? "iCloud Drive" : u.lastPathComponent, ort: Lesezeichen.ortsname(u)) {
                    // Gleich zeigen, was passiert: die neue Quelle samt Fortschritt.
                    auswahl = try zentrale.ordnerHinzufuegen(u, name: $0, abgleich: $1)
                }
            case .onedrive: OneDriveView { auswahl = $0 }
            case .netzlaufwerk: NetzlaufwerkView { danachNetzwahl = true; blatt = nil }
            }
        }
    }

    private func gewaehlt(_ ergebnis: Result<URL, Error>) {
        switch ergebnis {
        case .success(let u): blatt = .ordner(u)
        case .failure(let f): zentrale.hinweis = f.localizedDescription
        }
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
                if quelle.rolle == .uebernommen {
                    // Der Stand oben gilt dem Hauptgerät, diese Zeile der Kopie hier.
                    if let b = zentrale.empfang[quelle.id] {
                        Text("Index wird geladen: \(Anzeige.groesse(b))").font(.caption).foregroundStyle(.secondary)
                    } else if case .fehler(let f) = zentrale.abgleich[quelle.id] {
                        Text(f).font(.caption).foregroundStyle(.orange)
                    }
                }
            }
            Spacer()
            if zentrale.laufend == quelle.id || fernlauf { ProgressView().controlSize(.small) }
            else if zentrale.beschaedigt.contains(quelle.id) || zentrale.fortschritt[quelle.id]?.phase == .fehler {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange).accessibilityLabel("Problem")
            }
        }
        .padding(.vertical, 4)
    }

    private var fernlauf: Bool {
        guard quelle.rolle == .uebernommen, let l = zentrale.laufstand[quelle.id] else { return false }
        return l.laeuft && l.frisch()
    }

    private func status(_ s: Indexstatistik?) -> LocalizedStringKey {
        if !quelle.aktiv { return "Ausgeschaltet" }
        let gefunden = s?.gefunden ?? 0
        if zentrale.warteschlange.contains(quelle.id) {
            guard let s, gefunden > 0 else { return "Wartet" }
            return s.ausstehend > 0 ? "\(gefunden) Dateien · \(s.ausstehend) ausstehend · wartet" : "\(gefunden) Dateien · wartet auf Aktualisierung"
        }
        if quelle.rolle == .uebernommen, let l = zentrale.laufstand[quelle.id] { return gemeldet(l) }
        if quelle.rolle == .uebernommen, let s, s.ausstehend == 0 {
            // Was das Hauptgerät noch vor sich hat, muss auch hier stehen.
            if s.letzterAbgleich > 0 { return "\(gefunden) Dateien · vollständig" }
            return gefunden == 0 ? "Auf dem Hauptgerät noch nicht eingelesen" : "\(gefunden) Dateien · wird noch durchgesehen"
        }
        if let s, s.ausstehend > 0 { return "\(s.gefunden) Dateien · \(s.ausstehend) ausstehend" }
        return s?.gefunden == 1 ? "1 Datei" : "\(s?.gefunden ?? 0) Dateien"
    }
}

private extension Quellenzeile {
    /// Was das Hauptgerät gerade meldet; der Index hier kann älter sein.
    func gemeldet(_ l: Laufstand) -> LocalizedStringKey {
        switch l.phase {
        case .suchen: return l.frisch() ? "Wird durchgesehen: \(l.gefunden) Dateien" : "\(l.gefunden) Dateien · unterbrochen"
        case .lesen: return l.frisch() ? "\(l.gefunden) Dateien · noch \(l.ausstehend) · wird eingelesen" : "\(l.gefunden) Dateien · noch \(l.ausstehend) · unterbrochen"
        case .wartet: return l.gefunden == 0 ? "Wartet auf dem Hauptgerät" : l.ausstehend > 0 ? "\(l.gefunden) Dateien · \(l.ausstehend) ausstehend · wartet" : "\(l.gefunden) Dateien · wartet auf Aktualisierung"
        case .angehalten: return "\(l.gefunden) Dateien · \(l.ausstehend) ausstehend · angehalten"
        case .fehler: return "\(l.gefunden) Dateien · Problem auf dem Hauptgerät"
        case .ruht: return l.ausstehend > 0 ? "\(l.gefunden) Dateien · \(l.ausstehend) ausstehend" : "\(l.gefunden) Dateien · vollständig"
        }
    }
}

/// Name und — ausdrücklich — die Freigabe für iCloud.
struct NeueQuelle: View {
    @Environment(\.dismiss) private var schliessen
    var vorschlag: String
    var ort: String
    var fertig: (String, Bool) throws -> Void
    @State private var fehler: String?
    @State private var name = ""
    @State private var abgleich = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $name)
                    LabeledContent("Ort", value: ort)
                    if let fehler { Label(fehler, systemImage: "exclamationmark.triangle").foregroundStyle(.red) }
                }
                #if os(macOS)
                if ort == "iCloud Drive" {
                    Section {
                        Text("Nicht enthalten sind die Ordner „Schreibtisch“ und „Dokumente“ sowie die Ordner einzelner Apps, etwa Pages. Der Finder zeigt sie nur gemeinsam an, sie liegen woanders. Füge sie bei Bedarf danach als eigene Quellen hinzu.")
                            .font(.callout)
                    }
                }
                #endif
                Abgleichwahl(an: $abgleich)
            }
            .formStyle(.grouped)
            .navigationTitle("Neue Quelle")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { schliessen() } }
                ToolbarItem(placement: .confirmationAction) { Button("Hinzufügen") {
                    // Bei einem Fehler bleibt das Blatt stehen und sagt, warum.
                    do { try fertig(name.isEmpty ? vorschlag : name, abgleich); schliessen() } catch { fehler = error.localizedDescription }
                } }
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
    var hinzugefuegt: (String) -> Void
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
                        Text("Microsoft verlangt, dass jede App angemeldet ist. Lege unter entra.microsoft.com → App-Registrierungen eine an (Umleitungs-URI docfinder://anmeldung) und trage hier ihre Anwendungs-ID ein. Für ein privates OneDrive muss sie persönliche Microsoft-Konten zulassen. Die Schritte stehen in der README. Oder binde stattdessen den Ordner der OneDrive-App ein — das geht ohne Einrichtung.")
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
                    Anmeldeknopf(art: .privat, titel: "Privates Konto anmelden …") { konto = $0 }
                    Anmeldeknopf(art: .arbeit, titel: "Arbeits- oder Schulkonto anmelden …") { konto = $0 }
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
                        if let konto { hinzugefuegt(zentrale.onedriveHinzufuegen(konto, name: name, unterordner: unterordner, abgleich: abgleich)) }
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
    var art: MicrosoftOAuth.Kontoart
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
                using: MicrosoftOAuth.anmeldeseite(app: MicrosoftEinstellung.app, pruefwort: wort, zustand: zustand, art: art),
                callbackURLScheme: "docfinder", preferredBrowserSession: nil)
            fertig(try await zentrale.anmeldungAbschliessen(rueckruf, pruefwort: wort, zustand: zustand, art: art))
        } catch let e as ASWebAuthenticationSessionError where e.code == .canceledLogin {
            // Lehnt Microsoft die App für private Konten ab, steht das nur auf
            // SEINER Seite; hier kommt bloß „abgebrochen“ an.
            if art == .privat {
                fehler = String(localized: "Nicht angemeldet. Hat Microsoft private Konten abgelehnt? Dann lässt deine App-Registrierung nur Arbeitskonten zu: unter entra.microsoft.com → App-Registrierungen → DocFinder → Manifest den Wert signInAudience auf AzureADandPersonalMicrosoftAccount stellen.")
            }
        } catch { fehler = error.localizedDescription }
    }
}
