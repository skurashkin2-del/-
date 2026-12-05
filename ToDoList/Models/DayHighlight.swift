import Foundation
import SwiftUI

public struct DayHighlight: Identifiable, Codable, Equatable {
    public var id: String // Format: yyyy-MM-dd
    public var title: String
    public var colorHex: String

    public init(id: String, title: String, colorHex: String) {
        self.id = id
        self.title = title
        self.colorHex = colorHex
    }

    public var color: Color {
        Color(hex: colorHex) ?? .red
    }

    public var date: Date? {
        Self.keyFormatter.date(from: id)
    }

    public static let keyFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.locale = Locale(identifier: "en_US_POSIX")
        return formatter
    }()

    public static func dayKey(for date: Date) -> String {
        keyFormatter.string(from: date)
    }

    public static let presetColors: [(name: String, hex: String)] = [
        ("Красный", "#EF4444"),
        ("Оранжевый", "#F97316"),
        ("Жёлтый", "#EAB308"),
        ("Зелёный", "#10B981"),
        ("Бирюзовый", "#06B6D4"),
        ("Синий", "#3B82F6"),
        ("Индиго", "#6366F1"),
        ("Фиолетовый", "#8B5CF6"),
        ("Розовый", "#EC4899")
    ]
}

extension Color {
    public func toHex() -> String {
        let uiColor = UIColor(self)
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0

        if uiColor.getRed(&r, green: &g, blue: &b, alpha: &a) {
            let ri = max(0, min(255, Int(round(r * 255))))
            let gi = max(0, min(255, Int(round(g * 255))))
            let bi = max(0, min(255, Int(round(b * 255))))
            return String(format: "#%02X%02X%02X", ri, gi, bi)
        }
        return "#EF4444"
    }
}
