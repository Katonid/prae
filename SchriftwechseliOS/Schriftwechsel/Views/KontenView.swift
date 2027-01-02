import SwiftUI

/// Einstellungen: Konten und was mitgelesen wird.
struct KontenView: View {
    @Environment(Zentrale.self) private var zentrale
    @Environment(\.dismiss) private var schliessen
    @State private var bearbeiten: Konto?
    @State private var neu = false
    @State private var ausMail = false
    @State private var papierkorb = true
    @State private var texte = true
    @State private var teilen = true

    var body: some View {
        NavigationStack {
            Form {
                Section("Mailkonten") {
                    ForEach(zentrale.konten) { k in
                        Button { bearbeiten = k } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(k.titel)
                                    switch zentrale.stand[k.id] {
                                    case .fehler(let s): Text(s).font(.caption).foregroundStyle(.red)
                                    case .laeuft(let s): Text(s).font(.caption).foregroundStyle(.secondary)
                                    default: Text(k.bezeichnung.isEmpty ? k.server : k.adresse).font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                                Spacer()
                                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                            }.contentShape(.rect)
                        }.buttonStyle(.plain)
                    }
                    Button("Konto hinzufügen …", systemImage: "plus") { neu = true }
                    #if os(macOS)
                    Button("Aus Apple Mail übernehmen …", systemImage: "envelope.badge.person.crop") { ausMail = true }
                    #endif
                }
                Section {
                    Toggle("Konten, Threads und Meldungen auf allen Geräten", isOn: $teilen)
                } footer: {
                    Text("Ein Konto, das du hier einrichtest, erscheint samt Passwort auch auf deinen anderen Geräten, und ein entferntes verschwindet dort. Ebenso deine Threads und Benachrichtigungen. Das läuft verschlüsselt über den iCloud-Schlüsselbund. Er muss auf jedem Gerät eingeschaltet sein (Systemeinstellungen → dein Name → iCloud → Passwörter) und braucht manchmal ein paar Minuten.")
                }
                Section {
                    Toggle("Alle Mailtexte für die Suche laden", isOn: $texte)
                    Toggle("Papierkorb mit einbeziehen", isOn: $papierkorb)
                } header: { Text("Umfang") } footer: {
                    Text("Ohne geladene Texte kennt die Suche nur Betreff und Personen; der Text folgt erst, wenn du einen Verlauf öffnest. Anhänge werden nie im Voraus geladen. Über Mobilfunk ruht das Nachladen.\n\nMails, die nur noch im Papierkorb liegen, sind im Verlauf orange markiert und lassen sich wiederherstellen. Viele Anbieter leeren den Papierkorb nach einigen Wochen selbst.\n\nEntwürfe und Spam bleiben immer außen vor.")
                }
                Section {
                    Text("Mails liegen nur auf diesem Gerät und bei deinem Anbieter, Passwörter nur im Schlüsselbund. Lesen verändert auf dem Server nichts, auch nicht den Zustand „ungelesen“. Geschrieben wird dort nur, wenn du etwas sendest (die Kopie im Ordner „Gesendet“) oder eine Mail aus dem Papierkorb wiederherstellst.")
                        .font(.callout).foregroundStyle(.secondary)
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Einstellungen")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { schliessen() } } }
            #endif
        }
        .onAppear { papierkorb = zentrale.mitPapierkorb; texte = zentrale.alleTexte; teilen = zentrale.kontenTeilen }
        .onChange(of: teilen) { if teilen != zentrale.kontenTeilen { zentrale.kontenTeilen = teilen } }
        .onChange(of: papierkorb) { if papierkorb != zentrale.mitPapierkorb { zentrale.mitPapierkorb = papierkorb } }
        .onChange(of: texte) { if texte != zentrale.alleTexte { zentrale.alleTexte = texte } }
        .sheet(item: $bearbeiten) { KontoView(konto: $0) }
        .sheet(isPresented: $neu) { KontoView(konto: nil) }
        #if os(macOS)
        .sheet(isPresented: $ausMail) { AppleMailView() }
        #endif
    }
}

struct KontoView: View {
    @Environment(Zentrale.self) private var zentrale
    @Environment(\.dismiss) private var schliessen
    private let vorhanden: Bool
    @State private var konto: Konto
    @State private var passwort = ""
    @State private var weitere: String
    @State private var anbieter: Anbieter?
    @State private var eigeneDaten = false
    /// Posteingangsserver der eigenen Domain, falls nachgesehen wurde.
    @State private var posteingang = ""
    @State private var sucht = false
    @State private var prueft = false
    @State private var fehler: String?
    @State private var loeschen = false

    /// `uebernommen`: Angaben aus Apple Mail, es fehlt nur das Passwort.
    init(konto: Konto?, uebernommen: Bool = false) {
        vorhanden = konto != nil && !uebernommen
        _konto = State(initialValue: konto ?? Konto())
        _weitere = State(initialValue: konto?.weitereAdressen.joined(separator: ", ") ?? "")
        _anbieter = State(initialValue: konto.flatMap { Anbieter.fuer(server: $0.server) })
        _eigeneDaten = State(initialValue: konto.map { Anbieter.fuer(server: $0.server) == nil } ?? false)
    }

    private var bereit: Bool {
        konto.adresse.contains("@") && !konto.server.isEmpty && (vorhanden || !passwort.isEmpty) && anbieter?.gesperrt != true && !prueft
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Mailadresse", text: $konto.adresse, prompt: Text("name@beispiel.de")).textContentType(.username).autocorrectionDisabled().beschriftet("Mailadresse")
                        #if os(iOS)
                        .textInputAutocapitalization(.never).keyboardType(.emailAddress)
                        #endif
                        .onChange(of: konto.adresse) { if let a = Anbieter.fuer(adresse: konto.adresse), a != anbieter { anbieter = a } }
                        .task(id: konto.adresse) { await nachsehen() }
                    Picker("Anbieter", selection: $anbieter) {
                        Text("Anderer").tag(Anbieter?.none)
                        ForEach(Anbieter.alle) { Text($0.name).tag(Anbieter?.some($0)) }
                    }
                    .onChange(of: anbieter) { uebernehmen() }
                    SecureField(vorhanden ? "Neues Passwort" : "Passwort", text: $passwort, prompt: Text(vorhanden ? "unverändert" : "")).textContentType(.password)
                        .beschriftet(vorhanden ? "Neues Passwort" : "Passwort")
                } footer: {
                    if sucht { HStack(spacing: 6) { ProgressView().controlSize(.mini); Text("Anbieter wird gesucht …") } }
                    else if !vorhanden, anbieter == nil {
                        #if os(iOS)
                        Text("Schon in der Passwörter-App gespeichert? Tippe ins Feld und dann über der Tastatur auf den Schlüssel: Adresse und Passwort werden zusammen eingesetzt. Die Serverdaten kennt die App bei den üblichen Anbietern selbst.")
                        #else
                        Text("Die Serverdaten kennt die App bei den üblichen Anbietern selbst.")
                        #endif
                    }
                    if let a = anbieter, !a.hinweis.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(a.hinweis).foregroundStyle(a.gesperrt ? .red : .secondary)
                            if let u = a.adresse.flatMap(URL.init) { Link("Seite des Anbieters öffnen", destination: u) }
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                Section {
                    TextField("Dein Name", text: $konto.absendername, prompt: Text("für den Absender")).beschriftet("Dein Name")
                    TextField("Bezeichnung", text: $konto.bezeichnung, prompt: Text("freiwillig")).beschriftet("Bezeichnung")
                    TextField("Weitere Adressen", text: $weitere, prompt: Text("freiwillig")).autocorrectionDisabled().beschriftet("Weitere Adressen")
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        #endif
                } footer: { Text("Weitere eigene Adressen mit Komma trennen: damit auch Mails, die du unter einem Alias geschrieben hast, als deine gelten.") }
                Section {
                    DisclosureGroup("Serverdaten", isExpanded: $eigeneDaten) {
                        TextField("IMAP-Server", text: $konto.server, prompt: Text("imap.beispiel.de")).beschriftet("IMAP-Server")
                        TextField("IMAP-Port", value: $konto.port, format: .number.grouping(.never)).beschriftet("IMAP-Port")
                        TextField("SMTP-Server", text: $konto.versandserver, prompt: Text("leer = nur lesen")).beschriftet("SMTP-Server")
                        TextField("SMTP-Port", value: $konto.versandport, format: .number.grouping(.never)).beschriftet("SMTP-Port")
                        TextField("Benutzername", text: $konto.benutzer, prompt: Text("leer = Mailadresse")).beschriftet("Benutzername")
                    }
                    .autocorrectionDisabled()
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    #endif
                } footer: { if eigeneDaten { Text("Nur verschlüsselt: IMAP über Port 993, SMTP über 465 oder 587.") } }
                if vorhanden {
                    Section { Button("Konto aus der App entfernen", role: .destructive) { loeschen = true } }
                }
            }
            .formStyle(.grouped)
            .disabled(prueft)
            .navigationTitle(vorhanden ? "Konto" : "Neues Konto")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { schliessen() } }
                ToolbarItem(placement: .confirmationAction) {
                    if prueft { ProgressView().controlSize(.small) } else { Button(vorhanden ? "Sichern" : "Anmelden") { sichern() }.disabled(!bereit) }
                }
            }
        }
        #if os(macOS)
        .frame(width: 540, height: 600)
        #endif
        .alert("Anmeldung nicht gelungen", isPresented: .init(get: { fehler != nil }, set: { if !$0 { fehler = nil } })) {} message: { Text(fehler ?? "") }
        .confirmationDialog("„\(konto.titel)“ aus der App entfernen?", isPresented: $loeschen) {
            Button("Entfernen", role: .destructive) { zentrale.kontoEntfernen(konto); schliessen() }
        } message: { Text((zentrale.kontenTeilen ? "Das Konto verschwindet auch in der App auf deinen anderen Geräten. " : "") + "Die Mails beim Anbieter bleiben unberührt.") }
    }

    private func uebernehmen() {
        guard let a = anbieter else { eigeneDaten = true; return }
        if a.serverIstPosteingang {
            konto.server = Anbieter.fuer(posteingang: posteingang) == a ? posteingang : ""; konto.versandserver = konto.server
            konto.port = 993; konto.versandport = a.versandport
            if konto.server.isEmpty { eigeneDaten = true }
            return
        }
        konto.server = a.server; konto.port = 993
        konto.versandserver = a.versand; konto.versandport = a.versandport
    }

    /// Eigene Domain: Wer ist der Anbieter? Erst, wenn nicht mehr getippt wird.
    private func nachsehen() async {
        let adresse = konto.adresse
        guard !vorhanden, konto.server.isEmpty || posteingang != "", adresse.contains("@"), Anbieter.fuer(adresse: adresse) == nil else { return }
        do { try await Task.sleep(for: .milliseconds(700)) } catch { return }
        sucht = true
        let fund = await Anbietersuche.suchen(adresse: adresse)
        sucht = false
        guard !Task.isCancelled, adresse == konto.adresse, let (a, server) = fund else { return }
        posteingang = server
        if a == anbieter { uebernehmen() } else { anbieter = a }
    }

    private func sichern() {
        var k = konto
        k.adresse = k.adresse.trimmingCharacters(in: .whitespaces)
        k.benutzer = k.benutzer.trimmingCharacters(in: .whitespaces)
        k.server = k.server.trimmingCharacters(in: .whitespaces); k.versandserver = k.versandserver.trimmingCharacters(in: .whitespaces)
        k.weitereAdressen = weitere.split(whereSeparator: { ",; \n".contains($0) }).map(String.init).filter { $0.contains("@") }
        var p = passwort
        if anbieter?.ohneLeerzeichen == true { p.removeAll(where: \.isWhitespace) }
        if p.isEmpty { p = Schluesselbund.lesen(k.id) ?? "" }
        guard !p.isEmpty else { fehler = "Bitte das Passwort eintragen."; return }
        prueft = true
        Task {
            do { try await zentrale.kontoSichern(k, passwort: p); schliessen() }
            catch { fehler = error.localizedDescription }
            prueft = false
        }
    }
}

private extension View {
    /// Das iPhone zeigt im Formular nur den Platzhalter, nicht den Namen des
    /// Feldes; der Mac setzt ihn von selbst davor.
    @ViewBuilder func beschriftet(_ titel: String) -> some View {
        #if os(iOS)
        LabeledContent(titel) { multilineTextAlignment(.trailing) }
        #else
        self
        #endif
    }
}

#if os(macOS)
/// Zeigt die Konten aus Apple Mail; je Konto ist nur das Passwort einzutragen.
struct AppleMailView: View {
    @Environment(Zentrale.self) private var zentrale
    @Environment(\.dismiss) private var schliessen
    @State private var gefunden: [Konto]?
    @State private var versuch = 0
    @State private var fehler: String?
    @State private var wahl: Konto?

    private func schonDa(_ k: Konto) -> Bool { zentrale.konten.contains { $0.adresse.lowercased() == k.adresse.lowercased() } }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if let fehler {
                        Text(fehler).foregroundStyle(.red)
                        Button("Erneut versuchen") { self.fehler = nil; versuch += 1 }
                    }
                    else if let gefunden {
                        if gefunden.isEmpty { Text("In Apple Mail ist kein passendes Konto eingerichtet.").foregroundStyle(.secondary) }
                        ForEach(gefunden) { k in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(k.titel)
                                    Text(k.adresse + (k.weitereAdressen.isEmpty ? "" : " und \(k.weitereAdressen.count) weitere")).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if schonDa(k) { Label("Eingerichtet", systemImage: "checkmark.circle.fill").foregroundStyle(.green) }
                                else { Button("Passwort eintragen …") { wahl = k } }
                            }
                        }
                    } else { HStack { ProgressView().controlSize(.small); Text("Apple Mail wird gefragt …") } }
                } footer: {
                    Text("Adressen, Namen und Server kommen aus Apple Mail. Die Passwörter gibt Apple Mail nicht heraus. Bei iCloud, Gmail und Yahoo brauchst du ohnehin ein eigenes App-Passwort; den Weg dorthin zeigt der nächste Schritt.")
                }
            }
            .formStyle(.grouped).navigationTitle("Aus Apple Mail übernehmen")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { schliessen() } } }
        }
        .frame(width: 520, height: 420)
        .task(id: versuch) {
            // Erst das Fenster zeigen: Die Abfrage hält den Hauptfaden an.
            try? await Task.sleep(for: .milliseconds(300))
            do { gefunden = try await AppleMail.konten() } catch { if error is CancellationError { return }; if case Mailfehler.abgelehnt(let s) = error { fehler = s } else { fehler = error.localizedDescription } }
        }
        .sheet(item: $wahl) { KontoView(konto: $0, uebernommen: true) }
    }
}
#endif
