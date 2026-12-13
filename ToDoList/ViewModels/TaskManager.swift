import Foundation
import Combine
import WidgetKit

public struct HeatmapDayCell: Identifiable {
    public let id: String
    public let date: Date
    public let count: Int
    public let isFuture: Bool
}

public class TaskManager: ObservableObject {
    @Published public var tasks: [TaskItem] = [] {
        didSet {
            saveTasks()
            syncToWidget()
            onLocalDataChanged()
        }
    }

    @Published public var dayHighlights: [DayHighlight] = [] {
        didSet {
            saveDayHighlights()
            onLocalDataChanged()
        }
    }

    @Published public var courseBlocks: [CourseBlock] = [] {
        didSet {
            saveCourseBlocks()
            onLocalDataChanged()
        }
    }

    @Published public var categories: [TaskCategory] = TaskCategory.defaults {
        didSet {
            saveCategories()
            onLocalDataChanged()
        }
    }

    private let storageKey = "TodoList_UserTasks_Storage_v1"
    private let dayHighlightsStorageKey = "TodoList_DayHighlights_v1"
    private let courseBlocksStorageKey = "TodoList_CourseBlocks_v1"
    private let categoriesStorageKey = "TodoList_Categories_v1"
    private let localUpdatedAtKey = "TodoList_LocalUpdatedAt_v1"
    private let widgetSuiteName = "group.com.user.todolist"
    private let widgetStorageKey = "widget_today_tasks"
    private let calendar = Calendar.current

    private var isInitialLoadFinished: Bool = false
    private var isApplyingCloudData: Bool = false
    private var pendingPushWorkItem: DispatchWorkItem? = nil

    public init() {
        loadCategories()
        loadTasks()
        loadDayHighlights()
        loadCourseBlocks()
        isInitialLoadFinished = true
        NotificationManager.shared.requestAuthorization()
        NotificationManager.shared.cancelLegacyEveningNotifications()
        syncToWidget()
        syncIfNeededOnActive()
    }

    // MARK: - Filter by Date and Category
    public func tasks(for date: Date, categoryId: String = "all") -> [TaskItem] {
        tasks.filter { task in
            guard !task.isUnscheduled else { return false }
            let isSameDay = calendar.isDate(task.dueDate, inSameDayAs: date)
            let matchesCategory = (categoryId == "all" || task.categoryId == categoryId)
            return isSameDay && matchesCategory
        }
        .sorted { (task1, task2) -> Bool in
            if task1.isCompleted != task2.isCompleted {
                return !task1.isCompleted
            }
            return task1.dueDate < task2.dueDate
        }
    }

    public func pendingTasksCount(for date: Date) -> Int {
        tasks.filter { !$0.isUnscheduled && calendar.isDate($0.dueDate, inSameDayAs: date) && !$0.isCompleted }.count
    }

    public func totalTasksCount(for date: Date) -> Int {
        tasks.filter { !$0.isUnscheduled && calendar.isDate($0.dueDate, inSameDayAs: date) }.count
    }

    public func completedTasksCount(for date: Date) -> Int {
        tasks.filter { !$0.isUnscheduled && calendar.isDate($0.dueDate, inSameDayAs: date) && $0.isCompleted }.count
    }

    public func hasTasks(for date: Date) -> Bool {
        tasks.contains { !$0.isUnscheduled && calendar.isDate($0.dueDate, inSameDayAs: date) }
    }

    public func weekDays(for referenceDate: Date) -> [Date] {
        guard let weekInterval = calendar.dateInterval(of: .weekOfYear, for: referenceDate) else {
            return []
        }
        return (0..<7).compactMap { offset in
            calendar.date(byAdding: .day, value: offset, to: weekInterval.start)
        }
    }

    // MARK: - Backlog (Tasks without a date)
    public func unscheduledTasks(categoryId: String = "all") -> [TaskItem] {
        tasks.filter { task in
            task.isUnscheduled && (categoryId == "all" || task.categoryId == categoryId)
        }
        .sorted { (t1, t2) -> Bool in
            if t1.isCompleted != t2.isCompleted {
                return !t1.isCompleted
            }
            return t1.createdAt > t2.createdAt
        }
    }

    public var pendingUnscheduledCount: Int {
        tasks.filter { $0.isUnscheduled && !$0.isCompleted }.count
    }

    public func scheduleTask(_ task: TaskItem, on date: Date) {
        guard let index = tasks.firstIndex(where: { $0.id == task.id }) else { return }
        let hour = calendar.component(.hour, from: tasks[index].dueDate)
        let minute = calendar.component(.minute, from: tasks[index].dueDate)
        let targetDate = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: date) ?? date

        tasks[index].isUnscheduled = false
        tasks[index].dueDate = targetDate
        if tasks[index].hasReminder {
            tasks[index].reminderDate = targetDate
            NotificationManager.shared.scheduleNotification(for: tasks[index])
        }
    }

    public func moveTaskToBacklog(_ task: TaskItem) {
        guard let index = tasks.firstIndex(where: { $0.id == task.id }) else { return }
        tasks[index].isUnscheduled = true
        tasks[index].hasReminder = false
        tasks[index].recurrence = .none
        NotificationManager.shared.cancelNotification(for: tasks[index])
    }

    // MARK: - Overdue Tasks (Прошлые невыполненные)
    public func overdueTasks() -> [TaskItem] {
        let startOfToday = calendar.startOfDay(for: Date())
        return tasks.filter { !$0.isUnscheduled && !$0.isCompleted && $0.dueDate < startOfToday }
            .sorted { $0.dueDate < $1.dueDate }
    }

    public func rolloverOverdueTasksToToday() {
        let now = Date()
        let startOfToday = calendar.startOfDay(for: now)
        for i in 0..<tasks.count {
            if !tasks[i].isUnscheduled && !tasks[i].isCompleted && tasks[i].dueDate < startOfToday {
                let hour = calendar.component(.hour, from: tasks[i].dueDate)
                let minute = calendar.component(.minute, from: tasks[i].dueDate)
                if let newDate = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: now) {
                    tasks[i].dueDate = newDate
                    if tasks[i].hasReminder {
                        tasks[i].reminderDate = newDate
                        NotificationManager.shared.scheduleNotification(for: tasks[i])
                    }
                }
            }
        }
    }

    // MARK: - Task Mutations
    public func addTask(
        title: String,
        notes: String,
        dueDate: Date,
        priority: TaskPriority,
        hasReminder: Bool = false,
        reminderDate: Date? = nil,
        recurrence: RecurrenceRule = .none,
        categoryId: String = "russian",
        subtasks: [SubTask] = [],
        isUnscheduled: Bool = false
    ) {
        let newTask = TaskItem(
            title: title.trimmingCharacters(in: .whitespacesAndNewlines),
            notes: notes.trimmingCharacters(in: .whitespacesAndNewlines),
            dueDate: dueDate,
            priority: priority,
            hasReminder: isUnscheduled ? false : hasReminder,
            reminderDate: isUnscheduled ? nil : reminderDate,
            recurrence: isUnscheduled ? .none : recurrence,
            categoryId: categoryId,
            subtasks: subtasks,
            isUnscheduled: isUnscheduled
        )
        tasks.append(newTask)
        if newTask.hasReminder && !newTask.isUnscheduled {
            NotificationManager.shared.scheduleNotification(for: newTask)
        }
    }

    public func toggleTaskCompletion(_ task: TaskItem) {
        guard let index = tasks.firstIndex(where: { $0.id == task.id }) else { return }

        let willBeCompleted = !tasks[index].isCompleted
        tasks[index].isCompleted = willBeCompleted

        let updated = tasks[index]
        if willBeCompleted {
            NotificationManager.shared.cancelNotification(for: updated)
            if updated.recurrence != .none {
                createNextRecurrence(for: updated)
            }
        } else if updated.hasReminder {
            NotificationManager.shared.scheduleNotification(for: updated)
        }
    }

    private func createNextRecurrence(for task: TaskItem) {
        var nextDate: Date? = nil
        let currentDueDate = task.dueDate

        switch task.recurrence {
        case .none:
            return
        case .daily:
            nextDate = calendar.date(byAdding: .day, value: 1, to: currentDueDate)
        case .weekdays:
            var testDate = calendar.date(byAdding: .day, value: 1, to: currentDueDate) ?? currentDueDate
            while calendar.isDateInWeekend(testDate) {
                testDate = calendar.date(byAdding: .day, value: 1, to: testDate) ?? testDate
            }
            nextDate = testDate
        case .weekly:
            nextDate = calendar.date(byAdding: .day, value: 7, to: currentDueDate)
        case .monthly:
            nextDate = calendar.date(byAdding: .month, value: 1, to: currentDueDate)
        }

        if let validNextDate = nextDate {
            let resetSubtasks = task.subtasks.map { SubTask(id: UUID(), title: $0.title, isCompleted: false) }
            var nextReminder: Date? = nil
            if task.hasReminder, let oldReminder = task.reminderDate {
                let interval = oldReminder.timeIntervalSince(task.dueDate)
                nextReminder = validNextDate.addingTimeInterval(interval)
            }

            let nextTask = TaskItem(
                id: UUID(),
                title: task.title,
                notes: task.notes,
                dueDate: validNextDate,
                isCompleted: false,
                priority: task.priority,
                createdAt: Date(),
                hasReminder: task.hasReminder,
                reminderDate: nextReminder,
                recurrence: task.recurrence,
                categoryId: task.categoryId,
                subtasks: resetSubtasks
            )
            tasks.append(nextTask)
            if nextTask.hasReminder {
                NotificationManager.shared.scheduleNotification(for: nextTask)
            }
        }
    }

    public func toggleSubtask(taskId: UUID, subtaskId: UUID) {
        guard let taskIndex = tasks.firstIndex(where: { $0.id == taskId }) else { return }
        if let subIndex = tasks[taskIndex].subtasks.firstIndex(where: { $0.id == subtaskId }) {
            tasks[taskIndex].subtasks[subIndex].isCompleted.toggle()
        }
    }

    public func deleteTask(_ task: TaskItem) {
        NotificationManager.shared.cancelNotification(for: task)
        tasks.removeAll { $0.id == task.id }
    }

    public func deleteTask(withId id: UUID) {
        NotificationManager.shared.cancelNotification(withId: id)
        tasks.removeAll { $0.id == id }
    }

    public func updateTask(_ updatedTask: TaskItem) {
        if let index = tasks.firstIndex(where: { $0.id == updatedTask.id }) {
            tasks[index] = updatedTask
            if updatedTask.isCompleted {
                NotificationManager.shared.cancelNotification(for: updatedTask)
            } else if updatedTask.hasReminder {
                NotificationManager.shared.scheduleNotification(for: updatedTask)
            } else {
                NotificationManager.shared.cancelNotification(for: updatedTask)
            }
        }
    }

    // MARK: - Quick Fill: Recent Titles per Category
    public func recentTitles(for categoryId: String, limit: Int = 4) -> [String] {
        let filtered = tasks
            .filter { $0.categoryId == categoryId }
            .sorted { $0.createdAt > $1.createdAt }
        var seen = Set<String>()
        var result: [String] = []
        for task in filtered {
            let t = task.title.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !t.isEmpty, !seen.contains(t) else { continue }
            seen.insert(t)
            result.append(t)
            if result.count >= limit { break }
        }
        return result
    }

    // MARK: - Day Highlights (Calendar Events)
    public func highlight(for date: Date) -> DayHighlight? {
        let key = DayHighlight.dayKey(for: date)
        return dayHighlights.first { $0.id == key }
    }

    public func setHighlight(for date: Date, title: String, colorHex: String) {
        let key = DayHighlight.dayKey(for: date)
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            removeHighlight(for: date)
            return
        }
        let item = DayHighlight(id: key, title: trimmed, colorHex: colorHex)
        if let index = dayHighlights.firstIndex(where: { $0.id == key }) {
            dayHighlights[index] = item
        } else {
            dayHighlights.append(item)
        }
    }

    public func removeHighlight(for date: Date) {
        let key = DayHighlight.dayKey(for: date)
        dayHighlights.removeAll { $0.id == key }
    }

    public func highlights(inMonthOf referenceDate: Date) -> [DayHighlight] {
        dayHighlights.filter { item in
            guard let date = item.date else { return false }
            return calendar.isDate(date, equalTo: referenceDate, toGranularity: .month)
        }
        .sorted { $0.id < $1.id }
    }

    // MARK: - Copy Day / Week
    @discardableResult
    public func copyDayTasks(from sourceDate: Date, to targetDate: Date, includeCompleted: Bool = true) -> Int {
        let sourceTasks = tasks(for: sourceDate).filter { includeCompleted || !$0.isCompleted }
        guard !sourceTasks.isEmpty else { return 0 }

        var copiedCount = 0
        for item in sourceTasks {
            let hour = calendar.component(.hour, from: item.dueDate)
            let minute = calendar.component(.minute, from: item.dueDate)
            let newDue = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: targetDate) ?? targetDate
            let resetSubtasks = item.subtasks.map { SubTask(id: UUID(), title: $0.title, isCompleted: false) }

            let cloned = TaskItem(
                id: UUID(),
                title: item.title,
                notes: item.notes,
                dueDate: newDue,
                isCompleted: false,
                priority: item.priority,
                createdAt: Date(),
                hasReminder: false,
                reminderDate: nil,
                recurrence: item.recurrence,
                categoryId: item.categoryId,
                subtasks: resetSubtasks,
                isUnscheduled: false
            )
            tasks.append(cloned)
            copiedCount += 1
        }
        return copiedCount
    }

    @discardableResult
    public func copyWeekTasks(from sourceReferenceDate: Date, weeksOffset: Int = 1) -> Int {
        let sourceDays = weekDays(for: sourceReferenceDate)
        var totalCopied = 0
        for day in sourceDays {
            if let targetDay = calendar.date(byAdding: .day, value: 7 * weeksOffset, to: day) {
                totalCopied += copyDayTasks(from: day, to: targetDay, includeCompleted: true)
            }
        }
        return totalCopied
    }

    // MARK: - Permanent Course Blocks (Schedule)
    public func courseBlocks(forWeekday weekday: Int) -> [CourseBlock] {
        courseBlocks
            .filter { $0.weekday == weekday }
            .sorted { $0.startTotalMinutes < $1.startTotalMinutes }
    }

    public func courseBlocks(for date: Date) -> [CourseBlock] {
        let weekday = calendar.component(.weekday, from: date)
        return courseBlocks(forWeekday: weekday)
    }

    public func addCourseBlock(_ block: CourseBlock) {
        courseBlocks.append(block)
    }

    public func updateCourseBlock(_ block: CourseBlock) {
        if let idx = courseBlocks.firstIndex(where: { $0.id == block.id }) {
            courseBlocks[idx] = block
        }
    }

    public func deleteCourseBlock(_ block: CourseBlock) {
        courseBlocks.removeAll { $0.id == block.id }
    }

    // MARK: - Category Editor Mutations
    public func addCategory(name: String, icon: String, colorHex: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let newCat = TaskCategory(
            id: "cat_\(UUID().uuidString.prefix(8))",
            name: trimmed,
            icon: icon,
            colorHex: colorHex
        )
        categories.append(newCat)
    }

    public func updateCategory(_ updated: TaskCategory) {
        guard updated.id != "all",
              let idx = categories.firstIndex(where: { $0.id == updated.id }) else { return }
        categories[idx] = updated
    }

    public func deleteCategory(_ category: TaskCategory) {
        guard category.id != "all" else { return }
        let remaining = categories.filter { $0.id != "all" && $0.id != category.id }
        guard let fallbackId = remaining.first?.id else { return }

        // Reassign existing tasks & course blocks so no data is lost
        for i in 0..<tasks.count where tasks[i].categoryId == category.id {
            tasks[i].categoryId = fallbackId
        }
        for i in 0..<courseBlocks.count where courseBlocks[i].categoryId == category.id {
            courseBlocks[i].categoryId = fallbackId
        }
        categories.removeAll { $0.id == category.id }
    }

    // MARK: - Search
    public func searchTasks(query: String) -> [TaskItem] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return [] }
        return tasks.filter {
            $0.title.lowercased().contains(q) ||
            $0.notes.lowercased().contains(q) ||
            $0.subtasks.contains { $0.title.lowercased().contains(q) }
        }
        .sorted { $0.dueDate > $1.dueDate }
    }

    // MARK: - Streak & Productivity Stats
    public var streakCount: Int {
        var streak = 0
        var checkDate = calendar.startOfDay(for: Date())

        let todayTasks = tasks.filter { !$0.isUnscheduled && calendar.isDate($0.dueDate, inSameDayAs: checkDate) }
        let hasCompletedToday = todayTasks.contains { $0.isCompleted }

        if hasCompletedToday {
            streak += 1
            guard let yesterday = calendar.date(byAdding: .day, value: -1, to: checkDate) else { return streak }
            checkDate = yesterday
        } else {
            guard let yesterday = calendar.date(byAdding: .day, value: -1, to: checkDate) else { return 0 }
            checkDate = yesterday
        }

        for _ in 0..<365 {
            let dayTasks = tasks.filter { !$0.isUnscheduled && calendar.isDate($0.dueDate, inSameDayAs: checkDate) }
            if dayTasks.contains(where: { $0.isCompleted }) {
                streak += 1
                guard let prev = calendar.date(byAdding: .day, value: -1, to: checkDate) else { break }
                checkDate = prev
            } else {
                break
            }
        }
        return streak
    }

    public var totalCompletedEver: Int {
        tasks.filter { $0.isCompleted }.count
    }

    public var overallCompletionRate: Double {
        guard !tasks.isEmpty else { return 0.0 }
        return Double(totalCompletedEver) / Double(tasks.count)
    }

    public func completedStatsForLast7Days() -> [(dayName: String, count: Int, date: Date)] {
        let today = calendar.startOfDay(for: Date())
        var results: [(dayName: String, count: Int, date: Date)] = []

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ru_RU")
        formatter.dateFormat = "EE"

        for offset in (0..<7).reversed() {
            if let date = calendar.date(byAdding: .day, value: -offset, to: today) {
                let count = tasks.filter {
                    !$0.isUnscheduled && calendar.isDate($0.dueDate, inSameDayAs: date) && $0.isCompleted
                }.count
                let dayName = formatter.string(from: date).capitalized
                results.append((dayName: dayName, count: count, date: date))
            }
        }
        return results
    }

    public func yearlyHeatmapWeeks(weeks: Int = 52) -> [[HeatmapDayCell]] {
        var ruCal = calendar
        ruCal.firstWeekday = 2 // Понедельник
        let today = ruCal.startOfDay(for: Date())

        guard let currentWeekInterval = ruCal.dateInterval(of: .weekOfYear, for: today),
              let firstWeekStart = ruCal.date(byAdding: .day, value: -7 * (weeks - 1), to: currentWeekInterval.start) else {
            return []
        }

        // Pre-count completed scheduled tasks per day key
        var countsByDay: [String: Int] = [:]
        for task in tasks where task.isCompleted && !task.isUnscheduled {
            let key = DayHighlight.dayKey(for: task.dueDate)
            countsByDay[key, default: 0] += 1
        }

        var columns: [[HeatmapDayCell]] = []
        for w in 0..<weeks {
            var weekCells: [HeatmapDayCell] = []
            for d in 0..<7 {
                if let date = ruCal.date(byAdding: .day, value: w * 7 + d, to: firstWeekStart) {
                    let key = DayHighlight.dayKey(for: date)
                    let isFuture = date > today
                    let count = isFuture ? 0 : (countsByDay[key] ?? 0)
                    weekCells.append(HeatmapDayCell(id: key, date: date, count: count, isFuture: isFuture))
                }
            }
            columns.append(weekCells)
        }
        return columns
    }

    public func completedStatsByCategory() -> [(category: TaskCategory, completed: Int, total: Int)] {
        categories.filter { $0.id != "all" }.map { cat in
            let catTasks = tasks.filter { $0.categoryId == cat.id }
            let completed = catTasks.filter { $0.isCompleted }.count
            return (category: cat, completed: completed, total: catTasks.count)
        }
        .filter { $0.total > 0 }
        .sorted { $0.completed > $1.completed }
    }

    // MARK: - JSON Export
    public func exportTasksJSON() -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .prettyPrinted
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(tasks),
           let str = String(data: data, encoding: .utf8) {
            return str
        }
        return "[]"
    }

    // MARK: - Widget Synchronization
    public func syncToWidget() {
        let today = Date()
        var dayTasks = tasks(for: today)
        // If no tasks specifically today, show upcoming uncompleted tasks so widget is never blank
        if dayTasks.isEmpty {
            dayTasks = tasks.filter { !$0.isCompleted }.sorted { $0.dueDate < $1.dueDate }
        }
        if dayTasks.isEmpty {
            dayTasks = tasks.sorted { $0.dueDate > $1.dueDate }
        }

        let widgetItems = dayTasks.prefix(8).map {
            WidgetTaskItem(
                id: $0.id.uuidString,
                title: $0.title,
                isCompleted: $0.isCompleted,
                priority: $0.priority.rawValue
            )
        }

        let suites = discoverSuites()

        if let tasksData = try? JSONEncoder().encode(widgetItems) {
            for suite in suites {
                if let groupDefaults = UserDefaults(suiteName: suite) {
                    groupDefaults.set(tasksData, forKey: widgetStorageKey)
                    groupDefaults.synchronize()
                }
                if let containerURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: suite) {
                    try? tasksData.write(to: containerURL.appendingPathComponent("widget_tasks.json"))
                }
            }
            UserDefaults.standard.set(tasksData, forKey: widgetStorageKey)
        }

        WidgetCenter.shared.reloadAllTimelines()
    }

    private func discoverSuites() -> [String] {
        var suites = [
            "group.com.user.todolist",
            "group.com.user.todolist.widget"
        ]
        if let bundleId = Bundle.main.bundleIdentifier {
            suites.append("group.\(bundleId)")
            let cleanId = bundleId.replacingOccurrences(of: ".widget", with: "")
            suites.append("group.\(cleanId)")
        }

        if let path = Bundle.main.path(forResource: "embedded", ofType: "mobileprovision"),
           let data = try? Data(contentsOf: URL(fileURLWithPath: path)),
           let content = String(data: data, encoding: .isoLatin1) {
            if let range = content.range(of: "<key>com.apple.security.application-groups</key>") {
                let sub = content[range.upperBound...]
                if let endRange = sub.range(of: "</array>") {
                    let arrayContent = String(sub[..<endRange.lowerBound])
                    let pattern = "<string>(.*?)</string>"
                    if let regex = try? NSRegularExpression(pattern: pattern) {
                        let nsStr = arrayContent as NSString
                        let matches = regex.matches(in: arrayContent, range: NSRange(location: 0, length: nsStr.length))
                        for match in matches {
                            if match.numberOfRanges > 1 {
                                let groupName = nsStr.substring(with: match.range(at: 1))
                                if !suites.contains(groupName) {
                                    suites.insert(groupName, at: 0)
                                }
                            }
                        }
                    }
                }
            }
        }
        return suites
    }

    // MARK: - Persistence (SAFE FOR UPDATES)
    private func saveTasks() {
        if let encoded = try? JSONEncoder().encode(tasks) {
            UserDefaults.standard.set(encoded, forKey: storageKey)
        }
    }

    private func loadTasks() {
        // ALWAYS keep user's existing tasks intact upon app update
        if let savedData = UserDefaults.standard.data(forKey: storageKey),
           let decoded = try? JSONDecoder().decode([TaskItem].self, from: savedData) {
            let validIds = Set(categories.map { $0.id })
            let fallbackId = categories.first(where: { $0.id != "all" })?.id ?? "russian"
            self.tasks = decoded.map { task in
                var t = task
                if !validIds.contains(t.categoryId) {
                    t.categoryId = fallbackId
                }
                return t
            }
            return
        }

        // ONLY on the very first install when nothing was saved yet
        loadInitialSampleTasks()
    }

    // MARK: - Cloud Sync (iPhone <-> PC via Firebase)
    private var localUpdatedAt: TimeInterval {
        get { UserDefaults.standard.double(forKey: localUpdatedAtKey) }
        set { UserDefaults.standard.set(newValue, forKey: localUpdatedAtKey) }
    }

    private func onLocalDataChanged() {
        guard isInitialLoadFinished, !isApplyingCloudData else { return }
        localUpdatedAt = Date().timeIntervalSince1970

        let cloud = CloudSyncService.shared
        guard cloud.autoSyncEnabled, cloud.isConfigured else { return }

        pendingPushWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.pushToCloud()
        }
        pendingPushWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0, execute: work)
    }

    public func syncIfNeededOnActive() {
        let cloud = CloudSyncService.shared
        guard cloud.autoSyncEnabled, cloud.isConfigured else { return }
        syncWithCloud()
    }

    public func syncWithCloud() {
        let cloud = CloudSyncService.shared
        guard cloud.isConfigured else { return }

        cloud.pull { [weak self] result in
            guard let self = self else { return }
            switch result {
            case .success(let remotePayload):
                if let remote = remotePayload {
                    if remote.updatedAt > self.localUpdatedAt + 0.5 {
                        self.applyCloudPayload(remote)
                    } else if self.localUpdatedAt > remote.updatedAt + 0.5 {
                        self.pushToCloud()
                    }
                } else {
                    // Empty cloud room -> upload current local state
                    self.pushToCloud()
                }
            case .failure:
                break
            }
        }
    }

    public func pushToCloud(completion: ((Bool) -> Void)? = nil) {
        let now = Date().timeIntervalSince1970
        if localUpdatedAt == 0 {
            localUpdatedAt = now
        }
        let payload = CloudSyncPayload(
            updatedAt: localUpdatedAt,
            deviceName: "iPhone",
            tasks: tasks,
            dayHighlights: dayHighlights,
            courseBlocks: courseBlocks,
            categories: categories
        )
        CloudSyncService.shared.push(payload: payload) { result in
            switch result {
            case .success:
                completion?(true)
            case .failure:
                completion?(false)
            }
        }
    }

    public func forcePullFromCloud(completion: ((Bool) -> Void)? = nil) {
        CloudSyncService.shared.pull { [weak self] result in
            guard let self = self else { return }
            switch result {
            case .success(let remote):
                if let remote = remote {
                    self.applyCloudPayload(remote)
                    completion?(true)
                } else {
                    completion?(false)
                }
            case .failure:
                completion?(false)
            }
        }
    }

    private func applyCloudPayload(_ payload: CloudSyncPayload) {
        isApplyingCloudData = true
        defer { isApplyingCloudData = false }

        var newCategories = payload.categories.isEmpty ? TaskCategory.defaults : payload.categories
        if !newCategories.contains(where: { $0.id == "all" }) {
            newCategories.insert(TaskCategory.defaults[0], at: 0)
        }
        self.categories = newCategories

        let validIds = Set(newCategories.map { $0.id })
        let fallbackId = newCategories.first(where: { $0.id != "all" })?.id ?? "russian"
        self.tasks = payload.tasks.map { item in
            var t = item
            if !validIds.contains(t.categoryId) {
                t.categoryId = fallbackId
            }
            return t
        }
        self.dayHighlights = payload.dayHighlights
        self.courseBlocks = payload.courseBlocks
        self.localUpdatedAt = payload.updatedAt > 0 ? payload.updatedAt : Date().timeIntervalSince1970
    }

    private func saveCategories() {
        if let encoded = try? JSONEncoder().encode(categories) {
            UserDefaults.standard.set(encoded, forKey: categoriesStorageKey)
        }
    }

    private func loadCategories() {
        if let savedData = UserDefaults.standard.data(forKey: categoriesStorageKey),
           let decoded = try? JSONDecoder().decode([TaskCategory].self, from: savedData),
           !decoded.isEmpty {
            var loaded = decoded
            if !loaded.contains(where: { $0.id == "all" }) {
                loaded.insert(TaskCategory.defaults[0], at: 0)
            }
            self.categories = loaded
        } else {
            self.categories = TaskCategory.defaults
        }
    }

    private func saveCourseBlocks() {
        if let encoded = try? JSONEncoder().encode(courseBlocks) {
            UserDefaults.standard.set(encoded, forKey: courseBlocksStorageKey)
        }
    }

    private func loadCourseBlocks() {
        if let savedData = UserDefaults.standard.data(forKey: courseBlocksStorageKey),
           let decoded = try? JSONDecoder().decode([CourseBlock].self, from: savedData) {
            self.courseBlocks = decoded
        }
    }

    private func saveDayHighlights() {
        if let encoded = try? JSONEncoder().encode(dayHighlights) {
            UserDefaults.standard.set(encoded, forKey: dayHighlightsStorageKey)
        }
    }

    private func loadDayHighlights() {
        if let savedData = UserDefaults.standard.data(forKey: dayHighlightsStorageKey),
           let decoded = try? JSONDecoder().decode([DayHighlight].self, from: savedData) {
            self.dayHighlights = decoded
        }
    }

    private func loadInitialSampleTasks() {
        let today = Date()
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today) ?? today

        tasks = [
            TaskItem(
                title: "Повторить орфоэпический словник и паронимы",
                notes: "Пройтись по ударениям из кодификатора ЕГЭ.",
                dueDate: today,
                isCompleted: false,
                priority: .high,
                recurrence: .none,
                categoryId: "russian",
                subtasks: [
                    SubTask(title: "Задание 4 (Ударения)", isCompleted: true),
                    SubTask(title: "Задание 5 (Паронимы)", isCompleted: false)
                ]
            ),
            TaskItem(
                title: "Решить вариант по базовой математике",
                notes: "Потренировать вычисления с дробями и геометрию.",
                dueDate: today,
                isCompleted: false,
                priority: .medium,
                recurrence: .weekly,
                categoryId: "math"
            ),
            TaskItem(
                title: "Прочитать критическую статью к произведению",
                notes: "Выписать ключевые цитаты и аргументы для сочинения.",
                dueDate: tomorrow,
                isCompleted: false,
                priority: .medium,
                recurrence: .none,
                categoryId: "literature"
            ),
            TaskItem(
                title: "Повторить блок «Человек и общество»",
                notes: "Составить развёрнутый план и выписать определения.",
                dueDate: tomorrow,
                isCompleted: false,
                priority: .medium,
                recurrence: .weekly,
                categoryId: "social"
            ),
            TaskItem(
                title: "Подготовить план репортажа / эссе",
                notes: "Выбрать актуальную тему, тезисы и структуру материала.",
                dueDate: today,
                isCompleted: false,
                priority: .high,
                recurrence: .none,
                categoryId: "journalism"
            )
        ]
    }
}
