import AppKit

/// Cầu nối tới SkyLight, framework riêng (private) của Apple.
///
/// Tạo một "space" nằm trên màn hình khóa rồi đưa cửa sổ của app vào đó.
/// Cách làm tham khảo từ SkyLightWindow (MIT, © 2025 Lakr Aream):
/// https://github.com/Lakr233/SkyLightWindow
///
/// Đây là API không có tài liệu, có thể đổi sau mỗi bản cập nhật macOS.
/// Thiếu hàm nào thì `init` ném lỗi thay vì làm app crash.
final class LockScreenSpace {
    enum Failure: Error {
        case frameworkMissing
        case functionMissing(String)
        case spaceNotCreated

        var message: LocalizedText {
            switch self {
            case .frameworkMissing:
                return LocalizedText("Can't open SkyLight", "Không mở được SkyLight", "无法打开 SkyLight")
            case .functionMissing(let name):
                return LocalizedText("This macOS no longer has \(name)", "macOS này không còn hàm \(name)", "此 macOS 已没有 \(name)")
            case .spaceNotCreated:
                return LocalizedText("Can't create a space", "Không tạo được space", "无法创建空间")
            }
        }
    }

    private typealias MainConnection = @convention(c) () -> Int32
    private typealias SpaceCreate = @convention(c) (Int32, Int32, Int32) -> Int32
    private typealias SpaceSetLevel = @convention(c) (Int32, Int32, Int32) -> Int32
    private typealias ShowSpaces = @convention(c) (Int32, CFArray) -> Int32
    private typealias AddWindows = @convention(c) (Int32, Int32, CFArray, Int32) -> Int32

    /// Màn hình khóa ở mức 300, thông báo trên màn hình khóa ở mức 400.
    private static let levelAboveLockScreen: Int32 = 400

    private let connection: Int32
    private let space: Int32
    private let addWindows: AddWindows

    /// Mã trả về khi đặt mức và hiện space. 0 là thành công.
    let setupCodes: [Int32]

    init() throws {
        let path = "/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight"
        guard let library = dlopen(path, RTLD_NOW) else { throw Failure.frameworkMissing }

        func load<T>(_ name: String, as type: T.Type) throws -> T {
            guard let symbol = dlsym(library, name) else { throw Failure.functionMissing(name) }
            return unsafeBitCast(symbol, to: type)
        }

        let mainConnection = try load("SLSMainConnectionID", as: MainConnection.self)
        let createSpace = try load("SLSSpaceCreate", as: SpaceCreate.self)
        let setLevel = try load("SLSSpaceSetAbsoluteLevel", as: SpaceSetLevel.self)
        let showSpaces = try load("SLSShowSpaces", as: ShowSpaces.self)
        addWindows = try load("SLSSpaceAddWindowsAndRemoveFromSpaces", as: AddWindows.self)

        connection = mainConnection()
        space = createSpace(connection, 1, 0)
        guard space != 0 else { throw Failure.spaceNotCreated }

        setupCodes = [
            setLevel(connection, space, LockScreenSpace.levelAboveLockScreen),
            showSpaces(connection, [NSNumber(value: space)] as CFArray),
        ]
    }

    /// Đưa cửa sổ lên trên màn hình khóa. Trả về 0 nếu thành công.
    func add(_ window: NSWindow) -> Int32 {
        addWindows(connection, space, [NSNumber(value: window.windowNumber)] as CFArray, 7)
    }
}
