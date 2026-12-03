import XCTest
@testable import KymMaths

final class ChapterReviewGuideTests: XCTestCase {
    func testEveryChapterHasUniqueSectionDeepLinkIDsAndResolvableTeachesCards() {
        let pack = SeedPackLoader.load()
        let library = ConceptLibrary(pack: pack)

        XCTAssertEqual(pack.chapters.count, 21)
        for chapter in pack.chapters {
            XCTAssertFalse(chapter.sections.isEmpty, "Chapter \(chapter.number) has no sections for review guide")
            let ids = chapter.sections.map(\.id)
            XCTAssertEqual(Set(ids).count, ids.count, "Chapter \(chapter.number) has duplicate section deep-link IDs")
            XCTAssertTrue(ids.allSatisfy { !$0.isEmpty })

            for section in chapter.sections {
                for cid in section.teaches ?? [] {
                    XCTAssertNotNil(library.cards[cid], "Ch \(chapter.number) section \(section.heading) references unknown concept card '\(cid)'")
                }
            }
        }
    }

    func testWonderShowcaseVignettesResolveRealChaptersAndWidgets() {
        let pack = SeedPackLoader.load()
        let chapterNumbers = Set(pack.chapters.map(\.number))
        let widgetIds = Set(pack.widgets.map(\.id))

        XCTAssertEqual(WonderShowcaseCatalog.all.count, 12)
        for item in WonderShowcaseCatalog.all {
            XCTAssertTrue(chapterNumbers.contains(item.chapterNumber), "Vignette \(item.id) targets missing chapter \(item.chapterNumber)")
            let hasDirectWidget = item.widgetId.map { widgetIds.contains($0) } ?? false
            XCTAssertTrue(hasDirectWidget || pack.widgets.contains(where: { $0.chapter == item.chapterNumber }),
                          "Vignette \(item.id) cannot resolve a widget for chapter \(item.chapterNumber)")
            XCTAssertLessThanOrEqual(item.caption.split(separator: " ").count, 20)
        }

        let vol1Only = WonderShowcaseCatalog.visible(for: [0, 1, 2, 3])
        XCTAssertFalse(vol1Only.isEmpty)
        XCTAssertTrue(vol1Only.allSatisfy { [0, 1, 2, 3].contains($0.chapterNumber) })
    }
}
