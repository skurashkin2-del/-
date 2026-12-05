import Foundation

public struct CourseBlock: Identifiable, Codable, Equatable {
    public var id: UUID
    public var title: String
    public var weekday: Int // 2 = Пн, 3 = Вт, 4 = Ср, 5 = Чт, 6 = Пт, 7 = Сб, 1 = Вс
    public var startHour: Int
    public var startMinute: Int
    public var endHour: Int
    public var endMinute: Int
    public var categoryId: String
    public var location: String

    public init(
        id: UUID = UUID(),
        title: String,
        weekday: Int = 2,
        startHour: Int = 16,
        startMinute: Int = 0,
        endHour: Int = 17,
        endMinute: Int = 30,
        categoryId: String = "russian",
        location: String = ""
    ) {
        self.id = id
        self.title = title
        self.weekday = weekday
        self.startHour = startHour
        self.startMinute = startMinute
        self.endHour = endHour
        self.endMinute = endMinute
        self.categoryId = categoryId
        self.location = location
    }

    public var startTotalMinutes: Int {
        startHour * 60 + startMinute
    }

    public var timeRangeString: String {
        String(format: "%02d:%02d – %02d:%02d", startHour, startMinute, endHour, endMinute)
    }

    public static let weekdaysOrdered: [(id: Int, shortName: String, fullName: String)] = [
        (2, "Пн", "Понедельник"),
        (3, "Вт", "Вторник"),
        (4, "Ср", "Среда"),
        (5, "Чт", "Четверг"),
        (6, "Пт", "Пятница"),
        (7, "Сб", "Суббота"),
        (1, "Вс", "Воскресенье")
    ]

    public static func weekdayName(for weekday: Int) -> String {
        weekdaysOrdered.first(where: { $0.id == weekday })?.fullName ?? "День"
    }
}
