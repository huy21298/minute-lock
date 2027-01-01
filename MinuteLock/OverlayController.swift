import AppKit
import Combine
import SwiftUI

/// Cửa sổ chỉ để nhìn: không nhận chuột, không nhận bàn phím,
/// nên ô mật khẩu và Touch ID bên dưới vẫn hoạt động bình thường.
private final class OverlayWindow: NSWindow {
    init(screen: NSScreen) {
        super.init(
            contentRect: screen.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isMovable = false
        canHide = false
        animationBehavior = .none
        ignoresMouseEvents = true
        canBecomeVisibleWithoutLogin = true
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        level = NSWindow.Level(rawValue: Int(Int32.max) - 2)
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// Giữ nguyên kích thước toàn màn hình, không bị đẩy xuống dưới menu bar.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

/// Ảnh nền tĩnh, nằm dưới phần chữ và không bao giờ phải vẽ lại.
private final class BackdropView: NSView {
    init(frame: NSRect, image: CGImage?) {
        super.init(frame: frame)
        let layer = CALayer()
        layer.contents = image
        layer.contentsGravity = .resize
        self.layer = layer
        wantsLayer = true
        autoresizingMask = [.width, .height]
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

/// Theo dõi lúc khóa và mở khóa máy để hiện hoặc ẩn lớp phủ.
@MainActor
final class OverlayController: NSObject, ObservableObject {
    static let shared = OverlayController()

    @Published private(set) var spaceStatus = LocalizedText("Starting", "Đang khởi động", "正在启动")
    @Published private(set) var lastLock = LocalizedText("Not locked yet", "Chưa khóa máy lần nào", "尚未锁定")
    @Published var isEnabled: Bool {
        didSet { UserDefaults.standard.set(isEnabled, forKey: Self.enabledKey) }
    }

    private static let enabledKey = "showOnLockScreen"

    let weather = WeatherStore()
    let calendar = CalendarStore()
    private let stats = SystemStats()
    private let display = DisplayState.shared
    private var displayChanges: AnyCancellable?
    private var space: LockScreenSpace?
    private var windows: [NSWindow] = []
    private var watcher: Task<Void, Never>?
    private var isLocked = false

    private override init() {
        isEnabled = UserDefaults.standard.object(forKey: OverlayController.enabledKey) as? Bool ?? true
        super.init()
    }

    func start() {
        weather.start()
        calendar.start()
        do {
            let space = try LockScreenSpace()
            self.space = space
            let failed = space.setupCodes.contains { $0 != 0 }
            spaceStatus = failed
                ? LocalizedText("SkyLight error \(space.setupCodes)", "SkyLight trả mã lỗi \(space.setupCodes)", "SkyLight 错误 \(space.setupCodes)")
                : LocalizedText("Ready", "Sẵn sàng", "就绪")
        } catch {
            let message = (error as? LockScreenSpace.Failure)?.message
                ?? LocalizedText(error.localizedDescription, error.localizedDescription,
                                 error.localizedDescription)
            spaceStatus = LocalizedText("Error: \(message.en)", "Lỗi: \(message.vi)", "错误：\(message.zh)")
        }

        // Màn hình tắt thì ngừng đọc số liệu, sáng lại thì đọc tiếp nếu lớp phủ còn hiện.
        displayChanges = display.$isAwake.dropFirst().sink { [weak self] isAwake in
            guard let self else { return }
            if isAwake, !self.windows.isEmpty {
                self.stats.start()
            } else {
                self.stats.stop()
            }
        }

        // .deliverImmediately: app chạy nền vẫn nhận thông báo ngay.
        let system = DistributedNotificationCenter.default()
        system.addObserver(self, selector: #selector(screenLocked),
                           name: Notification.Name("com.apple.screenIsLocked"),
                           object: nil, suspensionBehavior: .deliverImmediately)
        system.addObserver(self, selector: #selector(screenUnlocked),
                           name: Notification.Name("com.apple.screenIsUnlocked"),
                           object: nil, suspensionBehavior: .deliverImmediately)
        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged),
                                               name: NSApplication.didChangeScreenParametersNotification,
                                               object: nil)
    }

    /// Hiện lớp phủ vài giây ngay trên desktop, không cần khóa máy.
    func preview(seconds: Double = 5) {
        guard !isLocked else { return }
        show()
        watcher = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            self?.hide()
        }
    }

    // MARK: - Khóa và mở khóa

    @objc private func screenLocked() {
        isLocked = true
        let time = Date.now.formatted(date: .omitted, time: .standard)
        guard isEnabled else {
            lastLock = LocalizedText("Locked at \(time), overlay is off",
                                     "Khóa lúc \(time), lớp phủ đang tắt", "\(time) 锁定，叠加层已关闭")
            return
        }
        let codes = show()
        lastLock = LocalizedText("Locked at \(time), displays: \(codes.count), codes \(codes)",
                                 "Khóa lúc \(time), \(codes.count) màn hình, mã \(codes)", "\(time) 锁定，\(codes.count) 个显示器，代码 \(codes)")
        watchForUnlock()
    }

    @objc private func screenUnlocked() {
        isLocked = false
        hide()
    }

    @objc private func screensChanged() {
        guard isLocked, isEnabled else { return }
        show()
        watchForUnlock()
    }

    /// Phòng khi lỡ thông báo mở khóa: 3 giây một lần hỏi lại hệ thống,
    /// đã mở khóa thì ẩn lớp phủ. Chỉ tin sau khi từng thấy trạng thái khóa.
    private func watchForUnlock() {
        watcher?.cancel()
        watcher = Task { [weak self] in
            var sawLocked = false
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(3))
                guard !Task.isCancelled else { return }
                if Self.sessionIsLocked {
                    sawLocked = true
                } else if sawLocked {
                    self?.screenUnlocked()
                    return
                }
            }
        }
    }

    private static var sessionIsLocked: Bool {
        guard let session = CGSessionCopyCurrentDictionary() as? [String: Any] else { return false }
        return (session["CGSSessionScreenIsLocked"] as? NSNumber)?.boolValue ?? false
    }

    // MARK: - Cửa sổ

    /// Mỗi màn hình một cửa sổ. Trả về mã của SkyLight cho từng cửa sổ, 0 là thành công.
    @discardableResult
    private func show() -> [Int32] {
        hide()
        guard let space else { return [] }
        if display.isAwake { stats.start() }
        calendar.refresh()

        return NSScreen.screens.map { screen in
            let window = OverlayWindow(screen: screen)
            let host = NSHostingView(rootView: LockScreenView(stats: stats, weather: weather, calendar: calendar))
            host.sizingOptions = []

            let bounds = NSRect(origin: .zero, size: screen.frame.size)
            let container = NSView(frame: bounds)
            container.wantsLayer = true
            container.addSubview(BackdropView(frame: bounds,
                                              image: WallpaperStore.shared.backdrop(for: bounds.size)))
            host.frame = bounds
            host.autoresizingMask = [.width, .height]
            container.addSubview(host)
            window.contentView = container
            window.setFrame(screen.frame, display: true)
            let code = space.add(window)
            window.orderFrontRegardless()
            windows.append(window)
            return code
        }
    }

    private func hide() {
        watcher?.cancel()
        watcher = nil
        stats.stop()
        windows.forEach { $0.close() }
        windows.removeAll()
    }
}
