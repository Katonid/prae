import SwiftUI

@main
struct SchriftwechselApp: App {
    @State private var zentrale = Zentrale()
    #if os(macOS)
    @NSApplicationDelegateAdaptor private var start: MacStart
    #else
    @UIApplicationDelegateAdaptor private var start: AppStart
    #endif

    var body: some Scene {
        #if os(macOS)
        Window("Schriftwechsel", id: "haupt") {
            HauptView().environment(zentrale).frame(minWidth: 760, minHeight: 480)
        }
        .defaultSize(width: 1180, height: 800)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Neue Mail") { zentrale.neueMail(an: []) }.keyboardShortcut("n").disabled(zentrale.absender.isEmpty)
            }
            CommandGroup(after: .textEditing) {
                Button("Alle Mails durchsuchen") { zentrale.sucheOeffnen() }.keyboardShortcut("f", modifiers: [.command, .shift])
            }
            CommandGroup(before: .toolbar) {
                Button("Neue Mails abrufen") { zentrale.abgleichen() }.keyboardShortcut("r").disabled(zentrale.konten.isEmpty)
                Divider()
            }
        }
        Settings { KontenView().environment(zentrale).frame(width: 560, height: 560) }
        #else
        WindowGroup { HauptView().environment(zentrale) }
            .backgroundTask(.appRefresh(Hintergrund.kennung)) { await zentrale.hintergrundabruf() }
        #endif
    }
}
