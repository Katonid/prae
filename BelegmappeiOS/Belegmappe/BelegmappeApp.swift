import SwiftUI
import UserNotifications

@main
struct BelegmappeApp: App {
    @UIApplicationDelegateAdaptor(AppHelfer.self) private var helfer
    @State private var werk = Belegwerk()

    var body: some Scene {
        WindowGroup {
            WurzelView()
                .environment(werk)
                .tint(Stil.petrol)
                .onAppear { helfer.werk = werk }
        }
    }
}

/// Nimmt Antippen einer Erinnerung entgegen und zeigt Erinnerungen auch,
/// wenn die App gerade offen ist.
final class AppHelfer: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    weak var werk: Belegwerk?

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async
        -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard let text = response.notification.request.content.userInfo["rechnung"] as? String,
              let id = UUID(uuidString: text) else { return }
        await MainActor.run {
            werk?.oeffnen = id
        }
    }
}

extension WurzelView {
    func annehmen(_ url: URL) {
        guard url.isFileURL else { return }
        let zugriff = url.startAccessingSecurityScopedResource()
        defer { if zugriff { url.stopAccessingSecurityScopedResource() } }
        guard let daten = try? Data(contentsOf: url), !daten.isEmpty else { return }
        // Was iOS in unseren „Inbox"-Ordner kopiert hat, gehört weg.
        if url.path.contains("/Inbox/") { try? FileManager.default.removeItem(at: url) }
        if var e = werk.eingang {
            e.dateien.append(daten)
            werk.eingang = e
        } else {
            werk.eingang = Belegwerk.Eingang(dateien: [daten], name: url.deletingPathExtension().lastPathComponent)
        }
    }
}

/// Entscheidet, was zu sehen ist: Auftakt/Sperre, Einrichtung,
/// Personenwahl oder die Übersicht.
struct WurzelView: View {
    @Environment(Belegwerk.self) private var werk
    @Environment(\.scenePhase) private var phase
    @State private var entsperrt = false
    @State private var auftaktGezeigt = false
    @State private var sichtschutz = false

    var body: some View {
        ZStack {
            if entsperrt && werk.geladen {
                Group {
                    if werk.personen.isEmpty {
                        EinrichtungView()
                    } else if !werk.personGewaehlt {
                        PersonenwahlView()
                            .transition(.asymmetric(insertion: .opacity, removal: .scale(scale: 1.08).combined(with: .opacity)))
                    } else {
                        UebersichtView()
                            .transition(.asymmetric(insertion: .scale(scale: 0.94).combined(with: .opacity), removal: .opacity))
                    }
                }
                .transition(.opacity)
            }
            if !entsperrt || !werk.geladen {
                StartView(vollerAuftakt: !auftaktGezeigt, sperreAn: werk.einstellungen.sperreAn) {
                    auftaktGezeigt = true
                    Task {
                        while !werk.geladen { try? await Task.sleep(for: .milliseconds(80)) }
                        withAnimation(.spring(duration: 0.7)) { entsperrt = true }
                    }
                }
                .transition(.asymmetric(insertion: .opacity, removal: .scale(scale: 1.15).combined(with: .opacity)))
                .zIndex(2)
            }
            if sichtschutz && entsperrt {
                Sichtschutz().transition(.opacity).zIndex(3)
            }
            if let m = werk.meldung {
                VStack {
                    Spacer()
                    MeldungsBand(meldung: m)
                        .padding(.bottom, 90)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .zIndex(4)
                .task(id: m.id) {
                    try? await Task.sleep(for: .seconds(m.feier ? 2.6 : 1.8))
                    withAnimation(.spring) { if werk.meldung?.id == m.id { werk.meldung = nil } }
                }
            }
        }
        .animation(.spring(duration: 0.5), value: werk.meldung)
        .animation(.spring(duration: 0.55, bounce: 0.15), value: werk.personGewaehlt)
        .task {
            await werk.starten()
            if let letzte = werk.einstellungen.letztePerson, let id = UUID(uuidString: letzte),
               werk.person(id) != nil {
                werk.aktivePersonID = id
            }
        }
        // Teilen → Arztrechnungen (1.0.13): Die Datei wird gleich gelesen
        // (das Zugriffsrecht gilt nur jetzt) und wartet in `werk.eingang`,
        // bis die Übersicht zu sehen ist.
        .onOpenURL { url in annehmen(url) }
        .onChange(of: phase) { _, neu in
            switch neu {
            case .background:
                // Erst im Hintergrund sperren, nicht schon bei „inaktiv":
                // Die Face-ID-Abfrage selbst macht die App kurz inaktiv.
                if werk.einstellungen.sperreAn && entsperrt { entsperrt = false }
                sichtschutz = true
            case .inactive:
                if entsperrt { withAnimation(.easeOut(duration: 0.15)) { sichtschutz = true } }
            case .active:
                withAnimation(.easeIn(duration: 0.2)) { sichtschutz = false }
                Task { await werk.neuLaden() }
            @unknown default:
                break
            }
        }
    }
}
