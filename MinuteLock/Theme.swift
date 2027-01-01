import SwiftUI

enum Palette {
    static let shade = Color(white: 0.036)
    static let text = Color(red: 0xE9 / 255, green: 0xEE / 255, blue: 0xF0 / 255)
    static let secondary = Color(red: 0xA9 / 255, green: 0xB5 / 255, blue: 0xBC / 255)
    static let axis = Color(red: 0x8D / 255, green: 0x9A / 255, blue: 0xA2 / 255)
    static let digit = Color(red: 0xF4 / 255, green: 0xF7 / 255, blue: 0xF8 / 255)
    static let past = Color.white.opacity(0.5)
    static let future = Color.white.opacity(0.24)
    static let onAccent = Color(red: 0x14 / 255, green: 0x10 / 255, blue: 0x0E / 255)
    static let accent = Color(red: 0xFF / 255, green: 0x6B / 255, blue: 0x2C / 255)
}

extension Font {
    enum Saira: String {
        case regular = "Saira-Regular"
        case medium = "Saira-Medium"
        case semibold = "Saira-SemiBold"
    }

    static func saira(_ size: CGFloat, _ weight: Saira = .regular) -> Font {
        .custom(weight.rawValue, fixedSize: size)
    }
}

extension Path {
    static func dot(at center: CGPoint, diameter: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: center.x - diameter / 2, y: center.y - diameter / 2,
                               width: diameter, height: diameter))
    }
}
