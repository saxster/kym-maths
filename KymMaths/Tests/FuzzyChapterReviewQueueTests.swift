import Foundation
import XCTest
@testable import KymMaths

final class FuzzyChapterReviewQueueTests: XCTestCase {
    private let calendar = Calendar(identifier: .gregorian)

    private func makeDate(year: Int = 2026, month: Int = 12, day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 10))!
    }

    private func makePulse(chapter: Int, pulse: ChapterPulse, at date: Date) -> CalloutResponseRecord {
        CalloutResponseRecord(
            id: ChapterPulse.calloutId(for: chapter),
            chapterNumber: chapter,
            responseText: pulse.rawValue,
            isUnlocked: true,
            updatedAt: date
        )
    }

    func testEmptyQueueWhenNoChapterMarkedFuzzy() {
        let pack = SeedPackLoader.load()
        let result = FuzzyChapterReviewQueue.dueItems(
            chapters: pack.chapters,
            calloutResponses: [:],
            boards: WorkedExampleBoardCatalog.all,
            now: makeDate(day: 3),
            calendar: calendar
        )
        XCTAssertTrue(result.items.isEmpty)
        XCTAssertEqual(result.totalFuzzyCount, 0)
    }

    func testExpandingSpacedIntervalsAndOldestFirstOrdering() {
        let pack = SeedPackLoader.load()
        let day1 = makeDate(day: 1)
        let day2 = makeDate(day: 2)
        let day3 = makeDate(day: 3)
        let day6 = makeDate(day: 6)

        var responses: [String: CalloutResponseRecord] = [
            ChapterPulse.calloutId(for: 5): makePulse(chapter: 5, pulse: .stillFuzzy, at: day2),
            ChapterPulse.calloutId(for: 2): makePulse(chapter: 2, pulse: .stillFuzzy, at: day1),
            ChapterPulse.calloutId(for: 7): makePulse(chapter: 7, pulse: .stillFuzzy, at: day3),
        ]

        // Limit 2, oldest first: Ch 2 then Ch 5
        let initial = FuzzyChapterReviewQueue.dueItems(
            chapters: pack.chapters,
            calloutResponses: responses,
            boards: WorkedExampleBoardCatalog.all,
            now: day3,
            limit: 2,
            calendar: calendar
        )
        XCTAssertEqual(initial.totalFuzzyCount, 3)
        XCTAssertEqual(initial.items.map(\.chapter.number), [2, 5])
        XCTAssertNotNil(initial.items.first?.microBoard)

        // After revisiting Ch 2 on day 3 (revisitCount = 1 -> waits 1 day), Ch 2 rests on day 3 and returns on day 4
        responses[FuzzyChapterReviewQueue.revisitCalloutId(for: 2)] = CalloutResponseRecord(
            id: FuzzyChapterReviewQueue.revisitCalloutId(for: 2),
            chapterNumber: 2,
            responseText: "1",
            isUnlocked: true,
            updatedAt: day3
        )
        let sameDay = FuzzyChapterReviewQueue.dueItems(
            chapters: pack.chapters,
            calloutResponses: responses,
            boards: WorkedExampleBoardCatalog.all,
            now: day3,
            limit: 2,
            calendar: calendar
        )
        XCTAssertFalse(sameDay.items.map(\.chapter.number).contains(2))

        // After 2nd revisit on day 3 (revisitCount = 2 -> waits 3 days), Ch 2 rests on day 5 and returns on day 6
        responses[FuzzyChapterReviewQueue.revisitCalloutId(for: 2)] = CalloutResponseRecord(
            id: FuzzyChapterReviewQueue.revisitCalloutId(for: 2),
            chapterNumber: 2,
            responseText: "2",
            isUnlocked: true,
            updatedAt: day3
        )
        let day5 = FuzzyChapterReviewQueue.dueItems(
            chapters: pack.chapters,
            calloutResponses: responses,
            boards: WorkedExampleBoardCatalog.all,
            now: makeDate(day: 5),
            limit: 3,
            calendar: calendar
        )
        XCTAssertFalse(day5.items.map(\.chapter.number).contains(2))

        let day6Result = FuzzyChapterReviewQueue.dueItems(
            chapters: pack.chapters,
            calloutResponses: responses,
            boards: WorkedExampleBoardCatalog.all,
            now: day6,
            limit: 3,
            calendar: calendar
        )
        XCTAssertTrue(day6Result.items.map(\.chapter.number).contains(2))
    }

    func testSnoozeForTodayAndClearToMadeSenseAndLatestOwnWordsFiltering() {
        let pack = SeedPackLoader.load()
        let day3 = makeDate(day: 3)

        var responses: [String: CalloutResponseRecord] = [
            ChapterPulse.calloutId(for: 5): makePulse(chapter: 5, pulse: .stillFuzzy, at: day3),
            FuzzyChapterReviewQueue.revisitCalloutId(for: 5): CalloutResponseRecord(
                id: FuzzyChapterReviewQueue.revisitCalloutId(for: 5),
                chapterNumber: 5,
                responseText: "1",
                isUnlocked: true,
                updatedAt: day3.addingTimeInterval(10)
            ),
            FuzzyChapterReviewQueue.snoozeCalloutId(for: 5): CalloutResponseRecord(
                id: FuzzyChapterReviewQueue.snoozeCalloutId(for: 5),
                chapterNumber: 5,
                responseText: FuzzyChapterReviewQueue.dayKey(for: day3, calendar: calendar),
                isUnlocked: true,
                updatedAt: day3.addingTimeInterval(20)
            ),
        ]

        // Snoozed for today -> hidden on day 3
        let snoozed = FuzzyChapterReviewQueue.dueItems(
            chapters: pack.chapters,
            calloutResponses: responses,
            boards: WorkedExampleBoardCatalog.all,
            now: day3,
            calendar: calendar
        )
        XCTAssertTrue(snoozed.items.isEmpty)
        XCTAssertEqual(snoozed.totalFuzzyCount, 1)

        // Metadata rows must NEVER leak into PatternedBook.latestOwnWords handwritten margin notes
        XCTAssertNil(PatternedBook.latestOwnWords(in: [5], responses: responses))

        // Flipping pulse to madeSense removes it from fuzzy queue entirely
        responses[ChapterPulse.calloutId(for: 5)] = makePulse(chapter: 5, pulse: .madeSense, at: day3.addingTimeInterval(30))
        let cleared = FuzzyChapterReviewQueue.dueItems(
            chapters: pack.chapters,
            calloutResponses: responses,
            boards: WorkedExampleBoardCatalog.all,
            now: makeDate(day: 10),
            calendar: calendar
        )
        XCTAssertTrue(cleared.items.isEmpty)
        XCTAssertEqual(cleared.totalFuzzyCount, 0)
    }

    @MainActor
    func testReMarkingStillFuzzyResetsRevisitCountOnNextRevisit() throws {
        let store = AppStore(db: DatabaseManager(inMemory: true))
        let day1 = makeDate(day: 1)
        let day5 = makeDate(day: 5)
        let day6 = makeDate(day: 6)

        // Prior cycle reached revisitCount = 3 on day 1
        store.recordFuzzyChapterRevisited(4, now: day1)
        store.recordFuzzyChapterRevisited(4, now: day1.addingTimeInterval(10))
        store.recordFuzzyChapterRevisited(4, now: day1.addingTimeInterval(20))
        XCTAssertEqual(store.calloutResponses[FuzzyChapterReviewQueue.revisitCalloutId(for: 4)]?.responseText, "3")

        // Learner re-marks Chapter 4 "Still fuzzy" on day 5 (newer than prior revisit)
        let freshPulse = CalloutResponseRecord(
            id: ChapterPulse.calloutId(for: 4),
            chapterNumber: 4,
            responseText: ChapterPulse.stillFuzzy.rawValue,
            isUnlocked: true,
            updatedAt: day5,
            thinkingWhileReading: "",
            confidencePercent: ChapterPulse.stillFuzzy.confidencePercent
        )
        try store.db.saveCalloutResponse(freshPulse)
        store.refreshState()

        // First revisit in the new cycle must record "1", NOT carry over "4"
        store.recordFuzzyChapterRevisited(4, now: day6)
        XCTAssertEqual(store.calloutResponses[FuzzyChapterReviewQueue.revisitCalloutId(for: 4)]?.responseText, "1")
    }
}
