import SwiftUI

// MARK: - Interactive Visual Chapter Review Guide (one-page navigable map of a chapter's ideas)

/// One-page visual map of a chapter's sections: each tile shows the section's plain-English
/// "say it back" rule, its linked concept cards (`section.teaches`), its tempting mistake,
/// and a direct jump straight to that exact section in the chapter.
struct ChapterReviewGuideSheet: View {
    let chapter: PatternedWorldChapter
    let onJumpToSection: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.standardTheme) private var theme
    @Environment(\.conceptLibrary) private var library
    @State private var openConcept: ConceptRequest?

    private var terms: [FormulaTermMapping] { chapter.intuitionToFormula.termMappings }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: StandardSpacing.lg) {
                header
                formulaStrip
                sectionGrid
            }
            .padding(StandardSpacing.xl)
        }
        .background(theme.bg)
        .pageSizedSheet()
        .sheet(item: $openConcept) { request in
            ConceptCardSheet(start: request.id)
                .fittedFormSheet()
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: StandardSpacing.md) {
            VStack(alignment: .leading, spacing: StandardSpacing.xxs) {
                Kicker("Chapter \(chapter.number) · Review guide")
                Text(chapter.title)
                    .standardType(.display)
                    .foregroundStyle(theme.ink)
                Text("Every big idea from this chapter on one page. Tap any card to jump back to where it is taught.")
                    .patternedType(.readingSmall)
                    .foregroundStyle(theme.mute(theme.ink))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: StandardSpacing.sm)
            SheetCloseButton { dismiss() }
        }
    }

    private var formulaStrip: some View {
        VStack(alignment: .leading, spacing: StandardSpacing.xs) {
            Kicker("What stays the same", muted: true)
            ByrneText(PatternedBook.byrneMarked(chapter.intuitionToFormula.ahaInvariant, terms: terms))
                .patternedType(.readingDefault)
                .foregroundStyle(theme.ink)
                .fixedSize(horizontal: false, vertical: true)
            if !chapter.intuitionToFormula.formulaDisplay.isEmpty {
                ByrneText(PatternedBook.byrneMarked(chapter.intuitionToFormula.formulaDisplay, terms: terms))
                    .patternedType(.mathInline)
                    .foregroundStyle(theme.ink)
                    .padding(.top, StandardSpacing.xxs)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .paperCard(padding: StandardSpacing.md)
    }

    private var sectionGrid: some View {
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: 280), spacing: StandardSpacing.md, alignment: .top)],
            alignment: .leading,
            spacing: StandardSpacing.md
        ) {
            ForEach(Array(chapter.sections.enumerated()), id: \.element.id) { idx, section in
                sectionTile(section, index: idx)
            }
        }
    }

    private func sectionTile(_ section: PatternedWorldSection, index: Int) -> some View {
        let sayBack = section.teachingSteps.first(where: { $0.kind == .sayBack })?.text
            ?? section.teachingSteps.first(where: { $0.kind == .idea })?.text
            ?? section.excerpt
        let mistake = section.teachingSteps.first(where: { $0.kind == .mistake })?.text
        let taughtIds = (section.teaches ?? []).filter { library.cards[$0] != nil }

        return VStack(alignment: .leading, spacing: StandardSpacing.sm) {
            HStack(alignment: .firstTextBaseline, spacing: StandardSpacing.xs) {
                Text("\(chapter.number).\(index + 1)")
                    .standardType(.uiHeadline)
                    .foregroundStyle(theme.brass)
                Text(PatternedBook.stripCode(section.heading))
                    .standardType(.headlineSm)
                    .foregroundStyle(theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }

            ByrneText(PatternedBook.byrneMarked(sayBack, terms: terms))
                .patternedType(.readingDefault)
                .foregroundStyle(theme.ink)
                .fixedSize(horizontal: false, vertical: true)

            if let mistake, !mistake.isEmpty {
                HStack(alignment: .top, spacing: StandardSpacing.xs) {
                    Circle()
                        .fill(theme.patterned.color(.moves))
                        .frame(width: 6, height: 6)
                        .padding(.top, 7)
                    Text("Watch out: \(mistake)")
                        .patternedType(.readingSmall)
                        .foregroundStyle(theme.mute(theme.ink))
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if !taughtIds.isEmpty {
                FlowLayout(spacing: StandardSpacing.xs) {
                    ForEach(taughtIds, id: \.self) { cid in
                        if let card = library.cards[cid] {
                            PatternedChip(card.name, isSelected: false) {
                                openConcept = ConceptRequest(id: cid)
                            }
                        }
                    }
                }
            }

            Spacer(minLength: StandardSpacing.xxs)

            Button("Go to section") {
                dismiss()
                onJumpToSection(section.id)
            }
            .buttonStyle(TextLinkButtonStyle())
            .accessibilityHint("Jumps straight to \(PatternedBook.stripCode(section.heading))")
        }
        .frame(maxWidth: .infinity, minHeight: 190, alignment: .topLeading)
        .paperCard(padding: StandardSpacing.md)
    }
}
