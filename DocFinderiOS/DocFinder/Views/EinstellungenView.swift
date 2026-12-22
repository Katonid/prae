import SwiftUI
#if os(macOS)
import ServiceManagement
#endif

struct EinstellungenView: View {
    @Environment(Zentrale.self) private var zentrale
    @AppStorage(Zentrale.intervallSchluessel) private var minuten = 60
    @AppStorage("auslagern") private var auslagern = true
    @AppStorage("wachhalten") private var wachhalten = true
    @AppStorage("menueleiste") private var menueleiste = true
    @AppStorage(MicrosoftEinstellung.schluessel) private var app = ""
    @State private var temporaer: Int64 = 0
    @State private var verdichtet = false
    #if os(macOS)
    @State private var anmeldestart = SMAppService.mainApp.status == .enabled
    #endif

    var body: some View {
        Form {
            Section {
                Picker("Automatisch aktualisieren", selection: $minuten) {
                    Text("Nie").tag(0)
                    Text("Alle 15 Minuten").tag(15)
                    Text("Stündlich").tag(60)
                    Text("Alle 6 Stunden").tag(360)
                    Text("Täglich").tag(1440)
                }
                Toggle("Aus iCloud geladene Dateien wieder auslagern", isOn: $auslagern)
                #if os(macOS)
                Toggle("Mac beim Indizieren wach halten", isOn: $wachhalten)
                Toggle("In der Menüleiste zeigen", isOn: $menueleiste)
                Toggle("Beim Anmelden starten", isOn: $anmeldestart).onChange(of: anmeldestart) { _, an in
                    do { if an { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } }
                    catch { zentrale.hinweis = error.localizedDescription; anmeldestart = SMAppService.mainApp.status == .enabled }
                }
                #endif
            } header: { Text("Indizierung") } footer: {
                #if os(macOS)
                Text("Solange DocFinder in der Menüleiste steht, läuft die Indizierung auch bei geschlossenem Fenster weiter.")
                #else
                Text("iPhone und iPad indizieren nur, solange DocFinder geöffnet ist — iOS lässt lange Arbeiten im Hintergrund nicht zu. Den großen Bestand liest am besten der Mac.")
                #endif
            }
            Section("Speicher") {
                LabeledContent("Suchindex", value: Anzeige.groesse(zentrale.indexbytes))
                LabeledContent("Temporäre Dateien", value: Anzeige.groesse(temporaer))
                Button("Index verdichten") {
                    verdichtet = true
                    Task { await zentrale.verdichten(); verdichtet = false }
                }
                .disabled(verdichtet || zentrale.laufend != nil)
            }
            Section("iCloud") {
                LabeledContent("Abgleich") {
                    switch zentrale.cloudBereit {
                    case nil: Text("Wird geprüft …")
                    case true?: Text("Bereit")
                    case false?: Text("Nicht verfügbar")
                    }
                }
                LabeledContent("Dieses Gerät", value: Zentrale.geraetename)
            }
            Section {
                TextField("Anwendungs-ID", text: $app).autocorrectionDisabled()
                ForEach(zentrale.konten) { k in
                    HStack { Label(k.name, systemImage: "person.crop.circle"); Spacer(); Button("Abmelden") { zentrale.abmelden(k.id) } }
                }
            } header: { Text("Microsoft") } footer: {
                Text("DocFinder darf in OneDrive nur lesen. Die Anmeldung liegt im Schlüsselbund dieses Geräts; dein Kennwort sieht die App nie.")
            }
            Section {
                LabeledContent("Fassung", value: "\(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "") (\(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? ""))")
            } footer: {
                Text("Alles wird auf deinen Geräten gelesen. Keine fremden Dienste, keine Werbung, keine Auswertung. Deine Dokumente verändert DocFinder nie.")
            }
        }
        .formStyle(.grouped)
        .task { temporaer = await zentrale.temporaereBytes() }
    }
}
