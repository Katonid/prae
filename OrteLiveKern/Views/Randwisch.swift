import SwiftUI

#if !os(tvOS)
/// Wischen vom linken Rand nach rechts: eine Ebene zurück, wie überall auf dem iPhone.
/// Auf dem Mac ist der Rand ein Fensterrand, dort gilt es nicht.
enum Randwisch {
    static func beginnt(_ w: DragGesture.Value) -> Bool {
        #if os(iOS)
        w.startLocation.x < 32
        #else
        false
        #endif
    }

    static func reicht(_ w: DragGesture.Value) -> Bool {
        w.translation.width > 60 && w.translation.width > abs(w.translation.height)
    }
}

extension View {
    /// Für Ansichten ohne eigene Gesten.
    func randwisch(_ zurueck: @escaping () -> Void) -> some View {
        simultaneousGesture(DragGesture(minimumDistance: 10).onEnded { w in
            if Randwisch.beginnt(w), Randwisch.reicht(w) { zurueck() }
        })
    }
}
#endif
