import AppKit
import SwiftUI

/// Khung lịch: hôm nay và ngày mai cạnh nhau, chia theo giờ. Bấm vào thì mở app Lịch.
struct TimelinePanel: View {
    @ObservedObject var calendar: CalendarStore
    let date: Date
    let scale: CGFloat

    var body: some View {
        let today = calendar.schedule(daysAhead: 0, from: date)
        let tomorrow = calendar.schedule(daysAhead: 1, from: date)
        let allDayRows = min(max(today.allDay.count, tomorrow.allDay.count), DayColumn.maxAllDayRows)
        let hour = Calendar.current.component(.hour, from: date)

        Button(action: openCalendar) {
            HStack(alignment: .top, spacing: 28 * scale) {
                DayColumn(title: tr("Today", "Hôm nay", "今天"), schedule: today,
                          firstHour: min(hour, 24 - DayColumn.hours), allDayRows: allDayRows, now: date, scale: scale)
                DayColumn(title: tr("Tomorrow", "Ngày mai", "明天"), schedule: tomorrow,
                          firstHour: Self.firstHour(for: tomorrow), allDayRows: allDayRows, now: nil, scale: scale)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint(tr("Opens Calendar", "Mở app Lịch", "打开日历"))
    }

    /// Bình thường bắt đầu từ 7 giờ. Có lịch sớm hơn, hoặc chỉ có lịch tối, thì dời theo.
    private static func firstHour(for schedule: DaySchedule) -> Int {
        guard let first = schedule.timed.first else { return 7 }
        let hour = Int(max(0, first.start.timeIntervalSince(schedule.date)) / 3600)
        if hour < 7 { return hour }
        return hour >= 7 + DayColumn.hours ? 24 - DayColumn.hours : 7
    }

    private func openCalendar() {
        if let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.iCal") {
            NSWorkspace.shared.open(app)
        }
    }
}

private struct DayColumn: View {
    static let hours = 12
    static let maxAllDayRows = 2
    private static let labelWidth: CGFloat = 36

    let title: String
    let schedule: DaySchedule
    let firstHour: Int
    let allDayRows: Int
    /// Chỉ có ở cột hôm nay, để vẽ vạch giờ hiện tại.
    let now: Date?
    let scale: CGFloat

    private struct Block: Identifiable {
        let item: CalendarItem
        /// Tính bằng giờ, từ đầu khung giờ đang hiện.
        let top: Double
        let length: Double
        var lane = 0
        var lanes = 1

        var id: String { item.id }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            VStack(alignment: .leading, spacing: 4 * scale) {
                ForEach(schedule.allDay.prefix(Self.maxAllDayRows)) { item in
                    Text(item.title)
                        .font(.saira(15 * scale, .medium))
                        .foregroundStyle(Palette.text)
                        .lineLimit(1)
                        .padding(.horizontal, 10 * scale)
                        .frame(maxWidth: .infinity, minHeight: 26 * scale, maxHeight: 26 * scale, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 7 * scale).fill(Color.white.opacity(0.14)))
                }
            }
            .frame(height: CGFloat(allDayRows) * 30 * scale, alignment: .top)

            GeometryReader { area in
                hourGrid(size: area.size)
            }
            .padding(.top, 8 * scale)

            Text(moreText)
                .font(.saira(15 * scale))
                .foregroundStyle(Palette.secondary)
                .lineLimit(1)
                .frame(height: 22 * scale)
        }
    }

    private var header: some View {
        let parts = Calendar(identifier: .gregorian).dateComponents([.weekday, .day], from: schedule.date)

        return VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.saira(16 * scale))
                .foregroundStyle(now == nil ? Palette.secondary : Palette.accent)
            HStack(alignment: .firstTextBaseline, spacing: 10 * scale) {
                Text(verbatim: "\(parts.day ?? 1)")
                    .font(.saira(36 * scale, .medium))
                    .monospacedDigit()
                Text(DateNames.weekday(parts.weekday ?? 1))
                    .font(.saira(18 * scale))
            }
            .foregroundStyle(Palette.text)
        }
        .lineLimit(1)
        .frame(height: 86 * scale, alignment: .top)
    }

    private func hourGrid(size: CGSize) -> some View {
        let hourHeight: CGFloat = size.height / CGFloat(Self.hours)
        let left: CGFloat = Self.labelWidth * scale
        let width: CGFloat = size.width - left

        return ZStack(alignment: .topLeading) {
            ForEach(0..<Self.hours, id: \.self) { index in
                HStack(spacing: 0) {
                    Text(String(format: "%02d", firstHour + index))
                        .font(.saira(15 * scale))
                        .foregroundStyle(Palette.secondary)
                        .monospacedDigit()
                        .frame(width: left, alignment: .leading)
                    Rectangle()
                        .fill(Color.white.opacity(0.14))
                        .frame(height: 1)
                }
                .frame(height: 20 * scale)
                .offset(y: CGFloat(index) * hourHeight)
            }

            if let now {
                let hours = now.timeIntervalSince(schedule.date) / 3600 - Double(firstHour)
                HStack(spacing: 0) {
                    Circle().frame(width: 9 * scale, height: 9 * scale)
                    Rectangle().frame(height: 2 * scale)
                }
                .foregroundStyle(Palette.accent)
                .frame(width: width + 9 * scale, height: 9 * scale)
                .offset(x: left - 9 * scale, y: CGFloat(hours) * hourHeight + 5.5 * scale)
            }

            ForEach(blocks) { block in
                let laneWidth: CGFloat = width / CGFloat(block.lanes)
                let height: CGFloat = max(CGFloat(block.length) * hourHeight - 3 * scale, 24 * scale)
                eventBlock(block, height: height)
                    .frame(width: laneWidth - 3 * scale, height: height, alignment: .topLeading)
                    .offset(x: left + CGFloat(block.lane) * laneWidth,
                            y: CGFloat(block.top) * hourHeight + 10 * scale)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .clipped()
    }

    private func eventBlock(_ block: Block, height: CGFloat) -> some View {
        let isHappening = now.map { block.item.isHappening(at: $0) } ?? false

        return HStack(alignment: .top, spacing: 8 * scale) {
            Rectangle()
                .fill(isHappening ? Palette.accent : Palette.text)
                .frame(width: 3 * scale)
            VStack(alignment: .leading, spacing: 0) {
                Text(block.item.title)
                    .font(.saira(15 * scale, .medium))
                    .foregroundStyle(Palette.text)
                if height >= 44 * scale {
                    Text(block.item.timeRange)
                        .font(.saira(14 * scale))
                        .foregroundStyle(Palette.secondary)
                        .monospacedDigit()
                }
            }
            .lineLimit(1)
            .padding(.top, 1 * scale)
            Spacer(minLength: 0)
        }
        // Nền đặc để vạch giờ không cắt ngang chữ.
        .background(Color(white: 0.3).opacity(0.92))
        .clipShape(RoundedRectangle(cornerRadius: 6 * scale))
    }

    /// Các sự kiện rơi vào khung giờ đang hiện. Trùng giờ thì xếp cạnh nhau.
    private var blocks: [Block] {
        var result: [Block] = []
        var group: [Int] = []
        var groupEnd = -Double.infinity

        func closeGroup() {
            let lanes = (group.map { result[$0].lane }.max() ?? 0) + 1
            for index in group { result[index].lanes = lanes }
            group.removeAll()
        }

        for item in schedule.timed {
            let start: Double = item.start.timeIntervalSince(schedule.date) / 3600 - Double(firstHour)
            let end: Double = item.end.timeIntervalSince(schedule.date) / 3600 - Double(firstHour)
            let top: Double = max(start, 0)
            let bottom: Double = min(max(end, start + 0.5), Double(Self.hours))
            guard bottom > 0, top < Double(Self.hours) else { continue }

            if top >= groupEnd { closeGroup() }
            var block = Block(item: item, top: top, length: max(bottom - top, 0.5))
            let taken = Set(group.filter { result[$0].top + result[$0].length > top }.map { result[$0].lane })
            while taken.contains(block.lane) { block.lane += 1 }
            group.append(result.count)
            result.append(block)
            groupEnd = max(groupEnd, top + block.length)
        }
        closeGroup()
        return result
    }

    private var moreText: String {
        if schedule.timed.isEmpty && schedule.allDay.isEmpty { return tr("No events", "Không có lịch", "没有日程") }
        let last = schedule.date.addingTimeInterval(Double(firstHour + Self.hours) * 3600)
        let hidden = max(schedule.allDay.count - Self.maxAllDayRows, 0) + schedule.timed.filter { $0.start >= last }.count
        return hidden == 0 ? "" : tr("\(hidden) more", "Còn \(hidden) sự kiện khác", "还有 \(hidden) 个日程")
    }
}
