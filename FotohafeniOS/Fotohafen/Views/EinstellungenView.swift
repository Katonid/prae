import SwiftUI

struct EinstellungenView: View {
    @EnvironmentObject private var ablage: Einstellungsablage
    @State private var ordnerwahl = false
    @State private var anmeldung = false
    @State private var neuFragen = false
    @State private var abmeldenFragen = false

    var body: some View {
        NavigationStack {
            Form {
                Zeitraumwahl(ab: $ablage.werte.abDatum, bis: $ablage.werte.bisDatum)
                Section("Was wird gesichert?") {
                    Toggle("Fotos", isOn: $ablage.werte.fotos)
                    Toggle("Videos", isOn: $ablage.werte.videos)
                    Toggle("Live Photos: auch das Video", isOn: $ablage.werte.liveVideo)
                    Picker("Bearbeitete Bilder", selection: $ablage.werte.bearbeitete) {
                        Text("Original und Bearbeitung").tag(Einstellungen.Bearbeitete.beides)
                        Text("Nur das Original").tag(Einstellungen.Bearbeitete.original)
                        Text("Nur die Bearbeitung").tag(Einstellungen.Bearbeitete.bearbeitet)
                    }
                    NavigationLink { Albenwahl(auswahl: $ablage.werte.alben) } label: {
                        LabeledContent("Alben", value: ablage.werte.alben.isEmpty ? "Alle Bilder" : "\(ablage.werte.alben.count) gewählt")
                    }
                }
                Section {
                    Button { ordnerwahl = true } label: { LabeledContent("Ordner", value: ablage.werte.ziel) }
                    Strukturwahl(struktur: $ablage.werte.struktur)
                } header: { Text("Wohin?") } footer: {
                    Text("Gilt für neue Bilder. Bereits Gesichertes bleibt, wo es ist.")
                }
                Vergleichsordner(ordner: $ablage.werte.vergleichsordner)
                Section {
                    Toggle("Automatisch sichern", isOn: $ablage.werte.automatisch)
                    Toggle("Nur über WLAN", isOn: $ablage.werte.nurWLAN)
                    NavigationLink("Zuverlässig im Hintergrund") { HintergrundHilfe() }
                } header: { Text("Wann?") }
                Section("DiskStation") {
                    Button("Adresse und Anmeldung ändern") { anmeldung = true }
                    Button("Neu mit der DiskStation abgleichen") { neuFragen = true }
                    Button("Abmelden", role: .destructive) { abmeldenFragen = true }
                }
                Section {
                    LabeledContent("Fassung", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")
                }
            }
            .navigationTitle("Einstellungen")
            .sheet(isPresented: $ordnerwahl) { OrdnerwahlView { ablage.werte.ziel = $0 } }
            .sheet(isPresented: $anmeldung) {
                NavigationStack {
                    AnmeldungView {
                        anmeldung = false
                        Task { await Sicherung.geteilt.neuAnsetzen(verwerfen: false) }
                    }
                    .navigationTitle("Anmeldung").navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { anmeldung = false } } }
                }
            }
            .confirmationDialog("Neu abgleichen?", isPresented: $neuFragen, titleVisibility: .visible) {
                Button("Neu abgleichen") { Task { await Sicherung.geteilt.neuAbgleichen() } }
            } message: {
                Text("Fotohafen vergisst, was es gesichert hat, und vergleicht alle Bilder des Zeitraums neu. Was auf der DiskStation fehlt, wird wieder übertragen, auch wenn du es dort gelöscht hast.")
            }
            .confirmationDialog("Abmelden?", isPresented: $abmeldenFragen, titleVisibility: .visible) {
                Button("Abmelden", role: .destructive) { abmelden() }
            } message: { Text("Die Sicherung hört auf. Auf der DiskStation wird nichts gelöscht.") }
        }
    }

    private func abmelden() {
        var leer = Einstellungen()
        (leer.adresseHeim, leer.adresseUnterwegs) = (ablage.werte.adresseHeim, ablage.werte.adresseUnterwegs)
        Task {
            await DiskStation.geteilt.vergessen()
            ablage.werte = leer
            await Sicherung.geteilt.neuAbgleichen()
        }
    }
}

private struct Albenwahl: View {
    @Binding var auswahl: [String]
    @State private var alben: [(kennung: String, name: String)] = []
    var body: some View {
        List {
            Button { auswahl = [] } label: { zeile("Alle Bilder", an: auswahl.isEmpty) }
            Section("Nur aus diesen Alben") {
                ForEach(alben, id: \.kennung) { album in
                    Button {
                        if auswahl.contains(album.kennung) { auswahl.removeAll { $0 == album.kennung } } else { auswahl.append(album.kennung) }
                    } label: { zeile(album.name, an: auswahl.contains(album.kennung)) }
                }
            }
        }
        .navigationTitle("Alben")
        .task { alben = Bestand.alben() }
    }
    private func zeile(_ name: String, an: Bool) -> some View {
        HStack {
            Text(name).foregroundStyle(Color.primary)
            Spacer()
            if an { Image(systemName: "checkmark") }
        }
        .accessibilityAddTraits(an ? .isSelected : [])
    }
}

private struct HintergrundHilfe: View {
    var body: some View {
        List {
            Section {
                Text("Laufende Übertragungen erledigt iOS auch ohne die App. Wann es sie weckt, um nach neuen Bildern zu sehen, entscheidet iOS selbst, meist nachts am Ladegerät. Das gilt für jede App dieser Art.")
            }
            Section("Fest an ein Ereignis hängen") {
                Text("1. App „Kurzbefehle“ öffnen, unten „Automation“ und dann „+“ antippen.")
                Text("2. Auslöser wählen, zum Beispiel „Ladegerät“ oder „WLAN“ mit deinem Heimnetz.")
                Text("3. „Sofort ausführen“ einstellen.")
                Text("4. Als Aktion „Fotos sichern“ von Fotohafen wählen.")
            }
            Section("Sonst zu beachten") {
                Text("In den iOS-Einstellungen unter „Allgemein“ muss die Hintergrundaktualisierung für Fotohafen eingeschaltet sein.")
                Text("Wer die App in der App-Übersicht nach oben wegwischt, beendet damit auch ihre Übertragungen. Beim nächsten Öffnen geht es weiter.")
            }
        }
        .navigationTitle("Im Hintergrund")
    }
}
