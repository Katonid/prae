import SwiftUI

struct EinstellungenView: View {
    let kameras: [Kamera]
    @Environment(\.dismiss) private var schliessen
    @AppStorage(Vorgabe.dauer) private var dauer = 20
    @AppStorage(Vorgabe.inhalt) private var inhalt = "alles"
    @AppStorage(Vorgabe.uhr) private var uhr = false
    @AppStorage(Vorgabe.ausgelassen) private var ausgelassen = ""
    @AppStorage(Vorgabe.autostart) private var autostart = false
    @AppStorage(Vorgabe.wach) private var wach = true
    #if os(macOS)
    @State private var anmeldung = Anmeldeobjekt.an
    @State private var fehler: String?
    private let geraet = "den Mac"
    private let wachText = "Solange \(Ort.appName) geöffnet ist, geht der Mac weder in den Ruhezustand noch in den Bildschirmschoner."
    #elseif os(tvOS)
    private let wachText = "Solange \(Ort.appName) zu sehen ist, kommt kein Bildschirmschoner."
    #else
    private let geraet = "das Gerät"
    private let wachText = "Solange \(Ort.appName) im Vordergrund ist, bleibt der Bildschirm an. Das braucht mehr Akku."
    #endif

    private var waehlbar: [Kamera] { kameras.filter { Vorgabe.passt($0, inhalt: inhalt) } }

    var body: some View {
        NavigationStack {
            Form {
                Section("Fotoshow") {
                    #if os(tvOS)
                    // Keine Unterseiten: „Zurück“ schließt dort immer gleich alles.
                    weiter("Jedes Bild steht", $dauer, [(10, "10 Sekunden"), (20, "20 Sekunden"), (60, "1 Minute"), (300, "5 Minuten")])
                    weiter("Gezeigt werden", $inhalt, [("alles", "Fotos und Livevideos"), ("fotos", "Nur Fotos"), ("videos", "Nur Livevideos")])
                    #else
                    Picker("Jedes Bild steht", selection: $dauer) {
                        Text("10 Sekunden").tag(10)
                        Text("20 Sekunden").tag(20)
                        Text("1 Minute").tag(60)
                        Text("5 Minuten").tag(300)
                    }
                    Picker("Gezeigt werden", selection: $inhalt) {
                        Text("Fotos und Livevideos").tag("alles")
                        Text("Nur Fotos").tag("fotos")
                        Text("Nur Livevideos").tag("videos")
                    }
                    #endif
                    Toggle("Uhrzeit einblenden", isOn: $uhr)
                    #if !os(tvOS)
                    DisclosureGroup("Kameras auswählen") {
                        ForEach(waehlbar) { k in Toggle(k.ort, isOn: dabei(k)) }
                    }
                    #endif
                }
                Section {
                    Toggle("Fotoshow beim Öffnen der App starten", isOn: $autostart)
                    #if os(macOS)
                    Toggle("App beim Anmelden am Mac öffnen", isOn: $anmeldung)
                        .onChange(of: anmeldung) { _, an in
                            guard an != Anmeldeobjekt.an else { return }
                            do { try Anmeldeobjekt.setze(an); fehler = nil } catch {
                                fehler = "Das ließ sich nicht einstellen: \(error.localizedDescription)"
                                anmeldung = Anmeldeobjekt.an
                            }
                        }
                    if let fehler { Text(fehler).foregroundStyle(.red) }
                    #endif
                } header: { Text("Von selbst starten") }
                Section {
                    Toggle("Bildschirm wach halten", isOn: $wach)
                } header: { Text("Wachhalten") } footer: {
                    #if os(tvOS)
                    Text(wachText + " Während der Fotoshow gilt das immer.\n\nLivevideos von YouTube und aus Playern der Betreiber kann das Apple TV nicht zeigen. Diese Kameras gibt es auf iPhone, iPad und Mac.")
                    #else
                    Text(wachText + " Während der Fotoshow bleibt \(geraet == "den Mac" ? "der Mac" : geraet) immer wach.")
                    #endif
                }
                #if os(tvOS)
                Section("Kameras der Fotoshow, \(Ort.hier.name)") {
                    ForEach(waehlbar) { k in Toggle("\(k.ort), \(k.blick)", isOn: dabei(k)) }
                }
                #endif
            }
            .formStyle(.grouped)
            #if !os(tvOS)
            .randwisch { schliessen() }
            #endif
            .navigationTitle("Einstellungen")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            #if !os(tvOS)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Fertig") { schliessen() } }
            }
            #endif
        }
        #if os(macOS)
        .frame(width: 500, height: 600)
        #elseif os(tvOS)
        .frame(maxWidth: 1200)
        .frame(maxWidth: .infinity)
        .tint(.primary)
        .background(Ort.hier.grund.ignoresSafeArea())
        #endif
        .preferredColorScheme(.dark)
    }

    #if os(tvOS)
    /// Ein Klick schaltet zum nächsten Wert.
    private func weiter<W: Equatable>(_ name: String, _ wahl: Binding<W>, _ werte: [(W, String)]) -> some View {
        let i = werte.firstIndex { $0.0 == wahl.wrappedValue } ?? 0
        return Button { wahl.wrappedValue = werte[(i + 1) % werte.count].0 } label: {
            LabeledContent(name, value: werte[i].1)
        }
    }
    #endif

    private func dabei(_ k: Kamera) -> Binding<Bool> {
        Binding {
            !ausgelassen.split(separator: ",").contains(Substring(k.id))
        } set: { an in
            var weg = Set(ausgelassen.split(separator: ",").map(String.init))
            if an { weg.remove(k.id) } else { weg.insert(k.id) }
            ausgelassen = weg.sorted().joined(separator: ",")
        }
    }
}
