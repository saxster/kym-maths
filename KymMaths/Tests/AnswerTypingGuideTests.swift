import XCTest
@testable import KymMaths

final class AnswerTypingGuideTests: XCTestCase {
    func testPlainIntegerReturnsNoHintsEvenWithUnitsOrProse() {
        let key = AnswerKey(
            parts: [AnswerPart(label: "answer", anyOf: [.number(value: AnswerNumber(numerator: 24, denominator: 1)!, tolerance: 0, simplest: false)])],
            accepts: ["24"],
            rejects: [],
            mistakes: []
        )
        XCTAssertTrue(AnswerTypingGuide.hints(for: key, expectedText: "24").isEmpty)
        XCTAssertTrue(AnswerTypingGuide.hints(for: key, expectedText: "24 cm² (360/15)").isEmpty)
    }

    func testPlainNumericSeedPackQuestionsReturnNoSpuriousHints() {
        let pack = SeedPackLoader.load()
        for qid in ["q-oup-ch05-sb", "q-oup-ch08-wb-challenge", "q-oup-ch12-wb-focus"] {
            if let q = pack.schoolQuestions.first(where: { $0.id == qid }) {
                let hints = AnswerTypingGuide.hints(for: q.answerKey, expectedText: q.modelAnswer)
                XCTAssertTrue(hints.isEmpty, "Expected no formatting hints for numeric question \(qid), got: \(hints.map(\.id))")
            }
        }
    }

    func testFractionPowerRootPiScientificInequalityAndRatioHintsDetected() {
        let fracHints = AnswerTypingGuide.hints(for: nil, expectedText: "3/4")
        XCTAssertTrue(fracHints.contains(where: { $0.id == "fraction" }))

        let powerHints = AnswerTypingGuide.hints(for: nil, expectedText: "x^2 + 6x + 9")
        XCTAssertTrue(powerHints.contains(where: { $0.id == "power" }))

        let rootHints = AnswerTypingGuide.hints(for: nil, expectedText: "√2")
        XCTAssertTrue(rootHints.contains(where: { $0.id == "root" }))

        let piHints = AnswerTypingGuide.hints(for: nil, expectedText: "25π")
        XCTAssertTrue(piHints.contains(where: { $0.id == "pi" }))

        let piWordHints = AnswerTypingGuide.hints(for: nil, expectedText: "20pi")
        XCTAssertTrue(piWordHints.contains(where: { $0.id == "pi" }))

        // Whole-word guard: "spiral" or "pie" must not trigger pi hint
        XCTAssertFalse(AnswerTypingGuide.hints(for: nil, expectedText: "spiral pie chart").contains(where: { $0.id == "pi" }))

        let sciHints = AnswerTypingGuide.hints(for: nil, expectedText: "3.2 × 10^4")
        XCTAssertTrue(sciHints.contains(where: { $0.id == "scientific" }))

        let ineqHints = AnswerTypingGuide.hints(for: nil, expectedText: "x <= -3")
        XCTAssertTrue(ineqHints.contains(where: { $0.id == "inequality" }))

        let ratioHints = AnswerTypingGuide.hints(for: nil, expectedText: "3:5")
        XCTAssertTrue(ratioHints.contains(where: { $0.id == "ratio" }))
    }

    func testHintsCapAtThreeItems() {
        let hints = AnswerTypingGuide.hints(for: nil, expectedText: "x^2 + √2 / 3 <= 20π (3, -2) 2:3")
        XCTAssertLessThanOrEqual(hints.count, 3)
        XCTAssertGreaterThanOrEqual(hints.count, 1)
    }

    func testLatestOwnWordsExcludesPulseAndInterrogationMarkers() {
        let now = Date()
        let responses: [String: CalloutResponseRecord] = [
            "c1": CalloutResponseRecord(id: "c1", chapterNumber: 1, responseText: "Two turns face forward", isUnlocked: true, updatedAt: now.addingTimeInterval(-60), thinkingWhileReading: "", confidencePercent: 80),
            ChapterPulse.calloutId(for: 1): CalloutResponseRecord(id: ChapterPulse.calloutId(for: 1), chapterNumber: 1, responseText: ChapterPulse.stillFuzzy.rawValue, isUnlocked: true, updatedAt: now, thinkingWhileReading: "", confidencePercent: 35),
            "\(ChapterPulse.interrogationPrefix)q1": CalloutResponseRecord(id: "\(ChapterPulse.interrogationPrefix)q1", chapterNumber: 1, responseText: "checked", isUnlocked: true, updatedAt: now.addingTimeInterval(5), thinkingWhileReading: "", confidencePercent: 90),
        ]
        XCTAssertEqual(PatternedBook.latestOwnWords(in: [1], responses: responses), "Two turns face forward")
    }
}
