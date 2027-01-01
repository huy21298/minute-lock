import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Những thứ người dùng tự đặt lên bảng desktop: ảnh và thư mục.
@MainActor
final class BoardStore: ObservableObject {
    static let shared = BoardStore()
    static let maxPhotos = 6
    static let maxFolders = 5

    struct Photo: Identifiable {
        let url: URL
        let image: CGImage
        var id: URL { url }
    }

    struct Folder: Identifiable {
        let url: URL
        let icon: NSImage
        var id: URL { url }
        var name: String { FileManager.default.displayName(atPath: url.path) }
    }

    @Published private(set) var photos: [Photo] = []
    @Published private(set) var folders: [Folder] = []

    private static let photosKey = "boardPhotos"
    private static let foldersKey = "boardFolders"
    private let storage: URL

    private init() {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        storage = support.appendingPathComponent("MinuteLock/Board", isDirectory: true)

        let home = FileManager.default.homeDirectoryForCurrentUser
        let usual = ["Downloads", "Documents", "Pictures"].map { home.appendingPathComponent($0, isDirectory: true) }
        let saved = UserDefaults.standard.stringArray(forKey: BoardStore.foldersKey)
        let urls = saved.map { $0.map { URL(fileURLWithPath: $0) } }
            ?? usual + [URL(fileURLWithPath: "/Applications", isDirectory: true)]
        folders = urls.map { url in
            // Thư mục riêng tư của macOS thì dùng hình chung, để không bị hỏi quyền chỉ vì cái icon.
            let isUsual = usual.contains { $0.path == url.path }
            return Folder(url: url, icon: isUsual ? NSWorkspace.shared.icon(for: .folder)
                                                  : NSWorkspace.shared.icon(forFile: url.path))
        }
    }

    func start() {
        let files = (UserDefaults.standard.stringArray(forKey: Self.photosKey) ?? [])
            .map { storage.appendingPathComponent($0) }
        Task { photos = await Self.load(files) }
    }

    // MARK: - Ảnh

    func choosePhotos() {
        let urls = choose(types: [.image], folders: false)
        if !urls.isEmpty { addPhotos(urls) }
    }

    /// Chép ảnh vào thư mục của app. Quá số ô thì ảnh cũ nhất nhường chỗ.
    func addPhotos(_ sources: [URL]) {
        let storage = self.storage
        Task {
            let added = await Task.detached(priority: .userInitiated) { () -> [URL] in
                try? FileManager.default.createDirectory(at: storage, withIntermediateDirectories: true)
                return sources.prefix(Self.maxPhotos).compactMap { source in
                    let target = storage.appendingPathComponent("\(UUID().uuidString).jpg")
                    guard let image = WallpaperRenderer.image(at: source, maxPixels: 1200),
                          WallpaperRenderer.writeJPEG(image, to: target)
                    else { return nil }
                    return target
                }
            }.value
            let all = photos + (await Self.load(added))
            for old in all.dropLast(Self.maxPhotos) { try? FileManager.default.removeItem(at: old.url) }
            photos = Array(all.suffix(Self.maxPhotos))
            savePhotos()
        }
    }

    func remove(_ photo: Photo) {
        photos.removeAll { $0.id == photo.id }
        try? FileManager.default.removeItem(at: photo.url)
        savePhotos()
    }

    private func savePhotos() {
        UserDefaults.standard.set(photos.map(\.url.lastPathComponent), forKey: Self.photosKey)
    }

    private nonisolated static func load(_ urls: [URL]) async -> [Photo] {
        await Task.detached(priority: .userInitiated) {
            urls.compactMap { url in
                WallpaperRenderer.image(at: url, maxPixels: 1000).map { Photo(url: url, image: $0) }
            }
        }.value
    }

    // MARK: - Thư mục

    func chooseFolders() {
        let urls = choose(types: nil, folders: true)
        if !urls.isEmpty { addFolders(urls) }
    }

    /// Nhận cả file và app, không chỉ thư mục. Chỉ lưu đường dẫn, không chép hay di chuyển gì.
    func addFolders(_ urls: [URL]) {
        let new = urls.filter { url in !folders.contains { $0.url.path == url.path } }
            .map { Folder(url: $0, icon: NSWorkspace.shared.icon(forFile: $0.path)) }
        folders = Array((folders + new).suffix(Self.maxFolders))
        saveFolders()
    }

    func remove(_ folder: Folder) {
        folders.removeAll { $0.id == folder.id }
        saveFolders()
    }

    private func saveFolders() {
        UserDefaults.standard.set(folders.map(\.url.path), forKey: Self.foldersKey)
    }

    private func choose(types: [UTType]?, folders: Bool) -> [URL] {
        let panel = NSOpenPanel()
        if let types { panel.allowedContentTypes = types }
        panel.canChooseDirectories = folders
        panel.allowsMultipleSelection = true
        panel.prompt = tr("Add", "Thêm", "添加")
        NSApplication.shared.activate(ignoringOtherApps: true)
        return panel.runModal() == .OK ? panel.urls : []
    }
}
