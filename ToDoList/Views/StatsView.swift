import SwiftUI

public struct StatsView: View {
    @Environment(\.presentationMode) var presentationMode
    @ObservedObject var taskManager: TaskManager
    @ObservedObject var themeManager = ThemeManager.shared
    @State private var showingExportShareSheet: Bool = false
    @State private var exportText: String = ""
    @State private var selectedHeatmapDay: HeatmapDayCell? = nil

    private var weeklyStats: [(dayName: String, count: Int, date: Date)] {
        taskManager.completedStatsForLast7Days()
    }

    private var maxCountInWeek: Int {
        max(1, weeklyStats.map { $0.count }.max() ?? 1)
    }

    private var heatmapWeeks: [[HeatmapDayCell]] {
        taskManager.yearlyHeatmapWeeks(weeks: 52)
    }

    private var categoryBreakdown: [(category: TaskCategory, completed: Int, total: Int)] {
        taskManager.completedStatsByCategory()
    }

    public init(taskManager: TaskManager) {
        self.taskManager = taskManager
    }

    public var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 20) {
                    // Streak Card
                    HStack(spacing: 16) {
                        ZStack {
                            Circle()
                                .fill(LinearGradient(
                                    colors: [Color.orange, Color.red],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ))
                                .frame(width: 56, height: 56)
                            Image(systemName: "flame.fill")
                                .font(.system(size: 28))
                                .foregroundColor(.white)
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text("\(taskManager.streakCount) \(streakDeclension(taskManager.streakCount)) подряд")
                                .font(.system(size: 20, weight: .bold, design: .rounded))
                                .foregroundColor(.primary)

                            Text(taskManager.streakCount > 0 ? "Отличный темп! Продолжайте в том же духе." : "Выполните задачу сегодня, чтобы запустить серию.")
                                .font(.system(size: 13))
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                    }
                    .padding()
                    .background(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(Color(UIColor.secondarySystemGroupedBackground))
                            .shadow(color: Color.black.opacity(0.04), radius: 8, x: 0, y: 3)
                    )
                    .padding(.horizontal)

                    // Summary Stats Row
                    HStack(spacing: 12) {
                        StatCounterBox(
                            title: "Завершено",
                            value: "\(taskManager.totalCompletedEver)",
                            icon: "checkmark.circle.fill",
                            color: .green
                        )

                        StatCounterBox(
                            title: "Успешность",
                            value: "\(Int(taskManager.overallCompletionRate * 100))%",
                            icon: "chart.line.uptrend.xyaxis",
                            color: .blue
                        )

                        StatCounterBox(
                            title: "Всего задач",
                            value: "\(taskManager.tasks.count)",
                            icon: "list.bullet.clipboard.fill",
                            color: .purple
                        )
                    }
                    .padding(.horizontal)

                    // Weekly Bar Chart
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Активность за последние 7 дней")
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                            .foregroundColor(.primary)

                        HStack(alignment: .bottom, spacing: 12) {
                            ForEach(weeklyStats, id: \.date) { item in
                                VStack(spacing: 8) {
                                    Text("\(item.count)")
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundColor(item.count > 0 ? .primary : .secondary.opacity(0.6))

                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(item.count > 0 ? themeManager.accentColor : Color.secondary.opacity(0.15))
                                        .frame(height: max(10, CGFloat(item.count) / CGFloat(maxCountInWeek) * 110))

                                    Text(item.dayName)
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundColor(.secondary)
                                }
                                .frame(maxWidth: .infinity)
                            }
                        }
                        .frame(height: 160)
                        .padding(.top, 10)
                    }
                    .padding()
                    .background(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(Color(UIColor.secondarySystemGroupedBackground))
                            .shadow(color: Color.black.opacity(0.04), radius: 8, x: 0, y: 3)
                    )
                    .padding(.horizontal)

                    // Yearly Activity Heatmap (GitHub-style)
                    yearlyHeatmapCard

                    // Subject Breakdown
                    if !categoryBreakdown.isEmpty {
                        subjectBreakdownCard
                    }

                    // Export section
                    VStack(spacing: 12) {
                        Button(action: {
                            exportText = taskManager.exportTasksJSON()
                            showingExportShareSheet = true
                        }) {
                            HStack {
                                Image(systemName: "square.and.arrow.up")
                                    .font(.system(size: 16, weight: .semibold))
                                Text("Экспортировать резервную копию (JSON)")
                                    .font(.system(size: 15, weight: .semibold))
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(themeManager.accentColor.opacity(0.12))
                            .foregroundColor(themeManager.accentColor)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                    }
                    .padding(.horizontal)
                    .padding(.bottom, 20)
                }
                .padding(.top, 10)
            }
            .background(Color(UIColor.systemGroupedBackground).ignoresSafeArea())
            .navigationTitle("Продуктивность")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Закрыть") {
                        presentationMode.wrappedValue.dismiss()
                    }
                }
            }
            .sheet(isPresented: $showingExportShareSheet) {
                ShareSheet(items: [exportText])
            }
        }
    }

    // MARK: - Yearly Heatmap Card
    private var yearlyHeatmapCard: some View {
        let weeks = heatmapWeeks
        let dayLabels = ["Пн", "", "Ср", "", "Пт", "", "Вс"]

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Тепловая карта года (52 недели)")
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundColor(.primary)
                Spacer()
            }

            if let selected = selectedHeatmapDay {
                HStack(spacing: 6) {
                    Circle()
                        .fill(heatmapColor(for: selected.count, isFuture: selected.isFuture))
                        .frame(width: 10, height: 10)
                    Text("\(formatHeatmapDate(selected.date)): выполнено \(selected.count)")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.primary)
                    Spacer()
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(themeManager.accentColor.opacity(0.1))
                .cornerRadius(8)
            } else {
                Text("Нажми на любую клетку, чтобы увидеть результат за день")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            }

            HStack(alignment: .top, spacing: 6) {
                // Weekday labels column
                VStack(spacing: 3) {
                    Text(" ")
                        .font(.system(size: 9))
                        .frame(height: 12)
                    ForEach(0..<7, id: \.self) { row in
                        Text(dayLabels[row])
                            .font(.system(size: 9, weight: .medium))
                            .foregroundColor(.secondary)
                            .frame(height: 11)
                    }
                }

                // Horizontally scrollable 52 weeks (starts scrolled to the right / today)
                ScrollViewReader { proxy in
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(alignment: .top, spacing: 3) {
                            ForEach(weeks.indices, id: \.self) { wIdx in
                                let week = weeks[wIdx]
                                VStack(spacing: 3) {
                                    Text(monthAbbrevIfFirstWeekOfMonth(week: week))
                                        .font(.system(size: 9, weight: .semibold))
                                        .foregroundColor(.secondary)
                                        .frame(height: 12)

                                    ForEach(week) { cell in
                                        let isSelected = selectedHeatmapDay?.id == cell.id
                                        RoundedRectangle(cornerRadius: 2.5)
                                            .fill(heatmapColor(for: cell.count, isFuture: cell.isFuture))
                                            .frame(width: 11, height: 11)
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 2.5)
                                                    .stroke(Color.primary, lineWidth: isSelected ? 1.5 : 0)
                                            )
                                            .onTapGesture {
                                                if !cell.isFuture {
                                                    selectedHeatmapDay = cell
                                                }
                                            }
                                    }
                                }
                                .id(wIdx)
                            }
                        }
                        .padding(.trailing, 4)
                    }
                    .onAppear {
                        if !weeks.isEmpty {
                            proxy.scrollTo(weeks.count - 1, anchor: .trailing)
                        }
                    }
                }
            }

            // Legend
            HStack(spacing: 5) {
                Spacer()
                Text("Меньше")
                    .font(.system(size: 10))
                    .foregroundColor(.secondary)
                ForEach([0, 1, 2, 3, 5], id: \.self) { sampleCount in
                    RoundedRectangle(cornerRadius: 2.5)
                        .fill(heatmapColor(for: sampleCount, isFuture: false))
                        .frame(width: 10, height: 10)
                }
                Text("Больше")
                    .font(.system(size: 10))
                    .foregroundColor(.secondary)
            }
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color(UIColor.secondarySystemGroupedBackground))
                .shadow(color: Color.black.opacity(0.04), radius: 8, x: 0, y: 3)
        )
        .padding(.horizontal)
    }

    // MARK: - Subject Breakdown Card
    private var subjectBreakdownCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("По предметам")
                .font(.system(size: 16, weight: .bold, design: .rounded))

            ForEach(categoryBreakdown, id: \.category.id) { item in
                let ratio = item.total > 0 ? Double(item.completed) / Double(item.total) : 0
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        HStack(spacing: 6) {
                            Image(systemName: item.category.icon)
                                .font(.system(size: 11))
                                .foregroundColor(item.category.color)
                            Text(item.category.name)
                                .font(.system(size: 13, weight: .semibold))
                        }
                        Spacer()
                        Text("\(item.completed) / \(item.total)")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(.secondary)
                    }

                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            RoundedRectangle(cornerRadius: 4)
                                .fill(Color.secondary.opacity(0.14))
                                .frame(height: 6)
                            RoundedRectangle(cornerRadius: 4)
                                .fill(item.category.color)
                                .frame(width: max(0, geo.size.width * CGFloat(ratio)), height: 6)
                        }
                    }
                    .frame(height: 6)
                }
            }
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color(UIColor.secondarySystemGroupedBackground))
                .shadow(color: Color.black.opacity(0.04), radius: 8, x: 0, y: 3)
        )
        .padding(.horizontal)
    }

    private func heatmapColor(for count: Int, isFuture: Bool) -> Color {
        if isFuture {
            return Color.clear
        }
        switch count {
        case 0:
            return Color.secondary.opacity(0.15)
        case 1:
            return themeManager.accentColor.opacity(0.32)
        case 2:
            return themeManager.accentColor.opacity(0.55)
        case 3...4:
            return themeManager.accentColor.opacity(0.78)
        default:
            return themeManager.accentColor
        }
    }

    private func monthAbbrevIfFirstWeekOfMonth(week: [HeatmapDayCell]) -> String {
        let cal = Calendar.current
        for cell in week {
            if cal.component(.day, from: cell.date) == 1 {
                let f = DateFormatter()
                f.locale = Locale(identifier: "ru_RU")
                f.dateFormat = "LLL"
                return f.string(from: cell.date).replacingOccurrences(of: ".", with: "").capitalized
            }
        }
        return ""
    }

    private func formatHeatmapDate(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ru_RU")
        f.dateFormat = "d MMMM yyyy"
        return f.string(from: date)
    }

    private func streakDeclension(_ count: Int) -> String {
        let n = count % 100
        let n1 = n % 10
        if n > 10 && n < 20 { return "дней" }
        if n1 > 1 && n1 < 5 { return "дня" }
        if n1 == 1 { return "день" }
        return "дней"
    }
}

private struct StatCounterBox: View {
    let title: String
    let value: String
    let icon: String
    let color: Color

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 20))
                .foregroundColor(color)

            Text(value)
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundColor(.primary)

            Text(title)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(UIColor.secondarySystemGroupedBackground))
                .shadow(color: Color.black.opacity(0.03), radius: 6, x: 0, y: 2)
        )
    }
}

private struct ShareSheet: UIViewControllerRepresentable {
    var items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
