import Foundation
import Darwin

enum SerialPortError: Error, LocalizedError {
    case openFailed(String)
    case configureFailed
    case writeFailed
    case readTimeout
    case notOpen

    var errorDescription: String? {
        switch self {
        case .openFailed(let path): return "Could not open serial port \(path)"
        case .configureFailed: return "Could not configure serial port"
        case .writeFailed: return "Serial write failed"
        case .readTimeout: return "Serial read timed out"
        case .notOpen: return "Serial port is not open"
        }
    }
}

/// POSIX serial port with disciplined whole-buffer writes (important for Turing CDC framing on macOS).
final class SerialPort {
    private(set) var path: String
    private var fd: Int32 = -1

    var isOpen: Bool { fd >= 0 }

    init(path: String) {
        self.path = path
    }

    deinit {
        close()
    }

    func open(baud: speed_t = RevCConstants.baud) throws {
        close()
        let handle = Darwin.open(path, O_RDWR | O_NOCTTY | O_NONBLOCK)
        guard handle >= 0 else { throw SerialPortError.openFailed(path) }
        fd = handle

        var opts = termios()
        guard tcgetattr(fd, &opts) == 0 else {
            close()
            throw SerialPortError.configureFailed
        }

        cfmakeraw(&opts)
        cfsetspeed(&opts, baud)
        opts.c_cflag |= tcflag_t(CLOCAL | CREAD)
        opts.c_cflag &= ~tcflag_t(CRTSCTS)
        opts.c_iflag &= ~tcflag_t(IXON | IXOFF | IXANY)
        opts.c_cc.16 /* VMIN */ = 0
        opts.c_cc.17 /* VTIME */ = 0

        guard tcsetattr(fd, TCSANOW, &opts) == 0 else {
            close()
            throw SerialPortError.configureFailed
        }

        var flags = fcntl(fd, F_GETFL)
        flags &= ~O_NONBLOCK
        _ = fcntl(fd, F_SETFL, flags)
        _ = tcflush(fd, TCIOFLUSH)
    }

    /// Open briefly and raise DTR to wake a sleeping Turing bridge device.
    static func pulseWake(path: String, baud: speed_t = RevCConstants.baud) {
        let handle = Darwin.open(path, O_RDWR | O_NOCTTY | O_NONBLOCK)
        guard handle >= 0 else { return }
        defer { Darwin.close(handle) }

        var opts = termios()
        if tcgetattr(handle, &opts) == 0 {
            cfmakeraw(&opts)
            cfsetspeed(&opts, baud)
            opts.c_cflag |= tcflag_t(CLOCAL | CREAD | HUPCL)
            opts.c_cflag &= ~tcflag_t(CRTSCTS)
            _ = tcsetattr(handle, TCSANOW, &opts)
        }

        var bits: Int32 = 0
        if ioctl(handle, TIOCMGET, &bits) == 0 {
            bits |= TIOCM_DTR | TIOCM_RTS
            _ = ioctl(handle, TIOCMSET, &bits)
        }
        usleep(200_000)
    }

    func close() {
        guard fd >= 0 else { return }
        Darwin.close(fd)
        fd = -1
    }

    func flushInput() {
        guard fd >= 0 else { return }
        _ = tcflush(fd, TCIFLUSH)
        var flags = fcntl(fd, F_GETFL)
        _ = fcntl(fd, F_SETFL, flags | O_NONBLOCK)
        var tmp = [UInt8](repeating: 0, count: 256)
        while true {
            let n = Darwin.read(fd, &tmp, tmp.count)
            if n <= 0 { break }
        }
        _ = fcntl(fd, F_SETFL, flags)
    }

    /// One USB-friendly write: entire buffer drained before return.
    func writeTransfer(_ data: Data) throws {
        guard fd >= 0 else { throw SerialPortError.notOpen }
        try data.withUnsafeBytes { raw in
            guard let base = raw.bindMemory(to: UInt8.self).baseAddress else { return }
            var sent = 0
            let total = data.count
            while sent < total {
                let n = Darwin.write(fd, base.advanced(by: sent), total - sent)
                if n < 0 {
                    if errno == EINTR { continue }
                    throw SerialPortError.writeFailed
                }
                if n == 0 { throw SerialPortError.writeFailed }
                sent += n
            }
        }
        _ = tcdrain(fd)
    }

    func read(maxLength: Int, timeoutMs: Int) throws -> Data {
        guard fd >= 0 else { throw SerialPortError.notOpen }
        var result = Data()
        result.reserveCapacity(maxLength)
        let deadline = Date().addingTimeInterval(Double(timeoutMs) / 1000.0)
        var buf = [UInt8](repeating: 0, count: min(1024, maxLength))

        while result.count < maxLength {
            let remaining = maxLength - result.count
            var fds = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
            let wait = max(0, Int(deadline.timeIntervalSinceNow * 1000))
            if wait == 0 {
                if result.isEmpty { throw SerialPortError.readTimeout }
                break
            }
            let pr = poll(&fds, 1, Int32(wait))
            if pr == 0 {
                if result.isEmpty { throw SerialPortError.readTimeout }
                break
            }
            if pr < 0 {
                if errno == EINTR { continue }
                throw SerialPortError.readTimeout
            }
            let n = Darwin.read(fd, &buf, min(buf.count, remaining))
            if n < 0 {
                if errno == EINTR { continue }
                throw SerialPortError.readTimeout
            }
            if n == 0 { break }
            result.append(contentsOf: buf[0..<n])
        }
        return result
    }

    struct PortInfo: Hashable, Identifiable {
        var id: String { path }
        let path: String
        let name: String
        let serialNumber: String?

        var isSleepBridge: Bool {
            let hay = serialNumber ?? name
            return PanelProfile.knownSleepHints.contains { hay.contains($0) }
        }

        var isAwakePanel: Bool {
            let hay = serialNumber ?? name
            return PanelProfile.knownAwakeHints.contains { hay.contains($0) }
        }

        /// Any Q60/Q70-class Turing bridge we know how to wake or talk to.
        var isQSeriesCandidate: Bool { isSleepBridge || isAwakePanel }
    }

    static func availablePorts() -> [PortInfo] {
        let fm = FileManager.default
        guard let names = try? fm.contentsOfDirectory(atPath: "/dev") else { return [] }
        return names
            .filter { $0.hasPrefix("cu.usbmodem") || $0.hasPrefix("cu.usbserial") }
            .map { name in
                let serial: String?
                if PanelProfile.knownAwakeHints.contains(where: { name.contains($0) }) {
                    serial = PanelProfile.knownAwakeHints.first { name.contains($0) }
                } else if PanelProfile.knownSleepHints.contains(where: { name.contains($0) }) {
                    serial = PanelProfile.knownSleepHints.first { name.contains($0) }
                } else {
                    serial = nil
                }
                return PortInfo(path: "/dev/\(name)", name: name, serialNumber: serial)
            }
            .sorted { $0.path < $1.path }
    }
}
