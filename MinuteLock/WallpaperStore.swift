import AppKit
import Combine

struct WallpaperOption: Identifiable, Equatable {
    let id: String
    let title: LocalizedText
    let url: URL

    var name: String { title.text }
}

/// Các hình nền để chọn, hình đang dùng, và việc đặt nó làm hình nền của macOS.
/// macOS lưu hình nền riêng cho từng Space, nên mỗi khi sang Space khác app kiểm tra lại.
@MainActor
final class WallpaperStore: NSObject, ObservableObject {
    static let shared = WallpaperStore()

    let builtIns: [WallpaperOption]
    @Published private(set) var custom: WallpaperOption?
    @Published private(set) var selectedID: String?
    /// Hình đang dùng, đã thu nhỏ và đo độ sáng.
    @Published private(set) var look: WallpaperLook?
    @Published private(set) var problem: LocalizedText?
    /// Có đặt hình làm hình nền desktop hay không.
    @Published var isEnabled: Bool {
        didSet {
            guard isEnabled != oldValue else { return }
            UserDefaults.standard.set(isEnabled, forKey: Self.enabledKey)
            if isEnabled { apply() } else { restore() }
        }
    }

    private static let customID = "custom"
    private static let customTitle = LocalizedText("Your photo", "Ảnh của bạn", "你的照片")
    private static let enabledKey = "useOwnWallpaper"
    private static let selectedKey = "wallpaperID"
    private static let customKey = "customWallpaperFile"
    private static let previousKey = "previousWallpapers"

    private let folder: URL
    private var lastSet: [String: Date] = [:]
    /// Nền màn hình khóa đã vẽ sẵn cho từng cỡ màn hình.
    private var backdrops: [String: CGImage] = [:]

    var options: [WallpaperOption] { builtIns + (custom.map { [$0] } ?? []) }
    var selected: WallpaperOption? { options.first { $0.id == selectedID } }

    private override init() {
        let defaults = UserDefaults.standard
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let folder = support.appendingPathComponent("MinuteLock", isDirectory: true)
        self.folder = folder

        let names = [
            ("wave", LocalizedText("Wave", "Sóng", "波浪")), ("orbit", LocalizedText("Orbit", "Quỹ đạo", "轨道")),
            ("aurora", LocalizedText("Aurora", "Cực quang", "极光")), ("spiral", LocalizedText("Spiral", "Xoắn ốc", "螺旋")),
        ]
        builtIns = names.compactMap { id, title in
            Bundle.main.url(forResource: "Wallpaper-\(id)", withExtension: "jpg")
                .map { WallpaperOption(id: id, title: title, url: $0) }
        }
        isEnabled = defaults.object(forKey: WallpaperStore.enabledKey) as? Bool ?? true
        super.init()

        if let file = defaults.string(forKey: Self.customKey) {
            let url = folder.appendingPathComponent(file)
            if FileManager.default.fileExists(atPath: url.path) {
                custom = WallpaperOption(id: Self.customID, title: Self.customTitle, url: url)
            }
        }
        selectedID = defaults.string(forKey: Self.selectedKey)
    }

    func start() {
        NotificationCenter.default.addObserver(self, selector: #selector(environmentChanged),
                                               name: NSApplication.didChangeScreenParametersNotification,
                                               object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(environmentChanged),
                                                          name: NSWorkspace.activeSpaceDidChangeNotification,
                                                          object: nil)
        loadLook()
        environmentChanged()
    }

    /// Dùng hình này cho desktop và màn hình khóa.
    func save(_ option: WallpaperOption) {
        selectedID = option.id
        UserDefaults.standard.set(option.id, forKey: Self.selectedKey)
        if let custom { UserDefaults.standard.set(custom.url.lastPathComponent, forKey: Self.customKey) }
        lastSet.removeAll()
        loadLook()
        if isEnabled { apply() } else { isEnabled = true }
    }

    /// Chép ảnh người dùng chọn vào thư mục của app. Trả về nil nếu không đọc được ảnh.
    func importImage(from source: URL) async -> WallpaperOption? {
        // Tên mới mỗi lần, vì macOS nhớ hình nền theo đường dẫn.
        let target = folder.appendingPathComponent("custom-\(Int(Date.now.timeIntervalSince1970)).jpg")
        let folder = self.folder
        let isWritten = await Task.detached(priority: .userInitiated) {
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            guard let image = WallpaperRenderer.image(at: source, maxPixels: 5120) else { return false }
            return WallpaperRenderer.writeJPEG(image, to: target)
        }.value
        guard isWritten else { return nil }

        let option = WallpaperOption(id: Self.customID, title: Self.customTitle, url: target)
        custom = option
        return option
    }

    private func loadLook() {
        guard let option = selected ?? builtIns.first else { return }
        let sizes = NSScreen.screens.map(\.frame.size)
        Task {
            let (newLook, newBackdrops) = await Task.detached(priority: .userInitiated) {
                let look = WallpaperRenderer.look(for: option.url)
                var backdrops: [String: CGImage] = [:]
                if let look {
                    for size in sizes {
                        backdrops[Self.key(for: size)] = WallpaperRenderer.backdrop(for: look, size: size)
                    }
                }
                return (look, backdrops)
            }.value
            // Trong lúc chờ người dùng có thể đã chọn hình khác.
            if option == selected ?? builtIns.first {
                look = newLook
                backdrops = newBackdrops
            }
        }
    }

    /// Nền màn hình khóa cho cỡ màn hình này. Thường đã có sẵn, màn hình mới cắm thì vẽ ngay.
    func backdrop(for size: CGSize) -> CGImage? {
        let key = Self.key(for: size)
        if let ready = backdrops[key] { return ready }
        guard let look, let image = WallpaperRenderer.backdrop(for: look, size: size) else { return nil }
        backdrops[key] = image
        return image
    }

    private nonisolated static func key(for size: CGSize) -> String {
        "\(Int(size.width))x\(Int(size.height))"
    }

    // MARK: - Hình nền của macOS

    @objc private func environmentChanged() {
        if isEnabled { apply() }
    }

    private func apply() {
        guard let option = selected else { return }
        do {
            let file = try installedFile(for: option)
            var previous = Self.previousWallpapers

            for screen in NSScreen.screens {
                let name = screen.localizedName
                let current = NSWorkspace.shared.desktopImageURL(for: screen)
                if current?.lastPathComponent == file.lastPathComponent { continue }

                // Phòng khi macOS báo sai hình hiện tại: không đặt lại liên tục.
                if let last = lastSet[name], Date.now.timeIntervalSince(last) < 30 { continue }
                lastSet[name] = Date.now

                if let current, !current.path.hasPrefix(folder.path) { previous[name] = current.path }
                try place(file, on: screen)
            }
            UserDefaults.standard.set(previous, forKey: Self.previousKey)
            problem = nil
        } catch {
            problem = LocalizedText("Wallpaper: \(error.localizedDescription)",
                                    "Hình nền: \(error.localizedDescription)", "壁纸：\(error.localizedDescription)")
        }
    }

    private func restore() {
        lastSet.removeAll()
        let previous = Self.previousWallpapers
        do {
            for screen in NSScreen.screens {
                guard let path = previous[screen.localizedName],
                      FileManager.default.fileExists(atPath: path)
                else { continue }
                try place(URL(fileURLWithPath: path), on: screen)
            }
            problem = nil
        } catch {
            problem = LocalizedText("Wallpaper: \(error.localizedDescription)",
                                    "Hình nền: \(error.localizedDescription)", "壁纸：\(error.localizedDescription)")
        }
    }

    /// Tương đương kiểu "Fill Screen".
    private func place(_ file: URL, on screen: NSScreen) throws {
        try NSWorkspace.shared.setDesktopImageURL(file, for: screen, options: [
            .imageScaling: NSImageScaling.scaleProportionallyUpOrDown.rawValue,
            .allowClipping: true,
        ])
    }

    /// Hình có sẵn được chép ra ngoài app, để hình nền không mất khi app bị xóa hay build lại.
    private func installedFile(for option: WallpaperOption) throws -> URL {
        if option.id == Self.customID { return option.url }

        let files = FileManager.default
        let target = folder.appendingPathComponent("\(option.id)-1.jpg")
        if !files.fileExists(atPath: target.path) {
            try files.createDirectory(at: folder, withIntermediateDirectories: true)
            try files.copyItem(at: option.url, to: target)
        }
        return target
    }

    private static var previousWallpapers: [String: String] {
        UserDefaults.standard.dictionary(forKey: previousKey) as? [String: String] ?? [:]
    }
}
