import SwiftUI

/// Khung bầu trời: mặt trăng bằng chấm đúng pha của hôm nay, các ngày trong tháng âm, và đường đi của mặt trời.
/// Kéo trên hàng trăng nhỏ để xem trăng của ngày khác, thả ra thì về hôm nay.
struct MoonPanel: View {
    let date: Date
    let city: City
    let scale: CGFloat

    /// Thứ tự trong tháng âm của ngày đang kéo tới, 0 là mùng 1.
    @State private var scrubbed: Int?

    var body: some View {
        let month = LunarMonth(containing: date)
        let shown = scrubbed.map { month.noon(of: $0) } ?? date
        let phase = MoonPhase(date: shown)
        let percent = Int((phase.illumination * 100).rounded())

        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(scrubbed == nil ? tr("Moon", "Mặt trăng", "月亮") : Self.dayText(shown))
                    .font(.saira(22 * scale, .medium))
                    .foregroundStyle(Palette.text)
                Spacer()
                Text(tr("\(percent)% lit", "Sáng \(percent)%", "亮度 \(percent)%"))
                    .font(.saira(16 * scale))
                    .foregroundStyle(Palette.secondary)
                    .monospacedDigit()
            }
            .lineLimit(1)

            Spacer(minLength: 0)
            DotMoon(angle: phase.angle, scale: scale)
                .accessibilityLabel(phase.name)
            Spacer(minLength: 0)

            VStack(spacing: 2 * scale) {
                Text(phase.name)
                    .font(.saira(22 * scale, .medium))
                    .foregroundStyle(Palette.text)
                Text(month.fullMoonText(from: scrubbed ?? month.today))
                    .font(.saira(16 * scale))
                    .foregroundStyle(Palette.secondary)
            }
            .lineLimit(1)

            MonthStrip(month: month, selected: scrubbed ?? month.today, scale: scale) { scrubbed = $0 }
                .padding(.top, 12 * scale)

            SunArc(date: date, city: city, scale: scale)
                .padding(.top, 10 * scale)
        }
    }

    private static func dayText(_ date: Date) -> String {
        let parts = Calendar(identifier: .gregorian).dateComponents([.weekday, .day, .month], from: date)
        let (day, month) = (parts.day ?? 1, parts.month ?? 1)
        let weekday = DateNames.weekday(parts.weekday ?? 1)
        return tr("\(DateNames.shortWeekday(parts.weekday ?? 1)), \(DateNames.month(month).prefix(3)) \(day)",
                  "\(weekday) \(day)/\(month)", "\(month)月\(day)日 \(weekday)")
    }
}

/// Tháng âm chứa một ngày.
private struct LunarMonth {
    let firstDay: Date
    /// 29 hoặc 30 ngày.
    let length: Int
    /// 0 là mùng 1.
    let today: Int

    private static let calendar = Calendar(identifier: .gregorian)

    init(containing date: Date) {
        let day = LunarDate(date: date).day
        let start = Self.calendar.startOfDay(for: date)
        firstDay = Self.calendar.date(byAdding: .day, value: 1 - day, to: start) ?? start
        today = day - 1
        let last = Self.calendar.date(byAdding: .day, value: 29, to: firstDay) ?? start
        length = LunarDate(date: last).day == 30 ? 30 : 29
    }

    func noon(of index: Int) -> Date {
        let day = Self.calendar.date(byAdding: .day, value: index, to: firstDay) ?? firstDay
        return day.addingTimeInterval(12 * 3600)
    }

    /// Rằm là ngày 15 âm lịch, tức thứ tự 14.
    func fullMoonText(from index: Int) -> String {
        let left = index <= 14 ? 14 - index : length - index + 14
        if left == 0 { return tr("15th lunar day", "Ngày rằm", "农历十五") }
        return tr("\(left) \(left == 1 ? "day" : "days") to the 15th lunar day", "Còn \(left) ngày tới rằm", "距十五还有 \(left) 天")
    }
}

// MARK: - Mặt trăng

private struct DotMoon: View {
    let angle: Double
    let scale: CGFloat

    private static let radius: CGFloat = 146
    private static let pitch: CGFloat = 5

    private struct Dot {
        let x, y: CGFloat
        /// Hướng bề mặt tại chấm đó: sang phải và về phía người nhìn.
        let right, toward: Double
        /// Bề mặt sáng hay tối, 0 đến 1.
        let albedo: Double
    }

    var body: some View {
        let sunRight: Double = sin(angle * .pi / 180)
        let sunToward: Double = -cos(angle * .pi / 180)

        Canvas { context, size in
            let middle: CGFloat = size.width / 2
            for dot in Self.dots {
                let facing: Double = dot.right * sunRight + dot.toward * sunToward
                let light: Double = pow(min(max((facing + 0.03) / 0.38, 0), 1), 0.7)
                let brightness: Double = light * dot.albedo
                let diameter: CGFloat = 1.3 + 2.9 * CGFloat(brightness)
                let opacity: Double = 0.18 + 0.82 * pow(brightness, 0.8)
                let center = CGPoint(x: middle + dot.x * scale, y: middle + dot.y * scale)
                context.fill(Path.dot(at: center, diameter: diameter * scale),
                             with: .color(Palette.digit.opacity(opacity)))
            }
        }
        .frame(width: Self.radius * 2 * scale, height: Self.radius * 2 * scale)
    }

    /// Lưới tổ ong phủ kín đĩa trăng. Chỉ tính một lần.
    private static let dots: [Dot] = {
        var dots: [Dot] = []
        let rowHeight: CGFloat = pitch * 0.866
        let count = Int(radius / rowHeight) + 1
        for row in -count...count {
            let shift: CGFloat = row % 2 == 0 ? 0 : 0.5
            for column in (-count - 1)...(count + 1) {
                let x: CGFloat = (CGFloat(column) + shift) * pitch
                let y: CGFloat = CGFloat(row) * rowHeight
                guard x * x + y * y < (radius - 2) * (radius - 2) else { continue }
                let right = Double(x / radius), up = Double(-y / radius)
                let toward: Double = (1 - right * right - up * up).squareRoot()
                dots.append(Dot(x: x, y: y, right: right, toward: toward, albedo: albedo(right, up, toward)))
            }
        }
        return dots
    }()

    private struct Spot {
        let latitude, longitude, radius, strength: Double

        /// Khoảng cách góc từ tâm vùng này tới một điểm, tính bằng độ.
        func distance(_ x: Double, _ y: Double, _ z: Double) -> Double {
            let la = latitude * .pi / 180, lo = longitude * .pi / 180
            let c: Double = x * cos(la) * sin(lo) + y * sin(la) + z * cos(la) * cos(lo)
            return acos(min(max(c, -1), 1)) * 180 / .pi
        }
    }

    /// Các "biển" tối trên mặt trăng, đúng vị trí thật: Mưa, Thanh Bình, Yên Tĩnh, Khủng Hoảng…
    private static let seas = [
        Spot(latitude: 33, longitude: -16, radius: 19, strength: 0.70),
        Spot(latitude: 28, longitude: 18, radius: 11, strength: 0.75),
        Spot(latitude: 8, longitude: 31, radius: 14, strength: 0.75),
        Spot(latitude: 17, longitude: 59, radius: 8, strength: 0.80),
        Spot(latitude: -8, longitude: 51, radius: 12, strength: 0.65),
        Spot(latitude: -15, longitude: 35, radius: 6, strength: 0.65),
        Spot(latitude: -21, longitude: -17, radius: 12, strength: 0.65),
        Spot(latitude: -24, longitude: -39, radius: 7, strength: 0.75),
        Spot(latitude: 18, longitude: -57, radius: 20, strength: 0.67),
        Spot(latitude: -4, longitude: -45, radius: 14, strength: 0.63),
        Spot(latitude: -10, longitude: -23, radius: 8, strength: 0.65),
        Spot(latitude: 13, longitude: 4, radius: 5, strength: 0.65),
        Spot(latitude: 57, longitude: -10, radius: 7, strength: 0.55),
        Spot(latitude: 57, longitude: 18, radius: 6, strength: 0.55),
        Spot(latitude: 40, longitude: -45, radius: 9, strength: 0.63),
    ]

    /// Các hố sáng: Tycho, Copernicus, Kepler, Aristarchus.
    private static let craters = [
        Spot(latitude: -43, longitude: -11, radius: 11, strength: 0.40),
        Spot(latitude: 10, longitude: -20, radius: 8.8, strength: 0.28),
        Spot(latitude: 8, longitude: -38, radius: 6.6, strength: 0.24),
        Spot(latitude: 24, longitude: -47, radius: 6.6, strength: 0.28),
    ]

    private static func albedo(_ x: Double, _ y: Double, _ z: Double) -> Double {
        let coarse: Double = sin(x * 9.1 + y * 4.3) * sin(y * 8.7 - z * 5.1)
        let fine: Double = sin(x * 17.3 - y * 13.9 + z * 7) * sin(y * 19.1 + x * 6.3)
        let grain: Double = (coarse + 0.6 * fine) / 1.6

        var land: Double = 1
        for sea in seas {
            let distance: Double = sea.distance(x, y, z) + grain * 5
            let k: Double = min(max((sea.radius * 1.08 - distance) / 9 + 0.4, 0), 1)
            land *= 1 - k * k * (3 - 2 * k) * sea.strength
        }
        var value: Double = 0.86 + 0.07 * grain - 0.47 * (1 - land)
        for crater in craters {
            value += crater.strength * pow(max(0, 1 - crater.distance(x, y, z) / crater.radius), 1.5)
        }
        return min(max(value, 0.2), 1)
    }
}

// MARK: - Tháng âm

/// Mỗi ngày một mặt trăng nhỏ. Vòng cam là ngày đang xem.
private struct MonthStrip: View {
    let month: LunarMonth
    let selected: Int
    let scale: CGFloat
    let onScrub: (Int?) -> Void

    var body: some View {
        GeometryReader { area in
            let step: CGFloat = area.size.width / CGFloat(month.length)

            Canvas { context, size in
                let radius: CGFloat = 4.4 * scale
                for index in 0..<month.length {
                    let center = CGPoint(x: (CGFloat(index) + 0.5) * step, y: size.height / 2)
                    context.fill(Path.dot(at: center, diameter: radius * 2), with: .color(Palette.future))
                    context.fill(Self.litPart(angle: MoonPhase(date: month.noon(of: index)).angle,
                                              center: center, radius: radius),
                                 with: .color(Palette.text))
                    if index == selected {
                        context.stroke(Path.dot(at: center, diameter: radius * 2 + 7 * scale),
                                       with: .color(Palette.accent), lineWidth: 2 * scale)
                    }
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { onScrub(min(max(Int($0.location.x / step), 0), month.length - 1)) }
                    .onEnded { _ in onScrub(nil) }
            )
        }
        .frame(height: 28 * scale)
        .accessibilityHidden(true)
    }

    /// Nửa vành ngoài phía có nắng, khép lại bằng đường ranh sáng tối hình nửa elip.
    private static func litPart(angle: Double, center: CGPoint, radius: CGFloat) -> Path {
        let side: CGFloat = angle < 180 ? 1 : -1
        let bulge = CGFloat(cos(angle * .pi / 180))
        var path = Path()
        for step in 0...16 {
            let a: Double = -Double.pi / 2 + Double.pi * Double(step) / 16
            let point = CGPoint(x: center.x + side * radius * CGFloat(cos(a)), y: center.y + radius * CGFloat(sin(a)))
            if step == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        for step in 0...16 {
            let a: Double = Double.pi / 2 - Double.pi * Double(step) / 16
            path.addLine(to: CGPoint(x: center.x + side * bulge * radius * CGFloat(cos(a)),
                                     y: center.y + radius * CGFloat(sin(a))))
        }
        path.closeSubpath()
        return path
    }
}

// MARK: - Mặt trời

/// Cung chấm từ lúc mặt trời mọc tới lúc lặn, chấm cam là vị trí bây giờ.
private struct SunArc: View {
    let date: Date
    let city: City
    let scale: CGFloat

    private static let dots = 45

    var body: some View {
        let place = city.coordinate
        let sun = SunTimes(date: date, latitude: place.latitude, longitude: place.longitude)
        let progress = sun.progress(at: date)

        VStack(spacing: 6 * scale) {
            Canvas { context, size in
                let radiusX: CGFloat = size.width / 2 - 8 * scale
                let radiusY: CGFloat = size.height - 19 * scale

                func point(_ share: Double) -> CGPoint {
                    let a: Double = Double.pi * (1 - share)
                    return CGPoint(x: size.width / 2 + radiusX * CGFloat(cos(a)),
                                   y: size.height - 3 * scale - radiusY * CGFloat(sin(a)))
                }
                for index in 0..<Self.dots {
                    let share: Double = Double(index) / Double(Self.dots - 1)
                    let isPast = progress <= 1 && share <= progress
                    context.fill(Path.dot(at: point(share), diameter: (isPast ? 4.5 : 3) * scale),
                                 with: .color(isPast ? Palette.text : Palette.past))
                }
                if progress >= 0 && progress <= 1 {
                    context.fill(Path.dot(at: point(progress), diameter: 30 * scale),
                                 with: .color(Palette.accent.opacity(0.25)))
                    context.fill(Path.dot(at: point(progress), diameter: 16 * scale), with: .color(Palette.accent))
                }
            }
            .frame(height: 90 * scale)
            .overlay(alignment: .bottom) {
                VStack(spacing: 0) {
                    Text(tr("Daylight", "Ban ngày dài", "白昼"))
                        .font(.saira(15 * scale))
                        .foregroundStyle(Palette.secondary)
                    Text(sun.dayLength)
                        .font(.saira(18 * scale, .medium))
                        .foregroundStyle(Palette.text)
                }
            }
            HStack {
                Text(SunTimes.clock(sun.sunrise))
                Spacer()
                Text(SunTimes.clock(sun.sunset))
            }
            .font(.saira(16 * scale))
            .foregroundStyle(Palette.secondary)
        }
        .monospacedDigit()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tr("Sunrise \(SunTimes.clock(sun.sunrise)), sunset \(SunTimes.clock(sun.sunset))",
                               "Mặt trời mọc \(SunTimes.clock(sun.sunrise)), lặn \(SunTimes.clock(sun.sunset))",
                               "日出 \(SunTimes.clock(sun.sunrise))，日落 \(SunTimes.clock(sun.sunset))"))
    }
}
