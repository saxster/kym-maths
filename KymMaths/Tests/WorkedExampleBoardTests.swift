import XCTest
@testable import KymMaths

final class WorkedExampleBoardTests: XCTestCase {
    func testCatalogLoadsAll155BoardsAcrossAll21Chapters() {
        XCTAssertEqual(WorkedExampleBoardCatalog.all.count, 155)
        XCTAssertEqual(WorkedExampleBoardCatalog.all.filter { $0.kind == .example }.count, 118)
        XCTAssertEqual(WorkedExampleBoardCatalog.all.filter { $0.kind == .mistake }.count, 37)
        XCTAssertGreaterThanOrEqual(
            WorkedExampleBoardCatalog.all.filter { $0.hasPredictGate == true }.count,
            30
        )

        for chapter in 0...20 {
            let examples = WorkedExampleBoardCatalog.all.filter { $0.chapter == chapter && $0.kind == .example }
            let mistakes = WorkedExampleBoardCatalog.all.filter { $0.chapter == chapter && $0.kind == .mistake }
            XCTAssertFalse(examples.isEmpty, "Chapter \(chapter) is missing an example board")
            XCTAssertFalse(mistakes.isEmpty, "Chapter \(chapter) is missing a misconception micro-board")
        }
    }

    func testCatalogResolvesBySectionCodeAndPrefixStrippedTitle() {
        let b1 = WorkedExampleBoardCatalog.board(chapterNumber: 1, sectionHeading: "1.1 Minus times minus")
        XCTAssertEqual(b1?.id, "ch01-directed")

        let b2 = WorkedExampleBoardCatalog.board(chapterNumber: 1, sectionHeading: "1.2 Every number has an ingredients list")
        XCTAssertEqual(b2?.id, "ch01-primes")

        let b15 = WorkedExampleBoardCatalog.board(chapterNumber: 1, sectionHeading: "1.5 The number no fraction can reach")
        XCTAssertEqual(b15?.id, "ch01-surds")

        let b1Mistake = WorkedExampleBoardCatalog.board(chapterNumber: 1, sectionHeading: "1.1 Minus times minus", kind: .mistake)
        XCTAssertEqual(b1Mistake?.id, "ch01-directed-trap")

        let b14Mistake = WorkedExampleBoardCatalog.board(chapterNumber: 1, sectionHeading: "1.4 A shorthand for repeated multiplying", kind: .mistake)
        XCTAssertEqual(b14Mistake?.id, "ch01-powers-trap")

        // Prefix-stripped title fallback works generally across chapters
        let ch9Bearing = WorkedExampleBoardCatalog.board(chapterNumber: 9, sectionHeading: "Back-bearing from B to A", kind: .example)
        XCTAssertEqual(ch9Bearing?.id, "ch09-bearings")

        // Nonexistent numbered section codes stay nil (no false fallback)
        XCTAssertNil(WorkedExampleBoardCatalog.board(chapterNumber: 1, sectionHeading: "1.99 Nonexistent section"))
        XCTAssertNil(WorkedExampleBoardCatalog.board(chapterNumber: 4, sectionHeading: "1.1 Minus times minus"))
    }

    func testEvery118SeedPackSectionResolvesAnExampleBoard() {
        let pack = SeedPackLoader.load()
        XCTAssertEqual(pack.chapters.count, 21)

        var totalSections = 0
        for chapter in pack.chapters {
            for section in chapter.sections {
                totalSections += 1
                let board = WorkedExampleBoardCatalog.board(
                    chapterNumber: chapter.number,
                    sectionHeading: section.heading,
                    kind: .example
                )
                XCTAssertNotNil(board, "Ch \(chapter.number) section '\(section.heading)' has no dedicated .example board")
                XCTAssertEqual(board?.variantCount, 3, "Board \(board?.id ?? "") should provide 3 parameterized number sets")
            }
            let matchedMistakes = chapter.sections.compactMap {
                WorkedExampleBoardCatalog.board(chapterNumber: chapter.number, sectionHeading: $0.heading, kind: .mistake)
            }
            XCTAssertFalse(matchedMistakes.isEmpty, "Ch \(chapter.number) (\(chapter.title)) has no section matching a misconception board")
        }
        XCTAssertEqual(totalSections, 118)
    }

    func testAll64SchoolQuestionsAndAll55MisconceptionsResolveInteractiveBoardsWithoutLeakingAnswers() {
        let pack = SeedPackLoader.load()
        XCTAssertEqual(pack.schoolQuestions.count, 64)
        XCTAssertEqual(pack.misconceptions.count, 55)

        // Every one of the 55 misconceptions maps to an exact .mistake micro-board with a clear CTA label
        for misconception in pack.misconceptions {
            let exact = WorkedExampleBoardCatalog.all.first {
                $0.kind == .mistake && ($0.misconceptionIds ?? []).contains(misconception.id)
            }
            XCTAssertNotNil(exact, "Misconception '\(misconception.id)' has no mapped .mistake micro-board")
            XCTAssertFalse((exact?.ctaLabel ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                           "Mistake board \(exact?.id ?? "") is missing a contextual ctaLabel")
        }

        // Every school question resolves both a worked-example board and exact diagnostic mistake boards
        // whose CTA/title never gives away the workbook question's own specific answer (answer-isolation guard)
        for question in pack.schoolQuestions {
            let board = WorkedExampleBoardCatalog.board(for: question)
            XCTAssertNotNil(board, "Question \(question.id) (topic \(question.topicCode), ch \(question.linkedChapter)) resolved no board")
            XCTAssertEqual(board?.kind, .example, "Question \(question.id) should resolve an example board")

            for mistake in question.answerKey.mistakes {
                let mBoard = WorkedExampleBoardCatalog.mistakeBoard(for: mistake.misconception, question: question)
                XCTAssertNotNil(mBoard, "Question \(question.id) mistake \(mistake.misconception) resolved no .mistake board")
                XCTAssertEqual(mBoard?.kind, .mistake)
                if let cta = mBoard?.ctaLabel, !cta.isEmpty {
                    let marking = question.answerKey.mark(cta)
                    XCTAssertFalse(
                        marking.isCorrect,
                        "Mistake board CTA '\(cta)' for \(question.id) must never match the workbook question's right answer"
                    )
                }
            }
        }
    }

    func testSchemeURLUsesOfflineKymbookSchemeVariantFontScaleAndVoiceSyncWithoutTraversal() throws {
        for board in WorkedExampleBoardCatalog.all {
            let lightURL = try XCTUnwrap(WorkedExampleBoardBridge.schemeURL(for: board, isDark: false))
            XCTAssertEqual(lightURL.scheme, PatternedWorldBookSchemeHandler.scheme)
            XCTAssertEqual(lightURL.host, "book")
            XCTAssertFalse(lightURL.path.contains(".."))
            XCTAssertTrue(lightURL.absoluteString.contains("board=\(board.id)"))
            XCTAssertTrue(lightURL.absoluteString.contains("theme=light"))
            let expectedVariant = board.kind == .mistake ? "variant=micro" : "variant=full"
            XCTAssertTrue(lightURL.absoluteString.contains(expectedVariant))

            let darkSyncedURL = try XCTUnwrap(
                WorkedExampleBoardBridge.schemeURL(for: board, isDark: true, fontScale: 1.42, voiceSync: true)
            )
            XCTAssertTrue(darkSyncedURL.absoluteString.contains("theme=dark"))
            XCTAssertTrue(darkSyncedURL.absoluteString.contains("fontScale=1.42"))
            XCTAssertTrue(darkSyncedURL.absoluteString.contains("voiceSync=1"))
        }
    }

    func testBundledPatternedWorldBookContainsClean155BoardRuntimeWithoutTestOrLegacyArtifacts() throws {
        let root = try XCTUnwrap(PatternedWorldWebStageBridge.resolveIndexURL()?.deletingLastPathComponent())
        var requiredFiles = [
            "atlas/engine/board.js",
            "atlas/engine/board.css",
            "atlas/engine/board_diagrams.js",
            "atlas/engine/motion.js",
            "atlas/examples/maths/boards/embed.html",
            "atlas/examples/maths/boards/manifest.json",
            "atlas/examples/maths/boards/model.js",
            "atlas/examples/maths/boards/chapters/factory.js",
            "atlas/examples/maths/boards/vol1.js",
            "atlas/examples/maths/boards/vol2.js",
            "atlas/examples/maths/boards/vol3.js",
            "atlas/examples/maths/boards/vol4.js",
            "atlas/examples/maths/boards/vol5.js",
            "atlas/examples/maths/boards/models/vol1.js",
            "atlas/examples/maths/boards/models/vol2.js",
            "atlas/examples/maths/boards/models/vol3.js",
            "atlas/examples/maths/boards/models/vol4.js",
            "atlas/examples/maths/boards/models/vol5.js",
        ]
        for ch in 0...20 {
            requiredFiles.append(String(format: "atlas/examples/maths/boards/chapters/ch%02d.js", ch))
        }
        for rel in requiredFiles {
            let path = root.appendingPathComponent(rel).path
            XCTAssertTrue(FileManager.default.fileExists(atPath: path), "Missing bundled board asset: \(rel)")
        }
        // App bundle must exclude Node test scripts and legacy prototype copies
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("atlas/examples/maths/boards/checks.mjs").path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("atlas/examples/maths/ch01-board").path))
        for board in WorkedExampleBoardCatalog.all {
            XCTAssertTrue(WorkedExampleBoardBridge.bundledResourceExists(for: board), "Missing board HTML for \(board.id)")
        }
    }

    func testSharedBookKitCatalogParityWithMathsWorkedExampleCatalog() {
        let shared = WorkedExampleBoardCatalog.sharedBookKitCatalog
        XCTAssertEqual(shared.all.count, WorkedExampleBoardCatalog.all.count)
        XCTAssertEqual(shared.all.count, 155)
        XCTAssertEqual(shared.subject, .maths)
        for ch in 0...20 {
            XCTAssertFalse(shared.boards(forChapter: ch).isEmpty, "Shared BookKit catalog missing Ch \(ch)")
        }
        XCTAssertEqual(
            shared.board(chapterNumber: 1, sectionHeading: "1.1 Minus times minus")?.id,
            "ch01-directed"
        )
    }
}
