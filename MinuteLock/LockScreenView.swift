import SwiftUI

/// Kích thước lấy từ bản thiết kế 1512×982, nhân với `scale` theo màn hình thật.
private enum Layout {
    static let design = CGSize(width: 1512, height: 982)
    static let margin: CGFloat = 96
    static let headerTop: CGFloat = 44
    static let fieldTop: CGFloat = 112
    static let cell: CGFloat = 22
    static let fieldSize = CGSize(width: cell * CGFloat(MinuteField.columns),
                                  height: cell * CGFloat(MinuteField.rows))
    static let panelWidth: CGFloat = 440
}

/// Phần chữ và chấm của màn hình khóa. Nền do OverlayController đặt bên dưới, là một ảnh tĩnh.
struct LockScreenView: View {
    let stats: SystemStats
    let weather: WeatherStore
    let calendar: CalendarStore
    @ObservedObject var languages = LanguageStore.shared

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let scale = min(size.width / Layout.design.width, size.height / Layout.design.height)

            ZStack {
                TimelineView(.everyMinute) { context in
                    MinuteScreen(weather: weather, date: context.date, scale: scale)
                }
                .frame(width: Layout.design.width * scale, height: Layout.design.height * scale)

                // Dòng cuối của hai khối ngang hàng với ô mật khẩu: macOS đặt ô này
                // cách đáy khoảng 106 điểm trên màn hình lớn, 50 điểm trên MacBook.
                HStack(alignment: .bottom, spacing: 0) {
                    TimelineView(.everyMinute) { context in
                        AgendaPanel(calendar: calendar, date: context.date, scale: scale)
                    }
                    .frame(width: Layout.panelWidth * scale)
                    Spacer()
                    MeterPanel(stats: stats, scale: scale)
                        .frame(width: Layout.panelWidth * scale)
                }
                .padding(.horizontal, Layout.margin * scale)
                .frame(width: Layout.design.width * scale)
                .padding(.bottom, size.height >= 1200 ? 106 : 50)
                .frame(maxHeight: .infinity, alignment: .bottom)
            }
            .frame(width: size.width, height: size.height)
        }
        .ignoresSafeArea()
        .id(languages.language) // đổi ngôn ngữ thì dựng lại toàn bộ chữ
    }
}

private struct MinuteScreen: View {
    @ObservedObject var weather: WeatherStore
    let date: Date
    let scale: CGFloat

    var body: some View {
        let field = MinuteField(date: date)

        ZStack(alignment: .topLeading) {
            Color.clear

            header
                .frame(width: Layout.fieldSize.width * scale)
                .offset(x: Layout.margin * scale, y: Layout.headerTop * scale)

            ForEach([0, 6, 12, 18], id: \.self) { hour in
                Text(String(format: "%02d", hour))
                    .frame(width: 32 * scale, height: Layout.cell * scale, alignment: .trailing)
                    .offset(x: 48 * scale,
                            y: (Layout.fieldTop + CGFloat(hour) * Layout.cell) * scale)
            }
            .font(.saira(14 * scale))
            .foregroundStyle(Palette.axis)

            DotGrid(field: field, scale: scale)
                .frame(width: Layout.fieldSize.width * scale, height: Layout.fieldSize.height * scale)
                .offset(x: Layout.margin * scale, y: Layout.fieldTop * scale)

            ForEach([0, 15, 30, 45], id: \.self) { minute in
                Text(String(format: ":%02d", minute))
                    .offset(x: (Layout.margin + CGFloat(minute) * Layout.cell + 3) * scale,
                            y: (Layout.fieldTop + Layout.fieldSize.height + 10) * scale)
            }
            .font(.saira(14 * scale))
            .foregroundStyle(Palette.axis)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(date.formatted(date: .complete, time: .shortened))
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(Self.dateTitle(for: date))
                .font(.saira(26 * scale, .medium))
                .foregroundStyle(Palette.text)
            Text(LunarDate(date: date).text)
                .font(.saira(18 * scale))
                .foregroundStyle(Palette.secondary)
                .padding(.leading, 12 * scale)
            Spacer()
            if let report = weather.current(at: date) {
                Text(report.summary.text)
                    .font(.saira(18 * scale))
                    .foregroundStyle(Palette.secondary)
            }
        }
        .monospacedDigit()
    }

    private static func dateTitle(for date: Date) -> String {
        let parts = Calendar(identifier: .gregorian).dateComponents([.weekday, .day, .month], from: date)
        let weekday = DateNames.weekday(parts.weekday ?? 1)
        let (day, month) = (parts.day ?? 1, parts.month ?? 1)
        return tr("\(weekday), \(DateNames.month(month)) \(day)", "\(weekday), \(day) tháng \(month)", "\(month)月\(day)日 \(weekday)")
    }
}

private struct DotGrid: View {
    let field: MinuteField
    let scale: CGFloat

    var body: some View {
        // Tô từng chấm riêng: gộp hàng trăm chấm vào một Path làm vài chấm bị sứt mép.
        Canvas { context, _ in
            for index in 0..<MinuteField.count where index != field.now {
                let style = Self.style(for: field.dot(at: index))
                let dot = Path.dot(at: center(of: index), diameter: style.diameter * scale)
                context.fill(dot, with: .color(style.color))
            }
        }
        .overlay {
            NowDot(minute: field.now, diameter: 18 * scale).position(center(of: field.now))
        }
    }

    private static func style(for dot: MinuteField.Dot) -> (diameter: CGFloat, color: Color) {
        switch dot {
        case .past: return (6, Palette.past)
        case .future: return (3, Palette.future)
        case .digit: return (17, Palette.digit)
        }
    }

    private func center(of index: Int) -> CGPoint {
        let cell = Layout.cell * scale
        return CGPoint(x: (CGFloat(index % MinuteField.columns) + 0.5) * cell,
                       y: (CGFloat(index / MinuteField.columns) + 0.5) * cell)
    }
}

/// Phút hiện tại: chấm cam có vòng tròn.
/// Vòng lan ra 3 nhịp khi màn hình vừa sáng và 1 nhịp mỗi khi sang phút mới, còn lại đứng yên.
/// Không lặp mãi, vì chuyển động liên tục bắt màn hình phải vẽ lại suốt lúc khóa máy.
private struct NowDot: View {
    let minute: Int
    let diameter: CGFloat
    @ObservedObject var display = DisplayState.shared

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var expanded = true
    @State private var lastMinute: Int?

    private struct Trigger: Equatable {
        let minute: Int
        let isAwake: Bool
    }

    var body: some View {
        ZStack {
            Circle()
                .stroke(Palette.accent, lineWidth: diameter / 9)
                .scaleEffect(1.6)
                .opacity(0.45)
            Circle()
                .stroke(Palette.accent, lineWidth: diameter / 9)
                .scaleEffect(expanded ? 2.6 : 1)
                .opacity(expanded ? 0 : 0.9)
            Circle()
                .fill(Palette.accent)
        }
        .frame(width: diameter, height: diameter)
        .task(id: Trigger(minute: minute, isAwake: display.isAwake)) { await pulse() }
    }

    private func pulse() async {
        guard display.isAwake, !reduceMotion else {
            expanded = true
            lastMinute = nil
            return
        }
        let count = lastMinute == nil ? 3 : 1
        lastMinute = minute

        for _ in 0..<count {
            // Đang gõ mật khẩu thì đứng yên.
            if UserInput.isTyping {
                try? await Task.sleep(for: .seconds(2))
                if Task.isCancelled { return }
                continue
            }
            expanded = false
            try? await Task.sleep(for: .milliseconds(50))
            withAnimation(.easeOut(duration: 1.6)) { expanded = true }
            try? await Task.sleep(for: .seconds(2))
            if Task.isCancelled { return }
        }
    }
}

#Preview {
    LockScreenView(stats: SystemStats(), weather: WeatherStore(), calendar: CalendarStore())
        .frame(width: 1512, height: 982)
}
