import CoreGraphics
import CoreImage
import Foundation

/// Vẽ các khung kính của bảng desktop theo kiểu Liquid Glass: trong, mép cong bẻ hình nền phía sau,
/// viền bắt sáng ở hai góc đối nhau, bóng đổ nhẹ.
/// Hình nền đứng yên nên chỉ vẽ một lần thành ảnh tĩnh, không bắt máy tính lại liên tục.
enum GlassRenderer {
    struct Request: Equatable, Sendable {
        /// Cỡ màn hình, và ảnh kính nằm ở đâu trong màn hình đó, tính bằng điểm từ góc trên bên trái.
        let screen: CGSize
        let canvas: CGRect
        /// Điểm màn hình trên mỗi đơn vị thiết kế.
        let scale: CGFloat
        /// 2 trên màn Retina.
        let pixelsPerPoint: CGFloat
        /// Các khung, tính bằng đơn vị thiết kế từ góc trên bên trái của ảnh.
        let panels: [CGRect]

        /// Bảng desktop, `origin` là góc trên bên trái của bảng, `margin` là lề chứa bóng đổ.
        static func board(screen: CGSize, origin: CGPoint, scale: CGFloat, margin: CGFloat,
                          pixelsPerPoint: CGFloat) -> Request {
            let size = BoardLayout.size
            let canvas = CGRect(x: origin.x - margin, y: origin.y - margin,
                                width: size.width * scale + margin * 2, height: size.height * scale + margin * 2)
            return Request(screen: screen, canvas: canvas, scale: scale, pixelsPerPoint: pixelsPerPoint,
                           panels: BoardLayout.panels.map { $0.offsetBy(dx: margin / scale, dy: margin / scale) })
        }
    }

    // Các số dưới đây tính theo đơn vị thiết kế.
    private static let bezel: Float = 32
    private static let bend: Float = 46
    private static let radius: Float = 34
    private static let blur: CGFloat = 5
    private static let shadowReach: Float = 26
    private static let shadowDrop: Float = 6

    private static let context = CIContext(options: [.workingColorSpace: NSNull()])

    private struct Panel {
        let centerX, centerY, halfWidth, halfHeight: Float
    }

    /// `look` là nil khi không dùng hình nền của app: khi đó kính chỉ là lớp tối trong suốt.
    static func image(look: WallpaperLook?, request: Request) -> CGImage? {
        let width = Int((request.canvas.width * request.pixelsPerPoint).rounded())
        let height = Int((request.canvas.height * request.pixelsPerPoint).rounded())
        guard width > 0, height > 0, let sRGB = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }

        let source = UnsafeMutablePointer<Float>.allocate(capacity: width * height * 4)
        source.initialize(repeating: 0, count: width * height * 4)
        defer { source.deallocate() }
        if let look {
            guard fill(source, with: look, width: width, height: height, request: request, space: sRGB) else { return nil }
        }

        let output = UnsafeMutablePointer<UInt8>.allocate(capacity: width * height * 4)
        output.initialize(repeating: 0, count: width * height * 4)
        defer { output.deallocate() }

        let panels = request.panels.map {
            Panel(centerX: Float($0.midX), centerY: Float($0.midY),
                  halfWidth: Float($0.width / 2) - radius, halfHeight: Float($0.height / 2) - radius)
        }
        let unit = Float(request.scale * request.pixelsPerPoint)
        let extra = Float(look?.extraShade ?? 0)
        let keep: Float = 0.72 - 0.27 * extra
        let baseAlpha: Float = look == nil ? 0.5 : 1

        DispatchQueue.concurrentPerform(iterations: height) { row in
            let v: Float = (Float(row) + 0.5) / unit
            for column in 0..<width {
                let u: Float = (Float(column) + 0.5) / unit

                // Khung gần nhất và khoảng cách tới mép, âm là nằm trong khung.
                var nearest = panels[0]
                var distance = Float.infinity
                var shadowDistance = Float.infinity
                for panel in panels {
                    let d = edgeDistance(panel, u, v, radius)
                    if d < distance {
                        distance = d
                        nearest = panel
                    }
                    shadowDistance = min(shadowDistance, edgeDistance(panel, u, v - shadowDrop, radius))
                }

                let falloff: Float = min(max(1 - max(shadowDistance, 0) / shadowReach, 0), 1)
                let shadow: Float = 0.3 * falloff * falloff
                let coverage: Float = min(max(0.5 - distance * unit, 0), 1)
                let index = (row * width + column) * 4
                let pixel = output + index
                // Nhiễu dưới một bậc màu, để vùng tối chuyển màu mượt mà mắt không thấy hạt.
                let seed: Float = 0.06711056 * Float(column) + 0.00583715 * Float(row)
                let noise: Float = fraction(52.9829189 * fraction(seed))

                // Ngoài khung chỉ có bóng đổ.
                if coverage == 0 {
                    pixel[3] = UInt8(shadow * 255)
                    continue
                }

                let inside: Float = max(-distance, 0)
                var red: Float, green: Float, blue: Float
                var light: Float = 0
                var dim: Float = 1

                if inside < 64 {
                    let (nx, ny) = edgeNormal(nearest, u, v)
                    // Mép kính cong như một phần tư hình tròn: càng sát mép càng bẻ nhiều.
                    let t: Float = min(max(1 - inside / bezel, 0), 1)
                    let offset: Float = bend * (1 - (1 - t * t).squareRoot()) * unit
                    let x = Float(column), y = Float(row)
                    // Mỗi màu bẻ hơi khác nhau, như lăng kính.
                    red = sample(source, width, height, x - nx * offset * 0.93, y - ny * offset * 0.93, 0)
                    green = sample(source, width, height, x - nx * offset, y - ny * offset, 1)
                    blue = sample(source, width, height, x - nx * offset * 1.07, y - ny * offset * 1.07, 2)

                    // Ánh sáng từ góc trên bên trái, và phản lại yếu hơn ở góc dưới bên phải.
                    let facing: Float = -(nx * 0.6 + ny * 0.8)
                    let strength: Float = facing > 0 ? facing : -facing * 0.7
                    let face: Float = strength * strength
                    let rim: Float = exp(-max(inside - 0.6, 0) / 1.1) * (0.16 + 0.74 * face)
                    let glow: Float = exp(-inside / 9) * (0.02 + 0.15 * face)
                    light = min(rim + glow, 1)
                    let ring: Float = (inside - bezel * 0.55) / 7
                    dim = 1 - 0.07 * exp(-ring * ring)
                } else {
                    red = source[index]
                    green = source[index + 1]
                    blue = source[index + 2]
                }

                func finish(_ value: Float) -> Float {
                    // Chỗ sáng bị ghìm lại nhiều hơn chỗ tối, để chữ nằm trên vẫn đọc được.
                    let tinted: Float = (value * keep / (1 + 0.7 * value) + 0.045) * dim
                    return (tinted + (1 - tinted) * light) * coverage
                }
                let glassAlpha: Float = (baseAlpha + (1 - baseAlpha) * light) * coverage
                let alpha: Float = glassAlpha + shadow * (1 - coverage)
                let top: Float = min(alpha, 1) * 255
                pixel[0] = UInt8(min(finish(red) * 255 + noise, top))
                pixel[1] = UInt8(min(finish(green) * 255 + noise, top))
                pixel[2] = UInt8(min(finish(blue) * 255 + noise, top))
                pixel[3] = UInt8(top)
            }
        }

        return CGContext(data: output, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                         space: sRGB, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?.makeImage()
    }

    /// Phần hình nền nằm sau bảng, đặt giống kiểu "Fill Screen" của macOS, làm mờ nhẹ.
    private static func fill(_ buffer: UnsafeMutablePointer<Float>, with look: WallpaperLook,
                             width: Int, height: Int, request: Request, space: CGColorSpace) -> Bool {
        let info = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.floatComponents.rawValue
            | CGBitmapInfo.byteOrder32Little.rawValue
        guard let canvas = CGContext(data: buffer, width: width, height: height, bitsPerComponent: 32,
                                     bytesPerRow: width * 16, space: space, bitmapInfo: info)
        else { return false }
        canvas.interpolationQuality = .high

        let pixels = request.pixelsPerPoint
        let picture = CGSize(width: look.original.width, height: look.original.height)
        let zoom = max(request.screen.width / picture.width, request.screen.height / picture.height)
        let drawn = CGSize(width: picture.width * zoom * pixels, height: picture.height * zoom * pixels)
        let left = (request.screen.width * pixels - drawn.width) / 2 - request.canvas.minX * pixels
        let top = (request.screen.height * pixels - drawn.height) / 2 - request.canvas.minY * pixels
        let area = CGRect(x: 0, y: 0, width: width, height: height)
        canvas.draw(look.original, in: CGRect(x: left, y: CGFloat(height) - top - drawn.height,
                                              width: drawn.width, height: drawn.height))

        guard let sharp = canvas.makeImage() else { return false }
        let soft = CIImage(cgImage: sharp)
            .clampedToExtent()
            .applyingGaussianBlur(sigma: blur * request.scale * pixels)
            .cropped(to: area)
        guard let blurred = context.createCGImage(soft, from: area, format: .RGBAf, colorSpace: space) else { return false }
        canvas.setBlendMode(.copy)
        canvas.draw(blurred, in: area)
        return true
    }

    private static func fraction(_ value: Float) -> Float { value - value.rounded(.down) }

    private static func edgeDistance(_ panel: Panel, _ u: Float, _ v: Float, _ radius: Float) -> Float {
        let qx: Float = abs(u - panel.centerX) - panel.halfWidth
        let qy: Float = abs(v - panel.centerY) - panel.halfHeight
        let ox = max(qx, 0), oy = max(qy, 0)
        return (ox * ox + oy * oy).squareRoot() + min(max(qx, qy), 0) - radius
    }

    /// Hướng ra ngoài, vuông góc với mép gần nhất.
    private static func edgeNormal(_ panel: Panel, _ u: Float, _ v: Float) -> (Float, Float) {
        let qx: Float = abs(u - panel.centerX) - panel.halfWidth
        let qy: Float = abs(v - panel.centerY) - panel.halfHeight
        let signX: Float = u < panel.centerX ? -1 : 1
        let signY: Float = v < panel.centerY ? -1 : 1
        if qx > 0 && qy > 0 {
            let length: Float = max((qx * qx + qy * qy).squareRoot(), 0.0001)
            return (qx / length * signX, qy / length * signY)
        }
        return qx > qy ? (signX, 0) : (0, signY)
    }

    private static func sample(_ source: UnsafeMutablePointer<Float>, _ width: Int, _ height: Int,
                               _ x: Float, _ y: Float, _ channel: Int) -> Float {
        let px = min(max(x, 0), Float(width - 1)), py = min(max(y, 0), Float(height - 1))
        let x0 = Int(px), y0 = Int(py)
        let x1 = min(x0 + 1, width - 1), y1 = min(y0 + 1, height - 1)
        let fx = px - Float(x0), fy = py - Float(y0)
        let a = source[(y0 * width + x0) * 4 + channel], b = source[(y0 * width + x1) * 4 + channel]
        let c = source[(y1 * width + x0) * 4 + channel], d = source[(y1 * width + x1) * 4 + channel]
        let upper: Float = a + (b - a) * fx
        let lower: Float = c + (d - c) * fx
        return upper + (lower - upper) * fy
    }
}
