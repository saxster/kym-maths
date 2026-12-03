import XCTest
@testable import KymMaths

final class WorkedExampleBoardTests: XCTestCase {
    func testCatalogLoadsAll57BoardsAcrossAll21Chapters() {
        XCTAssertEqual(WorkedExampleBoardCatalog.all.count, 57)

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

        let b1Mistake = WorkedExampleBoardCatalog.board(chapterNumber: 1, sectionHeading: "1.1 Minus times minus", kind: .mistake)
        XCTAssertEqual(b1Mistake?.id, "ch01-directed-trap")

        let b14Mistake = WorkedExampleBoardCatalog.board(chapterNumber: 1, sectionHeading: "1.4 A shorthand for repeated multiplying", kind: .mistake)
        XCTAssertEqual(b14Mistake?.id, "ch01-powers-trap")

        // Prefix-stripped title fallback works generally across chapters
        let ch9Bearing = WorkedExampleBoardCatalog.board(chapterNumber: 9, sectionHeading: "Back-bearing from B to A", kind: .example)
        XCTAssertEqual(ch9Bearing?.id, "ch09-bearings")

        // Numbered section codes without a board stay nil (no false fallback)
        XCTAssertNil(WorkedExampleBoardCatalog.board(chapterNumber: 1, sectionHeading: "1.5 The number no fraction can reach"))
        XCTAssertNil(WorkedExampleBoardCatalog.board(chapterNumber: 4, sectionHeading: "1.1 Minus times minus"))
    }

    func testEverySeedPackChapterMatchesBothExampleAndMistakeBoardsOnRealSectionHeadings() {
        let pack = SeedPackLoader.load()
        XCTAssertEqual(pack.chapters.count, 21)

        for chapter in pack.chapters {
            let matchedExamples = chapter.sections.compactMap {
                WorkedExampleBoardCatalog.board(chapterNumber: chapter.number, sectionHeading: $0.heading, kind: .example)
            }
            let matchedMistakes = chapter.sections.compactMap {
                WorkedExampleBoardCatalog.board(chapterNumber: chapter.number, sectionHeading: $0.heading, kind: .mistake)
            }
            XCTAssertFalse(matchedExamples.isEmpty, "Ch \(chapter.number) (\(chapter.title)) has no section matching an example board")
            XCTAssertFalse(matchedMistakes.isEmpty, "Ch \(chapter.number) (\(chapter.title)) has no section matching a misconception board")
        }
    }

    func testAll64SchoolQuestionsResolveAnInteractiveExampleBoard() {
        let pack = SeedPackLoader.load()
        XCTAssertEqual(pack.schoolQuestions.count, 64)

        for question in pack.schoolQuestions {
            let board = WorkedExampleBoardCatalog.board(for: question)
            XCTAssertNotNil(board, "Question \(question.id) (topic \(question.topicCode), ch \(question.linkedChapter)) resolved no board")
            XCTAssertEqual(board?.kind, .example, "Question \(question.id) should resolve an example board")
        }
    }

    func testSchemeURLUsesOfflineKymbookSchemeAndVariantWithoutTraversal() throws {
        for board in WorkedExampleBoardCatalog.all {
            let lightURL = try XCTUnwrap(WorkedExampleBoardBridge.schemeURL(for: board, isDark: false))
            XCTAssertEqual(lightURL.scheme, PatternedWorldBookSchemeHandler.scheme)
            XCTAssertEqual(lightURL.host, "book")
            XCTAssertFalse(lightURL.path.contains(".."))
            XCTAssertTrue(lightURL.absoluteString.contains("board=\(board.id)"))
            XCTAssertTrue(lightURL.absoluteString.contains("theme=light"))
            let expectedVariant = board.kind == .mistake ? "variant=micro" : "variant=full"
            XCTAssertTrue(lightURL.absoluteString.contains(expectedVariant))

            let darkURL = try XCTUnwrap(WorkedExampleBoardBridge.schemeURL(for: board, isDark: true))
            XCTAssertTrue(darkURL.absoluteString.contains("theme=dark"))
        }
    }

    func testBundledPatternedWorldBookContainsClean57BoardRuntimeWithoutTestOrLegacyArtifacts() throws {
        let root = try XCTUnwrap(PatternedWorldWebStageBridge.resolveIndexURL()?.deletingLastPathComponent())
        let requiredFiles = [
            "atlas/engine/board.js",
            "atlas/engine/board.css",
            "atlas/engine/board_diagrams.js",
            "atlas/engine/motion.js",
            "atlas/examples/maths/boards/embed.html",
            "atlas/examples/maths/boards/manifest.json",
            "atlas/examples/maths/boards/model.js",
            "atlas/examples/maths/boards/vol1.js",
            "atlas/examples/maths/boards/vol2.js",
            "atlas/examples/maths/boards/vol3.js",
            "atlas/examples/maths/boards/vol4.js",
            "atlas/examples/maths/boards/vol5.js",
        ]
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
}
