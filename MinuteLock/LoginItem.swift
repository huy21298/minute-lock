import Combine
import Foundation
import ServiceManagement

/// Tự mở app khi đăng nhập vào máy. Nên bật sau khi đã cài app vào Applications,
/// vì macOS ghi nhớ đúng bản app đang chạy lúc bật.
@MainActor
final class LoginItem: ObservableObject {
    static let shared = LoginItem()

    @Published private(set) var isEnabled = SMAppService.mainApp.status == .enabled

    func setEnabled(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            NSLog("MinuteLock login item: \(error.localizedDescription)")
        }
        isEnabled = SMAppService.mainApp.status == .enabled
        // macOS đang chặn: mở đúng mục để người dùng cho phép.
        if enabled, SMAppService.mainApp.status == .requiresApproval {
            SMAppService.openSystemSettingsLoginItems()
        }
    }
}
