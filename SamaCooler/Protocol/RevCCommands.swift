import Foundation

/// Wire-level Rev C command bytes for Turing / TURZX / SAMA UsbMonitor panels.
/// Independent Swift implementation of the public serial protocol (not a copy of GPL sources).
enum RevCCommand {
    static let hello = Data([0x01, 0xef, 0x69, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0xc5, 0xd3])
    static let optionsPrefix = Data([0x7d, 0xef, 0x69, 0x00, 0x00, 0x00, 0x05, 0x00, 0x00, 0x00, 0x2d])
    static let restart = Data([0x84, 0xef, 0x69, 0x00, 0x00, 0x00, 0x01])
    static let turnOff = Data([0x83, 0xef, 0x69, 0x00, 0x00, 0x00, 0x01])
    static let turnOn = Data([0x83, 0xef, 0x69, 0x00, 0x00, 0x00, 0x00])
    static let setBrightnessPrefix = Data([0x7b, 0xef, 0x69, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00])
    static let stopVideo = Data([0x79, 0xef, 0x69, 0x00, 0x00, 0x00, 0x01])
    static let stopMedia = Data([0x96, 0xef, 0x69, 0x00, 0x00, 0x00, 0x01])
    static let queryStatus = Data([0xcf, 0xef, 0x69, 0x00, 0x00, 0x00, 0x01])
    static let preUpdateBitmap = Data([0x86, 0xef, 0x69, 0x00, 0x00, 0x00, 0x01])
    static let startDisplayBitmap = Data([0x2c])
    /// 2.1" / 2.8" round class size tag (0x0E10).
    static let displayBitmap2Inch = Data([0xc8, 0xef, 0x69, 0x00, 0x0e, 0x10])
    static let updateBitmap = Data([0xcc, 0xef, 0x69, 0x00])

    static let startModeDefault = Data([0x00])
    static let noFlip = Data([0x00])
    static let sleepOff = Data([0x00])
}

enum RevCConstants {
    /// Default Q60/Q70 canvas (both are 480×480 Rev C round modules).
    static let width = 480
    static let height = 480
    static let baud: speed_t = 115_200
    static let helloResponseLength = 23
    static let statusReadSize = 1024
    static let chunkPayload = 249
    static let padBlock = 250
    /// Legacy single-token aliases — prefer `PanelProfile.known*Hints`.
    static let sleepSerial = "CT21INCH"
    static let awakeSerial = "20080411"
    static let sleepVID = 0x1a86
    static let sleepPID = 0xca21
}

enum RevCPad {
    case null
    case startDisplay

    var byte: UInt8 {
        switch self {
        case .null: return 0x00
        case .startDisplay: return 0x2c
        }
    }
}

enum RevCCodec {
    /// Pad message length up to the next multiple of 250 bytes.
    static func pad(_ message: Data, with pad: RevCPad = .null) -> Data {
        var out = message
        let size = out.count
        let blocks = Int(ceil(Double(size) / Double(RevCConstants.padBlock)))
        let need = blocks * RevCConstants.padBlock - size
        if need > 0 {
            out.append(contentsOf: repeatElement(pad.byte, count: need))
        }
        return out
    }

    static func brightnessCommand(levelPercent: Int) -> Data {
        let clamped = max(0, min(100, levelPercent))
        let absolute = UInt8(Int((Double(clamped) / 100.0) * 255.0))
        var msg = RevCCommand.setBrightnessPrefix
        msg.append(absolute)
        return pad(msg)
    }

    static func optionsCommand() -> Data {
        var msg = RevCCommand.optionsPrefix
        msg.append(RevCCommand.startModeDefault)
        msg.append(0x00) // padding null
        msg.append(RevCCommand.noFlip)
        msg.append(RevCCommand.sleepOff)
        return pad(msg)
    }

    /// Full-frame payload: BGR pixels joined with 0x00 every 249 bytes.
    static func fullFramePayload(bgr: Data) -> Data {
        chunked(bgr, size: RevCConstants.chunkPayload, separator: 0x00)
    }

    static func chunked(_ data: Data, size: Int, separator: UInt8) -> Data {
        guard !data.isEmpty else { return Data() }
        var out = Data()
        out.reserveCapacity(data.count + data.count / size + 8)
        var index = 0
        while index < data.count {
            let end = min(index + size, data.count)
            out.append(data.subdata(in: index..<end))
            index = end
            if index < data.count {
                out.append(separator)
            }
        }
        return out
    }

    static func displayBitmapHeader(width: Int, sizeTag: UInt16 = 0x0E10) -> Data {
        // sizeTag (e.g. 0x0E10) is baked into displayBitmap2Inch; rewrite if needed.
        var msg = RevCCommand.displayBitmap2Inch
        if sizeTag != 0x0E10 {
            msg = Data([0xc8, 0xef, 0x69, 0x00,
                        UInt8((sizeTag >> 8) & 0xff), UInt8(sizeTag & 0xff)])
        }
        // width*width/64 as big-endian u16 (panel quirk used by Rev C 2" class)
        let value = UInt16((width * width) / 64)
        msg.append(UInt8((value >> 8) & 0xff))
        msg.append(UInt8(value & 0xff))
        return pad(msg)
    }

    static func parseHello(_ raw: Data) -> String {
        let printable = raw.compactMap { b -> Character? in
            guard b >= 32, b < 127 else { return nil }
            return Character(UnicodeScalar(b))
        }
        return String(printable)
    }

    static func isValidHelloID(_ id: String) -> Bool {
        id.lowercased().hasPrefix("chs_")
    }
}
