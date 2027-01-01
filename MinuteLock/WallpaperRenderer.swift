import CoreGraphics
import CoreImage
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Hình nền đã thu nhỏ, kèm độ sáng để biết phải phủ tối bao nhiêu.
struct WallpaperLook: @unchecked Sendable {
    let url: URL
    let original: CGImage
    /// Độ sáng trung bình, 0 là đen, 1 là trắng.
    let brightness: Double

    /// Ảnh tối trả về 0. Ảnh càng sáng càng gần 1, khi đó phải phủ tối thêm để đọc được chữ.
    var extraShade: Double { min(max((brightness - 0.12) / 0.4, 0), 1) }
}

/// Đọc, thu nhỏ và làm mờ ảnh. Chạy ngoài luồng chính vì ảnh có thể rất lớn.
enum WallpaperRenderer {
    /// Tính thẳng trên giá trị sRGB, không đổi không gian màu.
    private static let context = CIContext(options: [.workingColorSpace: NSNull()])

    static func look(for url: URL) -> WallpaperLook? {
        guard let original = image(at: url, maxPixels: 1920) else { return nil }
        return WallpaperLook(url: url, original: original, brightness: brightness(of: CIImage(cgImage: original)))
    }

    /// Nền màn hình khóa: hình mờ, tối hơn sau đồng hồ, hở ở vùng đăng nhập của macOS.
    /// Vẽ sẵn thành một ảnh tĩnh. Nếu để SwiftUI làm mờ trực tiếp thì mỗi ký tự gõ vào ô
    /// mật khẩu bên dưới đều bắt máy tính lại cả lớp nền, làm ô nhập bị khựng.
    static func backdrop(for look: WallpaperLook, size: CGSize) -> CGImage? {
        let area = CGRect(origin: .zero, size: size)
        let source = CIImage(cgImage: look.original)
        let fill = max(size.width / source.extent.width, size.height / source.extent.height)
        let scaled = source.transformed(by: CGAffineTransform(scaleX: fill, y: fill))
        let centered = scaled.transformed(by: CGAffineTransform(
            translationX: (size.width - scaled.extent.width) / 2,
            y: (size.height - scaled.extent.height) / 2))
        let blurred = centered
            .clampedToExtent()
            .applyingGaussianBlur(sigma: size.width / 80)
            .cropped(to: area)

        // Trục y của Core Image hướng lên: 0.36 từ đáy là 0.64 từ đỉnh.
        let extra = look.extraShade
        let shade = CIFilter(name: "CILinearGradient", parameters: [
            "inputPoint0": CIVector(x: 0, y: size.height * 0.36),
            "inputColor0": CIColor(red: 0.036, green: 0.036, blue: 0.036, alpha: 0.5 + 0.25 * extra),
            "inputPoint1": CIVector(x: 0, y: size.height * 0.20),
            "inputColor1": CIColor(red: 0.036, green: 0.036, blue: 0.036, alpha: 0.6 * extra),
        ])?.outputImage ?? CIImage.empty()

        let login = CGRect(x: size.width / 2 - 190, y: -60, width: 380, height: 350)
        let hole = (CIFilter(name: "CIRoundedRectangleGenerator", parameters: [
            "inputExtent": CIVector(cgRect: login),
            "inputRadius": 90,
            "inputColor": CIColor.black,
        ])?.outputImage ?? CIImage.empty())
            .applyingGaussianBlur(sigma: 30)

        let result = shade
            .composited(over: blurred)
            .applyingFilter("CISourceOutCompositing", parameters: [kCIInputBackgroundImageKey: hole])
            .cropped(to: area)

        // 16 bit để vùng tối chuyển màu mượt, không bị sọc.
        guard let sRGB = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        return context.createCGImage(result, from: area, format: .RGBA16, colorSpace: sRGB)
    }

    static func image(at url: URL, maxPixels: Int) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    static func writeJPEG(_ image: CGImage, to url: URL) -> Bool {
        guard let destination = CGImageDestinationCreateWithURL(
            url as CFURL, UTType.jpeg.identifier as CFString, 1, nil)
        else { return false }
        let options: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: 0.92]
        CGImageDestinationAddImage(destination, image, options as CFDictionary)
        return CGImageDestinationFinalize(destination)
    }

    private static func brightness(of image: CIImage) -> Double {
        let average = image.applyingFilter("CIAreaAverage",
                                           parameters: [kCIInputExtentKey: CIVector(cgRect: image.extent)])
        var pixel = [UInt8](repeating: 0, count: 4)
        context.render(average, toBitmap: &pixel, rowBytes: 4,
                       bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
                       format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB))
        return (0.2126 * Double(pixel[0]) + 0.7152 * Double(pixel[1]) + 0.0722 * Double(pixel[2])) / 255
    }
}
