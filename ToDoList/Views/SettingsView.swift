import SwiftUI

public struct SettingsView: View {
    @Environment(\.presentationMode) var presentationMode
    @ObservedObject var taskManager: TaskManager
    @ObservedObject var themeManager = ThemeManager.shared
    @ObservedObject var cloudSync = CloudSyncService.shared

    @State private var customColor: Color = ThemeManager.shared.accentColor
    @State private var iconError: String? = nil
    @State private var showIconErrorAlert: Bool = false

    public init(taskManager: TaskManager) {
        self.taskManager = taskManager
    }

    public var body: some View {
        NavigationView {
            List {
                // MARK: - Cloud Sync (iPhone <-> PC)
                Section(header: Text("Связь с ноутбуком")) {
                    NavigationLink(destination: CloudSyncSettingsView(taskManager: taskManager)) {
                        HStack(spacing: 12) {
                            Image(systemName: cloudSync.isConfigured ? "laptopcomputer.and.iphone" : "icloud")
                                .font(.system(size: 18))
                                .foregroundColor(cloudSync.isConfigured ? .green : themeManager.accentColor)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Синхронизация с ПК")
                                    .font(.system(size: 16, weight: .semibold))
                                Text(cloudSync.isConfigured ? "Подключено • \(cloudSync.sanitizedSyncCode)" : "Настроить дублирование на ноутбук")
                                    .font(.system(size: 12))
                                    .foregroundColor(cloudSync.isConfigured ? .green : .secondary)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }

                // MARK: - Subjects / Categories Editor
                Section(header: Text("Учёба и предметы")) {
                    NavigationLink(destination: CategoryEditorView(taskManager: taskManager)) {
                        HStack(spacing: 12) {
                            Image(systemName: "folder.badge.gearshape")
                                .font(.system(size: 18))
                                .foregroundColor(themeManager.accentColor)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Редактор предметов")
                                    .font(.system(size: 16, weight: .semibold))
                                Text("Активных предметов: \(taskManager.categories.filter { $0.id != "all" }.count)")
                                    .font(.system(size: 12))
                                    .foregroundColor(.secondary)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }

                // MARK: - Accent Theme Color
                Section(
                    header: Text("Тема оформления"),
                    footer: Text("Меняет основной акцентный цвет кнопок, вкладок, календаря и графиков по всему приложению.")
                ) {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 4), spacing: 14) {
                        ForEach(ThemeManager.themePresets) { preset in
                            let isChosen = themeManager.accentHex.uppercased() == preset.hex.uppercased()
                            Button(action: {
                                let generator = UIImpactFeedbackGenerator(style: .light)
                                generator.impactOccurred()
                                themeManager.accentHex = preset.hex
                                customColor = preset.color
                            }) {
                                VStack(spacing: 6) {
                                    ZStack {
                                        Circle()
                                            .fill(preset.color)
                                            .frame(width: 40, height: 40)
                                            .overlay(
                                                Circle()
                                                    .stroke(Color.primary, lineWidth: isChosen ? 2.5 : 0)
                                                    .padding(-3)
                                            )
                                        if isChosen {
                                            Image(systemName: "checkmark")
                                                .font(.system(size: 14, weight: .bold))
                                                .foregroundColor(.white)
                                        }
                                    }
                                    Text(preset.name)
                                        .font(.system(size: 11, weight: isChosen ? .bold : .medium))
                                        .foregroundColor(isChosen ? .primary : .secondary)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 8)

                    ColorPicker("Свой цвет темы", selection: $customColor, supportsOpacity: false)
                        .onChange(of: customColor) {
                            themeManager.setAccentColor(customColor)
                        }
                }

                // MARK: - App Icon Switcher
                Section(
                    header: Text("Иконка приложения"),
                    footer: Text("Меняет иконку «Мой План» на рабочем столе iPhone.")
                ) {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 4), spacing: 14) {
                        ForEach(ThemeManager.iconOptions) { option in
                            let isActive = themeManager.currentIconName == option.iconName
                            Button(action: {
                                let generator = UIImpactFeedbackGenerator(style: .medium)
                                generator.impactOccurred()
                                themeManager.setAppIcon(option.iconName) { err in
                                    if let err = err {
                                        iconError = err
                                        showIconErrorAlert = true
                                    }
                                }
                            }) {
                                VStack(spacing: 6) {
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                                            .fill(
                                                LinearGradient(
                                                    colors: option.previewColors,
                                                    startPoint: .topLeading,
                                                    endPoint: .bottomTrailing
                                                )
                                            )
                                            .frame(width: 58, height: 58)
                                            .shadow(color: Color.black.opacity(0.14), radius: 4, x: 0, y: 2)
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                                    .stroke(themeManager.accentColor, lineWidth: isActive ? 3 : 0)
                                                    .padding(-3)
                                            )

                                        Image(systemName: "checkmark")
                                            .font(.system(size: 24, weight: .bold))
                                            .foregroundColor(option.checkColor)
                                    }

                                    Text(option.title)
                                        .font(.system(size: 11, weight: isActive ? .bold : .medium))
                                        .foregroundColor(isActive ? themeManager.accentColor : .secondary)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 8)
                }
            }
            .navigationTitle("Настройки")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Готово") {
                        presentationMode.wrappedValue.dismiss()
                    }
                    .fontWeight(.bold)
                }
            }
            .alert("Не удалось сменить иконку", isPresented: $showIconErrorAlert) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(iconError ?? "Попробуйте позже")
            }
            .onAppear {
                customColor = themeManager.accentColor
            }
        }
    }
}
