import Photos
import SwiftUI

/// Erster Start: anmelden, dann Zielordner und Zeitraum festlegen.
struct EinrichtungView: View {
    @State private var angemeldet = false
    var body: some View {
        NavigationStack {
            AnmeldungView { angemeldet = true }
                .navigationTitle("Fotohafen")
                .navigationDestination(isPresented: $angemeldet) { ZielwahlView() }
        }
    }
}

/// Adresse und Konto. Auch aus den Einstellungen heraus benutzt.
struct AnmeldungView: View {
    @EnvironmentObject private var ablage: Einstellungsablage
    var fertig: () -> Void

    @State private var heim = ""
    @State private var unterwegs = ""
    @State private var benutzer = ""
    @State private var kennwort = ""
    @State private var code = ""
    @State private var codeNoetig = false
    @State private var laeuft = false
    @State private var fehler: String?
    @State private var zertifikat: Vertrauen.Zertifikat?

    var body: some View {
        Form {
            Section {
                adressfeld("192.168.178.20", text: $heim)
            } header: { Text("Adresse zu Hause") } footer: {
                Text("Ohne Zusatz wird verschlüsselt über Port 5001 verbunden. Ein anderer Port steht hinter einem Doppelpunkt.")
            }
            Section {
                adressfeld("meinnas.synology.me", text: $unterwegs)
            } header: { Text("Adresse unterwegs (freiwillig)") } footer: {
                Text("Nur nötig, wenn auch außer Haus gesichert werden soll. QuickConnect geht nicht, eine DDNS-Adresse schon.")
            }
            if [heim, unterwegs].contains(where: { $0.lowercased().hasPrefix("http://") }) {
                Label("Über http:// gehen Kennwort und Bilder unverschlüsselt durchs Netz.", systemImage: "lock.open")
                    .foregroundStyle(.orange)
            }
            Section("Konto auf der DiskStation") {
                TextField("Benutzername", text: $benutzer)
                    .textContentType(.username).textInputAutocapitalization(.never).autocorrectionDisabled()
                SecureField("Kennwort", text: $kennwort).textContentType(.password)
                if codeNoetig {
                    TextField("Code der Zwei-Faktor-Anmeldung", text: $code)
                        .textContentType(.oneTimeCode).keyboardType(.numberPad)
                }
            }
            if let fehler {
                Label(fehler, systemImage: "exclamationmark.triangle").foregroundStyle(.red)
            }
            Section {
                Button(action: anmelden) {
                    HStack {
                        Text("Anmelden").frame(maxWidth: .infinity)
                        if laeuft { ProgressView() }
                    }
                }
                .disabled(laeuft || benutzer.isEmpty || kennwort.isEmpty || (heim.isEmpty && unterwegs.isEmpty))
            }
        }
        .onAppear {
            guard benutzer.isEmpty else { return }
            (heim, unterwegs, benutzer) = (ablage.werte.adresseHeim, ablage.werte.adresseUnterwegs, ablage.werte.benutzer)
        }
        .alert("Unbekanntes Zertifikat", isPresented: Binding(get: { zertifikat != nil }, set: { if !$0 { zertifikat = nil } }), presenting: zertifikat) { z in
            Button("Vertrauen") {
                Vertrauen.geteilt.vertrauen(z)
                anmelden()
            }
            Button("Abbrechen", role: .cancel) {}
        } message: { z in
            Text("„\(z.host)“ weist sich mit einem selbst ausgestellten Zertifikat aus („\(z.name)“). Im eigenen Heimnetz ist das üblich. Fotohafen merkt sich genau dieses.\n\nFingerabdruck (SHA-256):\n\(z.lesbar)")
        }
    }

    private func adressfeld(_ beispiel: String, text: Binding<String>) -> some View {
        TextField(beispiel, text: text)
            .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
    }

    private func anmelden() {
        for eingabe in [heim, unterwegs] where !eingabe.isEmpty {
            if case .failure(let f) = Adresse.lesen(eingabe) { fehler = f.text; return }
        }
        var werte = ablage.werte
        (werte.adresseHeim, werte.adresseUnterwegs, werte.benutzer) = (heim, unterwegs, benutzer.trimmingCharacters(in: .whitespaces))
        laeuft = true
        fehler = nil
        Task {
            defer { laeuft = false }
            do {
                try await DiskStation.geteilt.neuAnmelden(werte, kennwort: kennwort, code: code.trimmingCharacters(in: .whitespaces))
                ablage.werte = werte
                fertig()
            } catch let Verbindungsfehler.zertifikat(z) {
                zertifikat = z
            } catch {
                if (error as? DSMFehler)?.brauchtCode == true {
                    // Beim ersten Mal kein Fehler, sondern die nächste Frage.
                    codeNoetig = true
                    if code.isEmpty { fehler = "Bitte den Code aus deiner Authentifizierungs-App eintragen."; return }
                }
                fehler = fehlertext(error)
            }
        }
    }
}

/// Zweiter Schritt der Einrichtung.
struct ZielwahlView: View {
    @EnvironmentObject private var ablage: Einstellungsablage
    @State private var werte = Einstellungen()
    @State private var ordnerwahl = false
    @State private var fehler: String?

    var body: some View {
        Form {
            Section {
                Button { ordnerwahl = true } label: {
                    LabeledContent("Ordner", value: werte.ziel.isEmpty ? "Wählen …" : werte.ziel)
                }
                Strukturwahl(struktur: $werte.struktur)
            } header: { Text("Wohin?") } footer: {
                Text("Einen Ordner, den es noch nicht gibt, legt Fotohafen an.")
            }
            Zeitraumwahl(ab: $werte.abDatum, bis: $werte.bisDatum)
            Vergleichsordner(ordner: $werte.vergleichsordner)
            Section {
                Toggle("Automatisch sichern", isOn: $werte.automatisch)
                Toggle("Nur über WLAN", isOn: $werte.nurWLAN)
                Toggle("Live Photos: auch das Video", isOn: $werte.liveVideo)
            }
            if let fehler { Label(fehler, systemImage: "exclamationmark.triangle").foregroundStyle(.red) }
            Section {
                Button("Fertig") { Task { await fertig() } }
                    .frame(maxWidth: .infinity).disabled(werte.ziel.isEmpty)
            }
        }
        .navigationTitle("Sicherung einrichten")
        .sheet(isPresented: $ordnerwahl) { OrdnerwahlView { werte.ziel = $0 } }
        .task { await vorschlagen() }
    }

    private func vorschlagen() async {
        guard werte.ziel.isEmpty else { return }
        werte = ablage.werte
        werte.automatisch = true
        do {
            let freigaben = Set(try await DiskStation.geteilt.freigaben().map(\.pfad))
            let geraet = Ziel.sauber(UIDevice.current.name)
            // Beide Orte liest auch Synology Photos ein.
            if freigaben.contains("/home") { werte.ziel = "/home/Photos/Fotohafen/" + geraet }
            else if freigaben.contains("/photo") { werte.ziel = "/photo/Fotohafen/" + geraet }
            var orte: [String] = []
            if freigaben.contains("/home"), (try? await DiskStation.geteilt.inhalt("/home/Photos", nurOrdner: true)) != nil { orte.append("/home/Photos") }
            if freigaben.contains("/photo") { orte.append("/photo") }
            werte.vergleichsordner = orte
        } catch { fehler = fehlertext(error) }
    }

    private func fertig() async {
        _ = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        // Setzt „eingerichtet“ und wechselt damit zur Hauptansicht.
        ablage.werte = werte
    }
}
