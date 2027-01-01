import AppKit
import Combine

/// Màn hình đang sáng hay đã tắt. Tắt rồi thì app ngừng đọc số liệu và ngừng chuyển động.
@MainActor
final class DisplayState: NSObject, ObservableObject {
    static let shared = DisplayState()

    @Published private(set) var isAwake: Bool

    private override init() {
        isAwake = CGDisplayIsAsleep(CGMainDisplayID()) == 0
        super.init()
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(self, selector: #selector(displaysSlept),
                           name: NSWorkspace.screensDidSleepNotification, object: nil)
        center.addObserver(self, selector: #selector(displaysWoke),
                           name: NSWorkspace.screensDidWakeNotification, object: nil)
    }

    @objc private func displaysSlept() { isAwake = false }
    @objc private func displaysWoke() { isAwake = true }
}
