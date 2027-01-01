import SwiftUI

/// Bốn dòng pin, CPU, bộ nhớ, mạng ở góc dưới bên phải.
struct MeterPanel: View {
    @ObservedObject var stats: SystemStats
    let scale: CGFloat

    var body: some View {
        let reading = stats.reading

        VStack(spacing: 16 * scale) {
            if let battery = reading.battery {
                MeterRow(label: tr("Battery", "Pin", "电池"),
                         symbol: battery.isPluggedIn ? "bolt.fill" : nil,
                         value: Self.percent(battery.fraction),
                         fraction: battery.fraction,
                         isWarning: battery.fraction <= 0.2 && !battery.isPluggedIn,
                         scale: scale)
            }
            MeterRow(label: "CPU", value: Self.percent(reading.cpu),
                     fraction: reading.cpu ?? 0, scale: scale)
            MeterRow(label: tr("Memory", "Bộ nhớ", "内存"), value: Self.percent(reading.memory),
                     fraction: reading.memory ?? 0, scale: scale)
            MeterRow(label: tr("Network", "Mạng", "网络"), value: Self.speed(reading.download),
                     fraction: Self.speedFraction(reading.download), scale: scale)
        }
    }

    private static func percent(_ fraction: Double?) -> String {
        guard let fraction else { return "–" }
        return "\(Int((fraction * 100).rounded()))%"
    }

    private static func speed(_ bytes: Double?) -> String {
        guard let bytes else { return "–" }
        if bytes < 999_500 { return "\(Int((bytes / 1000).rounded())) KB/s" }
        let digits = bytes < 99_950_000 ? 1 : 0
        let style = FloatingPointFormatStyle<Double>(locale: AppLanguage.current.locale)
            .precision(.fractionLength(digits))
        return "\((bytes / 1_000_000).formatted(style)) MB/s"
    }

    /// Thang log: 1 KB/s là trống, 100 MB/s là đầy.
    private static func speedFraction(_ bytes: Double?) -> Double {
        guard let bytes, bytes > 1000 else { return 0 }
        return min(log10(bytes / 1000) / 5, 1)
    }
}

private struct MeterRow: View {
    let label: String
    var symbol: String?
    let value: String
    let fraction: Double
    var isWarning = false
    let scale: CGFloat

    private static let dots = 20

    var body: some View {
        HStack(spacing: 16 * scale) {
            HStack(spacing: 5 * scale) {
                Text(label)
                if let symbol {
                    Image(systemName: symbol).font(.system(size: 11 * scale))
                }
            }
            .foregroundStyle(Palette.secondary)
            .fixedSize()
            .frame(width: 84 * scale, alignment: .leading)

            Canvas { context, size in
                let step = size.width / CGFloat(Self.dots)
                let lit = Int((fraction * Double(Self.dots)).rounded())
                for index in 0..<Self.dots {
                    let isLit = index < lit
                    let dot = Path.dot(at: CGPoint(x: (CGFloat(index) + 0.5) * step, y: size.height / 2),
                                       diameter: (isLit ? 7 : 4) * scale)
                    context.fill(dot, with: .color(isLit ? litColor : Palette.future))
                }
            }
            .frame(height: 12 * scale)

            Text(value)
                .font(.saira(17 * scale, .medium))
                .foregroundStyle(litColor)
                .monospacedDigit()
                .lineLimit(1)
                .fixedSize()
                .frame(width: 84 * scale, alignment: .trailing)
        }
        .font(.saira(17 * scale))
        .frame(height: 26 * scale)
    }

    private var litColor: Color { isWarning ? Palette.accent : Palette.text }
}
