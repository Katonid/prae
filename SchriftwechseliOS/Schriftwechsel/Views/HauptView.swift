import SwiftUI

struct HauptView: View {
    @Environment(Zentrale.self) private var zentrale
    @Environment(\.scenePhase) private var phase
    #if os(macOS)
    @Environment(\.openWindow) private var fenster
    #endif
    @State private var einrichten = false
    @State private var ausMail = false

    var body: some View {
        @Bindable var zentrale = zentrale
        Group {
            if zentrale.konten.isEmpty { willkommen }
            else {
                NavigationSplitView {
                    PersonenView().navigationSplitViewColumnWidth(min: 260, ideal: 310, max: 420)
                } detail: {
                    NavigationStack { detail }
                }
            }
        }
        .sheet(item: $zentrale.entwurf) { VerfassenView(entwurf: $0) }
        .sheet(isPresented: $einrichten) { KontoView(konto: nil) }
        #if os(macOS)
        .sheet(isPresented: $ausMail) { AppleMailView() }
        #endif
        .alert("Hinweis", isPresented: .init(get: { zentrale.hinweis != nil }, set: { if !$0 { zentrale.hinweis = nil } })) {} message: { Text(zentrale.hinweis ?? "") }
        .alert("Der Bestand lässt sich nicht öffnen", isPresented: .init(get: { zentrale.startfehler != nil }, set: { if !$0 { zentrale.startfehler = nil } })) {} message: { Text(zentrale.startfehler ?? "") }
        #if os(macOS)
        .onAppear { let f = fenster; zentrale.fensterZeigen = { f(id: "haupt") } }
        #else
        .task(id: phase == .background) { if phase != .background { await zentrale.kontenBeobachten() } }
        .task(id: phase == .background) { if phase != .background { await zentrale.dauerbetrieb() } }
        .onChange(of: phase) { if phase == .active { Task { await zentrale.meldungenAbgleichen() } } }
        .onChange(of: phase) { if phase == .background, !zentrale.meldungen.isEmpty { Hintergrund.anmelden() } }
        #endif
    }

    private var willkommen: some View {
        ContentUnavailableView {
            Label("Willkommen", systemImage: "envelope.open")
        } description: {
            Text("Schriftwechsel zeigt alle Mails zwischen dir und einer Person in einer durchgehenden, zeitlich geordneten Liste.\n\nRichte dazu zuerst ein Mailkonto ein. Beim Lesen ändert die App auf dem Server nichts.\n\nSchon auf einem anderen Gerät eingerichtet? Dann erscheint das Konto hier nach ein paar Minuten von selbst, wenn der iCloud-Schlüsselbund eingeschaltet ist.")
        } actions: {
            Button("Konto hinzufügen") { einrichten = true }.buttonStyle(.borderedProminent)
            #if os(macOS)
            Button("Aus Apple Mail übernehmen …") { ausMail = true }
            #endif
        }
    }

    @ViewBuilder private var detail: some View {
        let personen = zentrale.personen.filter { zentrale.auswahl.contains($0.id) }
        if zentrale.auswahl.contains(Zentrale.suchbereich) {
            SucheView()
        } else if !personen.isEmpty {
            VerlaufView(personen: personen, zentrale: zentrale)
        } else {
            ContentUnavailableView("Wähle links eine Person", systemImage: "person.2", description: Text("Der gesamte Schriftwechsel erscheint dann hier."))
        }
    }
}
