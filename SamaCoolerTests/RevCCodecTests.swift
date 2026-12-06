import XCTest
@testable import SamaCooler

final class RevCCodecTests: XCTestCase {
    func testPadTo250Multiple() {
        let raw = Data([0x01, 0x02, 0x03])
        let padded = RevCCodec.pad(raw)
        XCTAssertEqual(padded.count % 250, 0)
        XCTAssertEqual(padded.prefix(3), raw)
        XCTAssertTrue(padded.dropFirst(3).allSatisfy { $0 == 0 })
    }

    func testBrightnessScaling() {
        let cmd = RevCCodec.brightnessCommand(levelPercent: 100)
        XCTAssertEqual(cmd[10], 255)
        let mid = RevCCodec.brightnessCommand(levelPercent: 50)
        XCTAssertEqual(mid[10], 127)
    }

    func testHelloParse() {
        let raw = Data("chs_5inch.dev1_rom1.87".utf8)
        let id = RevCCodec.parseHello(raw)
        XCTAssertTrue(RevCCodec.isValidHelloID(id))
        XCTAssertTrue(id.hasPrefix("chs_"))
    }

    func testFullFrameChunking() {
        let bgra = Data(repeating: 0x11, count: 480 * 480 * 4)
        let payload = RevCCodec.fullFramePayload(bgr: bgra)
        let expectedSeparators = (bgra.count - 1) / 249
        XCTAssertEqual(payload.count, bgra.count + expectedSeparators)
        let padded = RevCCodec.pad(payload)
        XCTAssertEqual(padded.count % 250, 0)
    }

    func testDisplayHeaderFor480() {
        let header = RevCCodec.displayBitmapHeader(width: 480)
        // ends with 0x0E10 (baked) + 0x0E10 (width*width/64)
        XCTAssertEqual(Array(header.prefix(6)), [0xc8, 0xef, 0x69, 0x00, 0x0e, 0x10])
        XCTAssertEqual(Array(header[6..<8]), [0x0e, 0x10])
    }

    func testSolidBGRASize() {
        let data = FrameEncoder.solidBGRA(r: 255, g: 0, b: 0)
        XCTAssertEqual(data.count, 480 * 480 * 4)
        XCTAssertEqual(data[0], 0)   // B
        XCTAssertEqual(data[1], 0)   // G
        XCTAssertEqual(data[2], 255) // R
        XCTAssertEqual(data[3], 255) // A
    }
}
