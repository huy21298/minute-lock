import Foundation

/// Lưới 24 hàng (giờ) × 60 cột (phút). Mỗi ô là một phút trong ngày,
/// một số ô được "tô đậm" để ghép thành giờ hiện tại dạng HH:MM.
struct MinuteField {
    static let columns = 60
    static let rows = 24
    static let count = columns * rows

    enum Dot {
        case past, future, digit
    }

    /// Phút hiện tại tính từ 0 giờ, từ 0 đến 1439.
    let now: Int
    private let digits: Set<Int>

    init(hour: Int, minute: Int) {
        now = hour * Self.columns + minute
        digits = Self.digitCells(hour: hour, minute: minute)
    }

    init(date: Date, calendar: Calendar = .current) {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        self.init(hour: parts.hour ?? 0, minute: parts.minute ?? 0)
    }

    func dot(at index: Int) -> Dot {
        if digits.contains(index) { return .digit }
        return index < now ? .past : .future
    }

    // MARK: - Chữ số

    /// Font 5×7, mỗi điểm phóng thành 2×2 chấm trên lưới.
    static let glyphs: [[String]] = [
        ["01110", "10001", "10001", "10001", "10001", "10001", "01110"],
        ["00100", "01100", "00100", "00100", "00100", "00100", "01110"],
        ["01110", "10001", "00001", "00110", "01000", "10000", "11111"],
        ["11110", "00001", "00001", "01110", "00001", "00001", "11110"],
        ["00010", "00110", "01010", "10010", "11111", "00010", "00010"],
        ["11111", "10000", "11110", "00001", "00001", "10001", "01110"],
        ["01110", "10000", "10000", "11110", "10001", "10001", "01110"],
        ["11111", "00001", "00010", "00100", "00100", "00100", "00100"],
        ["01110", "10001", "10001", "01110", "10001", "10001", "01110"],
        ["01110", "10001", "10001", "01111", "00001", "00001", "01110"],
    ]

    private static let digitColumns = [5, 17, 33, 45]
    private static let topRow = 5

    private static func digitCells(hour: Int, minute: Int) -> Set<Int> {
        var cells = Set<Int>()
        let values = [hour / 10, hour % 10, minute / 10, minute % 10]

        for (value, startColumn) in zip(values, digitColumns) {
            for (glyphRow, line) in glyphs[value].enumerated() {
                for (glyphColumn, mark) in line.enumerated() where mark == "1" {
                    for dy in 0..<2 {
                        for dx in 0..<2 {
                            let row = topRow + glyphRow * 2 + dy
                            let column = startColumn + glyphColumn * 2 + dx
                            cells.insert(row * columns + column)
                        }
                    }
                }
            }
        }

        // Dấu hai chấm
        for row in [9, 10, 13, 14] {
            cells.insert(row * columns + 29)
            cells.insert(row * columns + 30)
        }
        return cells
    }
}
