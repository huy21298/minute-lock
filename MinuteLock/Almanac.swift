import Foundation

/// Lịch vạn niên của một ngày: can chi, hoàng đạo, trực, tiết khí, tính theo giờ Việt Nam.
/// Dùng được cho các năm 1800 đến 2199, cùng giới hạn với LunarDate.
struct Almanac {
    /// Vị trí trong 10 can và 12 chi.
    struct Pillar {
        let stem: Int
        let branch: Int

        var name: String {
            tr(vietnamese, vietnamese, "\(Almanac.chineseStems[stem])\(Almanac.chineseBranches[branch])")
        }

        private var vietnamese: String { "\(Almanac.stems[stem]) \(Almanac.branches[branch])" }
    }

    let day: Pillar
    let month: Pillar
    let year: Pillar
    let isAuspicious: Bool
    /// Trực Kiến, Trừ, Mãn…
    let officer: String
    /// Tiết khí đang ở trong ngày đó.
    let solarTerm: String
    /// 12 giờ bắt đầu từ giờ Tý (23 giờ), giờ nào là hoàng đạo.
    let goodHours: [Bool]

    /// Chi của tuổi xung với ngày.
    var clash: String { Self.branchName((day.branch + 6) % 12) }

    init(date: Date) {
        let parts = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: date)
        let (y, m, d) = (parts.year ?? 2027, parts.month ?? 1, parts.day ?? 1)
        let lunar = LunarDate(day: d, month: m, year: y)
        // Tháng 11 và 12 âm rơi vào đầu năm dương thì vẫn thuộc năm âm trước.
        let lunarYear = lunar.month >= 11 && m <= 2 ? y - 1 : y
        let julian = LunarDate.julianDay(d, m, y)

        day = Pillar(stem: (julian + 9) % 10, branch: (julian + 1) % 12)
        month = Pillar(stem: (lunarYear * 12 + lunar.month + 3) % 10, branch: (lunar.month + 1) % 12)
        year = Pillar(stem: (lunarYear + 6) % 10, branch: (lunarYear + 8) % 12)

        // Sáu vị trí hoàng đạo tính từ Thanh Long. Tháng 1 và 7 Thanh Long ở Tý, tháng 2 và 8 ở Dần…
        let good: Set<Int> = [0, 1, 4, 5, 7, 10]
        let dayStart = ((lunar.month - 1) % 6) * 2
        isAuspicious = good.contains((day.branch - dayStart + 12) % 12)
        // Với giờ thì tính theo chi của ngày: ngày Dần và Thân bắt đầu ở Tý, ngày Mão và Dậu ở Dần…
        let hourStart = ((day.branch + 4) % 6) * 2
        goodHours = (0..<12).map { good.contains(($0 - hourStart + 12) % 12) }

        // Lấy vị trí mặt trời lúc 24 giờ, để ngày chuyển tiết đã mang tên tiết mới.
        let longitude = Self.sunLongitude(Double(julian) + 0.5 - 7.0 / 24)
        let term = Int(longitude / 15) % 24
        solarTerm = tr(Self.termsEnglish[term], Self.terms[term], Self.termsChinese[term])
        let fromMajorSnow = (longitude - 255 + 360).truncatingRemainder(dividingBy: 360)
        let duty = (day.branch - Int(fromMajorSnow / 30) + 12) % 12
        officer = tr(Self.officers[duty], Self.officers[duty], Self.officersChinese[duty])
    }

    static func branchName(_ index: Int) -> String {
        tr(branches[index], branches[index], chineseBranches[index])
    }

    /// Chi của giờ hiện tại: 23 giờ đến 1 giờ là Tý.
    static func branch(ofHourAt date: Date) -> Int {
        (Calendar.current.component(.hour, from: date) + 1) / 2 % 12
    }

    private static func sunLongitude(_ julian: Double) -> Double {
        let rad = Double.pi / 180
        let t: Double = (julian - 2451545) / 36525
        let anomaly: Double = (357.5291 + 35999.0503 * t - 0.0001559 * t * t) * rad
        var longitude: Double = 280.46645 + 36000.76983 * t + 0.0003032 * t * t
        longitude += (1.9146 - 0.004817 * t) * sin(anomaly)
        longitude += (0.019993 - 0.000101 * t) * sin(2 * anomaly) + 0.00029 * sin(3 * anomaly)
        longitude -= 0.00569 + 0.00478 * sin((125.04 - 1934.136 * t) * rad)
        longitude = longitude.truncatingRemainder(dividingBy: 360)
        return longitude < 0 ? longitude + 360 : longitude
    }

    private static let stems = ["Giáp", "Ất", "Bính", "Đinh", "Mậu", "Kỷ", "Canh", "Tân", "Nhâm", "Quý"]
    private static let branches = ["Tý", "Sửu", "Dần", "Mão", "Thìn", "Tỵ", "Ngọ", "Mùi", "Thân", "Dậu", "Tuất", "Hợi"]
    private static let chineseStems = ["甲", "乙", "丙", "丁", "戊", "己", "庚", "辛", "壬", "癸"]
    private static let chineseBranches = ["子", "丑", "寅", "卯", "辰", "巳", "午", "未", "申", "酉", "戌", "亥"]
    private static let officers = ["Kiến", "Trừ", "Mãn", "Bình", "Định", "Chấp", "Phá", "Nguy", "Thành", "Thu", "Khai", "Bế"]
    private static let officersChinese = ["建", "除", "满", "平", "定", "执", "破", "危", "成", "收", "开", "闭"]
    private static let terms = [
        "Xuân phân", "Thanh minh", "Cốc vũ", "Lập hạ", "Tiểu mãn", "Mang chủng", "Hạ chí", "Tiểu thử",
        "Đại thử", "Lập thu", "Xử thử", "Bạch lộ", "Thu phân", "Hàn lộ", "Sương giáng", "Lập đông",
        "Tiểu tuyết", "Đại tuyết", "Đông chí", "Tiểu hàn", "Đại hàn", "Lập xuân", "Vũ thủy", "Kinh trập",
    ]
    private static let termsEnglish = [
        "Spring Equinox", "Clear and Bright", "Grain Rain", "Start of Summer", "Grain Buds", "Grain in Ear",
        "Summer Solstice", "Minor Heat", "Major Heat", "Start of Autumn", "End of Heat", "White Dew",
        "Autumn Equinox", "Cold Dew", "Frost's Descent", "Start of Winter", "Minor Snow", "Major Snow",
        "Winter Solstice", "Minor Cold", "Major Cold", "Start of Spring", "Rain Water", "Awakening of Insects",
    ]
    private static let termsChinese = [
        "春分", "清明", "谷雨", "立夏", "小满", "芒种", "夏至", "小暑", "大暑", "立秋", "处暑", "白露",
        "秋分", "寒露", "霜降", "立冬", "小雪", "大雪", "冬至", "小寒", "大寒", "立春", "雨水", "惊蛰",
    ]
}
