import SwiftUI

/// Eine Quelle im Einzelnen: Stand, Lauf, Abgleich, Problemfälle.
struct QuelleView: View {
    @Environment(Zentrale.self) private var zentrale
    var id: String
    @State private var name = ""
    @State private var ordnerwahl = false
    @State private var loeschen = false
    @State private var neubau = false
    @State private var wechsel = false

    var body: some View {
        if let q = zentrale.quelle(id) {
            Form {
                if zentrale.beschaedigt.contains(id) {
                    Section {
                        Label("Der Suchindex dieser Quelle ist beschädigt.", systemImage: "exclamationmark.octagon").foregroundStyle(.red)
                        Button("Index neu aufbauen") { zentrale.neuAufbauen(id) }
                    } footer: { Text("Deine Dokumente sind davon nicht betroffen.") }
                }
                if q.rolle == .hauptgeraet { Laufabschnitt(quelle: q) }
                else if let l = zentrale.laufstand[id] { Fernabschnitt(stand: l) }
                Zahlen(quelle: q)
                quelle(q)
                abgleich(q)
                verwaltung(q)
            }
            .formStyle(.grouped)
            .navigationTitle(q.name)
            .onAppear { name = q.name; zentrale.statistikLaden(id) }
            .ordnerwahl($ordnerwahl) { if case .success(let u) = $0 { zentrale.zuordnen(id, u) } }
        }
    }

    @ViewBuilder private func quelle(_ q: Quelle) -> some View {
        Section("Quelle") {
            LabeledContent("Art") { Text(q.art.bezeichnung) }
            LabeledContent("Ort", value: q.ort)
            if q.rolle == .hauptgeraet {
                TextField("Name", text: $name).onSubmit { if !name.isEmpty { zentrale.umbenennen(id, name) } }
            }
            if q.art == .onedriveKonto {
                LabeledContent("Anmeldung") {
                    Text(zentrale.konten.first { $0.id == q.konto }?.name ?? "Auf diesem Gerät nicht angemeldet")
                }
                Anmeldeknopf(art: .privat, titel: "Privates Konto (neu) anmelden …") { zentrale.kontoZuordnen(id, $0) }
                Anmeldeknopf(art: .arbeit, titel: "Arbeits- oder Schulkonto (neu) anmelden …") { zentrale.kontoZuordnen(id, $0) }
            } else {
                LabeledContent("Ordner auf diesem Gerät") { Text(zentrale.lesezeichen.hat(id) ? "Zugeordnet" : "Nicht zugeordnet") }
                Button(zentrale.lesezeichen.hat(id) ? "Ordner neu zuordnen …" : "Ordner zuordnen …") { ordnerwahl = true }
            }
            Toggle("Bei der Suche berücksichtigen", isOn: Binding { q.aktiv } set: { zentrale.aktivSetzen(id, $0) })
        }
    }

    @ViewBuilder private func abgleich(_ q: Quelle) -> some View {
        Section {
            if q.rolle == .hauptgeraet {
                Toggle("Index auf meine anderen Geräte übertragen", isOn: Binding { q.abgleichErlaubt } set: { zentrale.abgleichSetzen(id, $0) })
            }
            LabeledContent("Stand") {
                if let b = zentrale.empfang[id] { Text("Index wird geladen: \(Anzeige.groesse(b))") }
                else { switch zentrale.abgleichstand(q) {
                case .aus: Text("Bleibt auf diesem Gerät")
                case .keineCloud: Text("iCloud ist nicht verfügbar")
                case .laeuft: Text("Wird abgeglichen …")
                case .fehler(let f): Text(f).foregroundStyle(.orange)
                case .bereit(let d, let g): Text("\(d.formatted(.relative(presentation: .named))) von \(g)")
                } }
            }
            if q.rolle == .uebernommen {
                Button("Dieses Gerät zum Hauptgerät machen …") { wechsel = true }
                    .confirmationDialog("Dieses Gerät zum Hauptgerät machen?", isPresented: $wechsel, titleVisibility: .visible) {
                        Button("Hauptgerät werden") { Task { await zentrale.hauptgeraetWerden(id) } }
                    } message: { Text("Künftig liest dieses Gerät neue und geänderte Dokumente ein. Das bisherige Hauptgerät übernimmt dann nur noch den Index.") }
            }
        } header: { Text("Andere Geräte") } footer: {
            Text(q.rolle == .uebernommen ? "Diese Quelle wird auf einem anderen Gerät gelesen. Gesucht wird hier auch ohne Netz."
                 : q.abgleichErlaubt ? "Beim Ausschalten werden die Kopien in iCloud und auf den anderen Geräten gelöscht."
                 : "Der Index enthält den Text deiner Dokumente. Ausgeschaltet verlässt er dieses Gerät nicht.")
        }
    }

    @ViewBuilder private func verwaltung(_ q: Quelle) -> some View {
        Section {
            if q.rolle == .hauptgeraet { Button("Alle Dokumente neu lesen") { zentrale.allesNeuLesen(id) } }
            Button("Index löschen und neu aufbauen …") { neubau = true }
                .confirmationDialog("Index neu aufbauen?", isPresented: $neubau, titleVisibility: .visible) {
                    Button("Neu aufbauen", role: .destructive) { zentrale.neuAufbauen(id) }
                } message: { Text("Bis alles neu gelesen ist, findet die Suche hier nur einen Teil. Die Dokumente selbst bleiben unberührt.") }
            Button("Quelle entfernen …", role: .destructive) { loeschen = true }
                .confirmationDialog("„\(q.name)“ entfernen?", isPresented: $loeschen, titleVisibility: .visible) {
                    Button("Entfernen", role: .destructive) { zentrale.entfernen(id) }
                } message: {
                    Text(q.rolle == .uebernommen ? "Der Index wird nur auf diesem Gerät gelöscht."
                         : "Der Index wird gelöscht, auch die Kopien in iCloud und auf anderen Geräten. Die Dokumente selbst bleiben unberührt.")
                }
        }
    }
}

private struct Laufabschnitt: View {
    @Environment(Zentrale.self) private var zentrale
    var quelle: Quelle

    var body: some View {
        let f = zentrale.fortschritt[quelle.id], laeuft = zentrale.laufend == quelle.id
        Section("Indizierung") {
            if laeuft, let f {
                VStack(alignment: .leading, spacing: 8) {
                    if f.phase == .suchen {
                        ProgressView().progressViewStyle(.linear)
                        Text("Bestand wird durchgesehen: \(f.gefunden) Dateien")
                    } else {
                        ProgressView(value: f.anteil ?? 0)
                        HStack {
                            Text("\(f.erledigt) von \(f.gesamt) gelesen")
                            Spacer()
                            Text((f.anteil ?? 0).formatted(.percent.precision(.fractionLength(0))))
                        }
                    }
                }
                .monospacedDigit()
                TimelineView(.periodic(from: .now, by: 1)) { z in
                    LabeledContent("Laufzeit", value: Anzeige.dauer(z.date.timeIntervalSince(f.beginn)))
                    if let r = f.restzeit(jetzt: z.date) { LabeledContent("Voraussichtlich noch", value: Anzeige.dauer(r)) }
                }
                if f.ocrSeiten > 0 { LabeledContent("Seiten mit Texterkennung", value: "\(f.ocrSeiten)") }
                if f.fehler > 0 { LabeledContent("Probleme", value: "\(f.fehler)") }
                if !f.aktuell.isEmpty {
                    LabeledContent("Gerade") { VStack(alignment: .trailing) { ForEach(f.aktuell, id: \.self) { Text($0).lineLimit(1).truncationMode(.middle) } } }
                        .font(.callout)
                }
                Button("Anhalten", systemImage: "pause") { zentrale.anhalten(quelle.id) }
            } else if zentrale.warteschlange.contains(quelle.id) {
                if zentrale.plan.wechselt, zentrale.quellen.first(where: { zentrale.warteschlange.contains($0.id) })?.id == quelle.id {
                    Text("Gleich dran. Die angefangene Datei wird noch zu Ende gelesen.")
                } else {
                    Text("Wartet, bis eine andere Quelle fertig ist")
                    Button("Jetzt zuerst einlesen", systemImage: "arrow.up.to.line") { zentrale.vorziehen(quelle.id) }
                }
                Button("Nicht mehr warten") { zentrale.anhalten(quelle.id) }
            } else {
                if f?.phase == .fehler, let m = f?.meldung { Label(m, systemImage: "exclamationmark.triangle").foregroundStyle(.orange) }
                if f?.phase == .angehalten { Label("Angehalten. Der Fortschritt ist gespeichert.", systemImage: "pause.circle") }
                let offen = (zentrale.statistik[quelle.id]?.ausstehend ?? 0) > 0
                if zentrale.laufend != nil {
                    Button("Jetzt zuerst einlesen", systemImage: "arrow.up.to.line") { zentrale.vorziehen(quelle.id) }.disabled(!quelle.aktiv)
                    Button("Danach einlesen", systemImage: "text.append") { zentrale.indizieren(quelle.id) }.disabled(!quelle.aktiv)
                } else {
                    // Wer hier fortsetzt, will DIESE Quelle — auch nach einem Neustart.
                    Button(offen ? "Fortsetzen" : "Jetzt aktualisieren", systemImage: "play") {
                        if offen { zentrale.vorziehen(quelle.id) } else { zentrale.indizieren(quelle.id) }
                    }
                    .disabled(!quelle.aktiv)
                }
            }
        }
    }
}

/// Der Lauf auf dem Hauptgerät, gesehen von einem anderen Gerät.
private struct Fernabschnitt: View {
    var stand: Laufstand
    @State private var jetzt = Date()

    // Kein TimelineView um den Abschnitt: Damit verlöre er Überschrift und Fußzeile.
    var body: some View {
        Section {
            LabeledContent("Stand") { Text(text(jetzt)) }
            if stand.phase != .suchen, stand.gefunden > 0 {
                let fertig = max(0, stand.gefunden - stand.ausstehend)
                ProgressView(value: Double(fertig), total: Double(stand.gefunden))
                LabeledContent("Bearbeitet", value: "\(fertig) von \(stand.gefunden)")
            } else { LabeledContent("Gefundene Dateien", value: "\(stand.gefunden)") }
            LabeledContent("Gemeldet") {
                Text(Date(timeIntervalSince1970: min(stand.zeit, jetzt.timeIntervalSince1970)).formatted(.relative(presentation: .named)))
            }
        } header: { Text("Auf dem Hauptgerät") } footer: {
            if stand.laeuft {
                Text(stand.frisch(jetzt: jetzt) ? "Der Stand kommt etwa jede Minute. Neu Gelesenes wird hier etwa alle 20 Minuten durchsuchbar."
                     : "Seit einer Weile kam nichts mehr. Vielleicht schläft das Hauptgerät oder es hat kein Netz.")
            }
        }
        .monospacedDigit()
        .task(id: stand) {
            while !Task.isCancelled { jetzt = Date(); try? await Task.sleep(for: .seconds(15)) }
        }
    }

    private func text(_ jetzt: Date) -> LocalizedStringKey {
        switch stand.phase {
        case .suchen, .lesen:
            if !stand.frisch(jetzt: jetzt) { return "Unterbrochen" }
            return stand.phase == .suchen ? "Bestand wird durchgesehen" : "Wird eingelesen"
        case .wartet: return "Wartet auf eine andere Quelle"
        case .angehalten: return "Angehalten"
        case .fehler: return "Problem, bitte dort nachsehen"
        case .ruht: return stand.ausstehend == 0 ? "Vollständig" : "Noch nicht fertig"
        }
    }
}

private struct Zahlen: View {
    @Environment(Zentrale.self) private var zentrale
    var quelle: Quelle

    var body: some View {
        let s = zentrale.statistik[quelle.id] ?? Indexstatistik()
        Section(quelle.rolle == .uebernommen ? "Auf diesem Gerät durchsuchbar" : "Bestand") {
            LabeledContent("Gefundene Dateien", value: "\(s.gefunden)")
            LabeledContent("Gelesen", value: "\(s.fertig)")
            if s.ohneText > 0 { NavigationLink { Problemliste(id: quelle.id, titel: "Ohne Text", status: [.ohneText]) } label: { LabeledContent("davon ohne Text", value: "\(s.ohneText)") } }
            LabeledContent("Ausstehend", value: "\(s.ausstehend)")
            if s.fehlerhaft > 0 {
                NavigationLink { Problemliste(id: quelle.id, titel: "Probleme", status: [.fehler, .verschluesselt]) } label: {
                    LabeledContent("Fehlerhaft oder gesperrt") { Text("\(s.fehlerhaft)").foregroundStyle(.orange) }
                }
            }
            if s.nichtUnterstuetzt > 0 {
                NavigationLink { Problemliste(id: quelle.id, titel: "Nur Name durchsuchbar", status: [.nichtUnterstuetzt]) } label: {
                    LabeledContent("Nur Name durchsuchbar", value: "\(s.nichtUnterstuetzt)")
                }
            }
            if s.ocrSeiten > 0 { LabeledContent("Seiten mit Texterkennung", value: "\(s.ocrSeiten)") }
            LabeledContent("Größe des Index", value: Anzeige.groesse(s.bytes))
            LabeledContent("Zuletzt abgeglichen") {
                Text(s.letzterAbgleich > 0 ? Date(timeIntervalSince1970: s.letzterAbgleich).formatted(.relative(presentation: .named)) : "Noch nie")
            }
        }
    }
}

struct Problemliste: View {
    @Environment(Zentrale.self) private var zentrale
    var id: String
    var titel: LocalizedStringKey
    var status: [Dokumentstatus]
    @State private var liste: [Dokument] = []

    var body: some View {
        List(liste) { d in
            HStack(alignment: .top, spacing: 10) {
                Formatsymbol(endung: d.endung, groesse: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(d.name)
                    Text(Anzeige.ordner(d.pfad)).font(.caption).foregroundStyle(.secondary)
                    if !d.fehler.isEmpty { Text(d.fehler).font(.caption).foregroundStyle(.orange) }
                }
                Spacer()
                if zentrale.quelle(id)?.rolle == .hauptgeraet, Formate.lesbar(d.endung) {
                    Button("Erneut lesen", systemImage: "arrow.clockwise") { nochmal([d]) }.labelStyle(.iconOnly).buttonStyle(.borderless)
                }
            }
        }
        .navigationTitle(titel)
        .toolbar {
            if zentrale.quelle(id)?.rolle == .hauptgeraet {
                ToolbarItem { Button("Alle erneut lesen") { nochmal(liste.filter { Formate.lesbar($0.endung) }) }.disabled(liste.isEmpty) }
            }
        }
        .task(id: zentrale.statistik[id]) {
            guard let i = zentrale.index(id) else { return }
            let status = status
            liste = await Task.detached { (try? i.problemfaelle(status)) ?? [] }.value
        }
    }

    private func nochmal(_ d: [Dokument]) {
        zentrale.nochmalVersuchen(id, d)
        zentrale.statistikLaden(id)
    }
}
