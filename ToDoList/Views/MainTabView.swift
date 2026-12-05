import SwiftUI

public struct MainTabView: View {
    @StateObject private var taskManager = TaskManager()
    @ObservedObject private var themeManager = ThemeManager.shared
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

            BacklogView(taskManager: taskManager)
                .tabItem {
                    Label("Без даты", systemImage: "tray.full")
                }
                .badge(taskManager.pendingUnscheduledCount)
                .tag(2)

            ScheduleView(taskManager: taskManager)
                .tabItem {
                    Label("Курсы", systemImage: "clock.badge.checkmark")
                }
                .tag(3)
        }
        .tint(themeManager.accentColor)
        .accentColor(themeManager.accentColor)
    }
}
