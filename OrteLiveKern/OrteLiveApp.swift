import SwiftUI

@main
struct OrteLiveApp: App {
    @State private var buehne = Buehne()
    @State private var einstellungen = false
    /// Kameraliste je Ort; frische aus dem Netz ersetzen die beigelegten.
    @State private var listen = Dictionary(uniqueKeysWithValues: Ort.alle.map { ($0.id, Kameraliste.beigelegt($0)) })

    init() {
        Vorgabe.registriere()
        bereiteTonVor()
    }

    private var inhalt: some View {
        Wurzel(buehne: buehne, einstellungen: $einstellungen, listen: $listen)
    }

    #if os(macOS)
    private func menuepunkt(_ ort: Ort) -> some View {
        let i = Ort.alle.firstIndex { $0.id == ort.id } ?? 9
        return Toggle(ort.name, isOn: Binding { Ort.hier.id == ort.id } set: { _ in Ortswahl.gemeinsam.waehle(ort) })
            .keyboardShortcut(i < 9 ? KeyboardShortcut(KeyEquivalent(Character("\(i + 1)"))) : nil)
    }
    #endif

    var body: some Scene {
        #if os(macOS)
        Window(Ort.appName, id: "haupt") {
            inhalt.frame(minWidth: 640, minHeight: 420)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1280, height: 820)
        .commands {
            CommandGroup(replacing: .appSettings) {
                Button("Einstellungen …") { einstellungen = true }.keyboardShortcut(",").disabled(buehne.offen)
            }
            CommandGroup(before: .toolbar) {
                Button("Fotoshow starten") { buehne.starteShow(aus: listen[Ort.hier.id]?.kameras ?? []) }
                    .keyboardShortcut("f", modifiers: [.command, .shift]).disabled(buehne.show)
                Divider()
            }
            if Ort.alle.count > 1 {
                CommandMenu("Ort") {
                    ForEach(Ort.gruppen) { g in
                        if g.orte.count > 1 { Menu(g.name) { ForEach(g.orte) { menuepunkt($0) } } } else { menuepunkt(g.orte[0]) }
                    }
                    .disabled(buehne.offen)
                }
            }
        }
        #else
        WindowGroup { inhalt }
        #endif
    }
}

private struct Wurzel: View {
    let buehne: Buehne
    @Binding var einstellungen: Bool
    @Binding var listen: [String: Kameraliste]
    @AppStorage(Vorgabe.wach) private var wach = true
    @AppStorage(Vorgabe.autostart) private var autostart = false
    @Environment(\.scenePhase) private var phase

    private var liste: Kameraliste { listen[Ort.hier.id] ?? Kameraliste(kameras: [], extern: []) }

    var body: some View {
        ZStack {
            HauptView(buehne: buehne, einstellungen: $einstellungen, liste: liste)
                .accessibilityHidden(buehne.offen)
            #if !os(tvOS)
            if buehne.offen {
                BuehneView(buehne: buehne, kameras: liste.kameras)
                    .transition(.opacity)
            }
            #endif
        }
        .animation(.easeInOut(duration: 0.4), value: buehne.offen)
        #if os(tvOS)
        // Als eigene Ebene: Danach steht die Auswahl wieder auf derselben Kachel.
        .fullScreenCover(isPresented: Binding { buehne.offen } set: { if !$0 { buehne.beende() } }) {
            BuehneTV(buehne: buehne, kameras: liste.kameras)
        }
        .fullScreenCover(isPresented: $einstellungen) { EinstellungenView(kameras: liste.kameras) }
        #else
        .sheet(isPresented: $einstellungen) { EinstellungenView(kameras: liste.kameras) }
        #endif
        .preferredColorScheme(.dark)
        .tint(.akzent)
        // Aus dem Widget.
        .onOpenURL { adresse in
            guard let ziel = Verweis.lies(adresse) else { return }
            einstellungen = false
            Ortswahl.gemeinsam.waehle(ziel.ort)
            if let k = liste.kameras.first(where: { $0.id == ziel.kamera }) { buehne.zeige(k, aus: liste.kameras) }
        }
        .onChange(of: [wach, phase == .active], initial: true) { Wachhalter.immer = wach }
        .task {
            if autostart {
                try? await Task.sleep(for: .seconds(1))
                if !buehne.offen { buehne.starteShow(aus: liste.kameras) }
            }
        }
        .task(id: Ort.hier.id) {
            let ort = Ort.hier
            // Eine App, die tagelang läuft, holt die Liste zwischendurch neu.
            while !Task.isCancelled {
                if let neu = await Kameraliste.ausDemNetz(ort) { listen[ort.id] = neu }
                try? await Task.sleep(for: .seconds(6 * 3600))
            }
        }
    }
}
