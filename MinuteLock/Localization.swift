import Combine
import Foundation

enum AppLanguage: String, CaseIterable, Identifiable {
    case english = "en"
    case vietnamese = "vi"
    case chinese = "zh-Hans"

    static let defaultsKey = "language"
    /// Ngôn ngữ đang dùng. Chỉ LanguageStore được đổi giá trị này.
    static var current: AppLanguage = {
        let saved = UserDefaults.standard.string(forKey: defaultsKey) ?? ""
        return AppLanguage(rawValue: saved) ?? .english
    }()

    var id: String { rawValue }

    var name: String {
        switch self {
        case .english: return "English"
        case .vietnamese: return "Tiếng Việt"
        case .chinese: return "简体中文"
        }
    }

    var locale: Locale {
        switch self {
        case .english: return Locale(identifier: "en_US")
        case .vietnamese: return Locale(identifier: "vi_VN")
        case .chinese: return Locale(identifier: "zh_CN")
        }
    }
}

/// Câu chữ có đủ ba ngôn ngữ, dùng cho chữ được lưu lại rồi mới hiện.
struct LocalizedText: Equatable {
    let en: String
    let vi: String
    let zh: String

    init(_ en: String, _ vi: String, _ zh: String) {
        self.en = en
        self.vi = vi
        self.zh = zh
    }

    var text: String { text(in: .current) }

    func text(in language: AppLanguage) -> String {
        switch language {
        case .english: return en
        case .vietnamese: return vi
        case .chinese: return zh
        }
    }
}

/// Chọn câu theo ngôn ngữ đang dùng: tr("Today", "Hôm nay", "今天").
func tr(_ en: String, _ vi: String, _ zh: String) -> String {
    LocalizedText(en, vi, zh).text
}

@MainActor
final class LanguageStore: ObservableObject {
    static let shared = LanguageStore()

    @Published var language: AppLanguage = .current {
        didSet {
            AppLanguage.current = language
            UserDefaults.standard.set(language.rawValue, forKey: AppLanguage.defaultsKey)
        }
    }
}

/// Tên thứ và tháng theo ngôn ngữ đang dùng.
enum DateNames {
    /// `index` theo Calendar: 1 là Chủ Nhật.
    static func weekday(_ index: Int) -> String {
        tr(["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"][index - 1],
           ["Chủ Nhật", "Thứ Hai", "Thứ Ba", "Thứ Tư", "Thứ Năm", "Thứ Sáu", "Thứ Bảy"][index - 1],
           ["星期日", "星期一", "星期二", "星期三", "星期四", "星期五", "星期六"][index - 1])
    }

    static func shortWeekday(_ index: Int) -> String {
        tr(["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"][index - 1],
           ["CN", "T2", "T3", "T4", "T5", "T6", "T7"][index - 1],
           ["周日", "周一", "周二", "周三", "周四", "周五", "周六"][index - 1])
    }

    static func month(_ index: Int) -> String {
        tr(["January", "February", "March", "April", "May", "June", "July", "August",
            "September", "October", "November", "December"][index - 1],
           "Tháng \(index)", "\(index)月")
    }
}
