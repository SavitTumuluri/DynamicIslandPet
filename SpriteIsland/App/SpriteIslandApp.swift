import SwiftUI

@main
struct SpriteIslandApp: App {
    @AppStorage("hasSeenWelcome") private var hasSeenWelcome = false

    var body: some Scene {
        WindowGroup {
            if hasSeenWelcome {
                StudioView()
            } else {
                WelcomeView(theme: .lavender, actionTitle: "Get started") {
                    hasSeenWelcome = true
                }
            }
        }
    }
}
