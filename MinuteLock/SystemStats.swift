import Combine
import CoreGraphics
import Darwin
import Foundation
import IOKit.ps

struct SystemReading: Equatable, Sendable {
    struct Battery: Equatable, Sendable {
        let fraction: Double
        let isPluggedIn: Bool
    }

    /// nil khi máy không có pin.
    var battery: Battery?
    /// nil ở lần đo đầu, vì CPU và mạng cần hai lần đo để tính.
    var cpu: Double?
    var memory: Double?
    /// Tốc độ tải về, byte mỗi giây.
    var download: Double?
}

/// Đo số liệu hệ thống, chỉ chạy trong lúc lớp phủ đang hiện.
@MainActor
final class SystemStats: ObservableObject {
    @Published private(set) var reading = SystemReading()

    private var loop: Task<Void, Never>?

    func start() {
        stop()
        loop = Task { [weak self] in
            let sampler = SystemSampler()
            var pause = Duration.seconds(1)
            var isFirst = true
            while !Task.isCancelled {
                // Đang gõ mật khẩu thì để yên màn hình, gõ xong mới cập nhật.
                if isFirst || !UserInput.isTyping {
                    let new = await sampler.sample()
                    guard !Task.isCancelled, let self else { return }
                    if new != self.reading { self.reading = new }
                    if !isFirst { pause = .seconds(3) }
                    isFirst = false
                }
                try? await Task.sleep(for: pause)
            }
        }
    }

    func stop() {
        loop?.cancel()
        loop = nil
    }
}

/// Có đang gõ phím hay không. Chỉ hỏi macOS lần gõ gần nhất cách đây bao lâu,
/// không biết và không đọc được phím nào đã bấm.
enum UserInput {
    static var isTyping: Bool {
        CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: .keyDown) < 3
    }
}

/// Đo ngoài luồng chính.
private actor SystemSampler {
    private let host = mach_host_self()
    private var lastTicks: [UInt32]?
    private var lastBytes: [String: UInt32]?
    private var lastTime: TimeInterval = 0

    /// Làm tròn theo đúng độ chính xác được hiện, để số không đổi thì không phải vẽ lại.
    func sample() -> SystemReading {
        func rounded(_ value: Double?) -> Double? { value.map { ($0 * 100).rounded() / 100 } }
        let speed = download().map { bytes -> Double in
            let step = bytes < 999_500 ? 1000.0 : 100_000.0
            return (bytes / step).rounded() * step
        }
        return SystemReading(battery: battery(), cpu: rounded(cpu()), memory: rounded(memory()), download: speed)
    }

    private func battery() -> SystemReading.Battery? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef]
        else { return nil }

        for source in sources {
            guard let details = IOPSGetPowerSourceDescription(info, source)?
                    .takeUnretainedValue() as? [String: Any],
                  details[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let current = details[kIOPSCurrentCapacityKey] as? Int,
                  let full = details[kIOPSMaxCapacityKey] as? Int, full > 0
            else { continue }

            return SystemReading.Battery(
                fraction: Double(current) / Double(full),
                isPluggedIn: details[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
            )
        }
        return nil
    }

    private func cpu() -> Double? {
        var info = host_cpu_load_info()
        let capacity = MemoryLayout<host_cpu_load_info>.stride / MemoryLayout<integer_t>.stride
        var count = mach_msg_type_number_t(capacity)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: capacity) {
                host_statistics(host, HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }

        // Thứ tự: user, system, idle, nice
        let raw = info.cpu_ticks
        let ticks: [UInt32] = [raw.0, raw.1, raw.2, raw.3]
        defer { lastTicks = ticks }
        guard let last = lastTicks else { return nil }

        let delta = zip(ticks, last).map { Double($0 &- $1) }
        let total = delta.reduce(0, +)
        return total > 0 ? 1 - delta[2] / total : nil
    }

    /// Cách tính gần với "Memory Used" trong Activity Monitor.
    private func memory() -> Double? {
        var info = vm_statistics64()
        let capacity = MemoryLayout<vm_statistics64>.stride / MemoryLayout<integer_t>.stride
        var count = mach_msg_type_number_t(capacity)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: capacity) {
                host_statistics64(host, HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }

        let app = Double(info.internal_page_count) - Double(info.purgeable_count)
        let pages = app + Double(info.wire_count) + Double(info.compressor_page_count)
        let used = pages * Double(getpagesize())
        return min(max(used / Double(ProcessInfo.processInfo.physicalMemory), 0), 1)
    }

    /// Cộng các card mạng thật (en0, en1…), bỏ qua VPN để không đếm hai lần.
    private func download() -> Double? {
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, let first = head else { return nil }
        defer { freeifaddrs(head) }

        var bytes: [String: UInt32] = [:]
        for item in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let interface = item.pointee
            guard let address = interface.ifa_addr,
                  address.pointee.sa_family == UInt8(AF_LINK),
                  let data = interface.ifa_data
            else { continue }
            let name = String(cString: interface.ifa_name)
            guard name.hasPrefix("en") else { continue }
            bytes[name] = data.assumingMemoryBound(to: if_data.self).pointee.ifi_ibytes
        }

        let now = ProcessInfo.processInfo.systemUptime
        defer {
            lastBytes = bytes
            lastTime = now
        }
        guard let last = lastBytes, now > lastTime else { return nil }

        var received = 0.0
        for (name, value) in bytes {
            guard let previous = last[name] else { continue }
            let delta = value &- previous // bộ đếm 32 bit tự quay vòng
            if delta < UInt32.max / 2 { received += Double(delta) }
        }
        return received / (now - lastTime)
    }
}
