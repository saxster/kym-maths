import XCTest
@testable import KymMaths

@MainActor
final class ScratchpadPersistenceTests: XCTestCase {
    func testPayloadV2RoundTripPreservesNotesPencilKitAndMacStrokes() {
        let fakePKData = Data([0x50, 0x4B, 0x01, 0x02, 0x03, 0x04])
        let stroke = ScratchStroke(
            points: [CGPoint(x: 12, y: 24), CGPoint(x: 48, y: 64)],
            ink: .red
        )
        let payload = ScratchpadPayload(
            version: 2,
            notes: "3x + 4 = 19\n3x = 15\nx = 5",
            pkDrawingBase64: fakePKData.base64EncodedString(),
            macStrokes: [SerializedScratchStroke(stroke: stroke)],
            canvasWidth: 440,
            canvasHeight: 460
        )

        let encoded = payload.encode()
        let decoded = ScratchpadPayload.decode(from: encoded)

        XCTAssertEqual(decoded.version, 2)
        XCTAssertEqual(decoded.notes, payload.notes)
        XCTAssertEqual(decoded.pkDrawingBase64, fakePKData.base64EncodedString())
        XCTAssertEqual(decoded.macStrokes?.count, 1)
        XCTAssertEqual(decoded.macStrokes?.first?.toScratchStroke(), stroke)
        XCTAssertEqual(decoded.canvasWidth, 440)
        XCTAssertEqual(decoded.canvasHeight, 460)
    }

    func testPayloadDecodesLegacyV1UTF8PlainTextWithoutMigration() {
        let legacy = Data("Old plain working line 1\nLine 2".utf8)
        let decoded = ScratchpadPayload.decode(from: legacy)

        XCTAssertEqual(decoded.version, 2)
        XCTAssertEqual(decoded.notes, "Old plain working line 1\nLine 2")
        XCTAssertNil(decoded.pkDrawingBase64)
        XCTAssertNil(decoded.macStrokes)
    }

    func testCompositePreviewRendererProducesValidPNGHeader() {
        let stroke = ScratchStroke(
            points: [CGPoint(x: 40, y: 80), CGPoint(x: 180, y: 140)],
            ink: .blue
        )
        let png = ScratchpadPreviewRenderer.renderPNG(
            paperStyle: "grid",
            stamp: .singaporeBar,
            notes: "5 units = 240",
            inkStrokes: [stroke]
        )

        XCTAssertGreaterThan(png.count, 1000, "Composite scratchpad PNG should be non-empty")
        // Valid PNG magic bytes: 89 50 4E 47 0D 0A 1A 0A
        XCTAssertEqual(Array(png.prefix(8)), [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
    }
}
