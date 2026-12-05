import Foundation
import SwiftUI
import Combine

public struct AppThemePreset: Identifiable, Equatable {
    public let id: String
    public let name: String
    public let hex: String

    public var color: Color {
        Color(hex: hex) ?? .indigo
    }
}

public struct AppIconOption: Identifiable, Equatable {
    public let id: String
    public let iconName: String? // nil = default primary icon
    public let title: String
    public let previewColors: [Color]
    public let checkColor: Color
}

public class ThemeManager: ObservableObject {
    public static let shared = ThemeManager()

    private let accentHexKey = "TodoList_ThemeAccentHex_v1"
    private let iconNameKey = "TodoList_SelectedIconName_v1"

    @Published public var accentHex: String {
        didSet {
            UserDefaults.standard.set(accentHex, forKey: accentHexKey)
        }
    }

    @Published public var currentIconName: String? {
        didSet {
            UserDefaults.standard.set(currentIconName, forKey: iconNameKey)
        }
    }

    public var accentColor: Color {
        Color(hex: accentHex) ?? Color(hex: "#6366F1")!
    }

    public static let themePresets: [AppThemePreset] = [
        AppThemePreset(id: "indigo", name: "Индиго", hex: "#6366F1"),
        AppThemePreset(id: "blue", name: "Океан", hex: "#3B82F6"),
        AppThemePreset(id: "emerald", name: "Изумруд", hex: "#10B981"),
        AppThemePreset(id: "rose", name: "Коралл", hex: "#F43F5E"),
        AppThemePreset(id: "violet", name: "Фиолет", hex: "#8B5CF6"),
        AppThemePreset(id: "amber", name: "Янтарь", hex: "#F59E0B"),
        AppThemePreset(id: "teal", name: "Бирюза", hex: "#14B8A6"),
        AppThemePreset(id: "graphite", name: "Графит", hex: "#334155")
    ]

    public static let iconOptions: [AppIconOption] = [
        AppIconOption(
            id: "default",
            iconName: nil,
            title: "Классика",
            previewColors: [Color(hex: "#4F46E5") ?? .indigo, Color(hex: "#06B6D4") ?? .cyan],
            checkColor: .white
        ),
        AppIconOption(
            id: "dark",
            iconName: "AppIconDark",
            title: "Ночная",
            previewColors: [Color(hex: "#0F172A") ?? .black, Color(hex: "#1E293B") ?? .gray],
            checkColor: Color(hex: "#38BDF8") ?? .cyan
        ),
        AppIconOption(
            id: "emerald",
            iconName: "AppIconEmerald",
            title: "Изумруд",
            previewColors: [Color(hex: "#059669") ?? .green, Color(hex: "#34D399") ?? .mint],
            checkColor: .white
        ),
        AppIconOption(
            id: "sunset",
            iconName: "AppIconSunset",
            title: "Закат",
            previewColors: [Color(hex: "#E11D48") ?? .red, Color(hex: "#F97316") ?? .orange],
            checkColor: .white
        )
    ]

    private init() {
        self.accentHex = UserDefaults.standard.string(forKey: accentHexKey) ?? "#6366F1"
        self.currentIconName = UIApplication.shared.alternateIconName ?? UserDefaults.standard.string(forKey: iconNameKey)
    }

    public func setAccentColor(_ color: Color) {
        accentHex = color.toHex()
    }

    public func setAppIcon(_ iconName: String?, completion: ((String?) -> Void)? = nil) {
        guard UIApplication.shared.supportsAlternateIcons else {
            completion?("Устройство не поддерживает смену иконки.")
            return
        }
        UIApplication.shared.setAlternateIconName(iconName) { error in
            DispatchQueue.main.async {
                if let error = error {
                    completion?(error.localizedDescription)
                } else {
                    self.currentIconName = iconName
                    completion?(nil)
                }
            }
        }
    }
}
