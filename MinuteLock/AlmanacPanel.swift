import AppKit
import SwiftUI

/// Khung lịch vạn niên. Hai mũi tên để lùi, tới từng ngày, nút lịch để chọn ngày bất kỳ.
struct AlmanacPanel: View {
    let date: Date
    let scale: CGFloat

    /// Ngày đang tra, nil là hôm nay.
    @State private var picked: Date?

    var body: some View {
        let shown = picked ?? date
        let almanac = Almanac(date: shown)

        VStack(alignment: .leading, spacing: 0) {
            header(shown)
                .frame(height: 24 * scale)

            HStack(alignment: .firstTextBaseline) {
                Text(tr("\(almanac.day.name) day", "Ngày \(almanac.day.name)", "\(almanac.day.name)日"))
                    .font(.saira(26 * scale, .medium))
                    .foregroundStyle(Palette.text)
                Spacer()
                HStack(spacing: 7 * scale) {
                    Circle()
                        .fill(almanac.isAuspicious ? Palette.accent : Palette.secondary)
                        .frame(width: 9 * scale, height: 9 * scale)
                    Text(almanac.isAuspicious ? tr("Auspicious", "Hoàng đạo", "黄道日") : tr("Inauspicious", "Hắc đạo", "黑道日"))
                        .font(.saira(17 * scale, .medium))
                        .foregroundStyle(almanac.isAuspicious ? Palette.text : Palette.secondary)
                }
            }
            .frame(height: 36 * scale)

            Group {
                Text(tr("\(almanac.month.name) month, \(almanac.year.name) year",
                        "Tháng \(almanac.month.name), năm \(almanac.year.name)",
                        "\(almanac.year.name)年 \(almanac.month.name)月"))
                Text(tr("\(almanac.solarTerm), Trực \(almanac.officer), clashes with \(almanac.clash)",
                        "\(almanac.solarTerm), trực \(almanac.officer), xung tuổi \(almanac.clash)",
                        "\(almanac.solarTerm)，\(almanac.officer)日，冲\(almanac.clash)"))
            }
            .font(.saira(16 * scale))
            .foregroundStyle(Palette.secondary)
            .minimumScaleFactor(0.85)
            .frame(height: 22 * scale)

            Spacer(minLength: 0)
            HourStrip(goodHours: almanac.goodHours,
                      current: picked == nil ? Almanac.branch(ofHourAt: date) : nil, scale: scale)
        }
        .lineLimit(1)
    }

    private func header(_ shown: Date) -> some View {
        HStack(spacing: 0) {
            Button { picked = nil } label: {
                Text(picked == nil ? tr("Almanac", "Lịch vạn niên", "万年历") : Self.title(shown))
                    .font(.saira(16 * scale))
                    .foregroundStyle(picked == nil ? Palette.secondary : Palette.accent)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(tr("Back to today", "Về hôm nay", "回到今天"))
            Spacer()
            arrow("chevron.left", tr("Previous day", "Ngày trước", "前一天")) { move(-1) }
            arrow("calendar", tr("Choose a date", "Chọn ngày", "选择日期")) { chooseDate() }
            arrow("chevron.right", tr("Next day", "Ngày sau", "后一天")) { move(1) }
        }
        // Mũi tên canh giữa trong ô bấm, nên nới ra cho thẳng mép phải.
        .padding(.trailing, -10 * scale)
    }

    private func arrow(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 15 * scale, weight: .medium))
                .foregroundStyle(Palette.text)
                .frame(width: 34 * scale, height: 30 * scale)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func move(_ days: Int) {
        let calendar = Calendar(identifier: .gregorian)
        let target = calendar.date(byAdding: .day, value: days, to: picked ?? date) ?? date
        picked = calendar.isDate(target, inSameDayAs: date) ? nil : target
    }

    private func chooseDate() {
        let calendar = Calendar(identifier: .gregorian)
        let picker = NSDatePicker()
        picker.datePickerStyle = .clockAndCalendar
        picker.datePickerElements = .yearMonthDay
        picker.calendar = calendar
        picker.locale = AppLanguage.current.locale
        picker.dateValue = picked ?? date
        picker.minDate = calendar.date(from: DateComponents(year: 1800, month: 2, day: 1))
        picker.maxDate = calendar.date(from: DateComponents(year: 2199, month: 12, day: 1))
        picker.sizeToFit()

        // Ô gõ ngày, để nhảy nhanh tới năm xa.
        let field = NSDatePicker()
        field.datePickerStyle = .textFieldAndStepper
        field.datePickerElements = .yearMonthDay
        field.calendar = calendar
        field.locale = picker.locale
        field.minDate = picker.minDate
        field.maxDate = picker.maxDate
        field.dateValue = picker.dateValue
        let link = DateLink(field, picker)
        field.sizeToFit()

        let stack = NSStackView(views: [field, picker])
        stack.orientation = .vertical
        stack.spacing = 12
        stack.frame = NSRect(origin: .zero, size: stack.fittingSize)

        let alert = NSAlert()
        alert.messageText = tr("Look up a date", "Tra ngày", "查询日期")
        alert.accessoryView = stack
        alert.addButton(withTitle: tr("Show", "Xem", "查看"))
        alert.addButton(withTitle: tr("Cancel", "Hủy", "取消"))
        NSApplication.shared.activate(ignoringOtherApps: true)
        let response = withExtendedLifetime(link) { alert.runModal() }
        guard response == .alertFirstButtonReturn else { return }
        let target = picker.dateValue
        picked = calendar.isDate(target, inSameDayAs: date) ? nil : target
    }

    private static func title(_ date: Date) -> String {
        let parts = Calendar(identifier: .gregorian).dateComponents([.weekday, .day, .month, .year], from: date)
        let (day, month, year) = (parts.day ?? 1, parts.month ?? 1, parts.year ?? 2027)
        let weekday = DateNames.weekday(parts.weekday ?? 1)
        let lunar = LunarDate(date: date)
        return tr("\(DateNames.month(month).prefix(3)) \(day), \(year) (lunar \(lunar.day)/\(lunar.month))",
                  "\(weekday) \(day)/\(month)/\(year), \(lunar.day)/\(lunar.month) âm",
                  "\(year)年\(month)月\(day)日 \(weekday)")
    }
}

/// Sáu giờ hoàng đạo của ngày, kèm khung giờ. Đang trong giờ nào thì giờ đó màu cam.
private struct HourStrip: View {
    let goodHours: [Bool]
    let current: Int?
    let scale: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: 2 * scale) {
            Text(tr("Auspicious hours", "Giờ hoàng đạo", "吉时"))
                .font(.saira(15 * scale))
                .foregroundStyle(Palette.secondary)
            HStack(spacing: 0) {
                ForEach((0..<12).filter { goodHours[$0] }, id: \.self) { index in
                    hour(index)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private func hour(_ index: Int) -> some View {
        // Giờ Tý từ 23 đến 1, mỗi giờ sau đó dài hai tiếng.
        let start = (index * 2 + 23) % 24
        let range = "\(start)–\(index * 2 + 1)"
        let isNow = index == current

        return VStack(alignment: .leading, spacing: 0) {
            Text(Almanac.branchName(index))
                .font(.saira(17 * scale, .medium))
                .foregroundStyle(isNow ? Palette.accent : Palette.text)
            Text(tr(range, "\(range)h", range))
                .font(.saira(14 * scale))
                .foregroundStyle(isNow ? Palette.accent : Palette.secondary)
                .monospacedDigit()
        }
        .fixedSize()
        .accessibilityElement(children: .combine)
    }
}

/// Giữ ô gõ ngày và tờ lịch luôn cùng một ngày.
@MainActor
private final class DateLink: NSObject {
    private let pickers: [NSDatePicker]

    init(_ pickers: NSDatePicker...) {
        self.pickers = pickers
        super.init()
        for picker in pickers {
            picker.target = self
            picker.action = #selector(changed(_:))
        }
    }

    @objc private func changed(_ sender: NSDatePicker) {
        for picker in pickers where picker !== sender { picker.dateValue = sender.dateValue }
    }
}
