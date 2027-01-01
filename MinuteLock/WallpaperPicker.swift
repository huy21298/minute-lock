import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Cửa sổ chọn hình nền. Mở từ cửa sổ cài đặt.
@MainActor
final class WallpaperPickerWindow {
    static let shared = WallpaperPickerWindow()
    private var window: NSWindow?

    func show() {
        if window == nil {
            let picker = WallpaperPicker { [weak self] in self?.window?.close() }
            let window = NSWindow(contentViewController: NSHostingController(rootView: picker))
            window.styleMask = [.titled, .closable]
            window.appearance = NSAppearance(named: .darkAqua)
            window.isReleasedWhenClosed = false
            window.center()
            self.window = window
        }
        updateTitle()
        NSApplication.shared.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    func updateTitle() {
        window?.title = tr("Choose wallpaper", "Chọn hình nền", "选择壁纸")
    }
}

struct WallpaperPicker: View {
    let close: () -> Void

    @ObservedObject private var store = WallpaperStore.shared
    @ObservedObject private var languages = LanguageStore.shared
    @StateObject private var stats = SystemStats()
    @State private var choice: WallpaperOption?
    @State private var look: WallpaperLook?
    @State private var backdrop: CGImage?
    @State private var isImporting = false
    @State private var hasImportError = false

    private static let previewWidth: CGFloat = 680
    private static let spacing: CGFloat = 12
    private static let tileWidth = (previewWidth - spacing * 5) / 6

    init(close: @escaping () -> Void) {
        self.close = close
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                Text(tr("Lock screen preview", "Xem trước màn hình khóa", "锁屏预览"))
                    .font(.headline)
                Spacer()
                Picker(tr("Language", "Ngôn ngữ", "语言"), selection: $languages.language) {
                    ForEach(AppLanguage.allCases) { Text($0.name).tag($0) }
                }
                .fixedSize()
            }

            LockScreenPreview(stats: stats, look: look, backdrop: backdrop, width: Self.previewWidth)

            HStack(alignment: .top, spacing: Self.spacing) {
                ForEach(store.options) { option in
                    WallpaperTile(option: option, isSelected: option == choice, width: Self.tileWidth) {
                        choice = option
                    }
                }
                uploadTile
            }

            HStack(spacing: 12) {
                Text(hasImportError
                     ? tr("Can't read this image. Try a JPG, PNG or HEIC file.",
                          "Không đọc được ảnh này. Bạn thử ảnh JPG, PNG hoặc HEIC.", "无法读取此图片，请尝试 JPG、PNG 或 HEIC 文件。")
                     : tr("Used for both the desktop and the lock screen.",
                          "Hình được dùng cho cả desktop và màn hình khóa.", "用于桌面和锁屏。"))
                    .foregroundStyle(hasImportError ? Palette.accent : Palette.secondary)
                Spacer()
                Button(tr("Cancel", "Hủy", "取消"), action: close)
                    .keyboardShortcut(.cancelAction)
                Button(tr("Save", "Lưu", "保存")) {
                    if let choice { store.save(choice) }
                    close()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(choice == nil || isImporting)
            }
            .controlSize(.large)
        }
        .padding(24)
        .fixedSize()
        .id(languages.language)
        .onChange(of: languages.language) { _, _ in WallpaperPickerWindow.shared.updateTitle() }
        .dropDestination(for: URL.self) { urls, _ in
            guard let url = urls.first else { return false }
            importImage(url)
            return true
        }
        .onAppear {
            stats.start()
            if choice == nil { choice = store.selected ?? store.builtIns.first }
        }
        .onDisappear { stats.stop() }
        .task(id: choice?.url) {
            guard let url = choice?.url else { return }
            let result = await Task.detached(priority: .userInitiated) {
                let look = WallpaperRenderer.look(for: url)
                return (look, look.flatMap { WallpaperRenderer.backdrop(for: $0, size: LockScreenPreview.screen) })
            }.value
            if !Task.isCancelled { (look, backdrop) = result }
        }
    }

    private var uploadTile: some View {
        Button(action: chooseFile) {
            VStack(alignment: .leading, spacing: 8) {
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(Palette.axis, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                    .frame(width: Self.tileWidth, height: Self.tileWidth * 10 / 16)
                    .overlay {
                        if isImporting {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: "plus").font(.title2)
                        }
                    }
                Text(tr("Add photo", "Tải ảnh lên", "添加照片")).font(.callout)
            }
            .foregroundStyle(Palette.secondary)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isImporting)
        .help(tr("Choose a photo, or drop one on this window", "Chọn ảnh, hoặc kéo ảnh thả vào cửa sổ này", "选择照片，或将照片拖到此窗口"))
    }

    private func chooseFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        panel.prompt = tr("Choose", "Chọn", "选取")
        if panel.runModal() == .OK, let url = panel.url { importImage(url) }
    }

    private func importImage(_ url: URL) {
        isImporting = true
        hasImportError = false
        Task {
            if let option = await store.importImage(from: url) {
                choice = option
            } else {
                hasImportError = true
            }
            isImporting = false
        }
    }
}

private struct WallpaperTile: View {
    let option: WallpaperOption
    let isSelected: Bool
    let width: CGFloat
    let action: () -> Void

    @State private var image: CGImage?

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                ZStack {
                    Palette.shade
                    if let image {
                        Image(decorative: image, scale: 1).resizable().scaledToFill()
                    }
                }
                .frame(width: width, height: width * 10 / 16)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay {
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(isSelected ? Palette.accent : Palette.future,
                                      lineWidth: isSelected ? 3 : 1)
                }
                Text(option.name)
                    .font(.callout)
                    .foregroundStyle(isSelected ? Palette.text : Palette.secondary)
                    .lineLimit(1)
            }
            .frame(width: width, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .task(id: option.url) {
            let url = option.url
            image = await Task.detached { WallpaperRenderer.image(at: url, maxPixels: 400) }.value
        }
    }
}

/// Màn hình khóa thu nhỏ, dựng bằng chính giao diện thật.
private struct LockScreenPreview: View {
    let stats: SystemStats
    let look: WallpaperLook?
    let backdrop: CGImage?
    let width: CGFloat

    nonisolated static let screen = CGSize(width: 1512, height: 982)

    var body: some View {
        let scale = width / Self.screen.width
        let overlay = OverlayController.shared

        ZStack {
            if let look {
                Image(decorative: look.original, scale: 1)
                    .resizable()
                    .scaledToFill()
                    .frame(width: Self.screen.width, height: Self.screen.height)
                    .clipped()
            }
            if let backdrop {
                Image(decorative: backdrop, scale: 1).resizable()
            }
            LockScreenView(stats: stats, weather: overlay.weather, calendar: overlay.calendar)
            // Vị trí avatar và ô mật khẩu của macOS, vẽ tượng trưng.
            VStack(spacing: 40) {
                Circle().frame(width: 49, height: 49)
                Capsule().frame(width: 160, height: 28)
            }
            .foregroundStyle(Color.white.opacity(0.25))
            .padding(.bottom, 49)
            .frame(maxHeight: .infinity, alignment: .bottom)
        }
        .frame(width: Self.screen.width, height: Self.screen.height)
        .scaleEffect(scale, anchor: .topLeading)
        .frame(width: width, height: Self.screen.height * scale, alignment: .topLeading)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .allowsHitTesting(false)
        .accessibilityLabel(tr("Lock screen preview", "Xem trước màn hình khóa", "锁屏预览"))
    }
}
