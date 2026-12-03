import SwiftUI
import WebKit

// MARK: - Interactive Byrne worked-example & misconception micro-board catalog + offline WKWebView host

enum WorkedExampleBoardKind: String, Codable, Equatable, Sendable {
    case example
    case mistake
}

struct WorkedExampleBoardDescriptor: Codable, Equatable, Identifiable, Sendable {
    let id: String
    let chapter: Int
    let sectionCode: String
    let kind: WorkedExampleBoardKind
    let title: String
    let volumeModule: String
    let schoolTopicCodes: [String]?
    let misconceptionIds: [String]?
    let ctaLabel: String?
    let variantCount: Int?
    let hasPredictGate: Bool?

    init(
        id: String,
        chapter: Int,
        sectionCode: String,
        kind: WorkedExampleBoardKind,
        title: String,
        volumeModule: String,
        schoolTopicCodes: [String]? = nil,
        misconceptionIds: [String]? = nil,
        ctaLabel: String? = nil,
        variantCount: Int? = nil,
        hasPredictGate: Bool? = nil
    ) {
        self.id = id
        self.chapter = chapter
        self.sectionCode = sectionCode
        self.kind = kind
        self.title = title
        self.volumeModule = volumeModule
        self.schoolTopicCodes = schoolTopicCodes
        self.misconceptionIds = misconceptionIds
        self.ctaLabel = ctaLabel
        self.variantCount = variantCount
        self.hasPredictGate = hasPredictGate
    }

    var relativePath: String {
        "atlas/examples/maths/boards/embed.html"
    }
}

private struct WorkedExampleBoardManifest: Codable {
    let version: Int
    let boards: [WorkedExampleBoardDescriptor]
}

enum WorkedExampleBoardCatalog {
    static let all: [WorkedExampleBoardDescriptor] = loadManifest()

    /// Shared `KymBookKit` catalog projection uniting Maths with Physics, Chemistry, and Biology.
    static var sharedBookKitCatalog: BookKitBoardCatalog {
        let root = PatternedWorldWebStageBridge.resolveIndexURL()?
            .deletingLastPathComponent()
            .appendingPathComponent("atlas/examples/maths/boards", isDirectory: true)
        let mapped: [BookKitBoardDescriptor] = all.map { item in
            BookKitBoardDescriptor(
                id: item.id,
                subject: .maths,
                chapter: item.chapter,
                sectionCode: item.sectionCode,
                kind: item.kind == .mistake ? .mistake : .example,
                title: item.title,
                volumeModule: item.volumeModule,
                topicCodes: item.schoolTopicCodes ?? [],
                misconceptionIds: item.misconceptionIds ?? [],
                buggyRuleTrapIds: [],
                ctaLabel: item.ctaLabel,
                variantCount: item.variantCount ?? 0,
                hasPredictGate: item.hasPredictGate ?? false
            )
        }
        return BookKitBoardCatalog(subject: .maths, boardsRootURL: root, boards: mapped)
    }

    private static let fallback: [WorkedExampleBoardDescriptor] = [
        WorkedExampleBoardDescriptor(
            id: "ch01-directed",
            chapter: 1,
            sectionCode: "1.1",
            kind: .example,
            title: "Work out (−4) × 6 ÷ (−3)",
            volumeModule: "./chapters/ch01.js",
            schoolTopicCodes: ["1.1", "1.2"]
        ),
        WorkedExampleBoardDescriptor(
            id: "ch01-primes",
            chapter: 1,
            sectionCode: "1.2",
            kind: .example,
            title: "Write 84 as a product of prime factors",
            volumeModule: "./chapters/ch01.js",
            schoolTopicCodes: ["1.3", "1.4"]
        ),
    ]

    private static func loadManifest() -> [WorkedExampleBoardDescriptor] {
        guard let root = PatternedWorldWebStageBridge.resolveIndexURL()?.deletingLastPathComponent() else {
            return fallback
        }
        let url = root.appendingPathComponent("atlas/examples/maths/boards/manifest.json")
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(WorkedExampleBoardManifest.self, from: data),
              !decoded.boards.isEmpty
        else {
            return fallback
        }
        return decoded.boards
    }

    static func board(
        chapterNumber: Int,
        sectionHeading: String,
        kind: WorkedExampleBoardKind = .example
    ) -> WorkedExampleBoardDescriptor? {
        let lower = sectionHeading.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let candidates = all.filter { $0.chapter == chapterNumber && $0.kind == kind }
        if let byCode = candidates.first(where: { lower.hasPrefix($0.sectionCode) || lower.contains("\($0.sectionCode) ") }) {
            return byCode
        }
        // Only fall back by title keywords when a caller stripped the numeric prefix (e.g. "Minus times minus").
        let hasNumericCode = lower.split(separator: " ", maxSplits: 1).first.map { token in
            token.contains(".") && token.allSatisfy { $0.isNumber || $0 == "." }
        } ?? false
        guard !hasNumericCode, !candidates.isEmpty else { return nil }
        let headingTokens = Set(lower.split { !$0.isLetter && !$0.isNumber }.map(String.init).filter { $0.count >= 4 })
        if let byOverlap = candidates.max(by: { lhs, rhs in
            tokenOverlap(headingTokens, title: lhs.title) < tokenOverlap(headingTokens, title: rhs.title)
        }), tokenOverlap(headingTokens, title: byOverlap.title) > 0 {
            return byOverlap
        }
        return nil
    }

    private static func tokenOverlap(_ headingTokens: Set<String>, title: String) -> Int {
        let titleTokens = Set(title.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init).filter { $0.count >= 4 })
        return headingTokens.intersection(titleTokens).count
    }

    static func board(for question: SchoolMathsQuestion) -> WorkedExampleBoardDescriptor? {
        let topic = question.topicCode.trimmingCharacters(in: .whitespacesAndNewlines)
        let examples = all.filter { $0.kind == .example }
        if !topic.isEmpty,
           let byTopic = examples.first(where: { ($0.schoolTopicCodes ?? []).contains(topic) }) {
            return byTopic
        }
        if let byLinked = examples.first(where: { $0.chapter == question.linkedChapter }) {
            return byLinked
        }
        return examples.first { $0.chapter == question.unitNumber }
    }

    /// Resolves the matching `.mistake` micro-board for a diagnosed `AnswerKey.mistakes` misconception ID.
    static func mistakeBoard(
        for misconceptionId: String,
        question: SchoolMathsQuestion? = nil
    ) -> WorkedExampleBoardDescriptor? {
        let mistakes = all.filter { $0.kind == .mistake }
        if let exact = mistakes.first(where: { ($0.misconceptionIds ?? []).contains(misconceptionId) }) {
            return exact
        }
        if let question {
            if let byLinked = mistakes.first(where: { $0.chapter == question.linkedChapter }) {
                return byLinked
            }
            return mistakes.first { $0.chapter == question.unitNumber }
        }
        return nil
    }

    /// Flagship board for a chapter (preferring a `predict-gate` board when available).
    static func flagshipBoard(
        forChapter chapterNumber: Int,
        kind: WorkedExampleBoardKind = .example
    ) -> WorkedExampleBoardDescriptor? {
        let matches = all.filter { $0.chapter == chapterNumber && $0.kind == kind }
        return matches.first(where: { $0.hasPredictGate == true }) ?? matches.first
    }
}

enum WorkedExampleBoardBridge {
    static func schemeURL(
        for board: WorkedExampleBoardDescriptor,
        isDark: Bool,
        fontScale: Double = 1.0,
        voiceSync: Bool = false
    ) -> URL? {
        var components = URLComponents()
        components.scheme = PatternedWorldBookSchemeHandler.scheme
        components.host = "book"
        components.path = "/" + board.relativePath.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        var items = [
            URLQueryItem(name: "board", value: board.id),
            URLQueryItem(name: "theme", value: isDark ? "dark" : "light"),
            URLQueryItem(name: "variant", value: board.kind == .mistake ? "micro" : "full"),
        ]
        let clampedScale = min(1.6, max(0.85, fontScale))
        if abs(clampedScale - 1.0) > 0.01 {
            items.append(URLQueryItem(name: "fontScale", value: String(format: "%.2f", clampedScale)))
        }
        if voiceSync {
            items.append(URLQueryItem(name: "voiceSync", value: "1"))
        }
        components.queryItems = items
        return components.url
    }

    static func themeScript(isDark: Bool) -> String {
        let mode = isDark ? "dark" : "light"
        return """
        (function(){
          document.documentElement.setAttribute('data-theme', '\(mode)');
          if (window.setBoardTheme) { window.setBoardTheme(\(isDark ? "true" : "false")); }
        })();
        """
    }

    static func fontScaleScript(_ scale: Double) -> String {
        let clamped = min(1.6, max(0.85, scale))
        return "if (window.setBoardFontScale) { window.setBoardFontScale(\(String(format: "%.2f", clamped))); }"
    }

    static func dynamicTypeScale(for size: DynamicTypeSize) -> Double {
        switch size {
        case .xSmall: 0.88
        case .small: 0.94
        case .medium: 0.97
        case .large: 1.0
        case .xLarge: 1.08
        case .xxLarge: 1.16
        case .xxxLarge: 1.24
        case .accessibility1: 1.32
        case .accessibility2: 1.42
        case .accessibility3: 1.5
        case .accessibility4, .accessibility5: 1.58
        @unknown default: 1.0
        }
    }

    static func bundledResourceExists(for board: WorkedExampleBoardDescriptor) -> Bool {
        guard let root = PatternedWorldWebStageBridge.resolveIndexURL()?.deletingLastPathComponent() else {
            return false
        }
        let target = root.appendingPathComponent(board.relativePath)
        return FileManager.default.fileExists(atPath: target.path)
    }
}

// MARK: - Active Step Context & Offline-First Clara Interrogation

struct BoardStepContext: Equatable, Sendable {
    let boardId: String
    let boardTitle: String
    let stepIndex: Int
    let stepCount: Int
    let label: String
    let plainMath: String
    let plainReason: String
    let plainCaption: String
    let sayBack: String
    let kind: String
    let waitingForPredict: Bool
    let predictPrompt: String
    let variantIndex: Int
}

enum BoardStepInterrogationEngine {
    /// Deterministic British English (`en-GB`) explanation grounded in the active board beat,
    /// used instantly offline and as a clean fallback when no AI key is set.
    static func reply(
        question: String,
        step: BoardStepContext,
        chapterInvariant: String?
    ) -> String {
        let trimmed = question.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()
        let stepNum = step.stepIndex + 1

        if lower.contains("same") || lower.contains("stay") || lower.contains("rule") {
            if let inv = chapterInvariant?.trimmingCharacters(in: .whitespacesAndNewlines), !inv.isEmpty {
                return "In Step \(stepNum) (\(step.label)), what stays fixed is this: \(inv). \(step.sayBack.isEmpty ? step.plainReason : step.sayBack)"
            }
            return "In Step \(stepNum), keep hold of the big idea: \(step.sayBack.isEmpty ? step.plainReason : step.sayBack)"
        }

        if lower.contains("why") || lower.contains("how") {
            let reason = step.plainReason.isEmpty ? step.plainCaption : step.plainReason
            let mathBit = step.plainMath.isEmpty ? "" : " Look at \(step.plainMath)."
            return "For Step \(stepNum) (\(step.label)): \(reason)\(mathBit) Try checking that on the picture before we move on."
        }

        let core = step.plainReason.isEmpty ? step.plainCaption : step.plainReason
        let anchor = step.sayBack.isEmpty ? (chapterInvariant ?? "") : step.sayBack
        let anchorTail = anchor.isEmpty ? "" : " Keep in mind: \(anchor)"
        return "Good question about Step \(stepNum) (\(step.label)). \(core)\(anchorTail)"
    }
}

// MARK: - Bidirectional Clara Voice-Sync & Interrogation Controller

@MainActor
@Observable
final class WorkedExampleBoardVoiceController {
    let boardId: String
    let ownerID: String
    weak var webView: WKWebView?
    private weak var narrator: ChapterAudioNarrator?

    var isVoiceSyncEnabled = false
    var isBoardPlaying = false
    var isWaitingForPredict = false
    var activeStep: BoardStepContext?
    var isAskingClara = false
    var claraQuestionDraft = ""
    var claraReply: String?
    var isThinkingReply = false

    private var pendingAdvanceTask: Task<Void, Never>?
    private var advanceDelayNanoseconds: UInt64 = 350_000_000
    var onEvaluateJS: ((String) -> Void)?

    init(boardId: String, advanceDelayNanoseconds: UInt64 = 350_000_000) {
        self.boardId = boardId
        self.ownerID = "board-\(boardId)-\(UUID().uuidString)"
        self.advanceDelayNanoseconds = advanceDelayNanoseconds
    }

    func bind(narrator: ChapterAudioNarrator?) {
        self.narrator = narrator
    }

    private func evalJS(_ script: String) {
        if let onEvaluateJS {
            onEvaluateJS(script)
        } else {
            webView?.evaluateJavaScript(script, completionHandler: nil)
        }
    }

    func toggleVoiceSync(narrator: ChapterAudioNarrator?) {
        self.narrator = narrator
        if isVoiceSyncEnabled {
            disableVoiceSync(stopBoard: true)
        } else {
            enableVoiceSync()
        }
    }

    func enableVoiceSync() {
        guard let narrator else { return }
        pendingAdvanceTask?.cancel()
        isAskingClara = false
        narrator.claimOwner(id: ownerID) { [weak self] in
            self?.handlePreempted()
        }
        isVoiceSyncEnabled = true
        isBoardPlaying = true
        evalJS("if (window.setBoardVoiceSync) { window.setBoardVoiceSync(true); } if (window.boardSetPlaying) { window.boardSetPlaying(true); }")
        if let step = activeStep {
            speakActiveStep(step)
        }
    }

    func disableVoiceSync(stopBoard: Bool) {
        pendingAdvanceTask?.cancel()
        pendingAdvanceTask = nil
        isVoiceSyncEnabled = false
        if let narrator {
            if narrator.activeOwnerID == ownerID {
                narrator.stop()
                narrator.releaseOwner(id: ownerID)
            }
        }
        evalJS("if (window.setBoardVoiceSync) { window.setBoardVoiceSync(false); }\(stopBoard ? " if (window.boardSetPlaying) { window.boardSetPlaying(false); }" : "")")
        if stopBoard {
            isBoardPlaying = false
        }
    }

    func handlePreempted() {
        pendingAdvanceTask?.cancel()
        pendingAdvanceTask = nil
        isVoiceSyncEnabled = false
        isBoardPlaying = false
        evalJS("if (window.setBoardVoiceSync) { window.setBoardVoiceSync(false); } if (window.boardSetPlaying) { window.boardSetPlaying(false); }")
    }

    func handleStepChanged(_ step: BoardStepContext) {
        activeStep = step
        isWaitingForPredict = step.waitingForPredict
        if isVoiceSyncEnabled, !isAskingClara {
            speakActiveStep(step)
        }
    }

    func handlePlaybackStateChanged(playing: Bool, isComplete: Bool, waitingForPredict: Bool) {
        isBoardPlaying = playing
        isWaitingForPredict = waitingForPredict
        guard isVoiceSyncEnabled else { return }
        if !playing && !waitingForPredict {
            pendingAdvanceTask?.cancel()
            pendingAdvanceTask = nil
            if narrator?.activeOwnerID == ownerID {
                narrator?.stop()
            }
            if isComplete {
                isVoiceSyncEnabled = false
                narrator?.releaseOwner(id: ownerID)
                evalJS("if (window.setBoardVoiceSync) { window.setBoardVoiceSync(false); }")
            }
        } else if playing, let step = activeStep, !(narrator?.isSpeaking ?? false), !isAskingClara {
            speakActiveStep(step)
        }
    }

    func handleSpeedChanged(_ speed: Double) {
        guard let narrator else { return }
        narrator.playbackSpeedMultiplier = Float(min(1.5, max(0.75, speed)))
    }

    func handleVariantChanged() {
        pendingAdvanceTask?.cancel()
        pendingAdvanceTask = nil
        claraReply = nil
        isWaitingForPredict = false
        if narrator?.activeOwnerID == ownerID {
            narrator?.stop()
        }
    }

    func handlePredictAnswered(skipped: Bool, feedbackPlain: String) {
        isWaitingForPredict = false
        guard isVoiceSyncEnabled, let narrator else { return }
        pendingAdvanceTask?.cancel()
        if skipped {
            if narrator.activeOwnerID == ownerID {
                narrator.stop()
            }
            return
        }
        let cleaned = feedbackPlain.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else {
            scheduleAdvanceFromVoice()
            return
        }
        narrator.speak(
            text: cleaned,
            beatIndex: activeStep?.stepIndex ?? 0,
            beatId: "\(boardId)-predict-fb",
            ownerID: ownerID
        ) { [weak self] in
            self?.scheduleAdvanceFromVoice()
        }
    }

    func openInterrogation() {
        pendingAdvanceTask?.cancel()
        isAskingClara = true
        isBoardPlaying = false
        evalJS("if (window.boardSetPlaying) { window.boardSetPlaying(false); }")
        if narrator?.activeOwnerID == ownerID {
            narrator?.stop()
        }
    }

    func resumeAfterInterrogation() {
        isAskingClara = false
        if isVoiceSyncEnabled {
            isBoardPlaying = true
            evalJS("if (window.boardSetPlaying) { window.boardSetPlaying(true); }")
            if let step = activeStep {
                speakActiveStep(step)
            }
        } else {
            evalJS("if (window.boardSetPlaying) { window.boardSetPlaying(true); }")
        }
    }

    func submitInterrogation(
        question: String,
        chapterInvariant: String?,
        onAskAI: ((String, BoardStepContext) async -> String?)?
    ) async {
        let trimmed = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let step = activeStep else { return }
        isThinkingReply = true
        let offlineReply = BoardStepInterrogationEngine.reply(
            question: trimmed,
            step: step,
            chapterInvariant: chapterInvariant
        )
        let aiReply = await onAskAI?(trimmed, step)
        let finalReply = (aiReply?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false)
            ? aiReply!
            : offlineReply
        claraReply = finalReply
        isThinkingReply = false
        if isVoiceSyncEnabled, let narrator {
            narrator.speak(
                text: finalReply,
                beatIndex: step.stepIndex,
                beatId: "\(boardId)-ask-\(step.stepIndex)",
                ownerID: ownerID
            )
        }
    }

    func teardown() {
        pendingAdvanceTask?.cancel()
        pendingAdvanceTask = nil
        if let narrator, narrator.activeOwnerID == ownerID {
            narrator.stop()
            narrator.releaseOwner(id: ownerID)
        }
        isVoiceSyncEnabled = false
        isBoardPlaying = false
    }

    private func speakActiveStep(_ step: BoardStepContext) {
        guard let narrator else { return }
        pendingAdvanceTask?.cancel()
        let spoken: String
        if step.waitingForPredict && !step.predictPrompt.isEmpty {
            spoken = step.plainCaption.isEmpty
                ? step.predictPrompt
                : "\(step.plainCaption) \(step.predictPrompt)"
        } else {
            spoken = step.plainCaption
        }
        guard !spoken.isEmpty else { return }
        narrator.speak(
            text: spoken,
            beatIndex: step.stepIndex,
            beatId: "\(boardId)-step-\(step.stepIndex)",
            ownerID: ownerID
        ) { [weak self] in
            guard let self, self.isVoiceSyncEnabled, !self.isAskingClara, !self.isWaitingForPredict else { return }
            self.scheduleAdvanceFromVoice()
        }
    }

    /// Deterministically awaits any queued voice auto-advance task (used by tests to avoid timing sleeps).
    func waitForPendingVoiceAdvance() async {
        await pendingAdvanceTask?.value
    }

    private func scheduleAdvanceFromVoice() {
        pendingAdvanceTask?.cancel()
        let delay = advanceDelayNanoseconds
        pendingAdvanceTask = Task { @MainActor [weak self] in
            if delay > 0 {
                try? await Task.sleep(nanoseconds: delay)
            }
            guard !Task.isCancelled, let self, self.isVoiceSyncEnabled, !self.isAskingClara else { return }
            self.evalJS("if (window.boardAdvanceFromVoice) { window.boardAdvanceFromVoice(); }")
        }
    }
}

// MARK: - Inline Disclosure & Auto-Sizing Offline Byrne Board

/// Inline disclosure button + auto-sizing offline Byrne board for `.example` ("Play the board")
/// and `.mistake` ("See why it breaks") steps, plus Practice Studio worked examples & mistake routing.
struct WorkedExampleBoardDisclosure: View {
    let board: WorkedExampleBoardDescriptor
    var customOpenLabel: String? = nil
    var marksAsAssisted: Bool = true
    var initiallyExpanded: Bool = false
    var narrator: ChapterAudioNarrator? = nil
    var chapterInvariant: String? = nil
    var onAskAI: ((String, BoardStepContext) async -> String?)? = nil
    var onAssisted: ((String) -> Void)? = nil
    var onSpeakStep: ((String) -> Void)? = nil
    var onStopSpeaking: (() -> Void)? = nil

    @Environment(\.standardTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var isExpanded = false
    @State private var readAloudFallback = false
    @State private var contentHeight: CGFloat = 540
    @State private var voiceController: WorkedExampleBoardVoiceController

    init(
        board: WorkedExampleBoardDescriptor,
        customOpenLabel: String? = nil,
        marksAsAssisted: Bool = true,
        initiallyExpanded: Bool = false,
        narrator: ChapterAudioNarrator? = nil,
        chapterInvariant: String? = nil,
        onAskAI: ((String, BoardStepContext) async -> String?)? = nil,
        onAssisted: ((String) -> Void)? = nil,
        onSpeakStep: ((String) -> Void)? = nil,
        onStopSpeaking: (() -> Void)? = nil
    ) {
        self.board = board
        self.customOpenLabel = customOpenLabel
        self.marksAsAssisted = marksAsAssisted
        self.initiallyExpanded = initiallyExpanded
        self.narrator = narrator
        self.chapterInvariant = chapterInvariant
        self.onAskAI = onAskAI
        self.onAssisted = onAssisted
        self.onSpeakStep = onSpeakStep
        self.onStopSpeaking = onStopSpeaking
        _isExpanded = State(initialValue: initiallyExpanded)
        _voiceController = State(initialValue: WorkedExampleBoardVoiceController(boardId: board.id))
    }

    private var openLabel: String {
        if let customOpenLabel, !customOpenLabel.isEmpty { return customOpenLabel }
        if let cta = board.ctaLabel, !cta.isEmpty, board.kind == .mistake { return cta }
        return board.kind == .mistake ? "See why it breaks" : "Play the board"
    }

    private var closeLabel: String {
        board.kind == .mistake ? "Hide check" : "Hide the board"
    }

    private var hintLine: String {
        board.kind == .mistake
            ? "Try the tempting mistake and watch what goes wrong."
            : "Watch it step by step, scrub, or try new numbers."
    }

    private var fontScale: Double {
        WorkedExampleBoardBridge.dynamicTypeScale(for: dynamicTypeSize)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: StandardSpacing.sm) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: StandardSpacing.sm) {
                    toggleButton
                    trailingPromptOrVoice
                }
                VStack(alignment: .leading, spacing: StandardSpacing.xs) {
                    toggleButton
                    trailingPromptOrVoice
                }
            }

            if isExpanded {
                WorkedExampleBoardWebView(
                    board: board,
                    isDark: theme.isDark,
                    fontScale: fontScale,
                    voiceController: voiceController,
                    onContentHeight: { nextHeight in
                        let floor: CGFloat = board.kind == .mistake ? 280 : 360
                        let clamped = min(max(nextHeight, floor), 1300)
                        if abs(clamped - contentHeight) >= 2 {
                            contentHeight = clamped
                        }
                    },
                    onAssisted: { source in
                        if marksAsAssisted {
                            onAssisted?(source)
                        }
                    },
                    onStepContext: { ctx in
                        voiceController.bind(narrator: narrator)
                        voiceController.handleStepChanged(ctx)
                        if narrator == nil, readAloudFallback, !ctx.plainCaption.isEmpty {
                            onSpeakStep?(ctx.plainCaption)
                        }
                    },
                    onPlaybackState: { playing, isComplete, waitingForPredict in
                        voiceController.handlePlaybackStateChanged(
                            playing: playing,
                            isComplete: isComplete,
                            waitingForPredict: waitingForPredict
                        )
                    },
                    onSpeedChange: { speed in
                        voiceController.handleSpeedChanged(speed)
                    },
                    onPredict: { skipped, feedbackPlain in
                        voiceController.handlePredictAnswered(skipped: skipped, feedbackPlain: feedbackPlain)
                    },
                    onVariantChange: {
                        voiceController.handleVariantChanged()
                    }
                )
                .frame(height: contentHeight)
                .frame(maxWidth: .infinity)

                if voiceController.isAskingClara {
                    askClaraDrawer
                }
            }
        }
        .onAppear {
            voiceController.bind(narrator: narrator)
        }
        .onDisappear {
            voiceController.teardown()
            if readAloudFallback {
                readAloudFallback = false
                onStopSpeaking?()
            }
        }
    }

    private var toggleButton: some View {
        Button(isExpanded ? closeLabel : openLabel) {
            let opening = !isExpanded
            withAnimation(.easeInOut(duration: 0.2)) {
                isExpanded.toggle()
            }
            if opening {
                if marksAsAssisted {
                    onAssisted?("expand")
                }
            } else {
                voiceController.teardown()
                if readAloudFallback {
                    readAloudFallback = false
                    onStopSpeaking?()
                }
            }
        }
        .buttonStyle(OutlineButtonStyle())
        .accessibilityLabel(isExpanded ? closeLabel : openLabel)
    }

    @ViewBuilder private var trailingPromptOrVoice: some View {
        if !isExpanded {
            Text(hintLine)
                .patternedType(.readingSmall)
                .foregroundStyle(theme.mute(theme.ink))
                .fixedSize(horizontal: false, vertical: true)
        } else if narrator != nil {
            FlowLayout(spacing: StandardSpacing.xs) {
                PatternedChip(
                    voiceController.isVoiceSyncEnabled ? "Reading with Clara" : "Read with Clara",
                    isSelected: voiceController.isVoiceSyncEnabled
                ) {
                    voiceController.toggleVoiceSync(narrator: narrator)
                }
                PatternedChip(
                    voiceController.isAskingClara ? "Close Clara" : "Ask Clara",
                    isSelected: voiceController.isAskingClara
                ) {
                    if voiceController.isAskingClara {
                        voiceController.resumeAfterInterrogation()
                    } else {
                        voiceController.openInterrogation()
                    }
                }
            }
        } else if onSpeakStep != nil {
            PatternedChip(readAloudFallback ? "Reading aloud" : "Read board aloud", isSelected: readAloudFallback) {
                readAloudFallback.toggle()
                if !readAloudFallback {
                    onStopSpeaking?()
                }
            }
        }
    }

    private var askClaraDrawer: some View {
        let stepNum = (voiceController.activeStep?.stepIndex ?? 0) + 1
        let stepLabel = voiceController.activeStep?.label ?? "this step"
        return VStack(alignment: .leading, spacing: StandardSpacing.sm) {
            HStack {
                Kicker("Clara · Step \(stepNum) (\(stepLabel))")
                Spacer()
                Button("Resume board") {
                    voiceController.resumeAfterInterrogation()
                }
                .buttonStyle(TextLinkButtonStyle(arrow: false))
            }

            FlowLayout(spacing: StandardSpacing.xs) {
                PatternedChip("Why does Step \(stepNum) work?", isSelected: false) {
                    Task {
                        await voiceController.submitInterrogation(
                            question: "Why does Step \(stepNum) work?",
                            chapterInvariant: chapterInvariant,
                            onAskAI: onAskAI
                        )
                    }
                }
                PatternedChip("What stays the same here?", isSelected: false) {
                    Task {
                        await voiceController.submitInterrogation(
                            question: "What stays the same here?",
                            chapterInvariant: chapterInvariant,
                            onAskAI: onAskAI
                        )
                    }
                }
            }

            HStack(spacing: StandardSpacing.xs) {
                TextField("Ask Clara about Step \(stepNum)…", text: $voiceController.claraQuestionDraft)
                    .textFieldStyle(.plain)
                    .paperField()
                    .onSubmit { sendClaraQuestion() }
                Button(voiceController.isThinkingReply ? "Thinking…" : "Ask") {
                    sendClaraQuestion()
                }
                .buttonStyle(OutlineButtonStyle())
                .disabled(voiceController.claraQuestionDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || voiceController.isThinkingReply)
            }

            if let reply = voiceController.claraReply, !reply.isEmpty {
                ByrneText(reply)
                    .patternedType(.readingSmall)
                    .foregroundStyle(theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(StandardSpacing.sm)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: StandardRadius.md, style: .continuous)
                            .fill(theme.patterned.sunkColor)
                    )
            }
        }
        .paperCard(padding: StandardSpacing.md)
    }

    private func sendClaraQuestion() {
        let q = voiceController.claraQuestionDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        voiceController.claraQuestionDraft = ""
        Task {
            await voiceController.submitInterrogation(
                question: q,
                chapterInvariant: chapterInvariant,
                onAskAI: onAskAI
            )
        }
    }
}

// MARK: - Leak-Proof WebKit Bridge

/// Weak proxy passed to `WKUserContentController.add(_:name:)` so WebKit never strongly retains
/// the coordinator or voice controller across SwiftUI view lifecycles.
private final class WeakScriptMessageHandler: NSObject, WKScriptMessageHandler {
    weak var target: (any WKScriptMessageHandler)?

    init(target: any WKScriptMessageHandler) {
        self.target = target
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(userContentController, didReceive: message)
    }
}

private final class WorkedExampleBoardCoordinator: NSObject, WKScriptMessageHandler {
    var onContentHeight: ((CGFloat) -> Void)?
    var onAssisted: ((String) -> Void)?
    var onStepContext: ((BoardStepContext) -> Void)?
    var onPlaybackState: ((Bool, Bool, Bool) -> Void)?
    var onSpeedChange: ((Double) -> Void)?
    var onPredict: ((Bool, String) -> Void)?
    var onVariantChange: (() -> Void)?
    var lastBoardID: String?
    var lastIsDark: Bool?
    var lastFontScale: Double?

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let dict = message.body as? [String: Any] else { return }
        let type = (dict["type"] as? String) ?? ""
        Task { @MainActor [weak self] in
            guard let self else { return }
            switch type {
            case "contentHeight":
                if let h = dict["height"] as? Double {
                    self.onContentHeight?(CGFloat(h))
                }
            case "boardAssisted":
                if let source = dict["source"] as? String {
                    self.onAssisted?(source)
                }
            case "boardStep":
                let ctx = BoardStepContext(
                    boardId: (dict["boardId"] as? String) ?? (self.lastBoardID ?? ""),
                    boardTitle: (dict["boardTitle"] as? String) ?? "",
                    stepIndex: (dict["stepIndex"] as? Int) ?? 0,
                    stepCount: max(1, (dict["stepCount"] as? Int) ?? 1),
                    label: (dict["label"] as? String) ?? "",
                    plainMath: (dict["plainMath"] as? String) ?? "",
                    plainReason: (dict["plainReason"] as? String) ?? "",
                    plainCaption: (dict["plainCaption"] as? String) ?? "",
                    sayBack: (dict["sayBack"] as? String) ?? "",
                    kind: (dict["kind"] as? String) ?? "step",
                    waitingForPredict: (dict["waitingForPredict"] as? Bool) ?? false,
                    predictPrompt: (dict["predictPrompt"] as? String) ?? "",
                    variantIndex: (dict["variantIndex"] as? Int) ?? 0
                )
                self.onStepContext?(ctx)
            case "boardPlayback":
                let playing = (dict["playing"] as? Bool) ?? false
                let isComplete = (dict["isComplete"] as? Bool) ?? false
                let waitingForPredict = (dict["waitingForPredict"] as? Bool) ?? false
                self.onPlaybackState?(playing, isComplete, waitingForPredict)
            case "boardSpeed":
                if let speed = dict["speed"] as? Double {
                    self.onSpeedChange?(speed)
                }
            case "boardPredict":
                let skipped = (dict["skipped"] as? Bool) ?? false
                let feedbackPlain = (dict["feedbackPlain"] as? String) ?? ""
                self.onPredict?(skipped, feedbackPlain)
            case "boardVariant":
                self.onVariantChange?()
            default:
                break
            }
        }
    }
}

@MainActor
private enum WorkedExampleBoardFactory {
    static func makeWebView(
        board: WorkedExampleBoardDescriptor,
        isDark: Bool,
        fontScale: Double,
        voiceController: WorkedExampleBoardVoiceController,
        coordinator: WorkedExampleBoardCoordinator
    ) -> WKWebView {
        let config = WKWebViewConfiguration()
        if config.urlSchemeHandler(forURLScheme: PatternedWorldBookSchemeHandler.scheme) == nil {
            config.setURLSchemeHandler(PatternedWorldBookSchemeHandler(), forURLScheme: PatternedWorldBookSchemeHandler.scheme)
        }
        config.userContentController.add(WeakScriptMessageHandler(target: coordinator), name: "kymmathsBridge")
        config.userContentController.addUserScript(
            WKUserScript(
                source: WorkedExampleBoardBridge.themeScript(isDark: isDark),
                injectionTime: .atDocumentStart,
                forMainFrameOnly: true
            )
        )
        let webView = WKWebView(frame: .zero, configuration: config)
        voiceController.webView = webView
        coordinator.lastBoardID = board.id
        coordinator.lastIsDark = isDark
        coordinator.lastFontScale = fontScale
        if let url = WorkedExampleBoardBridge.schemeURL(
            for: board,
            isDark: isDark,
            fontScale: fontScale,
            voiceSync: voiceController.isVoiceSyncEnabled
        ) {
            webView.load(URLRequest(url: url))
        }
        return webView
    }

    static func sync(
        _ webView: WKWebView,
        board: WorkedExampleBoardDescriptor,
        isDark: Bool,
        fontScale: Double,
        voiceController: WorkedExampleBoardVoiceController,
        coordinator: WorkedExampleBoardCoordinator
    ) {
        voiceController.webView = webView
        if coordinator.lastBoardID != board.id {
            coordinator.lastBoardID = board.id
            coordinator.lastIsDark = isDark
            coordinator.lastFontScale = fontScale
            if let url = WorkedExampleBoardBridge.schemeURL(
                for: board,
                isDark: isDark,
                fontScale: fontScale,
                voiceSync: voiceController.isVoiceSyncEnabled
            ) {
                webView.load(URLRequest(url: url))
            }
            return
        }
        if coordinator.lastIsDark != isDark {
            coordinator.lastIsDark = isDark
            webView.evaluateJavaScript(WorkedExampleBoardBridge.themeScript(isDark: isDark), completionHandler: nil)
        }
        if abs((coordinator.lastFontScale ?? 1.0) - fontScale) > 0.01 {
            coordinator.lastFontScale = fontScale
            webView.evaluateJavaScript(WorkedExampleBoardBridge.fontScaleScript(fontScale), completionHandler: nil)
        }
    }

    static func teardown(_ webView: WKWebView) {
        webView.stopLoading()
        webView.configuration.userContentController.removeScriptMessageHandler(forName: "kymmathsBridge")
        webView.configuration.userContentController.removeAllUserScripts()
    }
}

#if os(macOS)
private struct WorkedExampleBoardWebView: NSViewRepresentable {
    let board: WorkedExampleBoardDescriptor
    let isDark: Bool
    let fontScale: Double
    let voiceController: WorkedExampleBoardVoiceController
    var onContentHeight: ((CGFloat) -> Void)?
    var onAssisted: ((String) -> Void)?
    var onStepContext: ((BoardStepContext) -> Void)?
    var onPlaybackState: ((Bool, Bool, Bool) -> Void)?
    var onSpeedChange: ((Double) -> Void)?
    var onPredict: ((Bool, String) -> Void)?
    var onVariantChange: (() -> Void)?

    func makeCoordinator() -> WorkedExampleBoardCoordinator {
        WorkedExampleBoardCoordinator()
    }

    func makeNSView(context: Context) -> WKWebView {
        wire(context.coordinator)
        let webView = WorkedExampleBoardFactory.makeWebView(
            board: board,
            isDark: isDark,
            fontScale: fontScale,
            voiceController: voiceController,
            coordinator: context.coordinator
        )
        webView.setValue(false, forKey: "drawsBackground")
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        wire(context.coordinator)
        WorkedExampleBoardFactory.sync(
            webView,
            board: board,
            isDark: isDark,
            fontScale: fontScale,
            voiceController: voiceController,
            coordinator: context.coordinator
        )
    }

    private func wire(_ c: WorkedExampleBoardCoordinator) {
        c.onContentHeight = onContentHeight
        c.onAssisted = onAssisted
        c.onStepContext = onStepContext
        c.onPlaybackState = onPlaybackState
        c.onSpeedChange = onSpeedChange
        c.onPredict = onPredict
        c.onVariantChange = onVariantChange
    }

    static func dismantleNSView(_ webView: WKWebView, coordinator: WorkedExampleBoardCoordinator) {
        coordinator.onContentHeight = nil
        coordinator.onAssisted = nil
        coordinator.onStepContext = nil
        coordinator.onPlaybackState = nil
        coordinator.onSpeedChange = nil
        coordinator.onPredict = nil
        coordinator.onVariantChange = nil
        WorkedExampleBoardFactory.teardown(webView)
    }
}
#else
private struct WorkedExampleBoardWebView: UIViewRepresentable {
    let board: WorkedExampleBoardDescriptor
    let isDark: Bool
    let fontScale: Double
    let voiceController: WorkedExampleBoardVoiceController
    var onContentHeight: ((CGFloat) -> Void)?
    var onAssisted: ((String) -> Void)?
    var onStepContext: ((BoardStepContext) -> Void)?
    var onPlaybackState: ((Bool, Bool, Bool) -> Void)?
    var onSpeedChange: ((Double) -> Void)?
    var onPredict: ((Bool, String) -> Void)?
    var onVariantChange: (() -> Void)?

    func makeCoordinator() -> WorkedExampleBoardCoordinator {
        WorkedExampleBoardCoordinator()
    }

    func makeUIView(context: Context) -> WKWebView {
        wire(context.coordinator)
        let webView = WorkedExampleBoardFactory.makeWebView(
            board: board,
            isDark: isDark,
            fontScale: fontScale,
            voiceController: voiceController,
            coordinator: context.coordinator
        )
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.isScrollEnabled = false
        webView.scrollView.bounces = false
        webView.scrollView.panGestureRecognizer.isEnabled = false
        webView.scrollView.delaysContentTouches = false
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        wire(context.coordinator)
        WorkedExampleBoardFactory.sync(
            webView,
            board: board,
            isDark: isDark,
            fontScale: fontScale,
            voiceController: voiceController,
            coordinator: context.coordinator
        )
    }

    private func wire(_ c: WorkedExampleBoardCoordinator) {
        c.onContentHeight = onContentHeight
        c.onAssisted = onAssisted
        c.onStepContext = onStepContext
        c.onPlaybackState = onPlaybackState
        c.onSpeedChange = onSpeedChange
        c.onPredict = onPredict
        c.onVariantChange = onVariantChange
    }

    static func dismantleUIView(_ webView: WKWebView, coordinator: WorkedExampleBoardCoordinator) {
        coordinator.onContentHeight = nil
        coordinator.onAssisted = nil
        coordinator.onStepContext = nil
        coordinator.onPlaybackState = nil
        coordinator.onSpeedChange = nil
        coordinator.onPredict = nil
        coordinator.onVariantChange = nil
        WorkedExampleBoardFactory.teardown(webView)
    }
}
#endif
