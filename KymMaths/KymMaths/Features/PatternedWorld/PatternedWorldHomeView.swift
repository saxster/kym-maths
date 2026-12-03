import SwiftUI

// MARK: - Room 3: The Patterned World

enum PatternedWorldReadingMode: String, CaseIterable, Identifiable, Sendable {
    case interactiveBeats = "One step at a time"
    case fullChapterScroll = "The whole chapter"

    var id: String { rawValue }
    var title: String { rawValue }
}

/// What the reader has done in this visit: which step they are on, what they typed but have not
/// saved, which gates they skipped. It outlives a trip back to the library, so returning to a
/// chapter finds the page as it was left.
@MainActor
@Observable
final class ChapterReadingState {
    var readingMode: PatternedWorldReadingMode = .interactiveBeats
    var activeBeatIndex = 0
    var completedBeatIds: Set<String> = []
    var narrator = ChapterAudioNarrator()
    var selectedTermSymbol: String?
    var highlightedColorRole: String?
    var showEmbeddedWebStage = true
    var calloutDrafts: [String: String] = [:]
    var readingThoughtsByChapter: [Int: String] = [:]
    var bypassedPredictionChapters: Set<Int> = []
    var revealedCheckCalloutIds: Set<String> = []
    var calloutConfidenceById: [String: Int] = [:]
    var pendingScrollTarget: String?

    func open(chapter number: Int, store: AppStore, targetSectionId: String? = nil) {
        narrator.stop()
        store.selectedChapterNumber = number
        activeBeatIndex = 0
        selectedTermSymbol = nil
        highlightedColorRole = nil
        if let targetSectionId, !targetSectionId.isEmpty {
            readingMode = .fullChapterScroll
            pendingScrollTarget = targetSectionId
        } else {
            pendingScrollTarget = nil
        }
    }
}

/// The room: the library of volumes and chapters, and a chapter open for reading.
struct PatternedWorldHomeView: View {
    @Bindable var store: AppStore
    @State private var reading = ChapterReadingState()
    @State private var isReadingChapter = false

    var body: some View {
        Group {
            if isReadingChapter {
                PatternedChapterView(store: store, reading: reading) {
                    reading.narrator.stop()
                    isReadingChapter = false
                }
            } else {
                PatternedLibraryView(store: store) { number, sectionId in
                    reading.open(chapter: number, store: store, targetSectionId: sectionId)
                    isReadingChapter = true
                }
            }
        }
        .onAppear {
            syncChapterNavigation()
        }
        .onChange(of: store.pendingChapterSectionId) { _, _ in
            syncChapterNavigation()
        }
        .onChange(of: store.deepLinkTail) { _, _ in
            syncChapterNavigation()
        }
        .onDisappear {
            reading.narrator.stop()
        }
    }

    private func syncChapterNavigation() {
        if let sectionId = store.pendingChapterSectionId {
            store.pendingChapterSectionId = nil
            reading.open(chapter: store.selectedChapterNumber, store: store, targetSectionId: sectionId)
            isReadingChapter = true
            return
        }
        // Another room (or a `chapter/<n>` / `chapter/<n>/review` link) lands directly in the chapter.
        if store.selectedChapterNumber != 0
            || store.deepLinkTail.contains("read")
            || store.deepLinkTail.contains("review") {
            isReadingChapter = true
        }
    }
}

// MARK: - The library

enum LibraryScopeFilter: String, CaseIterable, Identifiable, Sendable {
    case all = "All chapters"
    case stage8 = "Stage 8 school spine"
    case beyond = "Beyond school"

    var id: String { rawValue }
}

struct PatternedLibraryView: View {
    @Bindable var store: AppStore
    let openChapter: (Int, String?) -> Void

    @Environment(\.standardTheme) private var theme
    @State private var chosenVolume: Int?
    @State private var scopeFilter: LibraryScopeFilter = .all
    @State private var reviewGuideChapter: PatternedWorldChapter?
    @State private var width: CGFloat = 700
    @State private var showBookPrologue = false

    private var visibleNumbers: Set<Int> { Set(store.visiblePatternedWorldChapters.map(\.number)) }

    private var volume: PatternedWorldVolume {
        let number = chosenVolume ?? store.selectedChapter.volumeNumber
        return store.seedPack.volumes.first { $0.number == number } ?? store.seedPack.volumes[0]
    }

    private var continueChapter: (chapter: PatternedWorldChapter, fraction: Double)? {
        store.visiblePatternedWorldChapters
            .compactMap { ch -> (PatternedWorldChapter, Double, Date)? in
                guard let prog = store.readingProgressByChapter[ch.number],
                      prog.readFraction > 0, prog.readFraction < 0.9 else { return nil }
                return (ch, prog.readFraction, prog.updatedAt)
            }
            .max { $0.2 < $1.2 }
            .map { ($0.0, $0.1) }
    }

    private var scopedChapters: [PatternedWorldChapter] {
        switch scopeFilter {
        case .all:
            return store.seedPack.chapters.filter { $0.volumeNumber == volume.number }
        case .stage8:
            return store.visiblePatternedWorldChapters.filter { !$0.goesBeyondSchoolBook }
        case .beyond:
            return store.visiblePatternedWorldChapters.filter { $0.goesBeyondSchoolBook }
        }
    }

    var body: some View {
        let manifest = PatternedBook.bookManifest(
            chaptersCount: max(1, store.seedPack.chapters.count),
            learnerName: store.learnerDisplayName
        )
        ScrollView {
            VStack(alignment: .leading, spacing: StandardSpacing.xl) {
                EditorialHeader(
                    eyebrow: "\(PatternedBook.spelled(store.seedPack.volumes.count)) volumes · \(store.seedPack.chapters.count) chapters",
                    title: "The Patterned World",
                    subtitle: "Every chapter opens with one idea worth wondering about. Read it first; the maths is how you find out why it is true."
                )

                VStack(alignment: .leading, spacing: StandardSpacing.sm) {
                    BookKitCoverBanner(
                        manifest: manifest,
                        chapterCount: max(1, store.seedPack.chapters.count),
                        activeOrdinal: max(1, store.selectedChapterNumber + 1),
                        compact: false
                    )
                    HStack(spacing: StandardSpacing.sm) {
                        Kicker("Book introduction · 4-panel field guide (Kym, Clara & Master Bento)", muted: true)
                        Spacer(minLength: 0)
                        Button(showBookPrologue ? "Fold intro" : "Read 4-panel intro") {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                showBookPrologue.toggle()
                            }
                        }
                        .buttonStyle(OutlineButtonStyle())
                    }
                    if showBookPrologue {
                        BookKitComicStripView(
                            strip: manifest.resolvedPrologueStrip,
                            emblem: manifest.resolvedAtelierIdentity.emblem,
                            availableWidth: width,
                            continuationTitle: "Open Chapter 0",
                            onContinue: {
                                showBookPrologue = false
                                openChapter(0, nil)
                            }
                        )
                    }
                }

                if let active = continueChapter {
                    continueCard(chapter: active.chapter, fraction: active.fraction)
                }

                WonderShowcaseStrip(
                    vignettes: WonderShowcaseCatalog.visible(for: visibleNumbers)
                ) { vignette in
                    if let widgetId = vignette.widgetId {
                        store.openAtlasWidget(id: widgetId, chapterNumber: vignette.chapterNumber)
                    } else {
                        let targetSection = store.seedPack.chapters
                            .first { $0.number == vignette.chapterNumber }?
                            .sections.first { $0.heading.hasPrefix(vignette.sectionCode) }?.id
                        openChapter(vignette.chapterNumber, targetSection)
                    }
                }

                scopeFilterBar

                if scopeFilter == .all {
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 124), spacing: StandardSpacing.sm, alignment: .top)],
                        alignment: .leading,
                        spacing: StandardSpacing.sm
                    ) {
                        ForEach(store.seedPack.volumes) { vol in
                            volumeCard(vol)
                        }
                    }
                }

                let parts = PatternedBook.volumeName(volume, chapters: store.seedPack.chapters)
                let shelfKicker: String = switch scopeFilter {
                case .all:
                    "Volume \(PatternedBook.roman(volume.number)) · \(parts.name), \(parts.topics)"
                case .stage8:
                    "Stage 8 school spine · \(scopedChapters.count) chapters"
                case .beyond:
                    "Beyond school · \(scopedChapters.count) chapters"
                }
                VStack(alignment: .leading, spacing: StandardSpacing.sm) {
                    Kicker(shelfKicker, muted: true)
                    BookSpread(width: width) {
                        chapterList
                    } margin: {
                        libraryMargin
                    }
                }
            }
            .padding(.horizontal, StandardSpacing.xl)
            .padding(.top, StandardSpacing.xl)
            .padding(.bottom, StandardSpacing.xl3)
            .frame(maxWidth: 1180, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .readWidth($width)
        }
        .background(theme.bg)
        .sheet(item: $reviewGuideChapter) { ch in
            ChapterReviewGuideSheet(chapter: ch, learnerName: store.learnerDisplayName) { sectionId in
                openChapter(ch.number, sectionId)
            }
        }
    }

    private func continueCard(chapter: PatternedWorldChapter, fraction: Double) -> some View {
        VStack(alignment: .leading, spacing: StandardSpacing.xs) {
            Kicker("Continue where you left off · Chapter \(chapter.number)", muted: true)
            HStack(alignment: .center, spacing: StandardSpacing.md) {
                VStack(alignment: .leading, spacing: StandardSpacing.xxs) {
                    ByrneText(chapter.hookSummary)
                        .patternedType(.mathInline)
                        .foregroundStyle(theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(chapter.title)
                        .standardType(.uiBody)
                        .foregroundStyle(theme.mute(theme.ink))
                }
                Spacer(minLength: StandardSpacing.sm)
                Button("Continue Ch \(chapter.number)") {
                    openChapter(chapter.number, nil)
                }
                .buttonStyle(TextLinkButtonStyle())
            }
            ProgressRule(fraction)
                .padding(.top, StandardSpacing.xxs)
        }
        .paperCard(padding: StandardSpacing.md)
    }

    private var scopeFilterBar: some View {
        let stage8Count = store.visiblePatternedWorldChapters.filter { !$0.goesBeyondSchoolBook }.count
        let beyondCount = store.visiblePatternedWorldChapters.filter { $0.goesBeyondSchoolBook }.count
        return FlowLayout(spacing: StandardSpacing.xs) {
            PatternedChip("All chapters (\(store.visiblePatternedWorldChapters.count))", isSelected: scopeFilter == .all) {
                scopeFilter = .all
            }
            PatternedChip("Stage 8 school spine (\(stage8Count))", isSelected: scopeFilter == .stage8) {
                scopeFilter = .stage8
            }
            if beyondCount > 0 {
                PatternedChip("Beyond school (\(beyondCount))", isSelected: scopeFilter == .beyond) {
                    scopeFilter = .beyond
                }
            }
        }
    }

    // MARK: Volume cards

    private func volumeSpineColor(_ number: Int) -> Color {
        switch number {
        case 1: theme.patterned.color(.moves)
        case 2: theme.patterned.color(.stays)
        case 3: theme.patterned.color(.given)
        case 4: theme.brass
        default: theme.ink
        }
    }

    private func volumeCard(_ vol: PatternedWorldVolume) -> some View {
        let parts = PatternedBook.volumeName(vol, chapters: store.seedPack.chapters)
        let isOpen = vol.chapters.contains { visibleNumbers.contains($0) }
        let isChosen = vol.number == volume.number
        let readCount = vol.chapters.filter { (store.readingProgressByChapter[$0]?.readFraction ?? 0) >= 0.9 }.count
        let started = vol.chapters.contains { (store.readingProgressByChapter[$0]?.readFraction ?? 0) > 0 }
        let status = started ? "\(readCount) of \(vol.chapters.count) read" : "Not started"
        let spineTint = volumeSpineColor(vol.number)

        return Button {
            chosenVolume = vol.number
        } label: {
            VStack(alignment: .leading, spacing: StandardSpacing.xs) {
                VolumeFigure(volume: vol.number)
                    .frame(height: 76)
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, StandardSpacing.xs)
                    .opacity(isOpen ? 1 : 0.45)
                Kicker("Volume \(PatternedBook.roman(vol.number))")
                Text(parts.name)
                    .standardType(.headlineSm)
                    .foregroundStyle(theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text(parts.topics)
                    .standardType(.uiCaption)
                    .foregroundStyle(theme.mute(theme.ink))
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: StandardSpacing.xxs)
                if isOpen {
                    ViewThatFits(in: .horizontal) {
                        Text("\(PatternedBook.chapterRange(vol)) · \(status)")
                        VStack(alignment: .leading, spacing: 0) {
                            Text(PatternedBook.chapterRange(vol))
                            Text(status)
                        }
                    }
                    .standardType(.uiCaption)
                    .foregroundStyle(started ? theme.ink : theme.mute(theme.ink))
                } else {
                    StatusTag(.locked, label: "Ask a grown-up")
                }
            }
            .frame(maxWidth: .infinity, minHeight: 236, alignment: .topLeading)
            .padding(.leading, StandardSpacing.sm + 6)
            .padding(.trailing, StandardSpacing.sm)
            .padding(.vertical, StandardSpacing.sm)
            .background(
                RoundedRectangle(cornerRadius: StandardRadius.xl, style: .continuous)
                    .fill(theme.surface)
            )
            .overlay(alignment: .leading) {
                UnevenRoundedRectangle(
                    topLeadingRadius: StandardRadius.xl,
                    bottomLeadingRadius: StandardRadius.xl,
                    bottomTrailingRadius: 0,
                    topTrailingRadius: 0,
                    style: .continuous
                )
                .fill(spineTint.opacity(isChosen ? 0.92 : 0.55))
                .frame(width: 7)
            }
            .overlay(alignment: .topTrailing) {
                if isChosen {
                    Path { p in
                        p.move(to: CGPoint(x: 0, y: 0))
                        p.addLine(to: CGPoint(x: 12, y: 0))
                        p.addLine(to: CGPoint(x: 12, y: 22))
                        p.addLine(to: CGPoint(x: 6, y: 17))
                        p.addLine(to: CGPoint(x: 0, y: 22))
                        p.closeSubpath()
                    }
                    .fill(theme.patterned.color(.moves))
                    .frame(width: 12, height: 22)
                    .padding(.trailing, 14)
                    .accessibilityHidden(true)
                }
            }
            .overlay(
                RoundedRectangle(cornerRadius: StandardRadius.xl, style: .continuous)
                    .strokeBorder(isChosen ? theme.ink : theme.hairline(), lineWidth: isChosen ? 1.5 : 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isOpen)
        .accessibilityLabel("Volume \(vol.number), \(parts.name). \(isOpen ? status : "Switched off in Settings")")
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    // MARK: Chapter list

    private var chapterList: some View {
        let chapters = scopedChapters
        let visible = store.visiblePatternedWorldChapters
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(chapters) { chapter in
                let standing = ChapterStanding.of(chapter, in: visible, progress: store.readingProgressByChapter)
                chapterRow(chapter, standing: standing)
                if chapter.id != chapters.last?.id {
                    Rectangle().fill(theme.hairline()).frame(height: 1)
                }
            }
            Rectangle().fill(theme.hairline()).frame(height: 1)
        }
    }

    private func chapterRow(_ chapter: PatternedWorldChapter, standing: ChapterStanding) -> some View {
        let isCurrent: Bool = if case .reading = standing { true } else { false }
        let hasStarted = (store.readingProgressByChapter[chapter.number]?.readFraction ?? 0) > 0
        return HStack(alignment: .center, spacing: StandardSpacing.xs) {
            Button {
                openChapter(chapter.number, nil)
            } label: {
                HStack(alignment: .top, spacing: StandardSpacing.md) {
                    Text("\(chapter.number)")
                        .standardType(.headlineLg)
                        .foregroundStyle(theme.brass)
                        .frame(minWidth: 30, alignment: .leading)
                    VStack(alignment: .leading, spacing: StandardSpacing.xxs) {
                        // The chapter's opening idea, in the wonder face at a row's size.
                        ByrneText(chapter.hookSummary)
                            .patternedType(.mathInline)
                            .foregroundStyle(theme.ink)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(chapter.title)
                            .standardType(.uiBody)
                            .foregroundStyle(theme.mute(theme.ink))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: StandardSpacing.sm)
                    HStack(spacing: StandardSpacing.sm) {
                        standing.tag(chapter: chapter.number)
                        Image(systemName: "chevron.right")
                            .imageScale(.small)
                            .foregroundStyle(theme.mute(theme.ink))
                    }
                    .padding(.top, 6)
                }
                .padding(.vertical, StandardSpacing.md)
                .padding(.horizontal, StandardSpacing.sm)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens chapter \(chapter.number)")

            if hasStarted {
                Button("Review") {
                    reviewGuideChapter = chapter
                }
                .buttonStyle(TextLinkButtonStyle(arrow: false))
                .padding(.trailing, StandardSpacing.xs)
                .accessibilityLabel("Open review guide for chapter \(chapter.number)")
            }
        }
        .background(
            RoundedRectangle(cornerRadius: StandardRadius.lg, style: .continuous)
                .fill(isCurrent ? theme.surface : Color.clear)
        )
    }

    // MARK: Margin

    @ViewBuilder private var libraryMargin: some View {
        let previous = store.seedPack.volumes.first { $0.number == volume.number - 1 }
        if let previous {
            let prevName = PatternedBook.volumeName(previous, chapters: store.seedPack.chapters).name
            MarginNote(.sidenote(1), "Each volume stands on the one before. This one leans on Volume \(PatternedBook.roman(previous.number)), \(prevName).")
        } else {
            MarginNote(.sidenote(1), "This is where the book begins. Each volume after it stands on the one before.")
        }
        if let explorer = store.seedPack.explorers.first(where: { !Set($0.linkedChapters).isDisjoint(with: volume.chapters) }) {
            MarginNote(.sidenote(2), explorer.summary)
        }
        if let own = PatternedBook.latestOwnWords(in: Set(volume.chapters), responses: store.calloutResponses) {
            MarginNote(.hand, own)
        }
    }
}
