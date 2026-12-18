import SwiftUI

@main
struct KopieAblageApp: App {
    @State private var ablage = Ablage()

    var body: some Scene {
        WindowGroup {
            StartView()
                .environment(ablage)
        }
    }
}
