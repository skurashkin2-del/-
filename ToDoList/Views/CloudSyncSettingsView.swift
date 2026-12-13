import SwiftUI

public struct CloudSyncSettingsView: View {
    @ObservedObject var taskManager: TaskManager
    @ObservedObject var cloudSync = CloudSyncService.shared

    @State private var copiedLinkAlert: Bool = false
    @State private var statusBanner: String? = nil

    public init(taskManager: TaskManager) {
        self.taskManager = taskManager
    }

    private var lastSyncFormatted: String {
        guard let date = cloudSync.lastSyncDate else { return "Ещё не выполнялась" }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ru_RU")
        formatter.dateFormat = "d MMM, HH:mm:ss"
        return formatter.string(from: date)
    }

    public var body: some View {
        Form {
            // MARK: - Status & Toggle
            Section(
                header: Text("Облачная связка iPhone ⇄ ПК"),
                footer: Text("При включённой автосинхронизации изменения на iPhone и на ноутбуке автоматически обновляются через твою базу Firebase.")
            ) {
                HStack(spacing: 10) {
                    statusIcon
                    VStack(alignment: .leading, spacing: 2) {
                        Text(statusTitle)
                            .font(.system(size: 14, weight: .semibold))
                        Text("Последний синк: \(lastSyncFormatted)")
                            .font(.system(size: 12))
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                }
                .padding(.vertical, 4)

                Toggle("Автосинхронизация", isOn: $cloudSync.autoSyncEnabled)
            }

            // MARK: - Firebase Settings
            Section(header: Text("Подключение к Firebase Realtime Database")) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("URL базы Firebase")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    TextField("https://my-plan-default-rtdb.firebaseio.com", text: $cloudSync.firebaseURL)
                        .keyboardType(.URL)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                        .font(.system(size: 14, design: .monospaced))
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("Секретный код пары (комната)")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    HStack {
                        TextField("Например: plan-a7x9-2k4m", text: $cloudSync.syncCode)
                            .autocapitalization(.none)
                            .disableAutocorrection(true)
                            .font(.system(size: 14, design: .monospaced))

                        Button(action: {
                            cloudSync.generateNewSyncCode()
                        }) {
                            Text("Создать")
                                .font(.system(size: 12, weight: .bold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(Color.accentColor.opacity(0.14))
                                .foregroundColor(.accentColor)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }

                if let pairURL = cloudSync.quickPairWebURL {
                    Button(action: {
                        UIPasteboard.general.string = pairURL
                        let gen = UINotificationFeedbackGenerator()
                        gen.notificationOccurred(.success)
                        copiedLinkAlert = true
                    }) {
                        HStack(spacing: 8) {
                            Image(systemName: "laptopcomputer.and.iphone")
                            Text("Скопировать ссылку входа для ПК")
                                .fontWeight(.semibold)
                        }
                        .foregroundColor(.accentColor)
                    }
                }
            }

            // MARK: - Manual Sync Actions
            if cloudSync.isConfigured {
                Section(header: Text("Управление синхронизацией")) {
                    Button(action: {
                        statusBanner = nil
                        taskManager.syncWithCloud()
                    }) {
                        HStack {
                            Image(systemName: "arrow.triangle.2.circlepath")
                            Text("Синхронизировать сейчас (Умный обмен)")
                                .fontWeight(.semibold)
                        }
                    }

                    Button(action: {
                        taskManager.pushToCloud { ok in
                            statusBanner = ok ? "Данные отправлены с iPhone в облако!" : "Не удалось отправить"
                        }
                    }) {
                        HStack {
                            Image(systemName: "icloud.and.arrow.up")
                            Text("Отправить с iPhone ➔ на ПК")
                        }
                    }

                    Button(action: {
                        taskManager.forcePullFromCloud { ok in
                            statusBanner = ok ? "Данные загружены из облака на iPhone!" : "В облаке пока пусто или ошибка"
                        }
                    }) {
                        HStack {
                            Image(systemName: "icloud.and.arrow.down")
                            Text("Загрузить с ПК ➔ на iPhone")
                        }
                    }

                    if let banner = statusBanner {
                        Text(banner)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.green)
                    }
                }
            }

            // MARK: - Step-by-step guide
            Section(header: Text("Как настроить за 2 минуты (бесплатно)")) {
                VStack(alignment: .leading, spacing: 8) {
                    guideRow(num: "1", text: "Открой console.firebase.google.com под своим Google-аккаунтом и нажми «Create a project». ")
                    guideRow(num: "2", text: "В левом меню открой Build ➔ Realtime Database ➔ Create Database (режим Test mode).")
                    guideRow(num: "3", text: "Скопируй ссылку базы вида https://...-rtdb.firebaseio.com и вставь её выше.")
                    guideRow(num: "4", text: "Нажми «Создать» рядом с кодом пары, а затем «Скопировать ссылку входа для ПК» и открой её на ноутбуке.")
                }
                .padding(.vertical, 4)
            }
        }
        .navigationTitle("Синхронизация с ПК")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Ссылка для ПК скопирована!", isPresented: $copiedLinkAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Отправь эту ссылку себе на ноутбук (например в Telegram / Избранное) и открой — ПК-версия привяжется автоматически!")
        }
    }

    @ViewBuilder
    private var statusIcon: some View {
        switch cloudSync.state {
        case .idle:
            Image(systemName: cloudSync.isConfigured ? "icloud" : "icloud.slash")
                .foregroundColor(cloudSync.isConfigured ? .accentColor : .secondary)
                .font(.system(size: 20))
        case .syncing:
            ProgressView()
        case .success:
            Image(systemName: "checkmark.icloud.fill")
                .foregroundColor(.green)
                .font(.system(size: 20))
        case .error:
            Image(systemName: "exclamationmark.icloud.fill")
                .foregroundColor(.red)
                .font(.system(size: 20))
        }
    }

    private var statusTitle: String {
        switch cloudSync.state {
        case .idle:
            return cloudSync.isConfigured ? "Готово к синхронизации" : "Не настроено"
        case .syncing:
            return "Синхронизация..."
        case .success:
            return "Синхронизировано с облаком"
        case .error(let msg):
            return msg
        }
    }

    private func guideRow(num: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(num)
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(.white)
                .frame(width: 18, height: 18)
                .background(Color.accentColor)
                .clipShape(Circle())
            Text(text)
                .font(.system(size: 12))
                .foregroundColor(.secondary)
        }
    }
}
