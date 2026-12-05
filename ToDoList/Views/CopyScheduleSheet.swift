import SwiftUI

public struct CopyScheduleSheet: View {
    @Environment(\.presentationMode) var presentationMode
    @ObservedObject var taskManager: TaskManager
    let sourceDate: Date

    @State private var targetDate: Date = Date()
    @State private var includeCompleted: Bool = false
    @State private var resultBannerText: String? = nil

    private let calendar = Calendar.current

    public init(taskManager: TaskManager, sourceDate: Date) {
        self.taskManager = taskManager
        self.sourceDate = sourceDate
    }

    private var sourceDayTitle: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ru_RU")
        formatter.dateFormat = "d MMMM (EEEE)"
        return formatter.string(from: sourceDate)
    }

    private var sourceTasksCount: Int {
        taskManager.tasks(for: sourceDate).filter { includeCompleted || !$0.isCompleted }.count
    }

    public var body: some View {
        NavigationView {
            Form {
                Section(
                    header: Text("КОПИРОВАТЬ ДЕНЬ"),
                    footer: Text("Выбрано задач из \(sourceDayTitle): \(sourceTasksCount). Новые копии создадутся невыполненными с тем же временем и предметом.")
                ) {
                    Toggle("Включая уже выполненные", isOn: $includeCompleted)

                    DatePicker("Целевая дата", selection: $targetDate, displayedComponents: .date)
                        .datePickerStyle(.compact)

                    HStack(spacing: 8) {
                        quickTargetChip(title: "Завтра", offsetDays: 1, from: Date())
                        quickTargetChip(title: "Через неделю", offsetDays: 7, from: sourceDate)
                    }
                    .padding(.vertical, 4)

                    Button(action: copyDay) {
                        HStack {
                            Image(systemName: "doc.on.doc.fill")
                            Text("Скопировать задачи дня (\(sourceTasksCount))")
                                .fontWeight(.bold)
                        }
                        .frame(maxWidth: .infinity)
                        .foregroundColor(.white)
                        .padding(.vertical, 10)
                        .background(sourceTasksCount == 0 ? Color.gray : Color.accentColor)
                        .cornerRadius(10)
                    }
                    .buttonStyle(.plain)
                    .disabled(sourceTasksCount == 0)
                }

                Section(
                    header: Text("КОПИРОВАТЬ ВСЮ НЕДЕЛЮ"),
                    footer: Text("Переносит все задачи недели выбранного дня на следующую неделю (на те же дни недели).")
                ) {
                    Button(action: copyWeek) {
                        HStack {
                            Image(systemName: "calendar.badge.plus")
                            Text("Повторить всю неделю на следующую")
                                .fontWeight(.semibold)
                        }
                        .frame(maxWidth: .infinity)
                        .foregroundColor(.accentColor)
                        .padding(.vertical, 6)
                    }
                    .buttonStyle(.plain)
                }

                if let banner = resultBannerText {
                    Section {
                        HStack(spacing: 8) {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundColor(.green)
                            Text(banner)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(.green)
                        }
                    }
                }
            }
            .navigationTitle("Копирование расписания")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Готово") {
                        presentationMode.wrappedValue.dismiss()
                    }
                }
            }
            .onAppear {
                if let nextDay = calendar.date(byAdding: .day, value: 1, to: sourceDate) {
                    targetDate = nextDay
                }
            }
        }
    }

    private func quickTargetChip(title: String, offsetDays: Int, from base: Date) -> some View {
        Button(action: {
            if let d = calendar.date(byAdding: .day, value: offsetDays, to: base) {
                targetDate = d
            }
        }) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color.accentColor.opacity(0.12))
                .foregroundColor(.accentColor)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private func copyDay() {
        let count = taskManager.copyDayTasks(from: sourceDate, to: targetDate, includeCompleted: includeCompleted)
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(count > 0 ? .success : .warning)
        resultBannerText = count > 0 ? "Скопировано задач: \(count)" : "Нет задач для копирования"
    }

    private func copyWeek() {
        let count = taskManager.copyWeekTasks(from: sourceDate, weeksOffset: 1)
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(count > 0 ? .success : .warning)
        resultBannerText = count > 0 ? "Скопировано на следующую неделю: \(count) задач" : "На этой неделе нет задач"
    }
}
