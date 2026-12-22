import SwiftUI
#if os(macOS)
import AppKit
#endif

extension View {
    /// Fragt nach einem Ordner. Der Rückruf kommt erst, wenn der Dialog WEG
    /// ist — sonst kann SwiftUI ein Blatt oder eine Meldung verschlucken, die
    /// unmittelbar danach erscheinen soll.
    func ordnerwahl(_ offen: Binding<Bool>, netz: Bool = false, fertig: @escaping @MainActor (Result<URL, Error>) -> Void) -> some View {
        modifier(Ordnerwahl(offen: offen, netz: netz, fertig: fertig))
    }
}

private struct Ordnerwahl: ViewModifier {
    @Binding var offen: Bool
    var netz: Bool
    var fertig: @MainActor (Result<URL, Error>) -> Void

    func body(content: Content) -> some View {
        #if os(macOS)
        content.onChange(of: offen) { _, neu in
            guard neu else { return }
            offen = false
            Task { await fragen() }
        }
        #else
        content.fileImporter(isPresented: $offen, allowedContentTypes: [.folder]) { ergebnis in
            // Der Zugriff muss ab hier gehalten werden, nicht erst beim Merken.
            let zugriff = (try? ergebnis.get())?.startAccessingSecurityScopedResource() ?? false
            Task {
                try? await Task.sleep(for: .milliseconds(500))
                fertig(ergebnis)
                if zugriff, let u = try? ergebnis.get() {
                    // Der Nutzer benennt die Quelle noch; danach gilt das Lesezeichen.
                    try? await Task.sleep(for: .seconds(600))
                    u.stopAccessingSecurityScopedResource()
                }
            }
        }
        #endif
    }

    #if os(macOS)
    private func fragen() async {
        let dialog = NSOpenPanel()
        dialog.canChooseDirectories = true
        dialog.canChooseFiles = false
        dialog.allowsMultipleSelection = false
        dialog.prompt = String(localized: "Auswählen")
        dialog.message = String(localized: "Wähle den Ordner, den DocFinder durchsuchen soll. Es wird nur gelesen.")
        if netz { dialog.directoryURL = URL(fileURLWithPath: "/Volumes", isDirectory: true) }
        let antwort = await dialog.begin()
        guard antwort == .OK, let u = dialog.url else { return }
        dialog.orderOut(nil)
        try? await Task.sleep(for: .milliseconds(200))
        fertig(.success(u))
    }
    #endif
}

/// NAS und andere Netzlaufwerke: DocFinder spricht selbst kein SMB. Das System
/// verbindet (und behält das Kennwort in SEINEM Schlüsselbund), danach ist die
/// Freigabe ein Ordner wie jeder andere.
struct NetzlaufwerkView: View {
    @Environment(\.dismiss) private var schliessen
    @Environment(\.openURL) private var oeffnen
    @AppStorage("netzlaufwerk") private var adresse = ""
    var ordnerWaehlen: () -> Void

    /// Nimmt „diskstation“, „192.168.1.20/Dokumente“ und „smb://…“ an.
    private var ziel: URL? {
        var a = adresse.trimmingCharacters(in: .whitespacesAndNewlines)
        // Windows-Schreibweise mit umgekehrten Schrägstrichen
        a = a.replacingOccurrences(of: "\u{5C}", with: "/")
        if a.hasPrefix("//") { a = String(a.dropFirst(2)) }
        guard !a.isEmpty else { return nil }
        if !a.contains("://") { a = "smb://" + a }
        guard let u = URL(string: a), u.scheme?.lowercased() == "smb", u.host()?.isEmpty == false else { return nil }
        return u
    }

    var body: some View {
        NavigationStack {
            Form {
                #if os(macOS)
                Section {
                    TextField("Adresse", text: $adresse, prompt: Text(verbatim: "diskstation.local")).autocorrectionDisabled()
                    Button("Im Finder verbinden", systemImage: "network") { if let ziel { oeffnen(ziel) } }.disabled(ziel == nil)
                } header: { Text("1. Verbinden") } footer: {
                    Text("Der Name oder die IP-Adresse deiner DiskStation. Der Finder fragt nach deinem DSM-Benutzer und nach der Freigabe. Setze dort den Haken „Passwort im Schlüsselbund sichern“. Ist sie im Finder schon verbunden, weiter mit Schritt 2.")
                }
                Section {
                    Button("Ordner wählen …", systemImage: "folder") { ordnerWaehlen() }
                } header: { Text("2. Ordner wählen") } footer: {
                    Text("Im Dialog erscheint die verbundene Freigabe. Auf der DiskStation muss SMB eingeschaltet sein: Systemsteuerung → Dateidienste → SMB.")
                }
                #else
                Section {
                    Text("Öffne die App „Dateien“, tippe oben auf ••• und auf „Mit Server verbinden“. Gib die Adresse deiner DiskStation ein, zum Beispiel smb://diskstation.local, und melde dich mit deinem DSM-Benutzer an.")
                } header: { Text("1. Verbinden") }
                Section {
                    Button("Ordner wählen …", systemImage: "folder") { ordnerWaehlen() }
                } header: { Text("2. Ordner wählen") } footer: {
                    Text("Bei großen Beständen lohnt es sich, den Mac lesen zu lassen und hier nur den fertigen Index zu übernehmen.")
                }
                #endif
            }
            .formStyle(.grouped)
            .navigationTitle("DiskStation oder NAS")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { schliessen() } } }
        }
        #if os(macOS)
        .frame(minWidth: 480, minHeight: 380)
        #endif
    }
}
