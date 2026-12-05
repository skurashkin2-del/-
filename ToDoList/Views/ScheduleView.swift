import SwiftUI

public struct ScheduleView: View {
    @ObservedObject var taskManager: TaskManager
    @State private var isShowingAddBlock: Bool = false
    @State private var blockToEdit: CourseBlock? = nil
    @State private var defaultWeekdayForNew: Int = 2

    public init(taskManager: TaskManager) {
        self.taskManager = taskManager
    }

    public var body: some View {
        NavigationView {
            ZStack {
                Color(UIColor.systemGroupedBackground)
                    .ignoresSafeArea()

                if taskManager.courseBlocks.isEmpty {
                    VStack(spacing: 14) {
                        Spacer()
                        Image(systemName: "clock.badge.checkmark")
                            .font(.system(size: 54))
                            .foregroundColor(.secondary.opacity(0.45))
                        Text("Постоянное расписание пусто")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(.primary)
                        Text("Добавь регулярные уроки, курсы или тренировки по дням недели. Они будут отображаться на главном экране и в календаре.")
                            .font(.system(size: 14))
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 34)

                        Button(action: {
                            defaultWeekdayForNew = Calendar.current.component(.weekday, from: Date())
                            isShowingAddBlock = true
                        }) {
                            HStack(spacing: 6) {
                                Image(systemName: "plus")
                                Text("Добавить занятие")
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
                        ForEach(CourseBlock.weekdaysOrdered, id: \.id) { day in
                            let blocks = taskManager.courseBlocks(forWeekday: day.id)
                            Section(
                                header: HStack {
                                    Text(day.fullName.uppercased())
                                        .font(.system(size: 12, weight: .bold))
                                    Spacer()
                                    Button(action: {
                                        defaultWeekdayForNew = day.id
                                        isShowingAddBlock = true
                                    }) {
                                        Image(systemName: "plus.circle")
                                            .font(.system(size: 14, weight: .semibold))
                                    }
                                }
                            ) {
                                if blocks.isEmpty {
                                    Text("Свободный день")
                                        .font(.system(size: 13))
                                        .foregroundColor(.secondary.opacity(0.7))
                                } else {
                                    ForEach(blocks) { block in
                                        CourseBlockRow(
                                            block: block,
                                            category: taskManager.categories.first(where: { $0.id == block.categoryId })
                                        )
                                        .contentShape(Rectangle())
                                        .onTapGesture {
                                            blockToEdit = block
                                        }
                                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                            Button(role: .destructive) {
                                                withAnimation {
                                                    taskManager.deleteCourseBlock(block)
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
                    .listStyle(.insetGrouped)
                }
            }
            .navigationTitle("Постоянное расписание")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: {
                        defaultWeekdayForNew = Calendar.current.component(.weekday, from: Date())
                        isShowingAddBlock = true
                    }) {
                        Image(systemName: "plus.circle.fill")
                            .font(.system(size: 20))
                    }
                }
            }
            .sheet(isPresented: $isShowingAddBlock) {
                AddCourseBlockView(taskManager: taskManager, initialWeekday: defaultWeekdayForNew)
            }
            .sheet(item: $blockToEdit) { block in
                AddCourseBlockView(taskManager: taskManager, initialWeekday: block.weekday, editingBlock: block)
            }
        }
    }
}

private struct CourseBlockRow: View {
    let block: CourseBlock
    let category: TaskCategory?

    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 3)
                .fill(category?.color ?? .accentColor)
                .frame(width: 5, height: 36)

            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(block.title)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.primary)
                    Spacer()
                    if let cat = category, cat.id != "all" {
                        Text(cat.name)
                            .font(.system(size: 10, weight: .bold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(cat.color.opacity(0.14))
                            .foregroundColor(cat.color)
                            .clipShape(Capsule())
                    }
                }

                HStack(spacing: 10) {
                    HStack(spacing: 4) {
                        Image(systemName: "clock")
                            .font(.system(size: 11))
                        Text(block.timeRangeString)
                            .font(.system(size: 12, weight: .medium))
                    }
                    .foregroundColor(.secondary)

                    if !block.location.isEmpty {
                        HStack(spacing: 3) {
                            Image(systemName: "mappin.and.ellipse")
                                .font(.system(size: 10))
                            Text(block.location)
                                .font(.system(size: 12))
                        }
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }
}

public struct AddCourseBlockView: View {
    @Environment(\.presentationMode) var presentationMode
    @ObservedObject var taskManager: TaskManager
    var initialWeekday: Int
    var editingBlock: CourseBlock?

    @State private var title: String = ""
    @State private var weekday: Int = 2
    @State private var startTime: Date = Date()
    @State private var endTime: Date = Date()
    @State private var categoryId: String = "russian"
    @State private var location: String = ""

    private let calendar = Calendar.current

    public init(taskManager: TaskManager, initialWeekday: Int = 2, editingBlock: CourseBlock? = nil) {
        self.taskManager = taskManager
        self.initialWeekday = initialWeekday
        self.editingBlock = editingBlock
    }

    private var isEditing: Bool { editingBlock != nil }

    public var body: some View {
        NavigationView {
            Form {
                Section(header: Text("ЗАНЯТИЕ / КУРС")) {
                    TextField("Например: Курсы по обществу", text: $title)
                    TextField("Кабинет, адрес или ссылка (необязательно)", text: $location)
                }

                Section(header: Text("ДЕНЬ НЕДЕЛИ И ВРЕМЯ")) {
                    Picker("День недели", selection: $weekday) {
                        ForEach(CourseBlock.weekdaysOrdered, id: \.id) { item in
                            Text(item.fullName).tag(item.id)
                        }
                    }

                    DatePicker("Начало", selection: $startTime, displayedComponents: .hourAndMinute)
                    DatePicker("Окончание", selection: $endTime, displayedComponents: .hourAndMinute)
                }

                Section(header: Text("ПРЕДМЕТ")) {
                    Picker("Предмет", selection: $categoryId) {
                        ForEach(taskManager.categories.filter { $0.id != "all" }) { cat in
                            HStack {
                                Image(systemName: cat.icon)
                                    .foregroundColor(cat.color)
                                Text(cat.name)
                            }
                            .tag(cat.id)
                        }
                    }
                }
            }
            .navigationTitle(isEditing ? "Редактировать занятие" : "Новое занятие")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") { presentationMode.wrappedValue.dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isEditing ? "Сохранить" : "Добавить") {
                        save()
                    }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .fontWeight(.bold)
                }
            }
            .onAppear {
                if let block = editingBlock {
                    title = block.title
                    weekday = block.weekday
                    categoryId = block.categoryId
                    location = block.location
                    startTime = calendar.date(bySettingHour: block.startHour, minute: block.startMinute, second: 0, of: Date()) ?? Date()
                    endTime = calendar.date(bySettingHour: block.endHour, minute: block.endMinute, second: 0, of: Date()) ?? Date()
                } else {
                    weekday = initialWeekday
                    categoryId = taskManager.categories.first(where: { $0.id != "all" })?.id ?? "russian"
                    startTime = calendar.date(bySettingHour: 16, minute: 0, second: 0, of: Date()) ?? Date()
                    endTime = calendar.date(bySettingHour: 17, minute: 30, second: 0, of: Date()) ?? Date()
                }
            }
        }
    }

    private func save() {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else { return }

        let sh = calendar.component(.hour, from: startTime)
        let sm = calendar.component(.minute, from: startTime)
        let eh = calendar.component(.hour, from: endTime)
        let em = calendar.component(.minute, from: endTime)

        if var block = editingBlock {
            block.title = trimmedTitle
            block.weekday = weekday
            block.startHour = sh
            block.startMinute = sm
            block.endHour = eh
            block.endMinute = em
            block.categoryId = categoryId
            block.location = location.trimmingCharacters(in: .whitespacesAndNewlines)
            taskManager.updateCourseBlock(block)
        } else {
            let newBlock = CourseBlock(
                title: trimmedTitle,
                weekday: weekday,
                startHour: sh,
                startMinute: sm,
                endHour: eh,
                endMinute: em,
                categoryId: categoryId,
                location: location.trimmingCharacters(in: .whitespacesAndNewlines)
            )
            taskManager.addCourseBlock(newBlock)
        }
        presentationMode.wrappedValue.dismiss()
    }
}
