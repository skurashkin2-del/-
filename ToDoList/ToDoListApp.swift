import SwiftUI

@main
struct ToDoListApp: App {
    @StateObject private var themeManager = ThemeManager.shared

    var body: some Scene {
        WindowGroup {
            MainTabView()
                .tint(themeManager.accentColor)
                .accentColor(themeManager.accentColor)
        }
    }
}
