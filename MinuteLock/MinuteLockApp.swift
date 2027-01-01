import AppKit
import Carbon
import CoreText
import SwiftUI

@main
struct MinuteLockApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @ObservedObject private var languages = LanguageStore.shared
    @ObservedObject private var loginItem = LoginItem.shared
    @ObservedObject private var overlay = OverlayController.shared
    @ObservedObject private var desktop = DesktopController.shared
    @ObservedObject private var wallpaper = WallpaperStore.shared
    @ObservedObject private var weather = OverlayController.shared.weather
    @ObservedObject private var calendar = OverlayController.shared.calendar

    var body: some Scene {
        MenuBarExtra("MinuteLock", systemImage: "circle.grid.3x3.fill") {
            Button(tr("Settings…", "Cài đặt…", "设置…")) { SettingsWindow.shared.show() }
                .keyboardShortcut(",")
            Divider()
            Text(tr("Status: \(overlay.spaceStatus.en)", "Trạng thái: \(overlay.spaceStatus.vi)", "状态：\(overlay.spaceStatus.zh)"))
            Text(overlay.lastLock.text)
            Text(weather.status.text)
            Text(calendar.status.text)
            if let problem = wallpaper.problem { Text(problem.text) }
            if calendar.isDenied {
                Button(tr("Allow calendar access…", "Cho phép đọc lịch…", "允许访问日历…")) { CalendarStore.openPrivacySettings() }
            }
            Divider()
            Toggle(tr("Show on lock screen", "Hiện khi khóa máy", "在锁屏上显示"), isOn: $overlay.isEnabled)
            Toggle(tr("Show on desktop", "Hiện trên desktop", "在桌面上显示"), isOn: $desktop.isEnabled)
            Menu(tr("Desktop board", "Bảng trên desktop", "桌面面板")) {
                Button(tr("Add photos…", "Thêm ảnh…", "添加照片…")) { BoardStore.shared.choosePhotos() }
                Button(tr("Add folders…", "Thêm thư mục…", "添加文件夹…")) { BoardStore.shared.chooseFolders() }
            }
            .disabled(!desktop.isEnabled)
            Button(tr("Choose wallpaper…", "Chọn hình nền…", "选择壁纸…")) { WallpaperPickerWindow.shared.show() }
            Toggle(tr("Set as desktop wallpaper", "Đặt làm hình nền desktop", "设为桌面壁纸"), isOn: $wallpaper.isEnabled)
            Menu(tr("Calendars", "Lịch hiển thị", "显示的日历")) {
                ForEach(calendar.sources) { source in
                    Toggle(source.title, isOn: Binding(
                        get: { source.isShown },
                        set: { calendar.setShown($0, for: source.id) }
                    ))
                }
            }
            Toggle(tr("Show event names when locked", "Hiện tên sự kiện khi khóa", "锁屏时显示日程名称"), isOn: $calendar.showsTitles)
            Picker(tr("City", "Thành phố", "城市"), selection: $weather.city) {
                ForEach(City.allCases) { city in
                    Text(city.name).tag(city)
                }
            }
            .pickerStyle(.menu)
            Picker(tr("Language", "Ngôn ngữ", "语言"), selection: $languages.language) {
                ForEach(AppLanguage.allCases) { Text($0.name).tag($0) }
            }
            .pickerStyle(.menu)
            Button(tr("Preview for 5 seconds", "Xem thử 5 giây", "预览 5 秒")) { overlay.preview() }
            Toggle(tr("Open at login", "Tự mở khi bật máy", "登录时打开"),
                   isOn: Binding(get: { loginItem.isEnabled }, set: { loginItem.setEnabled($0) }))
            Divider()
            Button(tr("Quit MinuteLock", "Thoát MinuteLock", "退出 MinuteLock")) { NSApplication.shared.terminate(nil) }
                .keyboardShortcut("q")
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        let isLoginLaunch = Self.wasOpenedAtLogin
        registerFonts()
        Installer.quitOtherCopies()

        guard Installer.needsInstall else {
            start()
            // Máy tự mở lúc đăng nhập thì chạy êm, người dùng tự mở thì hiện cài đặt.
            if !isLoginLaunch { SettingsWindow.shared.show() }
            return
        }
        Task {
            do {
                try await Installer.install()
                NSApplication.shared.terminate(nil)
            } catch {
                // Không chép được thì vẫn chạy tại chỗ, và cho biết lý do.
                start()
                SettingsWindow.shared.show(problem: error.localizedDescription)
            }
        }
    }

    /// Mở lại app khi nó đang chạy (từ Finder, Spotlight, Dock) thì hiện cửa sổ cài đặt.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        SettingsWindow.shared.show()
        return false
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    @MainActor private func start() {
        OverlayController.shared.start()
        DesktopController.shared.start()
        WallpaperStore.shared.start()
    }

    private static var wasOpenedAtLogin: Bool {
        guard let event = NSAppleEventManager.shared().currentAppleEvent,
              event.eventID == AEEventID(kAEOpenApplication)
        else { return false }
        return event.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue == OSType(keyAELaunchedAsLogInItem)
    }

    private func registerFonts() {
        for url in Bundle.main.urls(forResourcesWithExtension: "ttf", subdirectory: nil) ?? [] {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }
}
