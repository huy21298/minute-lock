import AppKit
import SwiftUI

/// Cửa sổ cài đặt. Hiện mỗi khi người dùng mở app, hoặc chọn Cài đặt trên menu bar.
/// Đang mở thì app có icon trên Dock, đóng lại thì app chạy ngầm tiếp.
@MainActor
final class SettingsWindow: NSObject, NSWindowDelegate {
    static let shared = SettingsWindow()
    private var window: NSWindow?

    func show(problem: String? = nil) {
        if window == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(problem: problem)))
            window.title = "MinuteLock"
            window.styleMask = [.titled, .closable, .miniaturizable]
            window.appearance = NSAppearance(named: .darkAqua)
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.center()
            self.window = window
        }
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        window = nil
        NSApplication.shared.setActivationPolicy(.accessory)
    }
}

private struct SettingsView: View {
    /// Lỗi lúc tự cài vào Applications, nếu có.
    let problem: String?

    @ObservedObject private var languages = LanguageStore.shared
    @ObservedObject private var loginItem = LoginItem.shared
    @ObservedObject private var overlay = OverlayController.shared
    @ObservedObject private var desktop = DesktopController.shared
    @ObservedObject private var wallpaper = WallpaperStore.shared
    @ObservedObject private var weather = OverlayController.shared.weather
    @ObservedObject private var calendar = OverlayController.shared.calendar

    var body: some View {
        VStack(spacing: 0) {
            header
            Form {
                general
                lockScreen
                desktopBoard
                wallpaperSection
                weatherSection
                calendarSection
            }
            .formStyle(.grouped)
            Divider()
            footer
        }
        .frame(width: 540, height: 680)
        .id(languages.language)
    }

    private var header: some View {
        HStack(spacing: 14) {
            Image(nsImage: NSApplication.shared.applicationIconImage)
                .resizable()
                .frame(width: 64, height: 64)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(tr("MinuteLock is running", "MinuteLock đang chạy", "MinuteLock 正在运行"))
                    .font(.title2.bold())
                Text(subtitle)
                    .foregroundStyle(problem == nil ? Color.secondary : Palette.accent)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 24)
        .padding(.top, 16)
        .padding(.bottom, 4)
    }

    private var subtitle: String {
        if let problem {
            return tr("Couldn't install to Applications: ", "Chưa cài được vào Applications: ", "无法安装到“应用程序”：") + problem
        }
        if Installer.wasJustInstalled {
            return tr("Installed in Applications. You can delete the downloaded file.",
                      "Đã cài vào Applications. Bạn có thể xóa file đã tải về.", "已安装到“应用程序”，可以删除下载的文件。")
        }
        return tr("Press ⌃⌘Q to lock your Mac and see the clock.",
                  "Bấm ⌃⌘Q để khóa máy và xem đồng hồ.", "按 ⌃⌘Q 锁定 Mac 即可看到时钟。")
    }

    private var general: some View {
        Section {
            Picker(tr("Language", "Ngôn ngữ", "语言"), selection: $languages.language) {
                ForEach(AppLanguage.allCases) { Text($0.name).tag($0) }
            }
            Toggle(tr("Open at login", "Tự mở khi bật máy", "登录时打开"),
                   isOn: Binding(get: { loginItem.isEnabled }, set: { loginItem.setEnabled($0) }))
        }
    }

    private var lockScreen: some View {
        Section(tr("Lock screen", "Màn hình khóa", "锁屏")) {
            Toggle(tr("Show on lock screen", "Hiện khi khóa máy", "在锁屏上显示"), isOn: $overlay.isEnabled)
            Toggle(tr("Show event names", "Hiện tên sự kiện", "显示日程名称"), isOn: $calendar.showsTitles)
            LabeledContent(tr("Preview", "Xem thử", "预览")) {
                Button(tr("Show for 5 seconds", "Hiện 5 giây", "显示 5 秒")) { overlay.preview() }
            }
        }
    }

    private var desktopBoard: some View {
        Section(tr("Desktop", "Desktop", "桌面")) {
            Toggle(tr("Show board on desktop", "Hiện bảng trên desktop", "在桌面上显示面板"), isOn: $desktop.isEnabled)
            LabeledContent(tr("Shortcuts to folders", "Lối tắt thư mục", "文件夹快捷方式")) {
                Button(tr("Add…", "Thêm…", "添加…")) { BoardStore.shared.chooseFolders() }
            }
            LabeledContent(tr("Photos instead of the moon", "Ảnh thay cho mặt trăng", "用照片代替月亮")) {
                Button(tr("Add…", "Thêm…", "添加…")) { BoardStore.shared.choosePhotos() }
            }
        }
    }

    private var wallpaperSection: some View {
        Section(tr("Wallpaper", "Hình nền", "壁纸")) {
            LabeledContent {
                Button(tr("Choose…", "Chọn…", "选择…")) { WallpaperPickerWindow.shared.show() }
            } label: {
                HStack(spacing: 12) {
                    if let image = wallpaper.look?.original {
                        Image(decorative: image, scale: 1)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 80, height: 50)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                    Text(wallpaper.selected?.name ?? tr("Not chosen yet", "Chưa chọn", "尚未选择"))
                }
            }
            Toggle(tr("Also use on the desktop", "Dùng luôn cho desktop", "同时用于桌面"), isOn: $wallpaper.isEnabled)
            if let problem = wallpaper.problem { Text(problem.text).foregroundStyle(Palette.accent) }
        }
    }

    private var weatherSection: some View {
        Section {
            Picker(tr("City", "Thành phố", "城市"), selection: $weather.city) {
                ForEach(City.allCases) { Text($0.name).tag($0) }
            }
        } header: {
            Text(tr("Weather", "Thời tiết", "天气"))
        } footer: {
            Text(weather.status.text).foregroundStyle(.secondary)
        }
    }

    private var calendarSection: some View {
        Section {
            if calendar.isDenied {
                LabeledContent(tr("No access to Calendar", "Chưa được đọc Lịch", "无法访问日历")) {
                    Button(tr("Allow…", "Cho phép…", "允许…")) { CalendarStore.openPrivacySettings() }
                }
            }
            ForEach(calendar.sources) { source in
                Toggle(source.title, isOn: Binding(get: { source.isShown },
                                                   set: { calendar.setShown($0, for: source.id) }))
            }
        } header: {
            Text(tr("Calendars to show", "Lịch hiển thị", "显示的日历"))
        } footer: {
            Text(calendar.status.text).foregroundStyle(.secondary)
        }
    }

    private var footer: some View {
        HStack(spacing: 12) {
            Image(systemName: "circle.grid.3x3.fill")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text(tr("Close this window and MinuteLock keeps running. Find it again under this icon in the menu bar.",
                    "Đóng cửa sổ này thì app vẫn chạy. Tìm lại nó ở biểu tượng này trên menu bar.",
                    "关闭此窗口后应用仍会运行，可在菜单栏的此图标中找到。"))
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button(tr("Quit MinuteLock", "Thoát hẳn", "退出")) { NSApplication.shared.terminate(nil) }
            Button(tr("Done", "Xong", "完成")) { NSApplication.shared.keyWindow?.close() }
                .keyboardShortcut(.defaultAction)
        }
        .padding(16)
    }
}
