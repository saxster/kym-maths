import PDFKit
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

    @MainActor
    func testChapterRevisionPDFExporterProducesValidVectorA4PDFsAcrossShortAndDenseChapters() throws {
        let pack = SeedPackLoader.load()
        let library = ConceptLibrary(pack: pack)
        let targetChapters = [0, 1, 9, 16]

        for chNum in targetChapters {
            let chapter = try XCTUnwrap(pack.chapters.first(where: { $0.number == chNum }))
            let outURL = FileManager.default.temporaryDirectory
                .appendingPathComponent("test-\(UUID().uuidString)-\(ChapterRevisionPDFExporter.suggestedFilename(for: chapter))")
            defer { try? FileManager.default.removeItem(at: outURL) }

            let exportedURL = try ChapterRevisionPDFExporter.exportPDF(
                chapter: chapter,
                learnerName: "Kym",
                library: library,
                to: outURL
            )
            let data = try Data(contentsOf: exportedURL)
            XCTAssertTrue(data.starts(with: Data("%PDF-".utf8)), "Ch \(chNum) export must begin with %PDF- magic header")

            let doc = try XCTUnwrap(PDFDocument(url: exportedURL))
            XCTAssertGreaterThanOrEqual(doc.pageCount, 1, "Ch \(chNum) PDF must have at least one page")
            let firstPage = try XCTUnwrap(doc.page(at: 0))
            let bounds = firstPage.bounds(for: .mediaBox)
            XCTAssertEqual(bounds.width, ChapterRevisionPDFExporter.a4Size.width, accuracy: 1.0)
            XCTAssertEqual(bounds.height, ChapterRevisionPDFExporter.a4Size.height, accuracy: 1.0)

            let rawFullText = (0..<doc.pageCount).compactMap { doc.page(at: $0)?.string }.joined(separator: " ")
            let normalizedText = rawFullText
                .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            XCTAssertTrue(normalizedText.contains(chapter.title), "Ch \(chNum) PDF must contain selectable chapter title")
            if let firstSection = chapter.sections.first {
                let heading = PatternedBook.stripCode(firstSection.heading)
                XCTAssertTrue(
                    normalizedText.contains(heading),
                    "Ch \(chNum) PDF must contain first section heading '\(heading)'"
                )
            }
            if let check = chapter.skillCard?.sheCan {
                let normalizedPrompt = check.prompt.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
                XCTAssertTrue(normalizedText.contains(normalizedPrompt), "Ch \(chNum) PDF should include device-off check prompt")
            }
        }
    }
}
