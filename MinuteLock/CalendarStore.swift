import AppKit
import Combine
import EventKit
import Foundation

struct CalendarItem: Identifiable {
    let id: String
    let title: String
    let start: Date
    let end: Date
    let isAllDay: Bool
    /// Thuộc lịch ngày lễ hoặc sinh nhật chưa được bật: chỉ hiện đúng trong ngày đó.
    let isTodayOnly: Bool

    func isHappening(at date: Date) -> Bool {
        !isAllDay && start <= date && date < end
    }

    /// Ví dụ: "15:00–16:30".
    var timeRange: String {
        let calendar = Calendar(identifier: .gregorian)
        func clock(_ date: Date) -> String {
            let parts = calendar.dateComponents([.hour, .minute], from: date)
            return String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
        }
        return "\(clock(start))–\(clock(end))"
    }

    /// Ví dụ: "15:00", "Mai 09:00", "T2 09:00", "Hôm nay" (sự kiện cả ngày).
    func whenText(at date: Date) -> String {
        if isHappening(at: date) { return tr("Now", "Bây giờ", "现在") }

        let calendar = Calendar(identifier: .gregorian)
        let day = max(calendar.startOfDay(for: start), calendar.startOfDay(for: date))
        let distance = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: day).day ?? 0
        let parts = calendar.dateComponents([.hour, .minute, .weekday], from: start)
        let time = String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
        let weekday = DateNames.shortWeekday(parts.weekday ?? 1)

        switch distance {
        case 0: return isAllDay ? tr("Today", "Hôm nay", "今天") : time
        case 1: return isAllDay ? tr("Tomorrow", "Mai", "明天") : tr("\(weekday) \(time)", "Mai \(time)", "明天 \(time)")
        default: return isAllDay ? weekday : "\(weekday) \(time)"
        }
    }
}

/// Sự kiện của một ngày, cho khung lịch trên desktop.
struct DaySchedule {
    /// 0 giờ của ngày đó.
    let date: Date
    let allDay: [CalendarItem]
    /// Theo thứ tự giờ bắt đầu.
    let timed: [CalendarItem]
}

/// Một lịch trong app Lịch, kèm lựa chọn có hiện trên màn hình khóa hay không.
struct CalendarSource: Identifiable {
    let id: String
    let title: String
    let isShown: Bool
}

/// Đọc sự kiện từ app Lịch của macOS, gồm mọi tài khoản đã thêm vào đó. Chỉ đọc, không sửa.
@MainActor
final class CalendarStore: ObservableObject {
    @Published private(set) var status = LocalizedText("Calendar: waiting for access", "Lịch: đang chờ quyền", "日历：等待授权")
    @Published private(set) var isDenied = false
    @Published var showsTitles: Bool {
        didSet { UserDefaults.standard.set(showsTitles, forKey: Self.titlesKey) }
    }

    @Published private(set) var sources: [CalendarSource] = []
    /// Các ngày trong tháng này có sự kiện, không tính ngày lễ.
    @Published private(set) var eventDays: Set<Int> = []
    @Published private var items: [CalendarItem] = []
    private let store = EKEventStore()
    private var changes: AnyCancellable?
    private static let choicesKey = "calendarChoices"
    private static let titlesKey = "showEventTitles"
    private static let daysAhead = 7

    init() {
        showsTitles = UserDefaults.standard.object(forKey: CalendarStore.titlesKey) as? Bool ?? true
    }

    func start() {
        changes = NotificationCenter.default
            .publisher(for: .EKEventStoreChanged)
            .merge(with: NotificationCenter.default.publisher(for: .NSCalendarDayChanged))
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.refresh() }

        Task {
            _ = try? await store.requestFullAccessToEvents()
            refresh()
        }
    }

    /// Mở trang cấp quyền Lịch trong System Settings.
    static func openPrivacySettings() {
        let link = "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars"
        if let url = URL(string: link) { NSWorkspace.shared.open(url) }
    }

    func refresh() {
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else {
            isDenied = true
            items = []
            eventDays = []
            sources = []
            status = LocalizedText("Calendar: no access", "Lịch: chưa được cấp quyền", "日历：未授权")
            return
        }
        isDenied = false

        let calendar = Calendar(identifier: .gregorian)
        let now = Date.now
        let end = calendar.date(byAdding: .day, value: Self.daysAhead, to: calendar.startOfDay(for: now)) ?? now

        let choices = Self.choices
        let all = store.calendars(for: .event)
        sources = all
            .map { CalendarSource(id: $0.calendarIdentifier, title: $0.title,
                                  isShown: choices[$0.calendarIdentifier] ?? !Self.isHolidayCalendar($0)) }
            .sorted { $0.title.localizedCompare($1.title) == .orderedAscending }

        // Lịch đã tự tay tắt thì bỏ hẳn. Lịch ngày lễ chưa chọn gì thì chỉ lấy ngày hôm nay.
        let todayOnlyIDs = Set(all
            .filter { choices[$0.calendarIdentifier] == nil && Self.isHolidayCalendar($0) }
            .map(\.calendarIdentifier))
        let shown = all.filter { choices[$0.calendarIdentifier] != false }
        guard !shown.isEmpty else {
            items = []
            eventDays = []
            status = LocalizedText("Calendar: none selected", "Lịch: chưa chọn lịch nào", "日历：未选择")
            return
        }

        // Cùng một sự kiện có thể nằm trong nhiều lịch, chỉ giữ một.
        // Xếp lịch thường lên trước để bản trùng bị bỏ là bản trong lịch ngày lễ.
        var seen = Set<String>()
        // Lấy từ đầu ngày, để khung lịch vẫn thấy sự kiện đã qua của hôm nay.
        let predicate = store.predicateForEvents(withStart: calendar.startOfDay(for: now), end: end, calendars: shown)
        items = store.events(matching: predicate)
            .filter { $0.status != .canceled && !Self.isDeclined($0) }
            .map { event in
                CalendarItem(id: "\(event.calendarItemIdentifier)-\(event.startDate.timeIntervalSince1970)",
                             title: event.title ?? tr("Untitled", "Không có tên", "无标题"),
                             start: event.startDate, end: event.endDate, isAllDay: event.isAllDay,
                             isTodayOnly: event.calendar.map { todayOnlyIDs.contains($0.calendarIdentifier) } ?? false)
            }
            .sorted { !$0.isTodayOnly && $1.isTodayOnly }
            .filter { seen.insert("\($0.title)|\($0.start.timeIntervalSince1970)|\($0.isAllDay)").inserted }
        eventDays = daysWithEvents(in: shown.filter { !todayOnlyIDs.contains($0.calendarIdentifier) }, around: now)
        let count = upcomingCount(at: now)
        status = LocalizedText("Calendar: \(count) \(count == 1 ? "event" : "events") in the next \(Self.daysAhead) days",
                               "Lịch: \(count) sự kiện trong \(Self.daysAhead) ngày tới", "日历：未来 \(Self.daysAhead) 天有 \(count) 个日程")
    }

    private func daysWithEvents(in calendars: [EKCalendar], around date: Date) -> Set<Int> {
        let calendar = Calendar(identifier: .gregorian)
        guard !calendars.isEmpty, let month = calendar.dateInterval(of: .month, for: date) else { return [] }
        let predicate = store.predicateForEvents(withStart: month.start, end: month.end, calendars: calendars)

        var days = Set<Int>()
        for event in store.events(matching: predicate) where event.status != .canceled && !Self.isDeclined(event) {
            let start: Date = event.startDate
            let finish: Date = event.endDate
            let end = min(finish, month.end)
            var day = max(calendar.startOfDay(for: start), month.start)
            repeat {
                days.insert(calendar.component(.day, from: day))
                day = calendar.date(byAdding: .day, value: 1, to: day) ?? end
            } while day < end
        }
        return days
    }

    func setShown(_ isShown: Bool, for id: String) {
        var choices = Self.choices
        choices[id] = isShown
        UserDefaults.standard.set(choices, forKey: Self.choicesKey)
        refresh()
    }

    private static var choices: [String: Bool] {
        UserDefaults.standard.dictionary(forKey: choicesKey) as? [String: Bool] ?? [:]
    }

    /// Lịch ngày lễ và sinh nhật mặc định chỉ hiện mục của hôm nay, vì dễ lấn hết chỗ của lịch thật.
    private static func isHolidayCalendar(_ calendar: EKCalendar) -> Bool {
        if calendar.type == .birthday { return true }
        guard !calendar.allowsContentModifications else { return false }
        let title = calendar.title.lowercased()
        return ["holiday", "ngày lễ", "ngày nghỉ"].contains { title.contains($0) }
    }

    /// Theo ngày, trong cùng ngày thì sự kiện có giờ đứng trước sự kiện cả ngày.
    func upcoming(at date: Date, limit: Int) -> [CalendarItem] {
        let calendar = Calendar(identifier: .gregorian)
        let today = calendar.startOfDay(for: date)
        func sortDay(_ item: CalendarItem) -> Date { max(calendar.startOfDay(for: item.start), today) }

        let visible = items.filter { item in
            item.end > date && (!item.isTodayOnly || calendar.startOfDay(for: item.start) <= today)
        }
        let sorted = visible.sorted { a, b in
            let (dayA, dayB) = (sortDay(a), sortDay(b))
            if dayA != dayB { return dayA < dayB }
            if a.isAllDay != b.isAllDay { return b.isAllDay }
            if a.isTodayOnly != b.isTodayOnly { return b.isTodayOnly }
            return a.start < b.start
        }
        return Array(sorted.prefix(limit))
    }

    /// Số sự kiện chưa kết thúc trong 7 ngày tới, không tính ngày lễ.
    func upcomingCount(at date: Date) -> Int {
        items.filter { !$0.isTodayOnly && $0.end > date }.count
    }

    /// Sự kiện từ ngày kia trở đi, trong 7 ngày tới. Hôm nay và ngày mai đã có ở khung lịch.
    func later(from date: Date) -> [CalendarItem] {
        let calendar = Calendar(identifier: .gregorian)
        let today = calendar.startOfDay(for: date)
        let start = calendar.date(byAdding: .day, value: 2, to: today) ?? today
        return items.filter { !$0.isTodayOnly && $0.start >= start }.sorted { $0.start < $1.start }
    }

    func schedule(daysAhead: Int, from date: Date) -> DaySchedule {
        let calendar = Calendar(identifier: .gregorian)
        let today = calendar.startOfDay(for: date)
        let day = calendar.date(byAdding: .day, value: daysAhead, to: today) ?? today
        let nextDay = calendar.date(byAdding: .day, value: 1, to: day) ?? day

        let events = items
            .filter { $0.start < nextDay && $0.end > day && (!$0.isTodayOnly || daysAhead == 0) }
            .sorted { $0.start < $1.start }
        // Sự kiện phủ trọn ngày thì xếp chung với sự kiện cả ngày.
        func coversDay(_ item: CalendarItem) -> Bool { item.isAllDay || (item.start <= day && item.end >= nextDay) }
        return DaySchedule(date: day, allDay: events.filter(coversDay), timed: events.filter { !coversDay($0) })
    }

    private static func isDeclined(_ event: EKEvent) -> Bool {
        event.attendees?.contains { $0.isCurrentUser && $0.participantStatus == .declined } ?? false
    }
}
