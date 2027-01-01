import Combine
import Foundation

enum City: String, CaseIterable, Identifiable {
    case hoChiMinh = "TP. Hồ Chí Minh"
    case haNoi = "Hà Nội"
    case daNang = "Đà Nẵng"
    case haiPhong = "Hải Phòng"
    case canTho = "Cần Thơ"
    case hue = "Huế"
    case nhaTrang = "Nha Trang"
    case daLat = "Đà Lạt"

    var id: String { rawValue }

    /// Giá trị gốc là tên tiếng Việt, cũng là giá trị được lưu.
    var name: String {
        switch self {
        case .hoChiMinh: return tr("Ho Chi Minh City", rawValue, "胡志明市")
        case .haNoi: return tr("Hanoi", rawValue, "河内")
        case .daNang: return tr("Da Nang", rawValue, "岘港")
        case .haiPhong: return tr("Hai Phong", rawValue, "海防")
        case .canTho: return tr("Can Tho", rawValue, "芹苴")
        case .hue: return tr("Hue", rawValue, "顺化")
        case .nhaTrang: return tr("Nha Trang", rawValue, "芽庄")
        case .daLat: return tr("Da Lat", rawValue, "大叻")
        }
    }

    var coordinate: (latitude: Double, longitude: Double) {
        switch self {
        case .hoChiMinh: return (10.78, 106.70)
        case .haNoi: return (21.03, 105.85)
        case .daNang: return (16.07, 108.22)
        case .haiPhong: return (20.86, 106.68)
        case .canTho: return (10.03, 105.78)
        case .hue: return (16.46, 107.59)
        case .nhaTrang: return (12.24, 109.19)
        case .daLat: return (11.94, 108.44)
        }
    }
}

struct DayForecast: Identifiable {
    let date: Date
    let high: Double
    /// Khả năng mưa, 0 đến 100.
    let rainChance: Int

    var id: Date { date }
}

struct Weather {
    let temperature: Double
    let code: Int
    let isDay: Bool
    let updated: Date
    let days: [DayForecast]

    var conditionText: String { condition.text }

    /// Từ hôm nay trở đi, bỏ các ngày đã qua nếu số liệu tải từ hôm trước.
    func upcomingDays(from date: Date) -> [DayForecast] {
        let today = Calendar.current.startOfDay(for: date)
        return Array(days.filter { $0.date >= today }.prefix(5))
    }

    var summary: LocalizedText {
        let degrees = Int(temperature.rounded())
        return LocalizedText("\(degrees)° · \(condition.en)", "\(degrees)° · \(condition.vi)", "\(degrees)° · \(condition.zh)")
    }

    /// Mã thời tiết WMO.
    private var condition: LocalizedText {
        switch code {
        case 0: return isDay ? LocalizedText("Sunny", "Nắng", "晴") : LocalizedText("Clear", "Trời quang", "晴朗")
        case 1: return isDay ? LocalizedText("Mostly sunny", "Nắng nhẹ", "大致晴朗") : LocalizedText("Mostly clear", "Ít mây", "少云")
        case 2: return LocalizedText("Partly cloudy", "Có mây", "多云")
        case 3: return LocalizedText("Cloudy", "Nhiều mây", "阴")
        case 45, 48: return LocalizedText("Fog", "Sương mù", "雾")
        case 51...57: return LocalizedText("Drizzle", "Mưa phùn", "毛毛雨")
        case 61: return LocalizedText("Light rain", "Mưa nhẹ", "小雨")
        case 63: return LocalizedText("Rain", "Mưa vừa", "中雨")
        case 65: return LocalizedText("Heavy rain", "Mưa to", "大雨")
        case 66, 67: return LocalizedText("Freezing rain", "Mưa lạnh", "冻雨")
        case 71...77, 85, 86: return LocalizedText("Snow", "Tuyết", "雪")
        case 80: return LocalizedText("Light showers", "Mưa rào nhẹ", "小阵雨")
        case 81: return LocalizedText("Showers", "Mưa rào", "阵雨")
        case 82: return LocalizedText("Heavy showers", "Mưa rào to", "强阵雨")
        case 95, 97: return LocalizedText("Thunderstorm", "Dông", "雷阵雨")
        case 96, 99: return LocalizedText("Thunderstorm, hail", "Dông, mưa đá", "雷阵雨伴冰雹")
        default: return LocalizedText("Unknown", "Không rõ", "未知")
        }
    }
}

/// Lấy thời tiết từ Open-Meteo, 30 phút một lần, để lúc khóa máy đã có sẵn.
/// Chỉ gửi tọa độ của thành phố được chọn, không dùng vị trí thật của máy.
@MainActor
final class WeatherStore: ObservableObject {
    @Published private(set) var status = LocalizedText("Weather: loading", "Thời tiết: đang tải", "天气：加载中")
    @Published var city: City {
        didSet {
            guard city != oldValue else { return }
            UserDefaults.standard.set(city.rawValue, forKey: Self.cityKey)
            latest = nil
            start()
        }
    }

    @Published private var latest: Weather?
    private var loop: Task<Void, Never>?
    private static let cityKey = "weatherCity"

    init() {
        let saved = UserDefaults.standard.string(forKey: WeatherStore.cityKey) ?? ""
        city = City(rawValue: saved) ?? .hoChiMinh
    }

    /// Số liệu cũ quá 3 giờ thì thôi không hiện, tránh báo sai.
    func current(at date: Date) -> Weather? {
        guard let latest, date.timeIntervalSince(latest.updated) < 3 * 3600 else { return nil }
        return latest
    }

    func start() {
        loop?.cancel()
        status = LocalizedText("Weather: loading", "Thời tiết: đang tải", "天气：加载中")
        let city = self.city
        loop = Task { [weak self] in
            while !Task.isCancelled {
                let weather = try? await Self.fetch(city)
                guard !Task.isCancelled else { return }
                self?.update(weather)
                try? await Task.sleep(for: .seconds(weather == nil ? 120 : 1800))
            }
        }
    }

    private func update(_ weather: Weather?) {
        guard let weather else {
            status = LocalizedText("Weather: couldn't load, will retry",
                                   "Thời tiết: chưa tải được, sẽ thử lại", "天气：加载失败，将重试")
            return
        }
        latest = weather
        let time = weather.updated.formatted(date: .omitted, time: .shortened)
        status = LocalizedText("Weather: \(weather.summary.en), at \(time)",
                               "Thời tiết: \(weather.summary.vi), lúc \(time)", "天气：\(weather.summary.zh)，\(time) 更新")
    }

    private static func fetch(_ city: City) async throws -> Weather {
        struct Response: Decodable {
            struct Current: Decodable {
                let temperature_2m: Double
                let weather_code: Int
                let is_day: Int
            }
            struct Daily: Decodable {
                let time: [String]
                let temperature_2m_max: [Double?]
                let precipitation_probability_max: [Int?]
            }
            let current: Current
            let daily: Daily
        }

        var parts = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        parts.queryItems = [
            URLQueryItem(name: "latitude", value: String(city.coordinate.latitude)),
            URLQueryItem(name: "longitude", value: String(city.coordinate.longitude)),
            URLQueryItem(name: "current", value: "temperature_2m,weather_code,is_day"),
            URLQueryItem(name: "daily", value: "temperature_2m_max,precipitation_probability_max"),
            URLQueryItem(name: "forecast_days", value: "6"),
            URLQueryItem(name: "timezone", value: "auto"),
        ]

        let (data, response) = try await URLSession.shared.data(from: parts.url!)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw URLError(.badServerResponse)
        }
        let result = try JSONDecoder().decode(Response.self, from: data)
        let current = result.current
        let daily = result.daily
        let days = zip(daily.time, zip(daily.temperature_2m_max, daily.precipitation_probability_max))
            .compactMap { time, values -> DayForecast? in
                let parts = time.split(separator: "-").compactMap { Int($0) }
                guard parts.count == 3, let high = values.0,
                      let date = Calendar(identifier: .gregorian)
                          .date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
                else { return nil }
                return DayForecast(date: date, high: high, rainChance: values.1 ?? 0)
            }
        return Weather(temperature: current.temperature_2m, code: current.weather_code,
                       isDay: current.is_day == 1, updated: .now, days: days)
    }
}
