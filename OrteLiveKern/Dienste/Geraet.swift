import SwiftUI
#if os(macOS)
import AppKit
import ServiceManagement
#else
import AVFoundation
import UIKit
#endif

/// Hält das Gerät wach: auf dem Mac weder Ruhezustand noch Bildschirmschoner,
/// auf iPhone und iPad keine automatische Sperre, am Apple TV kein Bildschirmschoner. Zuklappen und das Sperren
/// von Hand wirken weiterhin.
@MainActor
enum Wachhalter {
    /// Einstellung des Nutzers.
    static var immer = false { didSet { setze(immer || show) } }
    /// Setzt die Bühne selbst: Bei verdecktem Fenster rechnet SwiftUI nicht nach.
    static var show = false { didSet { setze(immer || show) } }

    #if os(macOS)
    private static var marke: NSObjectProtocol?
    private static func setze(_ an: Bool) {
        if an, marke == nil {
            marke = ProcessInfo.processInfo.beginActivity(
                options: [.userInitiated, .idleDisplaySleepDisabled, .idleSystemSleepDisabled],
                reason: "\(Ort.appName) zeigt Livebilder")
        } else if !an, let m = marke {
            ProcessInfo.processInfo.endActivity(m)
            marke = nil
        }
    }
    #else
    private static func setze(_ an: Bool) { UIApplication.shared.isIdleTimerDisabled = an }
    #endif
}

/// Echtes Vollbild auf dem Mac. Auf iPhone und iPad füllt die Bühne ohnehin alles.
@MainActor
enum Vollbild {
    #if os(macOS)
    private static weak var fenster: NSWindow?
    private static var beobachter: NSObjectProtocol?

    static func an(beiEnde: @escaping @MainActor () -> Void) {
        guard beobachter == nil,
              let f = NSApp.mainWindow ?? NSApp.windows.first(where: { $0.canBecomeMain }),
              !f.styleMask.contains(.fullScreen) else { return }
        fenster = f
        f.collectionBehavior.insert(.fullScreenPrimary)
        beobachter = NotificationCenter.default.addObserver(
            forName: NSWindow.didExitFullScreenNotification, object: f, queue: .main) { _ in
            MainActor.assumeIsolated { loese(); beiEnde() }
        }
        f.toggleFullScreen(nil)
    }

    static func aus() {
        guard beobachter != nil else { return }
        loese()
        if let f = fenster, f.styleMask.contains(.fullScreen) { f.toggleFullScreen(nil) }
    }

    private static func loese() {
        if let b = beobachter { NotificationCenter.default.removeObserver(b) }
        beobachter = nil
    }
    #else
    static func an(beiEnde: @escaping @MainActor () -> Void) {}
    static func aus() {}
    #endif
}

#if os(macOS)
@MainActor
enum Anmeldeobjekt {
    static var an: Bool { SMAppService.mainApp.status == .enabled }
    static func setze(_ an: Bool) throws {
        if an { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
    }
}
#endif

@MainActor
func bereiteTonVor() {
    #if !os(macOS)
    // Die Videos sind stumm und dürfen laufende Musik nicht anhalten.
    try? AVAudioSession.sharedInstance().setCategory(.ambient)
    #endif
}
