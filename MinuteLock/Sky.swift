import Foundation

/// Mặt trăng nhìn từ Trái Đất tại một thời điểm. Tự tính, không cần mạng.
struct MoonPhase {
    /// Góc giữa mặt trăng và mặt trời, 0 đến 360 độ: 0 là trăng non, 180 là trăng tròn.
    let angle: Double

    /// Phần được chiếu sáng, 0 đến 1.
    var illumination: Double { (1 - cos(angle * .pi / 180)) / 2 }

    /// Công thức rút gọn trong Astronomical Algorithms của Jean Meeus, chương 48.
    init(date: Date) {
        let t: Double = (date.timeIntervalSince1970 / 86400 + 2440587.5 - 2451545) / 36525
        let rad = Double.pi / 180
        let d: Double = 297.8501921 + 445267.1114034 * t
        let sun: Double = (357.5291092 + 35999.0502909 * t) * rad
        let moon: Double = (134.9633964 + 477198.8675055 * t) * rad
        let elongation: Double = d * rad

        var angle: Double = d + 6.289 * sin(moon) - 2.1 * sin(sun)
        angle += 1.274 * sin(2 * elongation - moon) + 0.658 * sin(2 * elongation)
        angle += 0.214 * sin(2 * moon) + 0.11 * sin(elongation)
        angle = angle.truncatingRemainder(dividingBy: 360)
        self.angle = angle < 0 ? angle + 360 : angle
    }

    var name: String {
        switch angle {
        case 7..<83: return tr("Waxing crescent", "Lưỡi liềm đầu tháng", "蛾眉月")
        case 83..<97: return tr("First quarter", "Thượng huyền", "上弦月")
        case 97..<173: return tr("Waxing gibbous", "Trăng khuyết đầu tháng", "盈凸月")
        case 173..<187: return tr("Full moon", "Trăng tròn", "满月")
        case 187..<263: return tr("Waning gibbous", "Trăng khuyết cuối tháng", "亏凸月")
        case 263..<277: return tr("Last quarter", "Hạ huyền", "下弦月")
        case 277..<353: return tr("Waning crescent", "Lưỡi liềm cuối tháng", "残月")
        default: return tr("New moon", "Trăng non", "新月")
        }
    }
}

/// Giờ mặt trời mọc và lặn của một thành phố ở Việt Nam, sai số khoảng một phút.
struct SunTimes {
    let sunrise: Date
    let sunset: Date

    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Ho_Chi_Minh") ?? .current
        return calendar
    }()

    init(date: Date, latitude: Double, longitude: Double) {
        let rad = Double.pi / 180
        let noon = Self.calendar.startOfDay(for: date).addingTimeInterval(12 * 3600)
        let julian: Double = noon.timeIntervalSince1970 / 86400 + 2440587.5
        let day: Double = (julian - 2451545 - 0.5 + 0.0008).rounded(.up) - longitude / 360

        let anomaly: Double = (357.5291 + 0.98560028 * day) * rad
        let center: Double = 1.9148 * sin(anomaly) + 0.02 * sin(2 * anomaly) + 0.0003 * sin(3 * anomaly)
        let ecliptic: Double = anomaly + (center + 180 + 102.9372) * rad
        let transit: Double = 2451545 + day + 0.0053 * sin(anomaly) - 0.0069 * sin(2 * ecliptic)
        let declination: Double = asin(sin(ecliptic) * sin(23.4397 * rad))

        let top: Double = sin(-0.833 * rad) - sin(latitude * rad) * sin(declination)
        let bottom: Double = cos(latitude * rad) * cos(declination)
        let half: Double = acos(min(max(top / bottom, -1), 1)) / rad / 360
        sunrise = Date(timeIntervalSince1970: (transit - half - 2440587.5) * 86400)
        sunset = Date(timeIntervalSince1970: (transit + half - 2440587.5) * 86400)
    }

    /// 0 lúc mọc, 1 lúc lặn. Ngoài khoảng đó là ban đêm.
    func progress(at date: Date) -> Double {
        date.timeIntervalSince(sunrise) / sunset.timeIntervalSince(sunrise)
    }

    var dayLength: String {
        let minutes = Int((sunset.timeIntervalSince(sunrise) / 60).rounded())
        let (h, m) = (minutes / 60, minutes % 60)
        return tr("\(h) h \(m) min", "\(h) giờ \(m) phút", "\(h)小时\(m)分")
    }

    static func clock(_ date: Date) -> String {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
    }
}
