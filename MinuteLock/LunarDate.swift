import Foundation

/// Ngày âm lịch Việt Nam, theo thuật toán của Hồ Ngọc Đức với múi giờ UTC+7.
/// https://www.informatik.uni-leipzig.de/~duc/amlich/
/// Không dùng Calendar(.chinese) vì lịch Trung Quốc tính theo UTC+8, có lúc lệch một ngày.
struct LunarDate {
    let day: Int
    let month: Int
    let isLeapMonth: Bool

    var text: String {
        tr("Day \(day), \(isLeapMonth ? "leap" : "lunar") month \(month)",
           "\(day) tháng \(month)\(isLeapMonth ? " nhuận" : "") âm lịch",
           "农历\(isLeapMonth ? "闰" : "")\(Self.chineseMonths[month - 1])\(chineseDay)")
    }

    private static let chineseMonths = ["正月", "二月", "三月", "四月", "五月", "六月",
                                        "七月", "八月", "九月", "十月", "冬月", "腊月"]

    /// Ngày âm viết kiểu Trung Quốc: 初一, 十五, 廿四, 三十.
    private var chineseDay: String {
        let digits = ["一", "二", "三", "四", "五", "六", "七", "八", "九", "十"]
        switch day {
        case 1...10: return "初" + digits[day - 1]
        case 11...19: return "十" + digits[day - 11]
        case 20: return "二十"
        case 21...29: return "廿" + digits[day - 21]
        default: return "三十"
        }
    }

    init(date: Date) {
        let parts = Calendar(identifier: .gregorian).dateComponents([.day, .month, .year], from: date)
        self.init(day: parts.day ?? 1, month: parts.month ?? 1, year: parts.year ?? 2027)
    }

    init(day: Int, month: Int, year: Int) {
        let today = Self.julianDay(day, month, year)
        let k = Self.floorInt((Double(today) - 2415021.076998695) / Self.lunarMonth)

        var monthStart = Self.newMoonDay(k + 1)
        if monthStart > today { monthStart = Self.newMoonDay(k) }

        // Hai lần tháng 11 âm liền nhau, bao quanh tháng đang xét.
        var start11 = Self.month11Start(year)
        var end11 = start11
        if start11 >= monthStart {
            start11 = Self.month11Start(year - 1)
        } else {
            end11 = Self.month11Start(year + 1)
        }

        let offset = (monthStart - start11) / 29
        var lunarMonth = offset + 11
        var isLeap = false
        if end11 - start11 > 365 {
            let leapOffset = Self.leapMonthOffset(start11)
            if offset >= leapOffset {
                lunarMonth = offset + 10
                isLeap = offset == leapOffset
            }
        }
        if lunarMonth > 12 { lunarMonth -= 12 }

        self.day = today - monthStart + 1
        self.month = lunarMonth
        self.isLeapMonth = isLeap
    }

    // MARK: - Thiên văn

    private static let lunarMonth = 29.530588853
    private static let timeZone = 7.0

    private static func floorInt(_ value: Double) -> Int { Int(value.rounded(.down)) }

    static func julianDay(_ day: Int, _ month: Int, _ year: Int) -> Int {
        let a = (14 - month) / 12
        let y = year + 4800 - a
        let m = month + 12 * a - 3
        return day + (153 * m + 2) / 5 + 365 * y + y / 4 - y / 100 + y / 400 - 32045
    }

    /// Ngày có điểm sóc (trăng non) thứ k kể từ 1/1/1900.
    private static func newMoonDay(_ index: Int) -> Int {
        let k = Double(index)
        let t = k / 1236.85
        let t2 = t * t
        let t3 = t2 * t
        let rad = Double.pi / 180

        var mean = 2415020.75933 + 29.53058868 * k + 0.0001178 * t2 - 0.000000155 * t3
        mean += 0.00033 * sin((166.56 + 132.87 * t - 0.009173 * t2) * rad)

        let sun = (359.2242 + 29.10535608 * k - 0.0000333 * t2 - 0.00000347 * t3) * rad
        let moon = (306.0253 + 385.81691806 * k + 0.0107306 * t2 + 0.00001236 * t3) * rad
        let node = (21.2964 + 390.67050646 * k - 0.0016528 * t2 - 0.00000239 * t3) * rad

        var shift = (0.1734 - 0.000393 * t) * sin(sun) + 0.0021 * sin(2 * sun)
        shift -= 0.4068 * sin(moon)
        shift += 0.0161 * sin(2 * moon)
        shift -= 0.0004 * sin(3 * moon)
        shift += 0.0104 * sin(2 * node)
        shift -= 0.0051 * sin(sun + moon)
        shift -= 0.0074 * sin(sun - moon)
        shift += 0.0004 * sin(2 * node + sun)
        shift -= 0.0004 * sin(2 * node - sun)
        shift -= 0.0006 * sin(2 * node + moon)
        shift += 0.0010 * sin(2 * node - moon)
        shift += 0.0005 * sin(2 * moon + sun)

        let deltaT = -0.000278 + 0.000265 * t + 0.000262 * t2
        return floorInt(mean + shift - deltaT + 0.5 + timeZone / 24)
    }

    /// Cung hoàng đạo (0 đến 11) của mặt trời lúc 0 giờ ngày đó.
    private static func sunSector(_ julianDay: Int) -> Int {
        let t = (Double(julianDay) - 0.5 - timeZone / 24 - 2451545.0) / 36525
        let t2 = t * t
        let rad = Double.pi / 180
        let m = (357.52910 + 35999.05030 * t - 0.0001559 * t2 - 0.00000048 * t * t2) * rad

        var longitude = 280.46645 + 36000.76983 * t + 0.0003032 * t2
        longitude += (1.914600 - 0.004817 * t - 0.000014 * t2) * sin(m)
        longitude += (0.019993 - 0.000101 * t) * sin(2 * m)
        longitude += 0.000290 * sin(3 * m)
        longitude -= 360 * (longitude / 360).rounded(.down)
        return floorInt(longitude / 30)
    }

    /// Ngày bắt đầu tháng 11 âm, tháng luôn chứa đông chí.
    private static func month11Start(_ year: Int) -> Int {
        let k = floorInt(Double(julianDay(31, 12, year) - 2415021) / lunarMonth)
        let start = newMoonDay(k)
        return sunSector(start) >= 9 ? newMoonDay(k - 1) : start
    }

    private static func leapMonthOffset(_ start11: Int) -> Int {
        let k = floorInt((Double(start11) - 2415021.076998695) / lunarMonth + 0.5)
        var index = 1
        var sector = sunSector(newMoonDay(k + index))
        var previous: Int
        repeat {
            previous = sector
            index += 1
            sector = sunSector(newMoonDay(k + index))
        } while sector != previous && index < 14
        return index - 1
    }
}
