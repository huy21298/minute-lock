import SwiftUI

/// Góc dưới bên trái, cao bằng bốn dòng số liệu bên phải.
/// - Từ 3 sự kiện: hiện tối đa 4 dòng lịch.
/// - 1 hoặc 2 sự kiện: lịch ở trên, lưới ngày trong năm ở dưới.
/// - Không có sự kiện: đếm ngược ngày lễ và lưới ngày trong năm.
struct AgendaPanel: View {
    @ObservedObject var calendar: CalendarStore
    let date: Date
    let scale: CGFloat

    var body: some View {
        let events = calendar.upcoming(at: date, limit: 4)
        let progress = YearProgress(date: date)

        VStack(alignment: .leading, spacing: 0) {
            if events.isEmpty {
                countdown(progress)
            } else {
                VStack(spacing: 16 * scale) {
                    ForEach(events) { event in
                        EventRow(when: event.whenText(at: date),
                                 title: calendar.showsTitles ? event.title : tr("Busy", "Bận", "忙碌"),
                                 isHappening: event.isHappening(at: date),
                                 scale: scale)
                    }
                }
            }
            Spacer(minLength: 0)
            if events.count < 3 {
                YearGrid(progress: progress, scale: scale)
            }
        }
        .frame(height: 152 * scale)
    }

    private func countdown(_ progress: YearProgress) -> some View {
        let holiday = Holiday.next(from: date)

        return VStack(alignment: .leading, spacing: 0) {
            Text(holiday?.name ?? tr("This year", "Trong năm", "今年"))
                .font(.saira(15 * scale))
                .foregroundStyle(Palette.secondary)
                .frame(height: 22 * scale)
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text(holiday?.countdown ?? tr("\(progress.total - progress.day) days left",
                                              "Còn \(progress.total - progress.day) ngày", "还有 \(progress.total - progress.day) 天"))
                    .font(.saira(32 * scale, .medium))
                    .foregroundStyle(Palette.text)
                Spacer()
                HStack(spacing: 5 * scale) {
                    Text(tr("Day", "Ngày", "天数"))
                    Text("\(progress.day)")
                        .font(.saira(17 * scale, .semibold))
                        .foregroundStyle(Palette.accent)
                    Text("/ \(progress.total)")
                }
                .font(.saira(17 * scale))
                .foregroundStyle(Palette.secondary)
            }
            .frame(height: 42 * scale)
        }
        .monospacedDigit()
    }
}

private struct EventRow: View {
    let when: String
    let title: String
    let isHappening: Bool
    let scale: CGFloat

    var body: some View {
        HStack(spacing: 16 * scale) {
            Text(when)
                .font(.saira(17 * scale))
                .foregroundStyle(isHappening ? Palette.accent : Palette.secondary)
                .monospacedDigit()
                .frame(width: 98 * scale, alignment: .leading)
            Text(title)
                .font(.saira(17 * scale, .medium))
                .foregroundStyle(Palette.text)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .lineLimit(1)
        .frame(height: 26 * scale)
    }
}

/// Mỗi chấm một ngày, chấm cam là hôm nay.
private struct YearGrid: View {
    let progress: YearProgress
    let scale: CGFloat

    var body: some View {
        Canvas { context, size in
            let step = size.width / CGFloat(progress.columns)
            for day in 1...progress.total {
                let cell = progress.firstRow + day - 1
                let center = CGPoint(x: (CGFloat(cell / 7) + 0.5) * step,
                                     y: (CGFloat(cell % 7) + 0.5) * step)
                let diameter: CGFloat = day == progress.day ? 9 : (day < progress.day ? 5 : 3.5)
                let color = day == progress.day ? Palette.accent
                    : (day < progress.day ? Palette.past : Palette.future)
                context.fill(.dot(at: center, diameter: diameter * scale), with: .color(color))
            }
        }
        .aspectRatio(CGFloat(progress.columns) / 7, contentMode: .fit)
    }
}
