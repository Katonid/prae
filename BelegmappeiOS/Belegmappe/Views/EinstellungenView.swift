import SwiftUI
import UserNotifications

struct EinstellungenView: View {
    @Environment(Belegwerk.self) private var werk
    @Environment(\.dismiss) private var schliessen
    @Environment(\.openURL) private var oeffnen
    @State private var bearbeitet: Person?
    @State private var neuePerson = false
    @State private var erlaubnis: UNAuthorizationStatus = .notDetermined
    @State private var baut = false

    var body: some View {
        @Bindable var e = werk.einstellungen
        NavigationStack {
            Form {
                Section("Personen") {
                    ForEach(werk.personen) { p in
                        Button {
                            bearbeitet = p
                        } label: {
                            HStack(spacing: 12) {
                                Avatar(person: p, groesse: 36)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(p.name).foregroundStyle(.primary)
                                    Text(p.aufteilung).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.tertiary)
                            }
                        }
                    }
                    Button { neuePerson = true } label: { Label("Person anlegen", systemImage: "plus") }
                }

                Section {
                    Toggle("Vor dem Zahlungsziel erinnern", isOn: $e.erinnerungenAn)
                    if e.erinnerungenAn {
                        Stepper(value: $e.vorlaufTage, in: 0...14) {
                            Text(e.vorlaufTage == 0 ? "Nur am Tag selbst" : "\(e.vorlaufTage) \(e.vorlaufTage == 1 ? "Tag" : "Tage") vorher und am Tag")
                        }
                        Picker("Uhrzeit", selection: $e.stunde) {
                            ForEach(6..<22, id: \.self) { h in Text("\(h):00 Uhr").tag(h) }
                        }
                        if erlaubnis == .denied {
                            Button("Mitteilungen in den Einstellungen erlauben") {
                                if let u = URL(string: UIApplication.openNotificationSettingsURLString) { oeffnen(u) }
                            }
                            .foregroundStyle(Stil.koralle)
                        }
                    }
                } header: {
                    Text("Erinnerungen")
                } footer: {
                    Text("Gilt nur für dieses Gerät. Wer iPhone und iPad hat, kann sie auf einem davon abschalten. Die Zahl am App-Symbol zeigt überfällige Rechnungen.")
                }

                Section {
                    Toggle(isOn: $e.sperreAn) {
                        Label("Mit \(Sperre.verfahren.name) schützen", systemImage: Sperre.verfahren.symbol)
                    }
                } header: {
                    Text("Sicherheit")
                } footer: {
                    Text("Beim Öffnen und nach jedem Wechsel in eine andere App. Klappt \(Sperre.verfahren.name) nicht, hilft der Gerätecode.")
                }

                Section {
                    HStack {
                        Label(werk.ablage?.inWolke == true ? "iCloud Drive" : "Nur auf diesem Gerät",
                              systemImage: werk.ablage?.inWolke == true ? "icloud.fill" : "iphone")
                        Spacer()
                        if werk.ablage?.inWolke == true {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(Stil.minze)
                        }
                    }
                    if let link = werk.ablage?.dateienLink {
                        Button {
                            oeffnen(link)
                        } label: {
                            Label("Ordner in „Dateien\u{201C} öffnen", systemImage: "folder")
                        }
                    }
                    Button {
                        baut = true
                        Task {
                            _ = await werk.ordnerNeuAufbauen()
                            baut = false
                        }
                    } label: {
                        HStack {
                            Label("Ordner neu aufbauen", systemImage: "arrow.triangle.2.circlepath")
                            if baut { Spacer(); ProgressView() }
                        }
                    }
                    .disabled(baut)
                    if werk.unlesbar > 0 {
                        Label("\(werk.unlesbar) Rechnungsdateien ließen sich nicht lesen.", systemImage: "exclamationmark.triangle")
                            .foregroundStyle(Stil.koralle)
                    }
                    if werk.ausstehend > 0 {
                        Label("\(werk.ausstehend) Rechnungen werden noch aus iCloud geladen.", systemImage: "icloud.and.arrow.down")
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    Text("Ablage")
                } footer: {
                    Text(werk.ablage?.inWolke == true
                         ? "Rechnungen gleichen sich über iCloud zwischen deinen Geräten ab. Jede Rechnung liegt zusätzlich gut benannt als PDF in iCloud Drive → Arztrechnungen → Person → Jahr. Diese Kopien darfst du verschieben oder löschen; das Original bleibt in der App."
                         : "iCloud ist nicht erreichbar – bist du angemeldet und ist iCloud Drive eingeschaltet? Bis dahin liegt alles auf diesem Gerät (Dateien → Auf meinem iPhone → Arztrechnungen) und zieht in die Wolke um, sobald sie da ist.")
                }

                Section {
                    HStack {
                        Text("Texterkennung")
                        Spacer()
                        Text(KILeser.verfuegbar ? "Regeln + Apple Intelligence" : "Regeln auf dem Gerät")
                            .foregroundStyle(.secondary)
                    }
                    HStack {
                        Text("Fassung")
                        Spacer()
                        Text(fassung).foregroundStyle(.secondary)
                    }
                } header: {
                    Text("Über die App")
                } footer: {
                    Text("Alles bleibt auf deinen Geräten und in deiner iCloud. Texterkennung und Apple Intelligence laufen auf dem Gerät; nichts wird an einen Server geschickt.")
                }
            }
            .navigationTitle("Einstellungen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Fertig") { schliessen() } }
            }
            .sheet(item: $bearbeitet) { p in PersonEditor(person: p) }
            .sheet(isPresented: $neuePerson) { PersonEditor(person: Person(name: "", farbe: werk.personen.count)) }
            .task { erlaubnis = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus }
            .onChange(of: e.erinnerungenAn) { _, an in
                Task {
                    if an { _ = await Erinnerungen.erlaubnisHolen() }
                    erlaubnis = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
                    await werk.erinnerungenPlanen()
                }
            }
            .onChange(of: e.vorlaufTage) { _, _ in Task { await werk.erinnerungenPlanen() } }
            .onChange(of: e.stunde) { _, _ in Task { await werk.erinnerungenPlanen() } }
        }
    }

    private var fassung: String {
        let info = Bundle.main.infoDictionary
        let v = info?["CFBundleShortVersionString"] as? String ?? "?"
        let b = info?["CFBundleVersion"] as? String ?? "?"
        return "\(v) (\(b))"
    }
}
