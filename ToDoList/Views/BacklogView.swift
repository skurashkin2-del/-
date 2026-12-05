import SwiftUI

public struct BacklogView: View {
    @ObservedObject var taskManager: TaskManager

    @State private var selectedCategoryId: String = "all"
    @State private var isShowingAddTask: Bool = false
    @State private var taskToEdit: TaskItem? = nil
    @State private var taskToSchedule: TaskItem? = nil

    public init(taskManager: TaskManager) {
        self.taskManager = taskManager
    }

    private var backlogTasks: [TaskItem] {
        taskManager.unscheduledTasks(categoryId: selectedCategoryId)
    }

    public var body: some View {
        NavigationView {
            ZStack {
                Color(UIColor.systemGroupedBackground)
                    .ignoresSafeArea()

                VStack(spacing: 0) {
                    // Category Filter Bar
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(taskManager.categories) { cat in
                                let isSelected = selectedCategoryId == cat.id
                                Button(action: {
                                    withAnimation(.spring(response: 0.25, dampingFraction: 0.7)) {
                                        selectedCategoryId = cat.id
                                    }
                                }) {
                                    HStack(spacing: 5) {
                                        Image(systemName: cat.icon)
                                            .font(.system(size: 11))
                                        Text(cat.name)
                                            .font(.system(size: 12, weight: .semibold))
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(isSelected ? cat.color : Color(UIColor.secondarySystemBackground))
                                    .foregroundColor(isSelected ? .white : .primary)
                                    .clipShape(Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                    }
                    .background(Color(UIColor.systemBackground))
                    .shadow(color: Color.black.opacity(0.04), radius: 4, x: 0, y: 2)

                    if backlogTasks.isEmpty {
                        VStack(spacing: 14) {
                            Spacer()
                            Image(systemName: "tray.full")
                                .font(.system(size: 52))
                                .foregroundColor(.secondary.opacity(0.45))
                            Text("Полочка «Без даты» пуста")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundColor(.primary)
                            Text("Сюда можно складывать задачи и идеи без привязки ко дню, а потом перекидывать их на нужную дату.")
                                .font(.system(size: 14))
                                .foregroundColor(.secondary)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 36)

                            Button(action: { isShowingAddTask = true }) {
                                HStack(spacing: 6) {
                                    Image(systemName: "plus")
                                    Text("Добавить в планы")
                                }
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(.white)
                                .padding(.horizontal, 20)
                                .padding(.vertical, 11)
                                .background(Color.accentColor)
                                .clipShape(Capsule())
                            }
                            .padding(.top, 4)
                            Spacer()
                            Spacer()
                        }
                    } else {
                        List {
                            ForEach(backlogTasks) { task in
                                VStack(spacing: 6) {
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

                                    HStack {
                                        Spacer()
                                        Button(action: {
                                            taskToSchedule = task
                                        }) {
                                            HStack(spacing: 5) {
                                                Image(systemName: "calendar.badge.plus")
                                                    .font(.system(size: 12, weight: .semibold))
                                                Text("Поставить на дату")
                                                    .font(.system(size: 12, weight: .semibold))
                                            }
                                            .foregroundColor(.accentColor)
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 5)
                                            .background(Color.accentColor.opacity(0.12))
                                            .clipShape(Capsule())
                                        }
                                        .buttonStyle(.plain)
                                    }
                                    .padding(.trailing, 4)
                                }
                                .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                                .listRowBackground(Color.clear)
                                .listRowSeparator(.hidden)
                                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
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
                        .listStyle(.plain)
                    }
                }
            }
            .navigationTitle("В планах (без даты)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: { isShowingAddTask = true }) {
                        Image(systemName: "plus.circle.fill")
                            .font(.system(size: 20))
                    }
                }
            }
            .sheet(isPresented: $isShowingAddTask) {
                AddTaskView(taskManager: taskManager, initialDate: Date(), initialUnscheduled: true)
            }
            .sheet(item: $taskToEdit) { task in
                AddTaskView(taskManager: taskManager, initialDate: task.dueDate, editingTask: task)
            }
            .sheet(item: $taskToSchedule) { task in
                ScheduleDatePickerSheet(task: task, taskManager: taskManager)
                    .presentationDetents([.medium])
                    .presentationDragIndicator(.visible)
            }
        }
    }
}

private struct ScheduleDatePickerSheet: View {
    @Environment(\.presentationMode) var presentationMode
    let task: TaskItem
    @ObservedObject var taskManager: TaskManager
    @State private var chosenDate: Date = Date()

    private let calendar = Calendar.current

    var body: some View {
        NavigationView {
            VStack(spacing: 16) {
                Text(task.title)
                    .font(.system(size: 16, weight: .bold))
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)

                // Quick date buttons
                HStack(spacing: 10) {
                    quickButton(title: "Сегодня", date: Date())
                    if let tomorrow = calendar.date(byAdding: .day, value: 1, to: Date()) {
                        quickButton(title: "Завтра", date: tomorrow)
                    }
                    if let nextWeek = calendar.date(byAdding: .day, value: 7, to: Date()) {
                        quickButton(title: "Через неделю", date: nextWeek)
                    }
                }
                .padding(.horizontal)

                DatePicker("Выбрать день и время", selection: $chosenDate, displayedComponents: [.date, .hourAndMinute])
                    .datePickerStyle(.graphical)
                    .padding(.horizontal)

                Spacer()
            }
            .padding(.top, 12)
            .navigationTitle("Перенести в календарь")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") { presentationMode.wrappedValue.dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Назначить") {
                        let generator = UINotificationFeedbackGenerator()
                        generator.notificationOccurred(.success)
                        taskManager.scheduleTask(task, on: chosenDate)
                        presentationMode.wrappedValue.dismiss()
                    }
                    .fontWeight(.bold)
                }
            }
        }
    }

    private func quickButton(title: String, date: Date) -> some View {
        Button(action: {
            let generator = UINotificationFeedbackGenerator()
            generator.notificationOccurred(.success)
            taskManager.scheduleTask(task, on: date)
            presentationMode.wrappedValue.dismiss()
        }) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity)
                .background(Color.accentColor.opacity(0.12))
                .foregroundColor(.accentColor)
                .clipShape(Capsule())
        }
    }
}
