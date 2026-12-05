import SwiftUI

public struct CategoryEditorView: View {
    @ObservedObject var taskManager: TaskManager
    @State private var isShowingAdd: Bool = false
    @State private var categoryToEdit: TaskCategory? = nil

    public init(taskManager: TaskManager) {
        self.taskManager = taskManager
    }

    private var editableCategories: [TaskCategory] {
        taskManager.categories.filter { $0.id != "all" }
    }

    public var body: some View {
        List {
            Section(
                header: Text("Твои предметы и категории"),
                footer: Text("Нажми на предмет, чтобы поменять название, цвет или иконку. Свайпни влево, чтобы удалить.")
            ) {
                ForEach(editableCategories) { cat in
                    HStack(spacing: 12) {
                        ZStack {
                            Circle()
                                .fill(cat.color.opacity(0.18))
                                .frame(width: 36, height: 36)
                            Image(systemName: cat.icon)
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(cat.color)
                        }

                        Text(cat.name)
                            .font(.system(size: 16, weight: .medium))

                        Spacer()

                        Circle()
                            .fill(cat.color)
                            .frame(width: 14, height: 14)

                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(.secondary.opacity(0.6))
                    }
                    .padding(.vertical, 3)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        categoryToEdit = cat
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        if editableCategories.count > 1 {
                            Button(role: .destructive) {
                                withAnimation {
                                    taskManager.deleteCategory(cat)
                                }
                            } label: {
                                Label("Удалить", systemImage: "trash")
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Предметы")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button(action: { isShowingAdd = true }) {
                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 20))
                }
            }
        }
        .sheet(isPresented: $isShowingAdd) {
            EditCategorySheet(taskManager: taskManager)
        }
        .sheet(item: $categoryToEdit) { cat in
            EditCategorySheet(taskManager: taskManager, editingCategory: cat)
        }
    }
}

private struct EditCategorySheet: View {
    @Environment(\.presentationMode) var presentationMode
    @ObservedObject var taskManager: TaskManager
    var editingCategory: TaskCategory? = nil

    @State private var name: String = ""
    @State private var selectedIcon: String = "book.fill"
    @State private var selectedColor: Color = Color(hex: "#3B82F6") ?? .blue

    private let iconChoices = [
        "textformat", "function", "books.vertical.fill", "building.columns.fill",
        "newspaper.fill", "book.fill", "globe.europe.africa.fill", "laptopcomputer",
        "atom", "flask.fill", "pencil.and.outline", "sportscourt.fill",
        "music.note", "paintbrush.fill", "heart.fill", "briefcase.fill",
        "graduationcap.fill", "star.fill", "brain.head.profile", "camera.fill"
    ]

    private var isEditing: Bool { editingCategory != nil }

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("НАЗВАНИЕ")) {
                    TextField("Например: Английский язык", text: $name)
                }

                Section(header: Text("ЦВЕТ")) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(DayHighlight.presetColors, id: \.hex) { preset in
                                let c = Color(hex: preset.hex) ?? .blue
                                let isChosen = selectedColor.toHex().uppercased() == preset.hex.uppercased()
                                Button(action: { selectedColor = c }) {
                                    Circle()
                                        .fill(c)
                                        .frame(width: 32, height: 32)
                                        .overlay(
                                            Circle()
                                                .stroke(Color.primary, lineWidth: isChosen ? 2.5 : 0)
                                                .padding(-2)
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 6)
                    }

                    ColorPicker("Или выбрать свой цвет", selection: $selectedColor, supportsOpacity: false)
                }

                Section(header: Text("ИКОНКА")) {
                    let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 5)
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(iconChoices, id: \.self) { icon in
                            let isChosen = selectedIcon == icon
                            Button(action: { selectedIcon = icon }) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 10)
                                        .fill(isChosen ? selectedColor : Color(UIColor.secondarySystemBackground))
                                        .frame(height: 44)
                                    Image(systemName: icon)
                                        .font(.system(size: 18, weight: .semibold))
                                        .foregroundColor(isChosen ? .white : .primary)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 6)
                }
            }
            .navigationTitle(isEditing ? "Изменить предмет" : "Новый предмет")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") { presentationMode.wrappedValue.dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isEditing ? "Сохранить" : "Добавить") {
                        save()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .fontWeight(.bold)
                }
            }
            .onAppear {
                if let cat = editingCategory {
                    name = cat.name
                    selectedIcon = cat.icon
                    selectedColor = cat.color
                }
            }
        }
    }

    private func save() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        if var cat = editingCategory {
            cat.name = trimmed
            cat.icon = selectedIcon
            cat.colorHex = selectedColor.toHex()
            taskManager.updateCategory(cat)
        } else {
            taskManager.addCategory(name: trimmed, icon: selectedIcon, colorHex: selectedColor.toHex())
        }
        presentationMode.wrappedValue.dismiss()
    }
}
