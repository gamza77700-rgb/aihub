import SwiftUI

@main
struct AIHubApp: App {
    var body: some Scene {
        WindowGroup {
            TabView {
                ChatView()
                    .tabItem { Label("Чат", systemImage: "bubble.left.and.bubble.right") }
                AppBuilderView()
                    .tabItem { Label("App Builder", systemImage: "hammer") }
            }
            .tint(.purple)
        }
    }
}
