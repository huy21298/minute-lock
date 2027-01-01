import AppKit

/// Tự chép app vào Applications ở lần mở đầu tiên, và giữ cho chỉ có một bản chạy.
@MainActor
enum Installer {
    /// Bản vừa cài xong được mở kèm tham số này.
    private static let installedFlag = "--installed"
    private static let name = "MinuteLock.app"

    static var wasJustInstalled: Bool { CommandLine.arguments.contains(installedFlag) }

    static var needsInstall: Bool {
        #if DEBUG
        return false // chạy từ Xcode
        #else
        // Có cờ mà vẫn ở ngoài Applications thì đừng cài nữa, kẻo lặp mãi.
        return !wasJustInstalled && !isInstalled
        #endif
    }

    private static var folders: [URL] {
        // Tài khoản không có quyền quản trị thì dùng Applications riêng của người dùng.
        [URL(fileURLWithPath: "/Applications", isDirectory: true),
         FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications", isDirectory: true)]
    }

    private static var isInstalled: Bool {
        let path = Bundle.main.bundleURL.resolvingSymlinksInPath().path
        return folders.contains { path.hasPrefix($0.path + "/") }
    }

    /// Mở hai bản cùng lúc thì hai lớp phủ chồng lên nhau, nên bản vừa mở sẽ đóng bản kia.
    static func quitOtherCopies() {
        guard let id = Bundle.main.bundleIdentifier else { return }
        for app in NSRunningApplication.runningApplications(withBundleIdentifier: id)
        where app.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            app.terminate()
        }
    }

    /// Chép vào Applications rồi mở bản đó.
    static func install() async throws {
        var failure: Error?
        for folder in folders {
            do {
                let app = try await place(in: folder)
                let options = NSWorkspace.OpenConfiguration()
                options.createsNewApplicationInstance = true
                options.arguments = [installedFlag]
                _ = try await NSWorkspace.shared.openApplication(at: app, configuration: options)
                return
            } catch {
                failure = error
            }
        }
        if let failure { throw failure }
    }

    /// Bản cũ nếu có thì vào Thùng rác, không xóa hẳn. Máy đang có bản mới hơn thì giữ bản đó.
    private static func place(in folder: URL) async throws -> URL {
        let target = folder.appendingPathComponent(name, isDirectory: true)
        let source = Bundle.main.bundleURL
        if build(of: target) > build(of: source) { return target }

        let staging = folder.appendingPathComponent(".MinuteLock-\(UUID().uuidString).app", isDirectory: true)
        try await Task.detached(priority: .userInitiated) {
            let files = FileManager.default
            do {
                try files.createDirectory(at: folder, withIntermediateDirectories: true)
                // Chép xong hẳn mới thay, để lỡ lỗi giữa chừng thì bản cũ vẫn còn.
                try files.copyItem(at: source, to: staging)
                removeQuarantine(from: staging)
                if files.fileExists(atPath: target.path) { try files.trashItem(at: target, resultingItemURL: nil) }
                try files.moveItem(at: staging, to: target)
            } catch {
                try? files.removeItem(at: staging)
                throw error
            }
        }.value
        return target
    }

    private static func build(of app: URL) -> Int {
        let info = NSDictionary(contentsOf: app.appendingPathComponent("Contents/Info.plist"))
        return Int(info?["CFBundleVersion"] as? String ?? "") ?? 0
    }

    /// macOS đã kiểm tra bản tải về trước khi cho mở. Còn dấu "tải từ mạng" thì bản vừa chép sẽ bị
    /// chạy từ một thư mục tạm thay vì từ Applications.
    private nonisolated static func removeQuarantine(from app: URL) {
        let items = FileManager.default.enumerator(at: app, includingPropertiesForKeys: nil)
        for url in [app] + (items?.allObjects as? [URL] ?? []) {
            removexattr(url.path, "com.apple.quarantine", XATTR_NOFOLLOW)
        }
    }
}
