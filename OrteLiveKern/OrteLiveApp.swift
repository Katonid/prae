import SwiftUI

@main
struct OrteLiveApp: App {
    @State private var buehne = Buehne()
    @State private var einstellungen = false
    @State private var liste = Kameraliste.beigelegt()

    init() {
        Vorgabe.registriere()
        bereiteTonVor()
    }

    private var inhalt: some View {
        Wurzel(buehne: buehne, einstellungen: $einstellungen, liste: $liste)
    }

    var body: some Scene {
        #if os(macOS)
        Window(Ort.hier.titel, id: "haupt") {
            inhalt.frame(minWidth: 640, minHeight: 420)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1280, height: 820)
        .commands {
            CommandGroup(replacing: .appSettings) {
                Button("Einstellungen …") { einstellungen = true }.keyboardShortcut(",").disabled(buehne.offen)
            }
            CommandGroup(before: .toolbar) {
                Button("Fotoshow starten") { buehne.starteShow(aus: liste.kameras) }
                    .keyboardShortcut("f", modifiers: [.command, .shift]).disabled(buehne.show)
                Divider()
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
    @Binding var liste: Kameraliste
    @AppStorage(Vorgabe.wach) private var wach = true
    @AppStorage(Vorgabe.autostart) private var autostart = false
    @Environment(\.scenePhase) private var phase

    var body: some View {
        ZStack {
            HauptView(buehne: buehne, einstellungen: $einstellungen, liste: liste)
                .accessibilityHidden(buehne.offen)
            if buehne.offen {
                BuehneView(buehne: buehne, kameras: liste.kameras)
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.4), value: buehne.offen)
        .preferredColorScheme(.dark)
        .tint(.akzent)
        .sheet(isPresented: $einstellungen) { EinstellungenView(kameras: liste.kameras) }
        .onChange(of: [wach, phase == .active], initial: true) { Wachhalter.immer = wach }
        .task {
            if autostart {
                try? await Task.sleep(for: .seconds(1))
                if !buehne.offen { buehne.starteShow(aus: liste.kameras) }
            }
        }
        .task {
            // Eine App, die tagelang läuft, holt die Liste zwischendurch neu.
            while !Task.isCancelled {
                if let neu = await Kameraliste.ausDemNetz() { liste = neu }
                try? await Task.sleep(for: .seconds(6 * 3600))
            }
        }
    }
}
