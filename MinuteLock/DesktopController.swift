import AppKit
import SwiftUI

/// Cửa sổ nằm trên hình nền và file của desktop, dưới mọi cửa sổ khác.
/// Bấm vào được mà không làm app đang dùng mất tiêu điểm.
private final class DesktopPanel: NSPanel {
    init(frame: NSRect) {
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isMovable = false
        hidesOnDeactivate = false
        canHide = false // bấm Ẩn trên Dock không được làm mất bảng
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Nhận ngay cú bấm đầu tiên dù app không ở phía trước.
private final class DesktopHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

@MainActor
final class DesktopController: NSObject, ObservableObject {
    static let shared = DesktopController()

    @Published var isEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isEnabled, forKey: Self.enabledKey)
            rebuild()
        }
    }

    private static let enabledKey = "showOnDesktop"
    private let reminders = ReminderStore()
    private var windows: [NSWindow] = []

    private override init() {
        isEnabled = UserDefaults.standard.object(forKey: DesktopController.enabledKey) as? Bool ?? true
        super.init()
    }

    func start() {
        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged),
                                               name: NSApplication.didChangeScreenParametersNotification,
                                               object: nil)
        rebuild()
    }

    @objc private func screensChanged() {
        rebuild()
    }

    private func rebuild() {
        windows.forEach { $0.close() }
        windows.removeAll()
        guard isEnabled else { return }
        reminders.start()
        BoardStore.shared.start()

        for screen in NSScreen.screens {
            let area = screen.visibleFrame
            let design = BoardLayout.size
            // Chừa hai bên 120 điểm cho cột file của desktop.
            let fit = min((area.width - 240) / design.width, (area.height - 64) / design.height)
            let scale = min(fit, 1.25)
            let size = CGSize(width: design.width * scale, height: design.height * scale)
            let frame = NSRect(x: area.midX - size.width / 2,
                               y: area.maxY - (area.height - size.height) * 0.4 - size.height,
                               width: size.width, height: size.height).integral
            let origin = CGPoint(x: frame.minX - screen.frame.minX, y: screen.frame.maxY - frame.maxY)
            let margin = (BoardLayout.margin * scale).rounded()
            let glass = GlassRenderer.Request.board(screen: screen.frame.size, origin: origin, scale: scale,
                                                    margin: margin, pixelsPerPoint: screen.backingScaleFactor)
            show(BoardView(calendar: OverlayController.shared.calendar, reminders: reminders,
                           weather: OverlayController.shared.weather, board: .shared,
                           wallpapers: .shared, glass: glass, margin: margin),
                 in: frame.insetBy(dx: -margin, dy: -margin))
        }
    }

    private func show<Content: View>(_ view: Content, in frame: NSRect) {
        let panel = DesktopPanel(frame: frame)
        let host = DesktopHostingView(rootView: view)
        host.sizingOptions = []
        panel.contentView = host
        panel.setFrame(frame, display: true)
        panel.orderFrontRegardless()
        windows.append(panel)
    }
}
