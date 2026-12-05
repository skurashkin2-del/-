import SwiftUI

public struct MainTabView: View {
    @StateObject private var taskManager = TaskManager()
    @State private var selectedTab: Int = 0

    public init() {}

    public var body: some View {
        TabView(selection: $selectedTab) {
            ContentView(taskManager: taskManager)
                .tabItem {
                    Label("План", systemImage: "checklist")
                }
                .tag(0)

            MonthCalendarView(taskManager: taskManager)
                .tabItem {
                    Label("Календарь", systemImage: "calendar")
                }
                .tag(1)
        }
    }
}
