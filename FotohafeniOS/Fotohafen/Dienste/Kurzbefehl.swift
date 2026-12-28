import AppIntents

/// Für die App „Kurzbefehle“: damit lässt sich die Sicherung fest an ein
/// Ereignis hängen, statt auf iOS zu warten.
struct FotosSichern: AppIntent {
    static let title: LocalizedStringResource = "Fotos sichern"
    static let description = IntentDescription("Sucht neue Fotos und Videos und überträgt sie auf die DiskStation.")

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard Einstellungen.laden().eingerichtet else { return .result(dialog: "Fotohafen ist noch nicht eingerichtet.") }
        await Sicherung.geteilt.einrichten()
        let lauf = await Sicherung.geteilt.starten(vonHand: true)
        // Kurzbefehle brechen nach etwa 30 Sekunden ab; was übergeben ist,
        // überträgt das System danach allein weiter.
        await withTaskGroup(of: Void.self) { gruppe in
            gruppe.addTask { await lauf?.value }
            gruppe.addTask { try? await Task.sleep(for: .seconds(22)) }
            await gruppe.next()
            gruppe.cancelAll()
        }
        return .result(dialog: "Die Sicherung läuft.")
    }
}

struct Kurzbefehle: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: FotosSichern(), phrases: ["Fotos sichern mit \(.applicationName)"],
                    shortTitle: "Fotos sichern", systemImageName: "arrow.up.circle")
    }
}
