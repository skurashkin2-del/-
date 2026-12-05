import SwiftUI
import PDFKit

public struct MonthlyPDFExportView: View {
    @Environment(\.presentationMode) var presentationMode
    @ObservedObject var taskManager: TaskManager
    @State private var referenceDate: Date
    @State private var pdfData: Data? = nil
    @State private var exportedFileURL: URL? = nil
    @State private var showingShareSheet: Bool = false

    private let ruCalendar: Calendar = {
        var cal = Calendar.current
        cal.locale = Locale(identifier: "ru_RU")
        cal.firstWeekday = 2 // Понедельник
        return cal
    }()

    public init(taskManager: TaskManager, initialMonth: Date = Date()) {
        self.taskManager = taskManager
        self._referenceDate = State(initialValue: initialMonth)
    }

    private var monthTitle: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ru_RU")
        formatter.dateFormat = "LLLL yyyy"
        let str = formatter.string(from: referenceDate)
        return str.prefix(1).capitalized + str.dropFirst()
    }

    private var monthTasksCount: Int {
        taskManager.tasks.filter {
            ruCalendar.isDate($0.dueDate, equalTo: referenceDate, toGranularity: .month)
        }.count
    }

    private var monthEventsCount: Int {
        taskManager.highlights(inMonthOf: referenceDate).count
    }

    public var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                // Month Switcher
                HStack {
                    Button(action: { shiftMonth(by: -1) }) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 14, weight: .bold))
                            .padding(8)
                            .background(Color(UIColor.secondarySystemBackground))
                            .clipShape(Circle())
                    }

                    Spacer()

                    VStack(spacing: 2) {
                        Text(monthTitle)
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                        Text("Задач: \(monthTasksCount) • Событий: \(monthEventsCount)")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(.secondary)
                    }

                    Spacer()

                    Button(action: { shiftMonth(by: 1) }) {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 14, weight: .bold))
                            .padding(8)
                            .background(Color(UIColor.secondarySystemBackground))
                            .clipShape(Circle())
                    }
                }
                .padding(.horizontal)
                .padding(.vertical, 10)
                .background(Color(UIColor.systemBackground))

                // Live PDF Preview
                ZStack {
                    Color(UIColor.systemGroupedBackground)

                    if let data = pdfData {
                        PDFKitPreview(data: data)
                            .padding(12)
                    } else {
                        ProgressView("Генерация PDF...")
                    }
                }

                // Export Action Bar
                VStack(spacing: 10) {
                    Button(action: sharePDF) {
                        HStack(spacing: 8) {
                            Image(systemName: "doc.richtext.fill")
                                .font(.system(size: 16, weight: .bold))
                            Text("Поделиться / Сохранить PDF")
                                .font(.system(size: 16, weight: .semibold))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Color.accentColor)
                        .foregroundColor(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .disabled(pdfData == nil)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 14)
                .background(Color(UIColor.systemBackground))
            }
            .navigationTitle("Экспорт месяца в PDF")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Готово") {
                        presentationMode.wrappedValue.dismiss()
                    }
                }
            }
            .onAppear {
                regeneratePDF()
            }
            .onChange(of: referenceDate) {
                regeneratePDF()
            }
            .sheet(isPresented: $showingShareSheet) {
                if let url = exportedFileURL {
                    PDFShareActivityView(items: [url])
                }
            }
        }
    }

    private func shiftMonth(by value: Int) {
        if let next = ruCalendar.date(byAdding: .month, value: value, to: referenceDate) {
            referenceDate = next
        }
    }

    private func regeneratePDF() {
        pdfData = MonthlyPDFGenerator.generatePDF(
            monthDate: referenceDate,
            taskManager: taskManager,
            calendar: ruCalendar
        )
    }

    private func sharePDF() {
        guard let data = pdfData else { return }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ru_RU")
        formatter.dateFormat = "LLLL_yyyy"
        let rawName = formatter.string(from: referenceDate).capitalized
        let safeName = rawName.replacingOccurrences(of: " ", with: "_")
        let fileName = "План_\(safeName).pdf"
        let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)

        do {
            try data.write(to: tempURL, options: .atomic)
            exportedFileURL = tempURL
            showingShareSheet = true
        } catch {
            // Ignore write errors silently
        }
    }
}

// MARK: - PDFKit SwiftUI Wrapper
private struct PDFKitPreview: UIViewRepresentable {
    let data: Data

    func makeUIView(context: Context) -> PDFView {
        let pdfView = PDFView()
        pdfView.autoScales = true
        pdfView.displayMode = .singlePageContinuous
        pdfView.displayDirection = .vertical
        pdfView.backgroundColor = .clear
        pdfView.document = PDFDocument(data: data)
        return pdfView
    }

    func updateUIView(_ uiView: PDFView, context: Context) {
        uiView.document = PDFDocument(data: data)
    }
}

private struct PDFShareActivityView: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

// MARK: - PDF Renderer (A4 Landscape)
private enum MonthlyPDFGenerator {
    static let pageWidth: CGFloat = 842
    static let pageHeight: CGFloat = 595
    static let margin: CGFloat = 28

    static func generatePDF(monthDate: Date, taskManager: TaskManager, calendar: Calendar) -> Data {
        let pageRect = CGRect(x: 0, y: 0, width: pageWidth, height: pageHeight)
        let format = UIGraphicsPDFRendererFormat()
        let meta: [String: Any] = [
            kCGPDFContextTitle as String: "Расписание на месяц — Мой План",
            kCGPDFContextCreator as String: "Мой План"
        ]
        format.documentInfo = meta

        let renderer = UIGraphicsPDFRenderer(bounds: pageRect, format: format)

        let monthTitleFormatter = DateFormatter()
        monthTitleFormatter.locale = Locale(identifier: "ru_RU")
        monthTitleFormatter.dateFormat = "LLLL yyyy"
        let rawTitle = monthTitleFormatter.string(from: monthDate)
        let monthTitle = rawTitle.prefix(1).capitalized + rawTitle.dropFirst()

        let monthTasks = taskManager.tasks
            .filter { calendar.isDate($0.dueDate, equalTo: monthDate, toGranularity: .month) }
            .sorted { $0.dueDate < $1.dueDate }
        let monthHighlights = taskManager.highlights(inMonthOf: monthDate)

        return renderer.pdfData { ctx in
            // PAGE 1: Full Month Calendar Grid
            ctx.beginPage()
            drawCalendarGridPage(
                in: ctx.cgContext,
                monthDate: monthDate,
                monthTitle: monthTitle,
                monthTasks: monthTasks,
                taskManager: taskManager,
                calendar: calendar
            )

            // PAGE 2+: Detailed Schedule by Date (if there are any tasks or highlighted events)
            if !monthTasks.isEmpty || !monthHighlights.isEmpty {
                drawDetailedListPages(
                    ctx: ctx,
                    monthDate: monthDate,
                    monthTitle: monthTitle,
                    taskManager: taskManager,
                    calendar: calendar
                )
            }
        }
    }

    private static func drawCalendarGridPage(
        in cg: CGContext,
        monthDate: Date,
        monthTitle: String,
        monthTasks: [TaskItem],
        taskManager: TaskManager,
        calendar: Calendar
    ) {
        // White paper background
        UIColor.white.setFill()
        cg.fill(CGRect(x: 0, y: 0, width: pageWidth, height: pageHeight))

        // Header
        let titleAttrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 22, weight: .bold),
            .foregroundColor: UIColor.label
        ]
        let subtitleAttrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 11, weight: .medium),
            .foregroundColor: UIColor.secondaryLabel
        ]

        let completedCount = monthTasks.filter { $0.isCompleted }.count
        (monthTitle as NSString).draw(at: CGPoint(x: margin, y: margin), withAttributes: titleAttrs)
        ("Мой План • Задач за месяц: \(monthTasks.count) (выполнено: \(completedCount))" as NSString)
            .draw(at: CGPoint(x: margin, y: margin + 26), withAttributes: subtitleAttrs)

        // Subject legend on the top right
        let activeCategories = taskManager.categories.filter { $0.id != "all" }
        var legendX = pageWidth - margin
        for cat in activeCategories.reversed() {
            let catFont = UIFont.systemFont(ofSize: 9, weight: .semibold)
            let catAttrs: [NSAttributedString.Key: Any] = [
                .font: catFont,
                .foregroundColor: UIColor.darkGray
            ]
            let textSize = (cat.name as NSString).size(withAttributes: catAttrs)
            let itemWidth = textSize.width + 18
            legendX -= itemWidth

            let dotRect = CGRect(x: legendX, y: margin + 12, width: 7, height: 7)
            uiColor(fromHex: cat.colorHex).setFill()
            UIBezierPath(ovalIn: dotRect).fill()

            (cat.name as NSString).draw(at: CGPoint(x: legendX + 10, y: margin + 10), withAttributes: catAttrs)
        }

        // Grid Geometry
        let gridTop: CGFloat = margin + 52
        let gridWidth = pageWidth - margin * 2
        let weekdayHeaderHeight: CGFloat = 22
        let weekdays = ["Пн", "Вт", "Ср", "Чт", "Пт", "Сб", "Вс"]

        let colWidth = gridWidth / 7.0

        // Draw weekday header row
        let headerBg = UIColor(white: 0.96, alpha: 1)
        headerBg.setFill()
        UIBezierPath(roundedRect: CGRect(x: margin, y: gridTop, width: gridWidth, height: weekdayHeaderHeight), cornerRadius: 5).fill()

        for i in 0..<7 {
            let wAttr: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 10, weight: .bold),
                .foregroundColor: i >= 5 ? UIColor.systemRed.withAlphaComponent(0.8) : UIColor.darkGray
            ]
            let text = weekdays[i] as NSString
            let size = text.size(withAttributes: wAttr)
            let x = margin + CGFloat(i) * colWidth + (colWidth - size.width) / 2
            let y = gridTop + (weekdayHeaderHeight - size.height) / 2
            text.draw(at: CGPoint(x: x, y: y), withAttributes: wAttr)
        }

        // Compute days of month
        guard let monthInterval = calendar.dateInterval(of: .month, for: monthDate),
              let dayRange = calendar.range(of: .day, in: .month, for: monthDate) else { return }

        let firstDay = monthInterval.start
        let weekdayOfFirst = calendar.component(.weekday, from: firstDay)
        let leadingEmpty = (weekdayOfFirst - calendar.firstWeekday + 7) % 7

        var cells: [Date?] = Array(repeating: nil, count: leadingEmpty)
        for d in dayRange {
            if let date = calendar.date(byAdding: .day, value: d - 1, to: firstDay) {
                cells.append(date)
            }
        }
        let rem = cells.count % 7
        if rem != 0 {
            cells.append(contentsOf: Array(repeating: nil, count: 7 - rem))
        }

        let rowsCount = max(1, cells.count / 7)
        let bodyTop = gridTop + weekdayHeaderHeight + 4
        let bodyHeight = pageHeight - margin - bodyTop
        let cellHeight = bodyHeight / CGFloat(rowsCount)

        for idx in 0..<cells.count {
            let row = idx / 7
            let col = idx % 7
            let cellRect = CGRect(
                x: margin + CGFloat(col) * colWidth,
                y: bodyTop + CGFloat(row) * cellHeight,
                width: colWidth,
                height: cellHeight
            )

            // Border
            UIColor(white: 0.85, alpha: 1).setStroke()
            let borderPath = UIBezierPath(rect: cellRect)
            borderPath.lineWidth = 0.7
            borderPath.stroke()

            guard let date = cells[idx] else {
                UIColor(white: 0.985, alpha: 1).setFill()
                cg.fill(cellRect.insetBy(dx: 0.5, dy: 0.5))
                continue
            }

            let highlight = taskManager.highlight(for: date)
            let dayTasks = taskManager.tasks(for: date)
            let isToday = calendar.isDateInToday(date)

            // Highlight background if marked
            if let mark = highlight {
                uiColor(fromHex: mark.colorHex).withAlphaComponent(0.14).setFill()
                cg.fill(cellRect.insetBy(dx: 0.5, dy: 0.5))
            } else if isToday {
                UIColor.systemBlue.withAlphaComponent(0.06).setFill()
                cg.fill(cellRect.insetBy(dx: 0.5, dy: 0.5))
            }

            // Day number
            let dayNum = "\(calendar.component(.day, from: date))" as NSString
            let numAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 10.5, weight: isToday || highlight != nil ? .bold : .semibold),
                .foregroundColor: isToday ? UIColor.systemBlue : (col >= 5 ? UIColor.systemRed.withAlphaComponent(0.85) : UIColor.black)
            ]
            dayNum.draw(at: CGPoint(x: cellRect.minX + 5, y: cellRect.minY + 3), withAttributes: numAttrs)

            var cursorY = cellRect.minY + 18

            // Draw Highlight Event Badge
            if let mark = highlight {
                let markColor = uiColor(fromHex: mark.colorHex)
                let badgeRect = CGRect(x: cellRect.minX + 4, y: cursorY, width: colWidth - 8, height: 13)
                markColor.setFill()
                UIBezierPath(roundedRect: badgeRect, cornerRadius: 3).fill()

                let markStyle = NSMutableParagraphStyle()
                markStyle.lineBreakMode = .byTruncatingTail
                let markAttrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 8, weight: .bold),
                    .foregroundColor: UIColor.white,
                    .paragraphStyle: markStyle
                ]
                (mark.title as NSString).draw(
                    in: badgeRect.insetBy(dx: 3, dy: 1),
                    withAttributes: markAttrs
                )
                cursorY += 15
            }

            // Draw Tasks inside Cell
            let lineHeight: CGFloat = 11.5
            let maxLines = Int((cellRect.maxY - cursorY - 3) / lineHeight)
            let visibleCount = min(dayTasks.count, max(0, maxLines))

            for tIdx in 0..<visibleCount {
                let task = dayTasks[tIdx]
                let catHex = taskManager.categories.first(where: { $0.id == task.categoryId })?.colorHex ?? "#3B82F6"
                let dotColor = task.isCompleted ? UIColor.systemGreen : uiColor(fromHex: catHex)

                let dotRect = CGRect(x: cellRect.minX + 5, y: cursorY + 3, width: 4.5, height: 4.5)
                dotColor.setFill()
                UIBezierPath(ovalIn: dotRect).fill()

                let pStyle = NSMutableParagraphStyle()
                pStyle.lineBreakMode = .byTruncatingTail
                var tAttrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 8, weight: task.isCompleted ? .regular : .medium),
                    .foregroundColor: task.isCompleted ? UIColor.gray : UIColor.black,
                    .paragraphStyle: pStyle
                ]
                if task.isCompleted {
                    tAttrs[.strikethroughStyle] = NSUnderlineStyle.single.rawValue
                }

                let textRect = CGRect(x: cellRect.minX + 12, y: cursorY, width: colWidth - 16, height: lineHeight)
                (task.title as NSString).draw(in: textRect, withAttributes: tAttrs)
                cursorY += lineHeight
            }

            if dayTasks.count > visibleCount && visibleCount > 0 {
                let moreAttrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 7.5, weight: .bold),
                    .foregroundColor: UIColor.darkGray
                ]
                ("+\(dayTasks.count - visibleCount) ещё" as NSString).draw(
                    at: CGPoint(x: cellRect.minX + 5, y: cellRect.maxY - 11),
                    withAttributes: moreAttrs
                )
            }
        }
    }

    private static func drawDetailedListPages(
        ctx: UIGraphicsPDFRendererContext,
        monthDate: Date,
        monthTitle: String,
        taskManager: TaskManager,
        calendar: Calendar
    ) {
        guard let monthInterval = calendar.dateInterval(of: .month, for: monthDate),
              let dayRange = calendar.range(of: .day, in: .month, for: monthDate) else { return }

        let dayFormatter = DateFormatter()
        dayFormatter.locale = Locale(identifier: "ru_RU")
        dayFormatter.dateFormat = "d MMMM, EEEE"

        let timeFormatter = DateFormatter()
        timeFormatter.locale = Locale(identifier: "ru_RU")
        timeFormatter.dateFormat = "HH:mm"

        var activeDates: [Date] = []
        for d in dayRange {
            if let date = calendar.date(byAdding: .day, value: d - 1, to: monthInterval.start) {
                let hasTasks = !taskManager.tasks(for: date).isEmpty
                let hasMark = taskManager.highlight(for: date) != nil
                if hasTasks || hasMark {
                    activeDates.append(date)
                }
            }
        }

        guard !activeDates.isEmpty else { return }

        var cursorY: CGFloat = margin
        var isFirstDetailPage = true

        func startNewPage() {
            ctx.beginPage()
            UIColor.white.setFill()
            ctx.cgContext.fill(CGRect(x: 0, y: 0, width: pageWidth, height: pageHeight))

            let headerAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 16, weight: .bold),
                .foregroundColor: UIColor.black
            ]
            let subAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 10, weight: .medium),
                .foregroundColor: UIColor.gray
            ]
            let titleText = isFirstDetailPage ? "\(monthTitle) — Подробный список" : "\(monthTitle) — Продолжение"
            (titleText as NSString).draw(at: CGPoint(x: margin, y: margin), withAttributes: headerAttrs)
            ("Мой План • Задачи и события" as NSString).draw(at: CGPoint(x: pageWidth - margin - 150, y: margin + 4), withAttributes: subAttrs)

            UIColor(white: 0.85, alpha: 1).setStroke()
            let line = UIBezierPath()
            line.move(to: CGPoint(x: margin, y: margin + 26))
            line.addLine(to: CGPoint(x: pageWidth - margin, y: margin + 26))
            line.lineWidth = 0.8
            line.stroke()

            cursorY = margin + 36
            isFirstDetailPage = false
        }

        startNewPage()

        for date in activeDates {
            let dayTasks = taskManager.tasks(for: date)
            let mark = taskManager.highlight(for: date)
            let neededHeight = CGFloat(28 + (mark != nil ? 20 : 0) + dayTasks.count * 18)

            if cursorY + min(neededHeight, 70) > pageHeight - margin {
                startNewPage()
            }

            // Day heading
            let dateTitle = dayFormatter.string(from: date).capitalized
            let dayAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 12, weight: .bold),
                .foregroundColor: UIColor.black
            ]
            (dateTitle as NSString).draw(at: CGPoint(x: margin, y: cursorY), withAttributes: dayAttrs)
            cursorY += 18

            // Event highlight pill if present
            if let mark = mark {
                let markColor = uiColor(fromHex: mark.colorHex)
                let pillRect = CGRect(x: margin + 8, y: cursorY, width: 260, height: 16)
                markColor.withAlphaComponent(0.16).setFill()
                UIBezierPath(roundedRect: pillRect, cornerRadius: 4).fill()

                let markTextAttrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 9.5, weight: .bold),
                    .foregroundColor: markColor
                ]
                ("★ Событие: \(mark.title)" as NSString).draw(at: CGPoint(x: margin + 14, y: cursorY + 2), withAttributes: markTextAttrs)
                cursorY += 20
            }

            // Tasks for the day
            for task in dayTasks {
                if cursorY + 18 > pageHeight - margin {
                    startNewPage()
                }
                let cat = taskManager.categories.first(where: { $0.id == task.categoryId })
                let catName = (cat.map { $0.id != "all" ? "[\($0.name)] " : "" }) ?? ""
                let status = task.isCompleted ? "✓" : "○"
                let timeStr = timeFormatter.string(from: task.dueDate)
                let fullLine = "\(status) \(timeStr)  \(catName)\(task.title)"

                var tAttrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 10, weight: task.isCompleted ? .regular : .medium),
                    .foregroundColor: task.isCompleted ? UIColor.gray : UIColor.darkText
                ]
                if task.isCompleted {
                    tAttrs[.strikethroughStyle] = NSUnderlineStyle.single.rawValue
                }

                (fullLine as NSString).draw(
                    in: CGRect(x: margin + 10, y: cursorY, width: pageWidth - margin * 2 - 10, height: 16),
                    withAttributes: tAttrs
                )
                cursorY += 16
            }

            cursorY += 8
        }
    }

    private static func uiColor(fromHex hex: String) -> UIColor {
        let clean = hex.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "#", with: "")
        var rgb: UInt64 = 0
        guard Scanner(string: clean).scanHexInt64(&rgb) else { return .systemRed }
        let r = CGFloat((rgb & 0xFF0000) >> 16) / 255.0
        let g = CGFloat((rgb & 0x00FF00) >> 8) / 255.0
        let b = CGFloat(rgb & 0x0000FF) / 255.0
        return UIColor(red: r, green: g, blue: b, alpha: 1.0)
    }
}
