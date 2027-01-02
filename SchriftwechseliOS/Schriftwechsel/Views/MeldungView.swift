import SwiftUI
import UserNotifications
#if os(macOS)
import ServiceManagement
#endif

/// Einstellen, ob und worüber ein Verlauf meldet.
struct MeldungView: View {
    @Environment(Zentrale.self) private var zentrale
    @Environment(\.dismiss) private var schliessen
    @Environment(\.openURL) private var oeffnen
    var name: String
    var adressen: [String]
    /// Aus einem Thread heraus geöffnet: diesen gleich vorwählen.
    var thema: Thema?

    @State private var an = true
    @State private var regel = Meldung(adressen: [])
    @State private var mails: [Mailzeile] = []
    @State private var kennungen: Set<String> = []
    @State private var gemeldet: Set<String> = []
    @State private var bereit = false
    @State private var verboten = false
    #if os(macOS)
    @State private var startet = SMAppService.mainApp.status == .enabled
    #endif

    private var themen: [Thema] { zentrale.themen.filter { !$0.kennungen.isDisjoint(with: kennungen) || regel.threads.contains($0.id) } }
    private var leer: Bool { an && regel.nurThemen && regel.threads.isEmpty && Meldung.liste(regel.worte).isEmpty }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Bei neuen Nachrichten melden", isOn: $an)
                    if an {
                        Picker("Melden", selection: $regel.nurThemen) {
                            Text("Alle").tag(false)
                            Text("Nur bestimmte Themen").tag(true)
                        }
                    }
                    if verboten {
                        Label("Mitteilungen sind für Schriftwechsel ausgeschaltet.", systemImage: "bell.slash").foregroundStyle(.red)
                        Button("Einstellungen öffnen") { if let u = Self.einstellungen { oeffnen(u) } }
                    }
                } footer: { Text(takt) }
                #if os(macOS)
                if an {
                    Section {
                        Toggle("Beim Anmelden am Mac starten", isOn: $startet)
                            .onChange(of: startet) {
                                do { if startet { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } }
                                catch { startet = SMAppService.mainApp.status == .enabled }
                            }
                    } footer: { Text("Damit auch nach einem Neustart gemeldet wird.") }
                }
                #endif
                if an {
                    if regel.nurThemen {
                        Section {
                            ForEach(themen) { t in
                                Toggle(isOn: .init(get: { regel.threads.contains(t.id) }, set: { if $0 { regel.threads.insert(t.id) } else { regel.threads.remove(t.id) } })) {
                                    HStack { Circle().fill(t.farbe).frame(width: 9, height: 9); Text(t.name) }
                                }
                            }
                            if bereit, themen.isEmpty { Text("In diesem Verlauf gibt es noch keinen Thread.").foregroundStyle(.secondary) }
                        } header: { Text("Zu diesen Threads") } footer: { Text("Eine Mail gehört dazu, wenn sie auf eine Mail des Threads antwortet oder denselben Betreff hat.") }
                        Section {
                            feld("Stichwörter", $regel.worte, "z. B. Waldhaus, Mietvertrag")
                        } footer: { Text("Auch Mails mit einem dieser Wörter melden, etwa wenn jemand mit neuem Betreff schreibt. Mehrere mit Komma trennen.") }
                    }
                    Section {
                        feld("Nie melden bei", $regel.ohne, "z. B. Newsletter, Werbung")
                    } footer: { Text("Enthält eine Mail eines dieser Wörter, bleibt sie in jedem Fall stumm.") }
                    Section {
                        ForEach(mails) { m in
                            let ja = gemeldet.contains(m.kennung)
                            HStack(spacing: 10) {
                                Image(systemName: ja ? "bell.fill" : "bell.slash").foregroundStyle(ja ? Color.accentColor : .secondary).frame(width: 22).accessibilityLabel(ja ? "Gemeldet" : "Nicht gemeldet")
                                Text(m.titel).lineLimit(1).foregroundStyle(ja ? .primary : .secondary)
                                Spacer(minLength: 6)
                                Text(m.datum.kurz).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        if bereit, mails.isEmpty { Text("Noch keine erhaltene Mail").foregroundStyle(.secondary) }
                    } header: { Text("Probe an den letzten Mails") } footer: { Text("So hätte die Einstellung bei diesen Mails entschieden.") }
                }
            }
            .formStyle(.grouped)
            .navigationTitle(name)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { schliessen() } }
                ToolbarItem(placement: .confirmationAction) { Button("Sichern") { sichern() }.disabled(!bereit || leer) }
            }
        }
        #if os(macOS)
        .frame(width: 520, height: 620)
        #endif
        .task { await laden() }
        .task(id: [AnyHashable(regel), AnyHashable(mails.count)]) { await probe() }
    }

    private var takt: String {
        #if os(macOS)
        "Gilt auf allen deinen Geräten. Solange die App auf diesem Mac läuft, auch mit geschlossenem Fenster, bemerkt sie neue Mails sofort und schickt sie per Push an iPhone und iPad. Absender, Betreff und Textanfang gehen dafür über deine private iCloud."
        #else
        "Gilt auf allen deinen Geräten. Sofort kommt die Meldung, solange Schriftwechsel auf einem deiner Macs läuft: Er schickt sie per Push. Läuft er nicht, bestimmt iOS, wann die App selbst nachsehen darf, und es kann Stunden dauern."
        #endif
    }

    private static var einstellungen: URL? {
        #if os(macOS)
        URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension")
        #else
        URL(string: UIApplication.openNotificationSettingsURLString)
        #endif
    }

    private func feld(_ titel: String, _ text: Binding<String>, _ beispiel: String) -> some View {
        LabeledContent(titel) {
            TextField(titel, text: text, prompt: Text(beispiel)).labelsHidden().multilineTextAlignment(.trailing).autocorrectionDisabled()
        }
    }

    private func laden() async {
        if let da = zentrale.meldung(adressen) {
            regel = da
            regel.threads.formIntersection(zentrale.themen.map(\.id))
            if leer { regel.nurThemen = false }
        }
        if let thema { regel.nurThemen = true; regel.threads.insert(thema.id) }
        verboten = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .denied
        let a = adressen, speicher = zentrale.speicher
        let alle = await Task.detached { (try? speicher?.verlauf(a)) ?? [] }.value
        kennungen = Set(alle.map(\.kennung))
        mails = alle.reversed().lazy.filter { !$0.vonMir }.prefix(12).map { $0 }
        bereit = true
    }

    private func probe() async {
        guard let speicher = zentrale.speicher else { return }
        try? await Task.sleep(for: .milliseconds(200))
        if Task.isCancelled { return }
        let (r, t, m) = (regel, zentrale.themen, mails)
        let neu = await Task.detached { () -> Set<String> in
            guard let f = try? Meldefilter(r, themen: t, speicher: speicher) else { return [] }
            return Set(m.filter(f.passt).map(\.kennung))
        }.value
        if !Task.isCancelled { gemeldet = neu }
    }

    private func sichern() {
        Task {
            if an, !(await Melder.erlaubnis()), !verboten { verboten = true; return }
            zentrale.meldungSetzen(an ? regel : nil, fuer: adressen)
            schliessen()
        }
    }
}
