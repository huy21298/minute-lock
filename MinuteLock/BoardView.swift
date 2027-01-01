import AppKit
import SwiftUI

/// Vị trí các khung kính trên bảng desktop, tính theo cỡ thiết kế.
enum BoardLayout {
    static let size = CGSize(width: 1640, height: 860)
    /// Lề quanh bảng để chứa bóng đổ của kính.
    static let margin: CGFloat = 32
    static let padding: CGFloat = 24

    static let today = CGRect(x: 0, y: 0, width: 560, height: 860)
    static let photos = CGRect(x: 584, y: 0, width: 420, height: 600)
    static let almanac = CGRect(x: 584, y: 624, width: 420, height: 236)
    static let folders = CGRect(x: 1028, y: 0, width: 612, height: 172)
    static let calendar = CGRect(x: 1028, y: 196, width: 612, height: 664)
    static let panels = [today, photos, almanac, folders, calendar]
}

/// Bảng desktop: các khung kính mờ, mỗi khung gom vài widget.
struct BoardView: View {
    @ObservedObject var calendar: CalendarStore
    @ObservedObject var reminders: ReminderStore
    @ObservedObject var weather: WeatherStore
    @ObservedObject var board: BoardStore
    @ObservedObject var wallpapers: WallpaperStore
    let glass: GlassRenderer.Request
    /// Lề quanh bảng, tính bằng điểm.
    let margin: CGFloat
    @ObservedObject var languages = LanguageStore.shared

    private var scale: CGFloat { glass.scale }

    var body: some View {
        ZStack(alignment: .topLeading) {
            GlassBackground(wallpapers: wallpapers, request: glass)
            content
                .padding(margin)
                .id(languages.language)
        }
        .environment(\.colorScheme, .dark)
        .contextMenu {
            Button(tr("MinuteLock settings…", "Cài đặt MinuteLock…", "MinuteLock 设置…")) { SettingsWindow.shared.show() }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var content: some View {
        ZStack(alignment: .topLeading) {
            if !board.photos.isEmpty {
                place(BoardLayout.photos, padding: 16) { PhotosPanel(board: board, scale: scale) }
            }
            place(BoardLayout.folders) { FoldersPanel(board: board, scale: scale) }
            TimelineView(.everyMinute) { context in
                ZStack(alignment: .topLeading) {
                    place(BoardLayout.today) { todayPanel(at: context.date) }
                    if board.photos.isEmpty {
                        place(BoardLayout.photos) { moonPanel(at: context.date) }
                    }
                    place(BoardLayout.almanac) { AlmanacPanel(date: context.date, scale: scale) }
                    place(BoardLayout.calendar) { TimelinePanel(calendar: calendar, date: context.date, scale: scale) }
                }
            }
        }
        .frame(width: BoardLayout.size.width * scale, height: BoardLayout.size.height * scale, alignment: .topLeading)
    }

    private func place<Content: View>(_ rect: CGRect, padding: CGFloat = BoardLayout.padding,
                                      @ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(padding * scale)
            .frame(width: rect.width * scale, height: rect.height * scale)
            .offset(x: rect.minX * scale, y: rect.minY * scale)
    }

    /// Chưa có ảnh thì khung này là mặt trăng. Kéo ảnh vào, hoặc bấm chuột phải, để đổi sang ảnh.
    private func moonPanel(at date: Date) -> some View {
        MoonPanel(date: date, city: weather.city, scale: scale)
            .contentShape(Rectangle())
            .contextMenu {
                Button(tr("Show my photos instead…", "Thay bằng ảnh của bạn…", "改为显示我的照片…")) { board.choosePhotos() }
                Button(tr("MinuteLock settings…", "Cài đặt MinuteLock…", "MinuteLock 设置…")) { SettingsWindow.shared.show() }
            }
            .dropDestination(for: URL.self) { urls, _ in
                board.addPhotos(urls)
                return !urls.isEmpty
            }
    }

    private func todayPanel(at date: Date) -> some View {
        VStack(spacing: 16 * scale) {
            HStack(spacing: 16 * scale) {
                DateCard(date: date, scale: scale)
                    .modifier(Card(scale: scale))
                TasksCard(reminders: reminders, calendar: calendar, date: date, scale: scale)
                    .modifier(Card(scale: scale))
            }
            .frame(height: 232 * scale)
            MonthCard(date: date, eventDays: calendar.eventDays, scale: scale)
                .frame(maxHeight: .infinity, alignment: .top)
                .modifier(Card(scale: scale))
                .frame(height: 300 * scale)
            WeatherWidget(weather: weather, date: date, scale: scale)
                .frame(maxHeight: .infinity, alignment: .top)
                .modifier(Card(scale: scale))
        }
    }
}

/// Ảnh các khung kính. Chỉ vẽ lại khi đổi hình nền hoặc đổi màn hình.
private struct GlassBackground: View {
    @ObservedObject var wallpapers: WallpaperStore
    let request: GlassRenderer.Request
    @State private var image: CGImage?

    private struct Key: Equatable {
        let wallpaper: URL?
        let isEnabled: Bool
        let request: GlassRenderer.Request
    }

    var body: some View {
        ZStack {
            if let image { Image(decorative: image, scale: 1).resizable() }
        }
        .frame(width: request.canvas.width, height: request.canvas.height)
        .accessibilityHidden(true)
        .task(id: Key(wallpaper: wallpapers.look?.url, isEnabled: wallpapers.isEnabled, request: request)) {
            let look = wallpapers.isEnabled ? wallpapers.look : nil
            // Hình nền còn đang tải thì chờ, tránh nháy một khung kính tạm.
            if wallpapers.isEnabled && look == nil { return }
            let request = self.request
            let result = await Task.detached(priority: .userInitiated) {
                GlassRenderer.image(look: look, request: request)
            }.value
            if !Task.isCancelled { image = result }
        }
    }
}

/// Thẻ con bên trong một khung kính.
private struct Card: ViewModifier {
    let scale: CGFloat

    /// Viền sáng ở hai góc đối nhau, cùng hướng ánh sáng với khung kính.
    private static let edge = LinearGradient(colors: [.white.opacity(0.26), .white.opacity(0.04), .white.opacity(0.14)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing)

    func body(content: Content) -> some View {
        content
            .padding(18 * scale)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                let shape = RoundedRectangle(cornerRadius: 18 * scale, style: .continuous)
                shape.fill(Color.white.opacity(0.055))
                shape.strokeBorder(Self.edge, lineWidth: 1)
            }
    }
}

// MARK: - Ảnh

/// Tối đa 6 ảnh xếp so le hai cột. Bấm để thêm, kéo ảnh vào cũng được, bấm chuột phải để xóa. Xóa hết thì mặt trăng trở lại.
private struct PhotosPanel: View {
    @ObservedObject var board: BoardStore
    let scale: CGFloat

    var body: some View {
        let photos = board.photos
        let leftCount = (photos.count + 1) / 2

        GeometryReader { area in
            let gap: CGFloat = 10 * scale
            let hasTwoColumns = photos.count > 1
            let width: CGFloat = hasTwoColumns ? (area.size.width - gap) / 2 : area.size.width

            HStack(spacing: gap) {
                column(Array(photos.prefix(leftCount)), weights: [3, 4, 3],
                       size: CGSize(width: width, height: area.size.height), gap: gap)
                if hasTwoColumns {
                    column(Array(photos.dropFirst(leftCount)), weights: [4, 3, 4],
                           size: CGSize(width: width, height: area.size.height), gap: gap)
                }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { board.choosePhotos() }
        .dropDestination(for: URL.self) { urls, _ in
            board.addPhotos(urls)
            return !urls.isEmpty
        }
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(tr("Add photos", "Thêm ảnh", "添加照片"))
    }

    private func column(_ photos: [BoardStore.Photo], weights: [CGFloat],
                        size: CGSize, gap: CGFloat) -> some View {
        let used: [CGFloat] = Array(weights.prefix(photos.count))
        let total: CGFloat = max(used.reduce(0, +), 1)
        let free: CGFloat = size.height - gap * CGFloat(max(photos.count - 1, 0))

        return VStack(spacing: gap) {
            ForEach(Array(photos.enumerated()), id: \.element.id) { index, photo in
                let height: CGFloat = free * used[index] / total
                Image(decorative: photo.image, scale: 1)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size.width, height: height)
                    .clipShape(RoundedRectangle(cornerRadius: 18 * scale, style: .continuous))
                    .contentShape(Rectangle())
                    .contextMenu {
                        Button(tr("Add photos…", "Thêm ảnh…", "添加照片…")) { board.choosePhotos() }
                        Button(tr("Remove this photo", "Bỏ ảnh này", "移除这张照片")) { board.remove(photo) }
                    }
            }
        }
        .frame(width: size.width, height: size.height, alignment: .top)
    }
}

// MARK: - Thư mục

/// Lối tắt tới thư mục, file hoặc app. Bấm để mở, kéo vào để thêm, bấm chuột phải để bỏ.
private struct FoldersPanel: View {
    @ObservedObject var board: BoardStore
    let scale: CGFloat

    var body: some View {
        HStack(spacing: 0) {
            ForEach(board.folders) { folder in
                Button { NSWorkspace.shared.open(folder.url) } label: {
                    tile(name: folder.name) {
                        Image(nsImage: folder.icon).resizable().scaledToFit()
                    }
                }
                .buttonStyle(.plain)
                .contextMenu {
                    Button(tr("Remove from board", "Bỏ khỏi bảng", "从面板移除")) { board.remove(folder) }
                }
            }
            if board.folders.count < BoardStore.maxFolders {
                Button { board.chooseFolders() } label: {
                    tile(name: tr("Add", "Thêm", "添加")) {
                        RoundedRectangle(cornerRadius: 14 * scale, style: .continuous)
                            .strokeBorder(Palette.secondary, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                            .overlay {
                                Image(systemName: "plus")
                                    .font(.system(size: 24 * scale))
                                    .foregroundStyle(Palette.secondary)
                            }
                            .padding(8 * scale)
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .dropDestination(for: URL.self) { urls, _ in
            board.addFolders(urls)
            return !urls.isEmpty
        }
    }

    private func tile<Icon: View>(name: String, @ViewBuilder icon: () -> Icon) -> some View {
        VStack(spacing: 8 * scale) {
            icon().frame(width: 80 * scale, height: 80 * scale)
            Text(name)
                .font(.saira(17 * scale))
                .foregroundStyle(Palette.text)
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .padding(.horizontal, 4 * scale)
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
    }
}
