import Foundation

enum TuringClientError: Error, LocalizedError {
    case deviceNotFound
    case wakeFailed
    case helloFailed(String)
    case notConnected

    var errorDescription: String? {
        switch self {
        case .deviceNotFound: return "SAMA Q60/Q70 Turing panel not found"
        case .wakeFailed: return "Could not wake the panel from sleep"
        case .helloFailed(let id): return "Unexpected HELLO response: \(id)"
        case .notConnected: return "Panel is not connected"
        }
    }
}

/// Controls SAMA Q60 / Q70 (Turing Rev C 480×480) USB LCDs over the awake CDC serial port.
final class TuringRevCClient {
    private let queue = DispatchQueue(label: "com.samatosh.revc", qos: .userInitiated)
    private var port: SerialPort?
    private(set) var displayID: String = ""
    private(set) var connectedPath: String?
    /// Active geometry / product profile (Q60 and Q70 share 480×480 Rev C).
    private(set) var profile: PanelProfile = .q60

    var isConnected: Bool { port?.isOpen == true }

    func applyProduct(_ product: SamaProduct) {
        queue.sync {
            profile = PanelProfile.profile(for: product)
        }
    }

    func connect(preferredPath: String? = nil) throws {
        try queue.sync {
            try connectLocked(preferredPath: preferredPath)
        }
    }

    func disconnect() {
        queue.sync {
            softStopLocked()
            port?.close()
            port = nil
            connectedPath = nil
            displayID = ""
        }
    }

    func setBrightness(_ percent: Int) throws {
        try queue.sync {
            guard let port else { throw TuringClientError.notConnected }
            try port.writeTransfer(RevCCodec.brightnessCommand(levelPercent: percent))
        }
    }

    func screenOff() throws {
        try queue.sync {
            guard let port else { throw TuringClientError.notConnected }
            try port.writeTransfer(RevCCodec.pad(RevCCommand.stopVideo))
            try port.writeTransfer(RevCCodec.pad(RevCCommand.stopMedia))
            _ = try? port.read(maxLength: RevCConstants.statusReadSize, timeoutMs: 500)
            try port.writeTransfer(RevCCodec.pad(RevCCommand.turnOff))
        }
    }

    func screenOn() throws {
        try queue.sync {
            guard let port else { throw TuringClientError.notConnected }
            try port.writeTransfer(RevCCodec.pad(RevCCommand.stopVideo))
            try port.writeTransfer(RevCCodec.pad(RevCCommand.stopMedia))
            _ = try? port.read(maxLength: RevCConstants.statusReadSize, timeoutMs: 500)
            try port.writeTransfer(RevCCodec.pad(RevCCommand.turnOn))
        }
    }

    /// Push a full 480×480 BGRA8888 frame. Command and pixel body use separate transfers.
    func displayFullFrame(bgr: Data) throws {
        try queue.sync {
            guard let port else { throw TuringClientError.notConnected }
            let expected = profile.bgraFrameBytes
            precondition(bgr.count == expected, "full frame must be BGRA \(expected) bytes, got \(bgr.count)")

            try port.writeTransfer(RevCCodec.pad(RevCCommand.preUpdateBitmap))
            try port.writeTransfer(RevCCodec.pad(RevCCommand.startDisplayBitmap, with: .startDisplay))
            try port.writeTransfer(RevCCodec.displayBitmapHeader(width: profile.width, sizeTag: profile.sizeTag))

            // Full-frame body must be padded to a multiple of 250; macOS CDC is happiest with 250-byte writes.
            let payload = RevCCodec.pad(RevCCodec.fullFramePayload(bgr: bgr))
            let sliceSize = RevCConstants.padBlock
            var offset = 0
            while offset < payload.count {
                let end = min(offset + sliceSize, payload.count)
                try port.writeTransfer(payload.subdata(in: offset..<end))
                offset = end
            }

            _ = try? port.read(maxLength: RevCConstants.statusReadSize, timeoutMs: 5000)
            try port.writeTransfer(RevCCodec.pad(RevCCommand.queryStatus))
            _ = try? port.read(maxLength: RevCConstants.statusReadSize, timeoutMs: 2000)
        }
    }

    // MARK: - Internals

    private func softStopLocked() {
        guard let port else { return }
        try? port.writeTransfer(RevCCodec.pad(RevCCommand.stopVideo))
        try? port.writeTransfer(RevCCodec.pad(RevCCommand.stopMedia))
        _ = try? port.read(maxLength: RevCConstants.statusReadSize, timeoutMs: 400)
        port.flushInput()
    }

    private func connectLocked(preferredPath: String?) throws {
        softStopLocked()
        port?.close()
        port = nil
        connectedPath = nil
        displayID = ""

        if let preferredPath, FileManager.default.fileExists(atPath: preferredPath) {
            if (try? openAndHello(path: preferredPath)) != nil { return }
        }

        var ports = SerialPort.availablePorts()
        var lastHelloError: Error = TuringClientError.deviceNotFound

        // Prefer the awake CDC interface, but don't give up on the first empty HELLO —
        // reopen leftover state from a previous app session often needs a soft reset.
        if let awake = ports.first(where: { $0.isAwakePanel }) {
            do {
                try openAndHello(path: awake.path)
                return
            } catch {
                lastHelloError = error
            }
        }

        // Wake sleep bridge(s), then rediscover / retry awake.
        let sleepers = ports.filter { $0.isSleepBridge }
        for sleeper in sleepers {
            SerialPort.pulseWake(path: sleeper.path)
        }
        if sleepers.isEmpty {
            // Zombie awake port: DTR pulse can re-sync the CDC stack.
            if let awake = ports.first(where: { $0.isAwakePanel }) {
                SerialPort.pulseWake(path: awake.path)
            } else if let any = ports.first {
                SerialPort.pulseWake(path: any.path)
            }
        }

        for attempt in 0..<18 {
            Thread.sleep(forTimeInterval: attempt == 0 ? 1.2 : 0.8)
            ports = SerialPort.availablePorts()
            if let awake = ports.first(where: { $0.isAwakePanel }) {
                do {
                    try openAndHello(path: awake.path)
                    return
                } catch {
                    lastHelloError = error
                    // Brief close + DTR nudge before next attempt
                    SerialPort.pulseWake(path: awake.path)
                }
            } else if let candidate = ports.first(where: { $0.isQSeriesCandidate }) {
                SerialPort.pulseWake(path: candidate.path)
            } else if sleepers.isEmpty, let any = ports.first {
                // Last resort: try HELLO on any usbmodem (some Q70 builds re-label CDC).
                do {
                    try openAndHello(path: any.path)
                    return
                } catch {
                    lastHelloError = error
                    SerialPort.pulseWake(path: any.path)
                }
            }
        }

        if case TuringClientError.helloFailed = lastHelloError {
            throw lastHelloError
        }
        throw TuringClientError.wakeFailed
    }

    private func openAndHello(path: String) throws {
        var lastID = ""
        var lastRawHint = ""

        // Several open cycles: first launch after quit often needs 2 tries.
        for cycle in 0..<3 {
            let serial = SerialPort(path: path)
            do {
                try serial.open()
            } catch {
                Thread.sleep(forTimeInterval: 0.6)
                continue
            }

            // Let the CDC interface settle after open / previous process release.
            Thread.sleep(forTimeInterval: 0.6 + Double(cycle) * 0.4)
            serial.flushInput()

            // Clear stuck bitmap/video session left by a killed process.
            try? serial.writeTransfer(RevCCodec.pad(RevCCommand.stopVideo))
            try? serial.writeTransfer(RevCCodec.pad(RevCCommand.stopMedia))
            _ = try? serial.read(maxLength: RevCConstants.statusReadSize, timeoutMs: 500)
            serial.flushInput()
            Thread.sleep(forTimeInterval: 0.25)

            for _ in 0..<10 {
                try serial.writeTransfer(RevCCodec.pad(RevCCommand.hello))
                let raw = readHelloResponse(from: serial)
                if !raw.isEmpty {
                    lastRawHint = raw.map { String(format: "%02x", $0) }.joined(separator: " ")
                }
                lastID = RevCCodec.parseHello(raw)
                if RevCCodec.isValidHelloID(lastID) {
                    try serial.writeTransfer(RevCCodec.pad(RevCCommand.stopVideo))
                    try serial.writeTransfer(RevCCodec.pad(RevCCommand.stopMedia))
                    _ = try? serial.read(maxLength: RevCConstants.statusReadSize, timeoutMs: 800)
                    try serial.writeTransfer(RevCCodec.optionsCommand())

                    self.port = serial
                    self.connectedPath = path
                    self.displayID = lastID
                    return
                }
                Thread.sleep(forTimeInterval: 0.45)
            }

            serial.close()
            Thread.sleep(forTimeInterval: 0.7)
        }

        let detail = lastID.isEmpty
            ? (lastRawHint.isEmpty ? "<empty>" : "<binary \(lastRawHint)>")
            : lastID
        throw TuringClientError.helloFailed(detail)
    }

    /// Accumulate HELLO bytes for up to ~2s (device sometimes dribbles the ID).
    private func readHelloResponse(from serial: SerialPort) -> Data {
        var collected = Data()
        let deadline = Date().addingTimeInterval(2.0)
        while Date() < deadline, collected.count < 64 {
            let waitMs = max(1, Int(deadline.timeIntervalSinceNow * 1000))
            if let chunk = try? serial.read(maxLength: 64 - collected.count, timeoutMs: min(waitMs, 400)) {
                collected.append(chunk)
                if RevCCodec.isValidHelloID(RevCCodec.parseHello(collected)) {
                    break
                }
                // Brief pause for more bytes of the same reply
                Thread.sleep(forTimeInterval: 0.05)
            } else if !collected.isEmpty {
                break
            }
        }
        return collected
    }
}
