import CoreGraphics
import Foundation
import PDFKit
import SwiftUI

// MARK: - Printable / GoodNotes A4 Vector PDF Exporter for Chapter Review Guides

/// Dedicated print-light (`StandardTheme.parchment`), eager-layout A4 vector PDF exporter.
/// Pins Dynamic Type to `.large` and `padScale` to `1.0`, translates CoreGraphics' bottom-left
/// PDF origin to anchor content flush at the top margin, and greedily paginates dense 8-section
/// chapters cleanly across pages with zero text clipping.
@MainActor
enum ChapterRevisionPDFExporter {
    static let a4Size = CGSize(width: 595, height: 842)
    static let pageMargin: CGFloat = 34
    static let printableWidth: CGFloat = a4Size.width - pageMargin * 2

    enum ExportError: LocalizedError {
        case contextCreationFailed
        case validationFailed

        var errorDescription: String? {
            switch self {
            case .contextCreationFailed: "Could not start the PDF document."
            case .validationFailed: "The exported PDF could not be verified."
            }
        }
    }

    static func suggestedFilename(for chapter: PatternedWorldChapter) -> String {
        let slug = chapter.title
            .lowercased()
            .replacingOccurrences(of: "[^a-z0-9]+", with: "-", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        let safeSlug = slug.isEmpty ? "review-guide" : slug
        return String(format: "Chapter-%02d-%@-Review-Guide.pdf", chapter.number, safeSlug)
    }

    @discardableResult
    static func exportPDF(
        chapter: PatternedWorldChapter,
        learnerName: String,
        library: ConceptLibrary,
        to destinationURL: URL? = nil
    ) throws -> URL {
        let url = destinationURL ?? FileManager.default.temporaryDirectory
            .appendingPathComponent(suggestedFilename(for: chapter))
        if FileManager.default.fileExists(atPath: url.path) {
            try? FileManager.default.removeItem(at: url)
        }

        let rows = Self.makeSectionRows(from: chapter.sections)
        let pageSpecs = Self.paginate(
            chapter: chapter,
            rows: rows,
            learnerName: learnerName,
            library: library
        )

        var mediaBox = CGRect(origin: .zero, size: a4Size)
        guard let consumer = CGDataConsumer(url: url as CFURL),
              let context = CGContext(consumer: consumer, mediaBox: &mediaBox, nil)
        else {
            throw ExportError.contextCreationFailed
        }

        for (pageIndex, spec) in pageSpecs.enumerated() {
            let pageView = ChapterRevisionSheetPageView(
                chapter: chapter,
                learnerName: learnerName,
                library: library,
                sectionRows: spec.rows,
                pageNumber: pageIndex + 1,
                totalPages: pageSpecs.count,
                showMasthead: pageIndex == 0,
                showFooterBox: pageIndex == pageSpecs.count - 1
            )
            .frame(width: a4Size.width, alignment: .topLeading)
            .environment(\.standardTheme, .parchment)
            .environment(\.dynamicTypeSize, .large)
            .environment(\.padScale, 1.0)

            let renderer = ImageRenderer(content: pageView)
            renderer.proposedSize = ProposedViewSize(width: a4Size.width, height: nil)
            renderer.scale = 2.0

            context.beginPDFPage(nil)
            // Paint crisp light parchment paper derived directly from StandardTheme.parchment.bg
            context.setFillColor(resolvedParchmentBackgroundCGColor())
            context.fill(mediaBox)

            renderer.render { renderedSize, render in
                context.saveGState()
                let yOffset = max(0, a4Size.height - renderedSize.height)
                context.translateBy(x: 0, y: yOffset)
                render(context)
                context.restoreGState()
            }
            context.endPDFPage()
        }
        context.closePDF()

        guard let doc = PDFDocument(url: url), doc.pageCount >= 1 else {
            throw ExportError.validationFailed
        }
        return url
    }

    // MARK: - Greedy non-clipping pagination

    struct IndexedSection: Identifiable {
        let index: Int
        let section: PatternedWorldSection
        var id: String { section.id }
    }

    struct SectionRowPair: Identifiable {
        let left: IndexedSection
        let right: IndexedSection?
        var id: String { "\(left.id)-\(right?.id ?? "end")" }
    }

    private struct PageChunk {
        var rows: [SectionRowPair]
    }

    private static func makeSectionRows(from sections: [PatternedWorldSection]) -> [SectionRowPair] {
        var pairs: [SectionRowPair] = []
        var idx = 0
        while idx < sections.count {
            let left = IndexedSection(index: idx, section: sections[idx])
            let right = (idx + 1 < sections.count)
                ? IndexedSection(index: idx + 1, section: sections[idx + 1])
                : nil
            pairs.append(SectionRowPair(left: left, right: right))
            idx += 2
        }
        return pairs
    }

    private static func measureHeight(
        chapter: PatternedWorldChapter,
        learnerName: String,
        library: ConceptLibrary,
        rows: [SectionRowPair],
        showMasthead: Bool,
        showFooterBox: Bool
    ) -> CGFloat {
        let view = ChapterRevisionSheetPageView(
            chapter: chapter,
            learnerName: learnerName,
            library: library,
            sectionRows: rows,
            pageNumber: 1,
            totalPages: 1,
            showMasthead: showMasthead,
            showFooterBox: showFooterBox
        )
        .frame(width: a4Size.width, alignment: .topLeading)
        .environment(\.standardTheme, .parchment)
        .environment(\.dynamicTypeSize, .large)
        .environment(\.padScale, 1.0)

        let renderer = ImageRenderer(content: view)
        renderer.proposedSize = ProposedViewSize(width: a4Size.width, height: nil)
        var measured: CGFloat = 0
        renderer.render { size, _ in
            measured = size.height
        }
        return measured
    }

    private static func paginate(
        chapter: PatternedWorldChapter,
        rows: [SectionRowPair],
        learnerName: String,
        library: ConceptLibrary
    ) -> [PageChunk] {
        guard !rows.isEmpty else { return [PageChunk(rows: [])] }

        // Fast path: check if the entire chapter fits comfortably on a single A4 page.
        let singleHeight = measureHeight(
            chapter: chapter,
            learnerName: learnerName,
            library: library,
            rows: rows,
            showMasthead: true,
            showFooterBox: true
        )
        if singleHeight <= a4Size.height {
            return [PageChunk(rows: rows)]
        }

        // Greedy multi-page pack so zero cards or footers ever clip.
        var pages: [PageChunk] = []
        var remaining = rows
        while !remaining.isEmpty {
            let isFirst = pages.isEmpty
            var chosen: [SectionRowPair] = []
            while !remaining.isEmpty {
                let candidate = chosen + [remaining[0]]
                let isLastCandidate = remaining.count == 1
                let h = measureHeight(
                    chapter: chapter,
                    learnerName: learnerName,
                    library: library,
                    rows: candidate,
                    showMasthead: isFirst,
                    showFooterBox: isLastCandidate
                )
                if h <= a4Size.height || chosen.isEmpty {
                    chosen = candidate
                    remaining.removeFirst()
                } else {
                    break
                }
            }
            pages.append(PageChunk(rows: chosen))
        }

        // Verify the final page's footer still fits with its chosen rows; if not, spill gracefully
        // (even when the final page has only a single tall row) so top content never clips.
        if let last = pages.last {
            let finalH = measureHeight(
                chapter: chapter,
                learnerName: learnerName,
                library: library,
                rows: last.rows,
                showMasthead: pages.count == 1,
                showFooterBox: true
            )
            if finalH > a4Size.height {
                if last.rows.count > 1 {
                    var trimmed = last.rows
                    let spilled = trimmed.removeLast()
                    pages[pages.count - 1] = PageChunk(rows: trimmed)
                    pages.append(PageChunk(rows: [spilled]))
                } else {
                    pages.append(PageChunk(rows: []))
                }
            }
        }

        return pages
    }

    private static func resolvedParchmentBackgroundCGColor() -> CGColor {
        #if canImport(UIKit)
        return UIColor(StandardTheme.parchment.bg).cgColor
        #elseif canImport(AppKit)
        return NSColor(StandardTheme.parchment.bg).cgColor
        #else
        return CGColor(gray: 0.97, alpha: 1.0)
        #endif
    }
}

// MARK: - Eager Print-Light A4 Page View

private struct ChapterRevisionSheetPageView: View {
    let chapter: PatternedWorldChapter
    let learnerName: String
    let library: ConceptLibrary
    let sectionRows: [ChapterRevisionPDFExporter.SectionRowPair]
    let pageNumber: Int
    let totalPages: Int
    let showMasthead: Bool
    let showFooterBox: Bool

    @Environment(\.standardTheme) private var theme

    private var terms: [FormulaTermMapping] { chapter.intuitionToFormula.termMappings }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if showMasthead {
                masthead
                formulaBox
            } else {
                continuationHeader
            }

            VStack(alignment: .leading, spacing: 10) {
                ForEach(sectionRows) { pair in
                    HStack(alignment: .top, spacing: 10) {
                        sectionCard(pair.left)
                            .frame(maxWidth: .infinity, alignment: .topLeading)
                        if let right = pair.right {
                            sectionCard(right)
                                .frame(maxWidth: .infinity, alignment: .topLeading)
                        } else {
                            Color.clear
                                .frame(maxWidth: .infinity)
                        }
                    }
                }
            }

            if showFooterBox {
                if let sheCan = chapter.skillCard?.sheCan {
                    deviceOffCheckBox(sheCan)
                }
                notesStrip
            }

            pageFooter
        }
        .padding(.horizontal, ChapterRevisionPDFExporter.pageMargin)
        .padding(.vertical, 26)
        .background(theme.bg)
    }

    private var masthead: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text("THE PATTERNED WORLD · VOLUME \(PatternedBook.roman(chapter.volumeNumber)) · CHAPTER \(chapter.number)")
                    .font(PatternedType.kicker.font(size: 8.5))
                    .tracking(1.1)
                    .foregroundStyle(theme.brass)
                Spacer()
                Text("Revision sheet for \(learnerName)")
                    .font(PatternedType.sidenote.font(size: 9))
                    .foregroundStyle(theme.mute(theme.ink))
            }
            Text(chapter.title)
                .font(PatternedType.chapterDisplay.font(size: 22))
                .foregroundStyle(theme.ink)
            if !chapter.hookSummary.isEmpty {
                ByrneText(PatternedBook.byrneMarked(chapter.hookSummary, terms: terms))
                    .font(PatternedType.question.font(size: 11))
                    .foregroundStyle(theme.mute(theme.ink))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Rectangle()
                .fill(theme.hairline())
                .frame(height: 1)
                .padding(.top, 4)
        }
    }

    private var continuationHeader: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("CHAPTER \(chapter.number) · \(chapter.title.uppercased()) (CONTINUED)")
                .font(PatternedType.kicker.font(size: 8.5))
                .tracking(1.0)
                .foregroundStyle(theme.brass)
            Spacer()
            Text("Page \(pageNumber) of \(totalPages)")
                .font(PatternedType.sidenote.font(size: 8.5))
                .foregroundStyle(theme.mute(theme.ink))
        }
        .padding(.bottom, 2)
    }

    private var formulaBox: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("WHAT STAYS THE SAME")
                .font(PatternedType.kicker.font(size: 8))
                .tracking(1.0)
                .foregroundStyle(theme.mute(theme.ink))
            ByrneText(PatternedBook.byrneMarked(chapter.intuitionToFormula.ahaInvariant, terms: terms))
                .font(PatternedType.readingDefault.font(size: 10.5))
                .foregroundStyle(theme.ink)
                .fixedSize(horizontal: false, vertical: true)
            if !chapter.intuitionToFormula.formulaDisplay.isEmpty {
                ByrneText(PatternedBook.byrneMarked(chapter.intuitionToFormula.formulaDisplay, terms: terms))
                    .font(PatternedType.mathInline.font(size: 12.5))
                    .foregroundStyle(theme.ink)
                    .padding(.top, 1)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: StandardRadius.md, style: .continuous)
                .fill(theme.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: StandardRadius.md, style: .continuous)
                .strokeBorder(theme.hairline(), lineWidth: 1)
        )
    }

    private func sectionCard(_ item: ChapterRevisionPDFExporter.IndexedSection) -> some View {
        let section = item.section
        let sayBack = section.teachingSteps.first(where: { $0.kind == .sayBack })?.text
            ?? section.teachingSteps.first(where: { $0.kind == .idea })?.text
            ?? section.excerpt
        let mistake = section.teachingSteps.first(where: { $0.kind == .mistake })?.text
        let taughtNames = (section.teaches ?? []).compactMap { library.cards[$0]?.name }

        return VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text("\(chapter.number).\(item.index + 1)")
                    .font(PatternedType.kicker.font(size: 9.5))
                    .foregroundStyle(theme.brass)
                Text(PatternedBook.stripCode(section.heading))
                    .font(PatternedType.reading.font(size: 11))
                    .fontWeight(.semibold)
                    .foregroundStyle(theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }

            ByrneText(PatternedBook.byrneMarked(sayBack, terms: terms))
                .font(PatternedType.readingDefault.font(size: 9.8))
                .foregroundStyle(theme.ink)
                .fixedSize(horizontal: false, vertical: true)

            if let mistake, !mistake.isEmpty {
                HStack(alignment: .top, spacing: 5) {
                    Circle()
                        .fill(theme.patterned.color(.moves))
                        .frame(width: 5, height: 5)
                        .padding(.top, 4)
                    Text("Watch out: \(mistake)")
                        .font(PatternedType.sidenote.font(size: 8.8))
                        .foregroundStyle(theme.mute(theme.ink))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if !taughtNames.isEmpty {
                Text(taughtNames.joined(separator: " · "))
                    .font(PatternedType.kicker.font(size: 8))
                    .foregroundStyle(theme.mute(theme.ink))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(9)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: StandardRadius.md, style: .continuous)
                .fill(theme.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: StandardRadius.md, style: .continuous)
                .strokeBorder(theme.hairline(), lineWidth: 0.9)
        )
    }

    private func deviceOffCheckBox(_ check: ChapterSkillCard.DeviceOffCheck) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("TEST YOURSELF WITH THE IPAD OFF")
                    .font(PatternedType.kicker.font(size: 8))
                    .tracking(1.0)
                    .foregroundStyle(theme.patterned.provenColor)
                Spacer()
                Text("Check: \(check.answer)")
                    .font(PatternedType.sidenote.font(size: 8))
                    .foregroundStyle(theme.mute(theme.ink))
            }
            Text(check.prompt)
                .font(PatternedType.readingSmall.font(size: 10))
                .foregroundStyle(theme.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: StandardRadius.md, style: .continuous)
                .fill(theme.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: StandardRadius.md, style: .continuous)
                .strokeBorder(theme.patterned.provenColor.opacity(0.45), lineWidth: 1)
        )
    }

    private var notesStrip: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("MY NOTES & WORKINGS")
                .font(PatternedType.kicker.font(size: 7.5))
                .tracking(1.0)
                .foregroundStyle(theme.mute(theme.ink))
            ForEach(0..<3, id: \.self) { _ in
                Rectangle()
                    .fill(theme.hairline())
                    .frame(height: 0.75)
                    .padding(.top, 10)
            }
        }
        .padding(.top, 2)
    }

    private var pageFooter: some View {
        HStack {
            Text("The Patterned World · Offline Chapter \(chapter.number) Revision Sheet")
                .font(PatternedType.sidenote.font(size: 8))
                .foregroundStyle(theme.mute(theme.ink))
            Spacer()
            Text("Page \(pageNumber) of \(totalPages)")
                .font(PatternedType.sidenote.font(size: 8))
                .foregroundStyle(theme.mute(theme.ink))
        }
        .padding(.top, 4)
    }
}
