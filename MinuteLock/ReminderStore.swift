import Combine
import EventKit
import Foundation

struct TaskItem: Identifiable, Sendable {
    let id: String
    let title: String
    let due: Date?
    let dueHasTime: Bool
    var isDone = false

    func isOverdue(at date: Date) -> Bool {
        guard let due else { return false }
        return dueHasTime ? due < date : due < Calendar.current.startOfDay(for: date)
    }

    /// Ví dụ: "Quá hạn", "Hôm nay", "Mai", "15/1".
    func dueText(at date: Date) -> String? {
        guard let due else { return nil }
        if isOverdue(at: date) { return tr("Overdue", "Quá hạn", "已逾期") }
        let calendar = Calendar.current
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date),
                                           to: calendar.startOfDay(for: due)).day ?? 0
        switch days {
        case 0: return tr("Today", "Hôm nay", "今天")
        case 1: return tr("Tomorrow", "Mai", "明天")
        default:
            let (day, month) = (calendar.component(.day, from: due), calendar.component(.month, from: due))
            return tr("\(DateNames.month(month).prefix(3)) \(day)", "\(day)/\(month)", "\(month)月\(day)日")
        }
    }
}

/// Đọc việc chưa xong từ app Reminders. Chỉ ghi khi người dùng bấm đánh dấu xong.
@MainActor
final class ReminderStore: ObservableObject {
    @Published private(set) var items: [TaskItem] = []

    private let store = EKEventStore()
    private var changes: AnyCancellable?
    private var pendingRefresh: Task<Void, Never>?

    func start() {
        guard changes == nil else { return }
        changes = NotificationCenter.default
            .publisher(for: .EKEventStoreChanged)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                // Đang có việc vừa đánh dấu xong thì chờ, để còn kịp bấm lại nếu nhầm.
                guard let self, !self.items.contains(where: \.isDone) else { return }
                self.refresh()
            }

        Task {
            _ = try? await store.requestFullAccessToReminders()
            refresh()
        }
    }

    func refresh() {
        guard EKEventStore.authorizationStatus(for: .reminder) == .fullAccess else {
            items = []
            return
        }
        Task { items = await Self.fetch(from: store) }
    }

    /// Đánh dấu xong, hoặc bỏ đánh dấu. Việc đã xong còn hiện thêm 5 giây rồi mới biến mất.
    func toggle(_ item: TaskItem) {
        guard let index = items.firstIndex(where: { $0.id == item.id }),
              let reminder = store.calendarItem(withIdentifier: item.id) as? EKReminder
        else { return }

        let isDone = !items[index].isDone
        reminder.isCompleted = isDone
        do {
            try store.save(reminder, commit: true)
            items[index].isDone = isDone
        } catch {
            store.reset()
        }

        pendingRefresh?.cancel()
        pendingRefresh = Task { [weak self] in
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled else { return }
            self?.refresh()
        }
    }

    private nonisolated static func fetch(from store: EKEventStore) async -> [TaskItem] {
        await withCheckedContinuation { continuation in
            let predicate = store.predicateForIncompleteReminders(withDueDateStarting: nil,
                                                                  ending: nil, calendars: nil)
            store.fetchReminders(matching: predicate) { reminders in
                let tasks = (reminders ?? []).map { reminder in
                    let due = reminder.dueDateComponents
                    return TaskItem(id: reminder.calendarItemIdentifier,
                                    title: reminder.title ?? tr("Untitled", "Không có tên", "无标题"),
                                    due: due.flatMap { Calendar.current.date(from: $0) },
                                    dueHasTime: due?.hour != nil)
                }
                // Có hạn đứng trước, hạn gần nhất lên đầu.
                continuation.resume(returning: tasks.sorted {
                    ($0.due ?? .distantFuture) < ($1.due ?? .distantFuture)
                })
            }
        }
    }
}
