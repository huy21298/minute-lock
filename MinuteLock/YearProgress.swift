import Foundation

/// Vị trí của một ngày trong năm. Lưới có 7 hàng, thứ Hai ở trên cùng, mỗi cột là một tuần.
struct YearProgress {
    let day: Int
    let total: Int
    /// Ngày 1/1 rơi vào hàng nào, 0 là thứ Hai.
    let firstRow: Int

    init(date: Date) {
        let calendar = Calendar(identifier: .gregorian)
        let newYear = calendar.dateInterval(of: .year, for: date)?.start ?? date
        day = calendar.ordinality(of: .day, in: .year, for: date) ?? 1
        total = calendar.range(of: .day, in: .year, for: date)?.count ?? 365
        firstRow = (calendar.component(.weekday, from: newYear) + 5) % 7
    }

    var columns: Int { (firstRow + total + 6) / 7 }
}

/// Ngày lễ sắp tới gần nhất.
struct Holiday {
    let name: String
    let daysLeft: Int

    var countdown: String {
        switch daysLeft {
        case 0: return tr("Today", "Hôm nay", "今天")
        case 1: return tr("Tomorrow", "Ngày mai", "明天")
        default: return tr("In \(daysLeft) days", "Còn \(daysLeft) ngày", "还有 \(daysLeft) 天")
        }
    }

    /// Mùng 1 Tết theo giờ Việt Nam: năm, tháng, ngày.
    private static let lunarNewYears = [
        (2027, 2, 6), (2028, 1, 26), (2029, 2, 13), (2030, 2, 2),
        (2031, 1, 23), (2032, 2, 11), (2033, 1, 31),
    ]

    static func next(from date: Date) -> Holiday? {
        let calendar = Calendar(identifier: .gregorian)
        let today = calendar.startOfDay(for: date)
        let year = calendar.component(.year, from: today)

        var days = lunarNewYears.map { (tr("Lunar New Year", "Tết Nguyên Đán", "春节"), $0) }
        days.append((tr("Reunification Day", "Lễ 30/4", "越南统一日"), (year, 4, 30)))
        days.append((tr("National Day", "Quốc khánh 2/9", "越南国庆日"), (year, 9, 2)))

        return days
            .compactMap { name, day -> Holiday? in
                let parts = DateComponents(year: day.0, month: day.1, day: day.2)
                guard let target = calendar.date(from: parts),
                      let left = calendar.dateComponents([.day], from: today, to: target).day,
                      left >= 0
                else { return nil }
                return Holiday(name: name, daysLeft: left)
            }
            .min { $0.daysLeft < $1.daysLeft }
    }
}
