import SwiftUI

private struct SelectedCalendarDay: Identifiable {
    let date: Date
    var id: String { DayHighlight.dayKey(for: date) }
}

public struct MonthCalendarView: View {
    @ObservedObject var taskManager: TaskManager

    @State private var currentMonth: Date = Date()
    @State private var selectedCategoryId: String = "all"
    @State private var activeDaySheet: SelectedCalendarDay? = nil
    @State private var addTaskTargetDate: SelectedCalendarDay? = nil
    @State private var isShowingPDFExport: Bool = false

    private let ruCalendar: Calendar = {
        var cal = Calendar.current
        cal.locale = Locale(identifier: "ru_RU")
        cal.firstWeekday = 2 // Понедельник
        return cal
    }()

    private let weekdaySymbols = ["Пн", "Вт", "Ср", "Чт", "Пт", "Сб", "Вс"]

    public init(taskManager: TaskManager) {
        self.taskManager = taskManager
    }

    private var monthTitle: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ru_RU")
        formatter.dateFormat = "LLLL yyyy"
        let str = formatter.string(from: currentMonth)
        return str.prefix(1).capitalized + str.dropFirst()
    }

    private var daysGrid: [Date?] {
        guard let monthInterval = ruCalendar.dateInterval(of: .month, for: currentMonth),
              let dayRange = ruCalendar.range(of: .day, in: .month, for: currentMonth) else {
            return []
        }

        let firstDayOfMonth = monthInterval.start
        let weekdayOfFirst = ruCalendar.component(.weekday, from: firstDayOfMonth)
        // Monday = 2 -> offset 0, Sunday = 1 -> offset 6
        let leadingEmptyDays = (weekdayOfFirst - ruCalendar.firstWeekday + 7) % 7

        var cells: [Date?] = Array(repeating: nil, count: leadingEmptyDays)
        for day in dayRange {
            if let date = ruCalendar.date(byAdding: .day, value: day - 1, to: firstDayOfMonth) {
                cells.append(date)
            }
        }

        let remainder = cells.count % 7
        if remainder != 0 {
            cells.append(contentsOf: Array(repeating: nil, count: 7 - remainder))
        }
        return cells
    }

    private var monthHighlights: [DayHighlight] {
        taskManager.highlights(inMonthOf: currentMonth)
    }

    private var monthTasksCount: Int {
        taskManager.tasks.filter { task in
            ruCalendar.isDate(task.dueDate, equalTo: currentMonth, toGranularity: .month) &&
            (selectedCategoryId == "all" || task.categoryId == selectedCategoryId)
        }.count
    }

    private var monthCompletedCount: Int {
        taskManager.tasks.filter { task in
            task.isCompleted &&
            ruCalendar.isDate(task.dueDate, equalTo: currentMonth, toGranularity: .month) &&
            (selectedCategoryId == "all" || task.categoryId == selectedCategoryId)
        }.count
    }

    public var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 12) {
                    // Top Month Navigation Card
                    monthHeaderView

                    // Subject Filter Bar
                    categoryFilterBar

                    // Calendar Grid
                    calendarGridCard

                    // Marked Events in This Month
                    monthEventsSection

                    Spacer(minLength: 24)
                }
                .padding(.top, 8)
            }
            .background(Color(UIColor.systemGroupedBackground).ignoresSafeArea())
            .navigationTitle("Календарь")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(action: {
                        isShowingPDFExport = true
                    }) {
                        HStack(spacing: 4) {
                            Image(systemName: "doc.richtext")
                                .font(.system(size: 13, weight: .semibold))
                            Text("PDF")
                                .font(.system(size: 12, weight: .bold))
                        }
                        .foregroundColor(.accentColor)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(Color.accentColor.opacity(0.12))
                        .clipShape(Capsule())
                    }
                }

                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: {
                        addTaskTargetDate = SelectedCalendarDay(date: Date())
                    }) {
                        Image(systemName: "plus.circle.fill")
                            .font(.system(size: 20))
                    }
                }
            }
            .sheet(item: $activeDaySheet) { selected in
                DayDetailSheet(
                    date: selected.date,
                    taskManager: taskManager,
                    initialCategoryId: selectedCategoryId
                )
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
            }
            .sheet(item: $addTaskTargetDate) { target in
                AddTaskView(taskManager: taskManager, initialDate: target.date)
            }
            .sheet(isPresented: $isShowingPDFExport) {
                MonthlyPDFExportView(taskManager: taskManager, initialMonth: currentMonth)
            }
        }
    }

    // MARK: - Month Header
    private var monthHeaderView: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(monthTitle)
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundColor(.primary)

                Text(monthTasksCount > 0
                     ? "Задач за месяц: \(monthCompletedCount) из \(monthTasksCount) готово"
                     : "На этот месяц задач нет")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.secondary)
            }

            Spacer()

            HStack(spacing: 8) {
                Button(action: { shiftMonth(by: -1) }) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 14, weight: .semibold))
                        .frame(width: 32, height: 32)
                        .background(Color(UIColor.secondarySystemBackground))
                        .clipShape(Circle())
                }

                Button("Сегодня") {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                        currentMonth = Date()
                    }
                }
                .font(.system(size: 12, weight: .semibold))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color.accentColor.opacity(0.12))
                .foregroundColor(.accentColor)
                .clipShape(Capsule())

                Button(action: { shiftMonth(by: 1) }) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 14, weight: .semibold))
                        .frame(width: 32, height: 32)
                        .background(Color(UIColor.secondarySystemBackground))
                        .clipShape(Circle())
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Color(UIColor.systemBackground))
        .cornerRadius(14)
        .padding(.horizontal, 12)
    }

    // MARK: - Category Filter Bar
    private var categoryFilterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(taskManager.categories) { cat in
                    let isSelected = selectedCategoryId == cat.id
                    Button(action: {
                        withAnimation(.spring(response: 0.25, dampingFraction: 0.75)) {
                            selectedCategoryId = cat.id
                        }
                    }) {
                        HStack(spacing: 5) {
                            Image(systemName: cat.icon)
                                .font(.system(size: 11))
                            Text(cat.name)
                                .font(.system(size: 12, weight: .semibold))
                        }
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(isSelected ? cat.color : Color(UIColor.systemBackground))
                        .foregroundColor(isSelected ? .white : .primary)
                        .clipShape(Capsule())
                        .shadow(color: Color.black.opacity(0.04), radius: 2, x: 0, y: 1)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 2)
        }
    }

    // MARK: - Calendar Grid Card
    private var calendarGridCard: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)

        return VStack(spacing: 8) {
            // Weekday Headers
            HStack(spacing: 4) {
                ForEach(weekdaySymbols.indices, id: \.self) { idx in
                    Text(weekdaySymbols[idx])
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(idx >= 5 ? .red.opacity(0.75) : .secondary)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.top, 4)

            // Days Grid
            LazyVGrid(columns: columns, spacing: 5) {
                ForEach(Array(daysGrid.enumerated()), id: \.offset) { _, dateOpt in
                    if let date = dateOpt {
                        let dayTasks = taskManager.tasks(for: date, categoryId: selectedCategoryId)
                        let highlight = taskManager.highlight(for: date)
                        let isSelected = activeDaySheet.map { ruCalendar.isDate($0.date, inSameDayAs: date) } ?? false

                        MonthDayCell(
                            date: date,
                            isToday: ruCalendar.isDateInToday(date),
                            isSelected: isSelected,
                            tasks: dayTasks,
                            categories: taskManager.categories,
                            highlight: highlight,
                            onTap: {
                                let generator = UIImpactFeedbackGenerator(style: .light)
                                generator.impactOccurred()
                                activeDaySheet = SelectedCalendarDay(date: date)
                            }
                        )
                    } else {
                        Color.clear
                            .frame(height: 76)
                    }
                }
            }

            // Hint footer
            HStack(spacing: 6) {
                Image(systemName: "hand.tap.fill")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                Text("Нажми на любой день, чтобы открыть задачи или отметить событие цветом")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                Spacer()
            }
            .padding(.top, 4)
        }
        .padding(10)
        .background(Color(UIColor.systemBackground))
        .cornerRadius(16)
        .shadow(color: Color.black.opacity(0.04), radius: 6, x: 0, y: 2)
        .padding(.horizontal, 12)
    }

    // MARK: - Month Marked Events List
    private var monthEventsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "bookmark.circle.fill")
                    .foregroundColor(.accentColor)
                Text("Отмеченные дни в этом месяце")
                    .font(.system(size: 15, weight: .bold))
                Spacer()
            }

            if monthHighlights.isEmpty {
                HStack(spacing: 10) {
                    Image(systemName: "paintbrush.pointed")
                        .font(.system(size: 18))
                        .foregroundColor(.secondary)
                    Text("Нажми на любую дату (например, 31 декабря), чтобы выделить её цветом и подписать событие.")
                        .font(.system(size: 13))
                        .foregroundColor(.secondary)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(UIColor.secondarySystemBackground))
                .cornerRadius(12)
            } else {
                ForEach(monthHighlights) { mark in
                    if let markDate = mark.date {
                        Button(action: {
                            activeDaySheet = SelectedCalendarDay(date: markDate)
                        }) {
                            HStack(spacing: 12) {
                                Circle()
                                    .fill(mark.color)
                                    .frame(width: 14, height: 14)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(mark.title)
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundColor(.primary)
                                    Text(formatShortDate(markDate))
                                        .font(.system(size: 12))
                                        .foregroundColor(.secondary)
                                }

                                Spacer()

                                let count = taskManager.totalTasksCount(for: markDate)
                                if count > 0 {
                                    Text("Задач: \(count)")
                                        .font(.system(size: 11, weight: .semibold))
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(mark.color.opacity(0.15))
                                        .foregroundColor(mark.color)
                                        .clipShape(Capsule())
                                }

                                Image(systemName: "chevron.right")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(.secondary)
                            }
                            .padding(12)
                            .background(mark.color.opacity(0.08))
                            .cornerRadius(12)
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(mark.color.opacity(0.25), lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(14)
        .background(Color(UIColor.systemBackground))
        .cornerRadius(16)
        .padding(.horizontal, 12)
    }

    private func shiftMonth(by value: Int) {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
            if let next = ruCalendar.date(byAdding: .month, value: value, to: currentMonth) {
                currentMonth = next
            }
        }
    }

    private func formatShortDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ru_RU")
        formatter.dateFormat = "d MMMM, EEEE"
        return formatter.string(from: date)
    }
}

// MARK: - Day Cell inside Month Grid
private struct MonthDayCell: View {
    let date: Date
    let isToday: Bool
    let isSelected: Bool
    let tasks: [TaskItem]
    let categories: [TaskCategory]
    let highlight: DayHighlight?
    let onTap: () -> Void

    private let calendar = Calendar.current

    private var dayNumber: String {
        "\(calendar.component(.day, from: date))"
    }

    private var maxVisibleTasks: Int {
        highlight == nil ? 2 : 1
    }

    private var cellBackground: Color {
        if let highlight = highlight {
            return highlight.color.opacity(0.18)
        }
        if isToday {
            return Color.accentColor.opacity(0.08)
        }
        return Color(UIColor.secondarySystemBackground).opacity(0.55)
    }

    private var borderColor: Color {
        if isSelected {
            return .accentColor
        }
        if let highlight = highlight {
            return highlight.color.opacity(0.7)
        }
        if isToday {
            return Color.accentColor.opacity(0.45)
        }
        return Color.clear
    }

    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 3) {
                // Day number header
                HStack(spacing: 2) {
                    Text(dayNumber)
                        .font(.system(size: 12, weight: isToday || highlight != nil ? .bold : .semibold))
                        .foregroundColor(isToday ? .white : .primary)
                        .frame(width: 20, height: 20)
                        .background(
                            Group {
                                if isToday {
                                    Circle().fill(Color.accentColor)
                                } else {
                                    Color.clear
                                }
                            }
                        )

                    Spacer(minLength: 0)

                    if !tasks.isEmpty {
                        let pending = tasks.filter { !$0.isCompleted }.count
                        if pending == 0 {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 9))
                                .foregroundColor(.green)
                        } else {
                            Text("\(tasks.count)")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundColor(.secondary)
                        }
                    }
                }

                // Highlight event tag (if marked)
                if let highlight = highlight {
                    Text(highlight.title)
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(highlight.color)
                        .cornerRadius(4)
                }

                // Task mini pills
                ForEach(tasks.prefix(maxVisibleTasks)) { task in
                    let catColor = categories.first(where: { $0.id == task.categoryId })?.color ?? .accentColor
                    HStack(spacing: 2) {
                        Circle()
                            .fill(task.isCompleted ? Color.green : catColor)
                            .frame(width: 4, height: 4)
                        Text(task.title)
                            .font(.system(size: 8.5, weight: .medium))
                            .foregroundColor(task.isCompleted ? .secondary : .primary)
                            .strikethrough(task.isCompleted)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 3)
                    .padding(.vertical, 1.5)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(catColor.opacity(task.isCompleted ? 0.08 : 0.16))
                    .cornerRadius(3)
                }

                if tasks.count > maxVisibleTasks {
                    Text("+\(tasks.count - maxVisibleTasks) ещё")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundColor(.secondary)
                        .padding(.leading, 2)
                }

                Spacer(minLength: 0)
            }
            .padding(4)
            .frame(maxWidth: .infinity, minHeight: 76, maxHeight: 76, alignment: .topLeading)
            .background(cellBackground)
            .cornerRadius(8)
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(borderColor, lineWidth: isSelected || highlight != nil ? 1.5 : 1)
            )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Mini Window / Bottom Sheet for Selected Day
public struct DayDetailSheet: View {
    @Environment(\.presentationMode) var presentationMode
    let date: Date
    @ObservedObject var taskManager: TaskManager
    var initialCategoryId: String = "all"

    @State private var isEditingHighlight: Bool = false
    @State private var highlightTitle: String = ""
    @State private var highlightColor: Color = Color(hex: "#EF4444") ?? .red
    @State private var isShowingAddTask: Bool = false
    @State private var isShowingCopySheet: Bool = false
    @State private var taskToEdit: TaskItem? = nil

    private var formattedTitle: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ru_RU")
        formatter.dateFormat = "EEEE, d MMMM yyyy"
        let str = formatter.string(from: date)
        return str.prefix(1).capitalized + str.dropFirst()
    }

    private var dayTasks: [TaskItem] {
        taskManager.tasks(for: date, categoryId: initialCategoryId)
    }

    private var currentHighlight: DayHighlight? {
        taskManager.highlight(for: date)
    }

    public var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 14) {
                    // Highlight / Event Section
                    dayHighlightCard

                    // Permanent Courses for this weekday
                    let courses = taskManager.courseBlocks(for: date)
                    if !courses.isEmpty {
                        dayCoursesCard(courses: courses)
                    }

                    // Tasks Section (just like main screen)
                    tasksSection
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .background(Color(UIColor.systemGroupedBackground).ignoresSafeArea())
            .navigationTitle(formattedTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Закрыть") {
                        presentationMode.wrappedValue.dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    HStack(spacing: 10) {
                        if !dayTasks.isEmpty {
                            Button(action: {
                                isShowingCopySheet = true
                            }) {
                                Image(systemName: "doc.on.doc")
                                    .font(.system(size: 14, weight: .semibold))
                            }
                        }

                        Button(action: {
                            isShowingAddTask = true
                        }) {
                            HStack(spacing: 4) {
                                Image(systemName: "plus.circle.fill")
                                Text("Задача")
                            }
                            .font(.system(size: 14, weight: .bold))
                        }
                    }
                }
            }
            .sheet(isPresented: $isShowingAddTask) {
                AddTaskView(taskManager: taskManager, initialDate: date)
            }
            .sheet(isPresented: $isShowingCopySheet) {
                CopyScheduleSheet(taskManager: taskManager, sourceDate: date)
            }
            .sheet(item: $taskToEdit) { task in
                AddTaskView(taskManager: taskManager, initialDate: task.dueDate, editingTask: task)
            }
            .onAppear {
                if let existing = currentHighlight {
                    highlightTitle = existing.title
                    highlightColor = existing.color
                }
            }
        }
    }

    // MARK: - Highlight Card
    private var dayHighlightCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            if isEditingHighlight {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Image(systemName: "paintbrush.fill")
                            .foregroundColor(highlightColor)
                        Text("Отметить этот день")
                            .font(.system(size: 15, weight: .bold))
                        Spacer()
                    }

                    TextField("Название события (напр. Новый год)", text: $highlightTitle)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 15))

                    // Preset Colors + System ColorPicker for ANY color
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Выбери цвет:")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(.secondary)

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 10) {
                                ForEach(DayHighlight.presetColors, id: \.hex) { preset in
                                    let c = Color(hex: preset.hex) ?? .red
                                    let isChosen = highlightColor.toHex().uppercased() == preset.hex.uppercased()
                                    Button(action: {
                                        highlightColor = c
                                    }) {
                                        Circle()
                                            .fill(c)
                                            .frame(width: 30, height: 30)
                                            .overlay(
                                                Circle()
                                                    .stroke(Color.primary, lineWidth: isChosen ? 2.5 : 0)
                                                    .padding(-2)
                                            )
                                            .overlay(
                                                Image(systemName: "checkmark")
                                                    .font(.system(size: 12, weight: .bold))
                                                    .foregroundColor(.white)
                                                    .opacity(isChosen ? 1 : 0)
                                            )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.vertical, 4)
                            .padding(.horizontal, 2)
                        }

                        ColorPicker("Или выбери любой другой цвет", selection: $highlightColor, supportsOpacity: false)
                            .font(.system(size: 13, weight: .medium))
                    }

                    HStack(spacing: 10) {
                        Button("Отмена") {
                            withAnimation {
                                isEditingHighlight = false
                            }
                        }
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Color(UIColor.secondarySystemBackground))
                        .cornerRadius(10)

                        Button("Сохранить") {
                            let generator = UINotificationFeedbackGenerator()
                            generator.notificationOccurred(.success)
                            withAnimation {
                                taskManager.setHighlight(
                                    for: date,
                                    title: highlightTitle,
                                    colorHex: highlightColor.toHex()
                                )
                                isEditingHighlight = false
                            }
                        }
                        .disabled(highlightTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(highlightTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? Color.gray : highlightColor)
                        .cornerRadius(10)
                    }
                }
            } else if let mark = currentHighlight {
                HStack(spacing: 12) {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(mark.color)
                        .frame(width: 6, height: 38)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Событие дня")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.secondary)
                        Text(mark.title)
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(.primary)
                    }

                    Spacer()

                    Button(action: {
                        highlightTitle = mark.title
                        highlightColor = mark.color
                        withAnimation {
                            isEditingHighlight = true
                        }
                    }) {
                        Image(systemName: "pencil")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(mark.color)
                            .frame(width: 32, height: 32)
                            .background(mark.color.opacity(0.14))
                            .clipShape(Circle())
                    }

                    Button(action: {
                        withAnimation {
                            taskManager.removeHighlight(for: date)
                            highlightTitle = ""
                        }
                    }) {
                        Image(systemName: "trash")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.red)
                            .frame(width: 32, height: 32)
                            .background(Color.red.opacity(0.12))
                            .clipShape(Circle())
                    }
                }
            } else {
                Button(action: {
                    highlightTitle = ""
                    withAnimation {
                        isEditingHighlight = true
                    }
                }) {
                    HStack(spacing: 10) {
                        Image(systemName: "paintbrush.pointed.fill")
                            .font(.system(size: 15))
                            .foregroundColor(.accentColor)
                        Text("Выделить этот день цветом и отметить событие")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.primary)
                        Spacer()
                        Image(systemName: "plus")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.accentColor)
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .background(
            Group {
                if let mark = currentHighlight, !isEditingHighlight {
                    mark.color.opacity(0.12)
                } else {
                    Color(UIColor.systemBackground)
                }
            }
        )
        .cornerRadius(14)
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(currentHighlight != nil && !isEditingHighlight ? (currentHighlight?.color.opacity(0.35) ?? Color.clear) : Color.clear, lineWidth: 1)
        )
    }

    private func dayCoursesCard(courses: [CourseBlock]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "clock.badge.checkmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(.accentColor)
                Text("Занятия по расписанию")
                    .font(.system(size: 13, weight: .bold))
                Spacer()
            }

            ForEach(courses) { block in
                let catColor = taskManager.categories.first(where: { $0.id == block.categoryId })?.color ?? .accentColor
                HStack(spacing: 8) {
                    Circle()
                        .fill(catColor)
                        .frame(width: 7, height: 7)
                    Text(block.timeRangeString)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(catColor)
                    Text(block.title)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.primary)
                    Spacer()
                }
            }
        }
        .padding(12)
        .background(Color(UIColor.systemBackground))
        .cornerRadius(14)
    }

    // MARK: - Tasks List Card (same TaskRowView as main screen)
    private var tasksSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Задачи на этот день")
                    .font(.system(size: 15, weight: .bold))
                Spacer()
                if !dayTasks.isEmpty {
                    let done = dayTasks.filter { $0.isCompleted }.count
                    Text("\(done)/\(dayTasks.count) готово")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.secondary)
                }
            }
            .padding(.horizontal, 4)

            if dayTasks.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "tray")
                        .font(.system(size: 32))
                        .foregroundColor(.secondary.opacity(0.5))
                    Text("На этот день задач нет")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(.secondary)

                    Button(action: {
                        isShowingAddTask = true
                    }) {
                        HStack(spacing: 6) {
                            Image(systemName: "plus")
                            Text("Добавить задачу")
                        }
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 9)
                        .background(Color.accentColor)
                        .clipShape(Capsule())
                    }
                    .padding(.top, 2)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
                .background(Color(UIColor.systemBackground))
                .cornerRadius(14)
            } else {
                VStack(spacing: 10) {
                    ForEach(dayTasks) { task in
                        TaskRowView(
                            task: task,
                            taskManager: taskManager,
                            onToggle: {
                                taskManager.toggleTaskCompletion(task)
                            },
                            onEdit: {
                                taskToEdit = task
                            }
                        )
                        .contextMenu {
                            Button {
                                taskToEdit = task
                            } label: {
                                Label("Редактировать", systemImage: "pencil")
                            }

                            Button {
                                withAnimation {
                                    taskManager.moveTaskToBacklog(task)
                                }
                            } label: {
                                Label("Убрать в «Без даты»", systemImage: "tray.full")
                            }

                            Button(role: .destructive) {
                                withAnimation {
                                    taskManager.deleteTask(task)
                                }
                            } label: {
                                Label("Удалить", systemImage: "trash")
                            }
                        }
                    }
                }
            }
        }
    }
}
