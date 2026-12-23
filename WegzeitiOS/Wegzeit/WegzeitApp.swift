import SwiftUI

@main
struct WegzeitApp: App {
    @State private var modell = Modell()

    var body: some Scene {
        WindowGroup {
            HauptView()
                .environment(modell)
        }
    }
}
