import Foundation

/// A single chapter Kymaia marked as "Still fuzzy" that is gently ready for another look.
struct FuzzyChapterReviewItem: Identifiable, Equatable, Sendable {
    let chapter: PatternedWorldChapter
    let markedAt: Date
    let revisitCount: Int
    let microBoard: WorkedExampleBoardDescriptor?

    var id: String { chapter.id }
}

/// Pure, zero-migration spaced-review queue for chapters marked `"Still fuzzy"`.
/// Uses existing `callout_responses` rows:
/// - `pulse-ch<n>` (`"still_fuzzy"` / `"made_sense"` + `updatedAt`)
/// - `fuzzy-revisit-ch<n>` (`"<revisitCount>"` + `updatedAt`)
/// - `fuzzy-snooze-ch<n>` (`"yyyy-MM-dd"`)
enum FuzzyChapterReviewQueue {
    static let revisitPrefix = "fuzzy-revisit-ch"
    static let snoozePrefix = "fuzzy-snooze-ch"
    /// Gentle expanding rest intervals in days: immediate gentle recap, then 1 day, 3 days, 7 days.
    static let intervalDays: [Int] = [0, 1, 3, 7]

    static func revisitCalloutId(for chapterNumber: Int) -> String {
        "\(revisitPrefix)\(chapterNumber)"
    }

    static func snoozeCalloutId(for chapterNumber: Int) -> String {
        "\(snoozePrefix)\(chapterNumber)"
    }

    static func isFuzzyMetadataCalloutId(_ id: String) -> Bool {
        id.hasPrefix("fuzzy-")
    }

    static func intervalDays(forRevisitCount count: Int) -> Int {
        let clamped = max(0, min(count, intervalDays.count - 1))
        return intervalDays[clamped]
    }

    static func dayKey(for date: Date, calendar: Calendar = .current) -> String {
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", comps.year ?? 2026, comps.month ?? 1, comps.day ?? 1)
    }

    struct QueueResult: Equatable, Sendable {
        let items: [FuzzyChapterReviewItem]
        let totalFuzzyCount: Int
    }

    static func dueItems(
        chapters: [PatternedWorldChapter],
        calloutResponses: [String: CalloutResponseRecord],
        boards: [WorkedExampleBoardDescriptor],
        now: Date = .now,
        limit: Int = 2,
        calendar: Calendar = .current
    ) -> QueueResult {
        let today = dayKey(for: now, calendar: calendar)
        let todayStart = calendar.startOfDay(for: now)

        var totalFuzzy = 0
        var ready: [(item: FuzzyChapterReviewItem, sortDate: Date)] = []

        for chapter in chapters {
            let pulseId = ChapterPulse.calloutId(for: chapter.number)
            guard let pulse = calloutResponses[pulseId],
                  pulse.responseText == ChapterPulse.stillFuzzy.rawValue
            else {
                continue
            }
            totalFuzzy += 1

            let snoozeId = snoozeCalloutId(for: chapter.number)
            if calloutResponses[snoozeId]?.responseText == today {
                continue
            }

            let revisitRecord = calloutResponses[revisitCalloutId(for: chapter.number)]
            let revisitCount: Int
            let anchorDate: Date
            if let revisitRecord, revisitRecord.updatedAt >= pulse.updatedAt {
                revisitCount = max(0, Int(revisitRecord.responseText.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0)
                anchorDate = revisitRecord.updatedAt
            } else {
                revisitCount = 0
                anchorDate = pulse.updatedAt
            }

            let waitDays = intervalDays(forRevisitCount: revisitCount)
            let anchorStart = calendar.startOfDay(for: anchorDate)
            let elapsedDays = calendar.dateComponents([.day], from: anchorStart, to: todayStart).day ?? 0
            guard elapsedDays >= waitDays else { continue }

            let board = boards.first(where: { $0.chapter == chapter.number && $0.kind == .mistake })
                ?? boards.first(where: { $0.chapter == chapter.number && $0.kind == .example })

            let item = FuzzyChapterReviewItem(
                chapter: chapter,
                markedAt: pulse.updatedAt,
                revisitCount: revisitCount,
                microBoard: board
            )
            ready.append((item, anchorDate))
        }

        ready.sort { lhs, rhs in
            if lhs.sortDate != rhs.sortDate {
                return lhs.sortDate < rhs.sortDate
            }
            return lhs.item.chapter.number < rhs.item.chapter.number
        }

        return QueueResult(
            items: Array(ready.prefix(max(0, limit)).map(\.item)),
            totalFuzzyCount: totalFuzzy
        )
    }
}
