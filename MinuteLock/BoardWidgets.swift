import AppKit
import SwiftUI

struct WidgetTitle: View {
    let text: String
    let scale: CGFloat

    var body: some View {
        Text(text)
            .font(.saira(15 * scale))
            .foregroundStyle(Palette.secondary)
            .lineLimit(1)
            .frame(height: 24 * scale)
    }
}

// MARK: - Hôm nay

/// Ngày trong tháng ghép bằng chấm, cùng bộ chữ số với màn hình khóa.
struct DateCard: View {
    let date: Date
    let scale: CGFloat

    var body: some View {
        let parts = Calendar(identifier: .gregorian).dateComponents([.weekday, .day, .month, .year], from: date)
        let day = parts.day ?? 1
        let month = parts.month ?? 1
        let year = parts.year ?? 2027

        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(DateNames.weekday(parts.weekday ?? 1))
                    .font(.saira(22 * scale, .medium))
                    .foregroundStyle(Palette.text)
                Spacer(minLength: 4 * scale)
                Text(verbatim: tr("\(DateNames.month(month).prefix(3)) \(year)", "\(month)/\(year)", "\(year)年\(month)月"))
                    .font(.saira(16 * scale))
                    .foregroundStyle(Palette.secondary)
            }
            Spacer(minLength: 0)
            DotNumber(digits: [day / 10, day % 10], cell: 16, lit: 13, scale: scale)
                .frame(maxWidth: .infinity)
            Spacer(minLength: 0)
            Text(LunarDate(date: date).text)
                .font(.saira(16 * scale))
                .foregroundStyle(Palette.secondary)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(date.formatted(date: .complete, time: .omitted))
    }
}

/// Số ghép bằng chấm, mỗi chữ số 5×7 chấm.
struct DotNumber: View {
    let digits: [Int]
    /// Khoảng cách giữa hai chấm và cỡ chấm sáng, trước khi nhân tỉ lệ.
    let cell: CGFloat
    let lit: CGFloat
    let scale: CGFloat

    private var columns: Int { digits.count * 6 - 1 }

    var body: some View {
        Canvas { context, _ in
            let step: CGFloat = cell * scale
            for row in 0..<7 {
                let line: [Character] = Array(digits.map { MinuteField.glyphs[$0][row] }.joined(separator: "0"))
                for column in 0..<line.count {
                    let isLit = line[column] == "1"
                    let center = CGPoint(x: (CGFloat(column) + 0.5) * step, y: (CGFloat(row) + 0.5) * step)
                    let diameter: CGFloat = isLit ? lit : 3
                    context.fill(Path.dot(at: center, diameter: diameter * scale),
                                 with: .color(isLit ? Palette.digit : Palette.future))
                }
            }
        }
        .frame(width: CGFloat(columns) * cell * scale, height: 7 * cell * scale)
    }
}

/// Lời nhắc chưa xong, bấm để đánh dấu xong. Không có lời nhắc nào thì hiện lịch từ ngày kia trở đi.
struct TasksCard: View {
    @ObservedObject var reminders: ReminderStore
    @ObservedObject var calendar: CalendarStore
    let date: Date
    let scale: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if reminders.items.isEmpty {
                header(tr("Upcoming", "Sắp tới", "近期日程"), count: calendar.later(from: date).count)
                events
            } else {
                header(tr("Reminders", "Lời nhắc", "提醒事项"), count: reminders.items.count)
                ForEach(reminders.items.prefix(3)) { item in
                    Button { reminders.toggle(item) } label: { row(for: item) }
                        .buttonStyle(.plain)
                        .accessibilityLabel(item.title)
                        .accessibilityValue(item.isDone ? tr("Done", "Đã xong", "已完成") : tr("Not done", "Chưa xong", "未完成"))
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func header(_ title: String, count: Int) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text("\(count)").monospacedDigit()
        }
        .font(.saira(22 * scale, .medium))
        .foregroundStyle(Palette.text)
        .lineLimit(1)
        .padding(.bottom, 10 * scale)
    }

    private func row(for item: TaskItem) -> some View {
        HStack(alignment: .top, spacing: 12 * scale) {
            Circle()
                .strokeBorder(item.isDone || item.isOverdue(at: date) ? Palette.accent : Palette.secondary, lineWidth: 2 * scale)
                .background(Circle().fill(item.isDone ? Palette.accent : .clear))
                .frame(width: 20 * scale, height: 20 * scale)
                .padding(.top, 2 * scale)
            VStack(alignment: .leading, spacing: 0) {
                Text(item.title)
                    .font(.saira(17 * scale, .medium))
                    .strikethrough(item.isDone)
                    .foregroundStyle(item.isDone ? Palette.secondary : Palette.text)
                if let due = item.dueText(at: date), !item.isDone {
                    Text(due)
                        .font(.saira(15 * scale))
                        .foregroundStyle(item.isOverdue(at: date) ? Palette.accent : Palette.secondary)
                }
            }
            Spacer(minLength: 0)
        }
        .lineLimit(1)
        .frame(height: 50 * scale, alignment: .top)
        .contentShape(Rectangle())
    }

    @ViewBuilder private var events: some View {
        let upcoming = calendar.later(from: date).prefix(3)
        if upcoming.isEmpty {
            Text(tr("Nothing else this week", "Trong tuần chưa có gì thêm", "本周没有其他日程"))
                .font(.saira(17 * scale))
                .foregroundStyle(Palette.secondary)
        }
        ForEach(upcoming) { event in
            VStack(alignment: .leading, spacing: 0) {
                Text(event.title)
                    .font(.saira(17 * scale, .medium))
                    .foregroundStyle(Palette.text)
                Text(event.whenText(at: date))
                    .font(.saira(15 * scale))
                    .foregroundStyle(Palette.secondary)
            }
            .lineLimit(1)
            .frame(height: 50 * scale, alignment: .top)
        }
    }
}

/// Lịch tháng, tuần bắt đầu từ thứ Hai. Hôm nay tô cam, ngày có sự kiện có chấm bên dưới.
struct MonthCard: View {
    let date: Date
    let eventDays: Set<Int>
    let scale: CGFloat

    private struct Cell: Identifiable {
        let id: Int
        let day: Int?
    }

    var body: some View {
        let calendar = Calendar(identifier: .gregorian)
        let parts = calendar.dateComponents([.day, .month], from: date)
        let holiday = Holiday.next(from: date)
        let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: 7)

        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(DateNames.month(parts.month ?? 1))
                    .font(.saira(22 * scale, .medium))
                    .foregroundStyle(Palette.text)
                Spacer()
                if let holiday {
                    Text("\(holiday.name) · \(holiday.countdown)")
                        .font(.saira(16 * scale))
                        .foregroundStyle(Palette.secondary)
                }
            }
            .lineLimit(1)
            .frame(height: 32 * scale)

            LazyVGrid(columns: columns, spacing: 0) {
                ForEach([2, 3, 4, 5, 6, 7, 1], id: \.description) { weekday in
                    Text(DateNames.shortWeekday(weekday))
                        .font(.saira(15 * scale))
                        .foregroundStyle(Palette.secondary)
                        .frame(height: 26 * scale)
                }
                ForEach(Self.cells(for: date, calendar: calendar)) { cell in
                    dayCell(cell, isToday: cell.day == parts.day)
                }
            }
        }
    }

    @ViewBuilder private func dayCell(_ cell: Cell, isToday: Bool) -> some View {
        if let day = cell.day {
            let isWeekend = cell.id % 7 > 4
            let color: Color = isToday ? Palette.onAccent : (isWeekend ? Palette.secondary : Palette.text)
            Text(verbatim: "\(day)")
                .font(.saira(18 * scale, isToday ? .semibold : .regular))
                .foregroundStyle(color)
                .monospacedDigit()
                .frame(width: 30 * scale, height: 30 * scale)
                .background(Circle().fill(isToday ? Palette.accent : .clear))
                .overlay(alignment: .bottom) {
                    Circle()
                        .fill(eventDays.contains(day) && !isToday ? Palette.accent : .clear)
                        .frame(width: 5 * scale, height: 5 * scale)
                        .offset(y: 2 * scale)
                }
                .frame(height: 34 * scale)
        } else {
            Color.clear.frame(height: 34 * scale)
        }
    }

    private static func cells(for date: Date, calendar: Calendar) -> [Cell] {
        guard let month = calendar.dateInterval(of: .month, for: date),
              let count = calendar.range(of: .day, in: .month, for: date)?.count
        else { return [] }
        let offset = (calendar.component(.weekday, from: month.start) + 5) % 7
        return (0..<(offset + count)).map { Cell(id: $0, day: $0 < offset ? nil : $0 - offset + 1) }
    }
}

// MARK: - Thời tiết

/// Mỗi cột một ngày, 5 chấm là khả năng mưa từ 0 đến 100%, dưới cùng là nhiệt độ cao nhất.
struct WeatherWidget: View {
    @ObservedObject var weather: WeatherStore
    let date: Date
    let scale: CGFloat

    private static let dots = 5

    var body: some View {
        let report = weather.current(at: date)

        VStack(alignment: .leading, spacing: 0) {
            WidgetTitle(text: weather.city.name, scale: scale)

            HStack(alignment: .firstTextBaseline, spacing: 12 * scale) {
                Text(report.map { "\(Int($0.temperature.rounded()))°" } ?? "–")
                    .font(.saira(32 * scale, .medium))
                    .foregroundStyle(Palette.text)
                Text(report?.conditionText ?? tr("Loading", "Đang tải", "加载中"))
                    .font(.saira(17 * scale))
                    .foregroundStyle(Palette.secondary)
                Spacer()
                Text(tr("Chance of rain", "Khả năng mưa", "降雨概率"))
                    .font(.saira(15 * scale))
                    .foregroundStyle(Palette.secondary)
            }
            .lineLimit(1)
            .frame(height: 42 * scale)

            HStack(spacing: 0) {
                ForEach(report?.upcomingDays(from: date) ?? []) { day in
                    column(for: day)
                        .frame(maxWidth: .infinity)
                }
            }
            // Cột canh giữa nên nới ra hai bên, để chữ thẳng mép với tiêu đề.
            .padding(.horizontal, -20 * scale)
            .padding(.top, 14 * scale)
        }
    }

    private func rainDot(isLit: Bool) -> some View {
        let diameter: CGFloat = isLit ? 8 : 4
        return Circle()
            .fill(isLit ? Palette.text : Palette.future)
            .frame(width: diameter * scale, height: diameter * scale)
            .frame(width: 8 * scale, height: 8 * scale)
    }

    private func column(for day: DayForecast) -> some View {
        let isToday = Calendar.current.isDate(day.date, inSameDayAs: date)
        let share: Double = Double(day.rainChance) / 100
        let lit = Int((share * Double(Self.dots)).rounded())
        let high = "\(Int(day.high.rounded()))°"
        let weekday = Calendar(identifier: .gregorian).component(.weekday, from: day.date)

        return VStack(spacing: 6 * scale) {
            Text(isToday ? tr("Today", "Nay", "今天") : DateNames.shortWeekday(weekday))
                .font(.saira(15 * scale))
                .foregroundStyle(isToday ? Palette.text : Palette.secondary)
                .frame(height: 20 * scale)
            VStack(spacing: 6 * scale) {
                ForEach(0..<Self.dots, id: \.self) { index in
                    // Đếm từ dưới lên: chấm cuối cùng sáng trước.
                    rainDot(isLit: Self.dots - index <= lit)
                }
            }
            Text(high)
                .font(.saira(17 * scale, .medium))
                .foregroundStyle(Palette.text)
                .frame(height: 24 * scale)
        }
        .lineLimit(1)
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(DateNames.weekday(weekday)), \(high), \(day.rainChance)%")
    }
}
