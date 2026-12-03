import Foundation
import Observation
import SwiftUI

// MARK: - Primary Rooms

enum AppRoom: String, CaseIterable, Identifiable, Sendable {
    case today
    case schoolMaths
    case patternedWorld
    case labsAtlas
    case polyaFluency
    case mathsJournal
    case coach
    case euclidWorkshop

    var id: String { rawValue }

    var title: String {
        switch self {
        case .today: return "Today"
        case .schoolMaths: return "School book"
        case .patternedWorld: return "The Patterned World"
        case .labsAtlas: return "Atlas"
        case .polyaFluency: return "Pólya & Speed"
        case .mathsJournal: return "Journal"
        case .coach: return "Coach"
        case .euclidWorkshop: return "Euclid's Workshop"
        }
    }

    var shortTitle: String {
        switch self {
        case .today: return "Today"
        case .schoolMaths: return "School book"
        case .patternedWorld: return "Patterned World"
        case .labsAtlas: return "Atlas"
        case .polyaFluency: return "Pólya & Speed"
        case .mathsJournal: return "Journal"
        case .coach: return "Coach"
        case .euclidWorkshop: return "Euclid"
        }
    }

    /// Line icons, matching the Figma set: chrome is ink, so no filled or coloured symbols.
    var systemImage: String {
        switch self {
        case .today: return "sun.max"
        case .schoolMaths: return "book"
        case .patternedWorld: return "hurricane"
        case .labsAtlas: return "atom"
        case .polyaFluency: return "lightbulb"
        case .mathsJournal: return "square.and.pencil"
        case .coach: return "bubble.left"
        case .euclidWorkshop: return "compass.drawing"
        }
    }
}

// MARK: - Observable AppStore

@MainActor
@Observable
final class AppStore {
    let db: DatabaseManager
    let seedPack: KymMathsSeedPack

    // Navigation
    /// Every assignment opens the room, so on iPhone, where the split view is one column, the column moves
    /// to the room. Assigning the room that is already active still opens it.
    var activeRoom: AppRoom = .today {
        didSet { compactColumn = .detail }
    }
    /// The column the collapsed (iPhone) split view shows. Swiping back sets it to `.sidebar`.
    var compactColumn: NavigationSplitViewColumn = .sidebar
    var selectedUnitNumber: Int = 1
    var selectedTopicCode: String = "1.1"
    var selectedChapterNumber: Int = 0
    var selectedWidgetId: String = "prime-factor-lattice"
    var selectedDiagramPlateId: String = "plate-prime-sieve-venn"
    var selectedPolyaStageId: String = "polya-1-understand"
    var selectedSpeedDeckId: String = "deck-squares-cubes"
    var activePracticeQuestion: SchoolMathsQuestion?
    var showCalendarSheet: Bool = false
    var showSettingsSheet: Bool = false
    var showDailyFlowSheet: Bool = false
    /// The DEBUG-only sheet that draws every Patterned component (`kymmaths://gallery`).
    var showPatternedGallery: Bool = false
    /// The concept card a `kymmaths://concept/<id>` link opened.
    var deepLinkedConcept: ConceptRequest?
    /// Path parts a deep link did not use, for the room it opened (`school/3/scanner` leaves `["scanner"]`).
    var deepLinkTail: [String] = []
    var euclidRoute: EuclidRoute = .map
    /// The proposition the Book I map shows in its detail panel.
    var euclidMapSelection: PropositionID = "I.1"

    // Customisation & Preferences (persisted in UserDefaults)
    var learnerDisplayName: String {
        didSet { UserDefaults.standard.set(learnerDisplayName, forKey: "kymmaths.pref.learnerName") }
    }
    var selectedCurriculumLens: MathsCurriculumLens {
        didSet { UserDefaults.standard.set(selectedCurriculumLens.rawValue, forKey: "kymmaths.pref.curriculumLens") }
    }
    var defaultWorkbookTier: CompanionWorkbookTierFilter {
        didSet { UserDefaults.standard.set(defaultWorkbookTier.rawValue, forKey: "kymmaths.pref.workbookTier") }
    }
    var showSingaporeBarModelsByDefault: Bool {
        didSet { UserDefaults.standard.set(showSingaporeBarModelsByDefault, forKey: "kymmaths.pref.showBarModels") }
    }
    var showIntuitionBeforeFormula: Bool {
        didSet { UserDefaults.standard.set(showIntuitionBeforeFormula, forKey: "kymmaths.pref.intuitionFirst") }
    }
    var enableAdvancedHorizonModules: Bool {
        didSet { UserDefaults.standard.set(enableAdvancedHorizonModules, forKey: "kymmaths.pref.enableHorizon") }
    }
    var dailyPracticeGoalMinutes: Int {
        didSet { UserDefaults.standard.set(dailyPracticeGoalMinutes, forKey: "kymmaths.pref.dailyGoalMinutes") }
    }
    var defaultScratchpadPaperStyle: String {
        didSet { UserDefaults.standard.set(defaultScratchpadPaperStyle, forKey: "kymmaths.pref.scratchpadPaper") }
    }

    var euclidProgress: EuclidProgress {
        didSet { euclidProgressStore?.save(euclidProgress) }
    }
    private var euclidProgressStore: EuclidProgressStore?
    var motifProgress: MotifProgress {
        didSet { motifProgressStore?.save(motifProgress) }
    }
    private var motifProgressStore: MotifProgressStore?

    // AI Mentor, Constitution & Guardrail Preferences (Ported from ../kym_tutor)
    var selectedSoulId: String {
        didSet { UserDefaults.standard.set(selectedSoulId, forKey: "kymmaths.pref.soulId") }
    }
    var requestedGuidanceStyle: TutorGuidanceStyle {
        didSet { UserDefaults.standard.set(requestedGuidanceStyle.rawValue, forKey: "kymmaths.pref.guidanceStyle") }
    }
    var aiFeaturePolicy: AIFeaturePolicy {
        didSet {
            UserDefaults.standard.set(aiFeaturePolicy.rawValue, forKey: "kymmaths.pref.aiPolicy")
            syncAIProviderConfig()
        }
    }
    var defaultAIProvider: AIProvider {
        didSet {
            UserDefaults.standard.set(defaultAIProvider.rawValue, forKey: "kymmaths.pref.aiProvider")
            syncAIProviderConfig()
        }
    }
    var allowRemoteCameraAIAnalysis: Bool {
        didSet {
            UserDefaults.standard.set(allowRemoteCameraAIAnalysis, forKey: "kymmaths.pref.allowRemoteCamera")
            syncAIProviderConfig()
        }
    }
    var soulParentOverrides: [String: String] {
        didSet {
            let safe = AgentSoulOverridePolicy.safeOverrides(from: soulParentOverrides)
            UserDefaults.standard.set(safe, forKey: "kymmaths.pref.soulOverrides")
        }
    }

    // AI Mentor Runtime State
    let safetyService = SafetyEscalationService()
    let aiRouter: PolicyDrivenAIProvider
    var currentUnderstandingPhase: UnderstandingPhase = .exploring
    var learnerTurnCount: Int = 0
    var mentorTurns: [MathsMentorTurn] = []
    var lastSafetyConcern: SafetyEscalationService.Concern?
    var didShareScratchpadWithCoach: Bool = false
    var activeMentorRole: AgentPromptRole = .teacher
    var promptSegmentSwitches: [String: Bool] = [:] {
        didSet {
            UserDefaults.standard.set(promptSegmentSwitches, forKey: PromptSegmentComposer.storageKey)
        }
    }
    var prerequisiteBrackets: [PrerequisiteStrandBracket] = []
    var activeLessonDAG: LessonDependencyDAG?
    var latestAnnotatedScratchpadCanvas: TutorCanvas?
    var webStageHealthVerified: Bool = false
    var latestStageTelemetry: InteractiveStageTelemetry?
    var stageGoalReachedByChapter: [Int: Bool] = [:]
    var stageSnapshots: [StageSnapshotRecord] = []
    var pendingStagePreset: StagePreset?
    var pendingChapterSectionId: String?

    // Reactive Database State
    var proofsByQuestionId: [String: QuestionProofRecord] = [:]
    var fsrsCards: [FSRSCardRecord] = []
    var bktSkillsById: [String: BKTSkillRecord] = [:]
    var journalEntries: [LabJournalEntryRecord] = []
    var propositionNodes: [PropositionNodeRecord] = []
    var derivationChains: [DerivationChainRecord] = []
    var diagramAttempts: [DiagramRecallAttemptRecord] = []
    var widgetStampsById: [String: WidgetChallengeStampRecord] = [:]
    var readingProgressByChapter: [Int: ChapterReadingProgressRecord] = [:]
    var deadlines: [SchoolDeadlineRecord] = []
    var capturedPages: [CapturedTextbookPageRecord] = []
    var calloutResponses: [String: CalloutResponseRecord] = [:]
    var slipTalliesById: [String: SlipTally] = [:]
    /// Every finished fact sprint, oldest first.
    var factSprints: [FactSprintRecord] = []
    /// Set when a named slip comes back. Hand in on that question waits until the walk-back is finished.
    var pendingWalkBack: WalkBack?

    init(db: DatabaseManager = .shared) {
        self.db = db
        self.seedPack = SeedPackLoader.load()

        let defaults = UserDefaults.standard
        self.learnerDisplayName = defaults.string(forKey: "kymmaths.pref.learnerName") ?? "Kym"
        self.selectedCurriculumLens = MathsCurriculumLens(
            rawValue: defaults.string(forKey: "kymmaths.pref.curriculumLens") ?? ""
        ) ?? .coreStage8Complete
        self.defaultWorkbookTier = CompanionWorkbookTierFilter(
            rawValue: defaults.string(forKey: "kymmaths.pref.workbookTier") ?? ""
        ) ?? .allTiers
        self.showSingaporeBarModelsByDefault = defaults.object(forKey: "kymmaths.pref.showBarModels") as? Bool ?? true
        self.showIntuitionBeforeFormula = defaults.object(forKey: "kymmaths.pref.intuitionFirst") as? Bool ?? true
        self.enableAdvancedHorizonModules = defaults.object(forKey: "kymmaths.pref.enableHorizon") as? Bool ?? true
        self.dailyPracticeGoalMinutes = defaults.object(forKey: "kymmaths.pref.dailyGoalMinutes") as? Int ?? 25
        self.defaultScratchpadPaperStyle = defaults.string(forKey: "kymmaths.pref.scratchpadPaper") ?? "grid"
        let euclidStore = EuclidProgressStore(defaults: defaults)
        self.euclidProgressStore = euclidStore
        self.euclidProgress = euclidStore.load()
        let motifStore = MotifProgressStore(defaults: defaults)
        self.motifProgressStore = motifStore
        self.motifProgress = motifStore.load()

        let savedSoul = defaults.string(forKey: "kymmaths.pref.soulId") ?? "polya"
        self.selectedSoulId = savedSoul
        self.requestedGuidanceStyle = TutorGuidanceStyle(
            rawValue: defaults.string(forKey: "kymmaths.pref.guidanceStyle") ?? ""
        ) ?? .adaptive
        let initialPolicy = AIFeaturePolicy(
            rawValue: defaults.string(forKey: "kymmaths.pref.aiPolicy") ?? ""
        ) ?? .localPreferred
        self.aiFeaturePolicy = initialPolicy
        let initialProvider = AIProvider(
            rawValue: defaults.string(forKey: "kymmaths.pref.aiProvider") ?? ""
        ) ?? .auto
        self.defaultAIProvider = initialProvider
        let initialRemoteConsent = defaults.object(forKey: "kymmaths.pref.allowRemoteCamera") as? Bool ?? false
        self.allowRemoteCameraAIAnalysis = initialRemoteConsent
        let rawOverrides = (defaults.dictionary(forKey: "kymmaths.pref.soulOverrides") as? [String: String]) ?? [
            "tone": "warm",
            "pacing": "steady",
            "response_length": "balanced",
            "analogy_preference": "use-when-helpful"
        ]
        self.soulParentOverrides = AgentSoulOverridePolicy.safeOverrides(from: rawOverrides)
        self.promptSegmentSwitches = (defaults.dictionary(forKey: PromptSegmentComposer.storageKey) as? [String: Bool])
            ?? PromptSegmentComposer.defaultSwitches()

        self.aiRouter = PolicyDrivenAIProvider(
            localProvider: LocalMathsConstitutionalProvider(),
            frontierProvider: FrontierMathsHTTPProvider(),
            defaultPolicy: initialPolicy,
            defaultProvider: initialProvider,
            allowRemoteCameraAIAnalysis: initialRemoteConsent
        )

        refreshState()
        rebuildMinimalLessonTree()
        #if DEBUG
        EuclidDebugLaunch.apply(to: self)
        // `-KymSeedFuzzyCh 5` seeds a sample "Still fuzzy" chapter for QA screenshot runs.
        if let rawFuzzy = UserDefaults.standard.string(forKey: "KymSeedFuzzyCh"),
           let chNum = Int(rawFuzzy) {
            saveCalloutResponse(
                calloutId: ChapterPulse.calloutId(for: chNum),
                chapterNumber: chNum,
                text: ChapterPulse.stillFuzzy.rawValue,
                confidencePercent: ChapterPulse.stillFuzzy.confidencePercent,
                isUnlockedOverride: true
            )
        }
        // `-KymDeepLink school/3` opens a deep link at launch, so screenshot scripts skip the simulator's open-URL prompt.
        if let link = UserDefaults.standard.string(forKey: "KymDeepLink"), let url = URL(string: "kymmaths://\(link)") {
            openDeepLink(url)
        }
        #endif
    }

    // MARK: - Euclid's Workshop

    @discardableResult
    func recordEuclid(_ level: SkillLevel, for id: PropositionID, assisted: Bool) -> ProgressOutcome {
        euclidProgress.record(level, for: id, assisted: assisted)
    }

    /// Opens the workshop. A board she can't build yet opens the map on it instead, which says what it needs.
    func openEuclid(_ route: EuclidRoute) {
        if case let .board(id) = route, !EuclidSpine.isOpen(id, progress: euclidProgress) {
            euclidMapSelection = id
            euclidRoute = .map
        } else {
            euclidRoute = route
        }
        activeRoom = .euclidWorkshop
    }

    /// The next proposition she can build: the first open one in Book I with no lamp lit yet.
    var euclidUpNext: EuclidProposition? {
        EuclidSpine.catalog.first { proposition in
            guard case .built = proposition.kind else { return false }
            return euclidProgress.highest(proposition.id) == nil
                && EuclidSpine.isOpen(proposition.id, progress: euclidProgress)
        }
    }

    /// Progress held in memory only, so a scripted demo never writes over Kym's own.
    func useEphemeralEuclidProgress(_ progress: EuclidProgress) {
        euclidProgressStore = nil
        euclidProgress = progress
        motifProgressStore = nil
        motifProgress = MotifProgress()
    }

    private func syncAIProviderConfig() {
        let policy = aiFeaturePolicy
        let provider = defaultAIProvider
        let remoteConsent = allowRemoteCameraAIAnalysis
        Task {
            await aiRouter.updateConfiguration(
                policy: policy,
                defaultProvider: provider,
                allowRemoteCameraAIAnalysis: remoteConsent
            )
        }
    }

    var activeSoul: AgentSoulDocument {
        AgentSoulCatalog.soul(for: selectedSoulId, overrides: soulParentOverrides)
    }

    func setSoulOverride(key: AgentSoulOverrideKey, value: String) {
        guard AgentSoulOverridePolicy.isAllowed(key: key.rawValue, value: value) else { return }
        var updated = soulParentOverrides
        updated[key.rawValue] = value
        soulParentOverrides = updated
    }

    func resetCustomisationDefaults() {
        UserDefaults.standard.set(StandardTheme.defaultID, forKey: StandardThemeStore.subjectAppStorageKey)
        learnerDisplayName = "Kym"
        selectedCurriculumLens = .coreStage8Complete
        defaultWorkbookTier = .allTiers
        showSingaporeBarModelsByDefault = true
        showIntuitionBeforeFormula = true
        enableAdvancedHorizonModules = true
        dailyPracticeGoalMinutes = 25
        defaultScratchpadPaperStyle = "grid"
        selectedSoulId = "polya"
        requestedGuidanceStyle = .adaptive
        aiFeaturePolicy = .localPreferred
        defaultAIProvider = .auto
        allowRemoteCameraAIAnalysis = false
        soulParentOverrides = [
            "tone": "warm",
            "pacing": "steady",
            "response_length": "balanced",
            "analogy_preference": "use-when-helpful"
        ]
    }

    func refreshState() {
        let proofs = (try? db.fetchAllProofs()) ?? []
        proofsByQuestionId = Dictionary(uniqueKeysWithValues: proofs.map { ($0.id, $0) })
        fsrsCards = (try? db.fetchAllFSRSCards()) ?? []
        let skills = (try? db.fetchAllBKTSkills()) ?? []
        bktSkillsById = Dictionary(uniqueKeysWithValues: skills.map { ($0.id, $0) })
        journalEntries = (try? db.fetchJournalEntries()) ?? []
        propositionNodes = (try? db.fetchPropositionNodes()) ?? []
        derivationChains = (try? db.fetchDerivationChains()) ?? []
        diagramAttempts = (try? db.fetchDiagramAttempts()) ?? []
        let stamps = (try? db.fetchWidgetStamps()) ?? []
        widgetStampsById = Dictionary(uniqueKeysWithValues: stamps.map { ($0.id, $0) })
        let progress = (try? db.fetchChapterReadingProgress()) ?? []
        readingProgressByChapter = Dictionary(uniqueKeysWithValues: progress.map { ($0.chapterNumber, $0) })
        deadlines = (try? db.fetchDeadlines()) ?? []
        capturedPages = (try? db.fetchCapturedPages()) ?? []
        let callouts = (try? db.fetchCalloutResponses()) ?? []
        calloutResponses = Dictionary(uniqueKeysWithValues: callouts.map { ($0.id, $0) })
        let tallies = (try? db.fetchSlipTallies()) ?? []
        slipTalliesById = Dictionary(uniqueKeysWithValues: tallies.map { ($0.id, $0) })
        factSprints = (try? db.fetchFactSprints()) ?? []

        SystemSurfaceSnapshotStore.writeSnapshot(from: self)
    }

    func setPromptSegmentEnabled(id: String, enabled: Bool) {
        var updated = promptSegmentSwitches
        updated[id] = enabled
        promptSegmentSwitches = updated
    }

    func rebuildMinimalLessonTree() {
        if prerequisiteBrackets.isEmpty || prerequisiteBrackets.first.map({ LessonDependencyDAG.bracket(id: $0.id, belongsToChapter: selectedChapter.number) }) == false {
            prerequisiteBrackets = LessonDependencyDAG.defaultBrackets(for: selectedChapter)
        }
        activeLessonDAG = LessonDependencyDAG.buildMinimalTree(
            for: selectedChapter,
            skills: Array(bktSkillsById.values),
            brackets: prerequisiteBrackets
        )
    }

    func recordPrerequisiteBracketAnswer(bracketId: String, answer: String) {
        for idx in prerequisiteBrackets.indices where prerequisiteBrackets[idx].id == bracketId {
            prerequisiteBrackets[idx].learnerResponse = answer
            let kw = prerequisiteBrackets[idx].expectedInvariantKeyword.lowercased()
            let clean = answer.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if clean.contains(kw) || (!clean.isEmpty && STEMPolynomial.areEquivalent(clean, kw)) {
                prerequisiteBrackets[idx].depthLevel = .symbolicFluent
            } else if !clean.isEmpty {
                prerequisiteBrackets[idx].depthLevel = .pictorialReady
            } else {
                prerequisiteBrackets[idx].depthLevel = .needsConcreteGroundFloor
            }
        }
        activeLessonDAG = LessonDependencyDAG.buildMinimalTree(
            for: selectedChapter,
            skills: Array(bktSkillsById.values),
            brackets: prerequisiteBrackets
        )
    }

    // MARK: - Computed Helpers

    var dueFSRSCards: [FSRSCardRecord] {
        let now = Date()
        return fsrsCards.filter { $0.dueAt <= now }
    }

    var visibleSchoolUnits: [SchoolMathsUnit] {
        seedPack.schoolTextbook.units(for: selectedCurriculumLens)
    }

    var visiblePatternedWorldChapters: [PatternedWorldChapter] {
        if enableAdvancedHorizonModules {
            return seedPack.chapters
        }
        return seedPack.chapters.filter { $0.volumeNumber <= 3 }
    }

    var selectedUnit: SchoolMathsUnit {
        seedPack.schoolTextbook.units.first(where: { $0.unitNumber == selectedUnitNumber })
            ?? seedPack.schoolTextbook.units[0]
    }

    var selectedTopic: SchoolMathsTopic {
        for unit in seedPack.schoolTextbook.units {
            if let topic = unit.topics.first(where: { $0.code == selectedTopicCode }) {
                return topic
            }
        }
        return selectedUnit.topics[0]
    }

    var selectedChapter: PatternedWorldChapter {
        seedPack.chapters.first(where: { $0.number == selectedChapterNumber })
            ?? seedPack.chapters[0]
    }

    var selectedWidget: InteractiveWidgetSpec {
        seedPack.widgets.first(where: { $0.id == selectedWidgetId })
            ?? seedPack.widgets[0]
    }

    var selectedDiagramPlate: DiagramRecallPlate {
        seedPack.diagramPlates.first(where: { $0.id == selectedDiagramPlateId })
            ?? seedPack.diagramPlates[0]
    }

    func questions(forUnit unitNumber: Int, tierFilter: CompanionWorkbookTierFilter = .allTiers) -> [SchoolMathsQuestion] {
        let all = seedPack.schoolQuestions.filter { $0.unitNumber == unitNumber }
        switch tierFilter {
        case .allTiers:
            return all
        case .focus, .practice, .challenge:
            return all.filter { $0.tier.caseInsensitiveCompare(tierFilter.rawValue) == .orderedSame }
        }
    }

    func questions(forTopic code: String) -> [SchoolMathsQuestion] {
        seedPack.schoolQuestions.filter { $0.topicCode == code }
    }

    func readiness(for unit: SchoolMathsUnit) -> UnitReadinessSnapshot {
        ReadinessService.snapshot(
            for: unit,
            pack: seedPack,
            proofs: Array(proofsByQuestionId.values),
            skills: Array(bktSkillsById.values),
            stamps: Array(widgetStampsById.values),
            readingProgress: Array(readingProgressByChapter.values)
        )
    }

    var overallIndependentProofCount: Int {
        proofsByQuestionId.values.filter { $0.level.isIndependentProof }.count
    }

    var overallSecureCount: Int {
        proofsByQuestionId.values.filter { $0.level == .secure }.count
    }

    var nextSchoolDeadline: SchoolDeadlineRecord? {
        let now = Date()
        return deadlines.filter { $0.dueAt >= now }.sorted(by: { $0.dueAt < $1.dueAt }).first
            ?? deadlines.first
    }

    // MARK: - Actions

    @discardableResult
    func submitQuestionAttempt(
        question: SchoolMathsQuestion,
        answerText: String,
        usedAssistance: Bool,
        highestHintRung: HintLadderRung = .none,
        confidencePercent: Int = 75,
        declinedToGuess: Bool = false,
        thinkingTrace: String = ""
    ) -> QuestionEvaluationResult {
        let existing = proofsByQuestionId[question.id]
        let (eval, record) = QuestionProofService.evaluateAndRecord(
            question: question,
            answerText: answerText,
            usedAssistance: usedAssistance,
            existingProof: existing,
            highestHintRung: highestHintRung,
            confidencePercent: confidencePercent,
            declinedToGuess: declinedToGuess,
            thinkingTrace: thinkingTrace
        )
        try? db.saveQuestionProof(record)

        if !declinedToGuess, let skill = bktSkillsById[question.topicCode] {
            let updatedSkill = BKTEngine.update(
                skill: skill,
                isCorrect: eval.isPass,
                usedAssistance: eval.effectiveUsedAssistance
            )
            try? db.saveBKTSkill(updatedSkill)
        }

        if let mistake = eval.mistake {
            recordSlip(mistake.misconception, on: question.id)
        }

        refreshState()
        return eval
    }

    private func recordSlip(_ misconceptionId: String, on questionId: String) {
        let tally = WalkBackRule.recordingSlip(
            misconceptionId, on: questionId, at: Date(), onto: slipTalliesById[misconceptionId]
        )
        try? db.saveSlipTally(tally)
        guard WalkBackRule.isDue(tally),
              let misconception = seedPack.misconceptions.first(where: { $0.id == misconceptionId }),
              let footing = seedPack.footings.first(where: { $0.id == misconception.standsOn })
        else { return }
        pendingWalkBack = WalkBack(questionId: questionId, misconception: misconception, footing: footing)
    }

    func finishWalkBack(passed: Bool) {
        guard let walkBack = pendingWalkBack else { return }
        pendingWalkBack = nil
        if let tally = slipTalliesById[walkBack.misconception.id] {
            try? db.saveSlipTally(WalkBackRule.recordingCheck(tally, passed: passed, at: Date()))
        }
        refreshState()
    }

    // MARK: Fact sprints

    @discardableResult
    func recordFactSprint(_ run: FactSprintRun, family: FactFamily, at date: Date) -> FactSprintRecord {
        let record = FactSprintRecord(
            id: UUID().uuidString,
            family: family,
            day: QuestionProofService.dayKey(for: date),
            right: run.right.count,
            wrong: run.missed.count,
            missed: run.stillDue,
            finishedAt: date
        )
        try? db.saveFactSprint(record)
        refreshState()
        return record
    }

    func todaysFactSprint(_ family: FactFamily, now: Date = .now) -> FactSprintRecord? {
        let today = QuestionProofService.dayKey(for: now)
        return factSprints.last { $0.family == family && $0.day == today }
    }

    /// "Last time": the latest sprint in this family that finished before `date`.
    func factSprint(_ family: FactFamily, before date: Date) -> FactSprintRecord? {
        factSprints.last { $0.family == family && $0.finishedAt < date }
    }

    func missedLastTime(_ family: FactFamily) -> [String] {
        factSprints.last { $0.family == family }?.missed ?? []
    }

    /// The first family with no sprint today, or nil when all four are done.
    func nextFactFamily(now: Date = .now) -> FactFamily? {
        FactFamily.allCases.first { todaysFactSprint($0, now: now) == nil }
    }

    func reviewFSRSCard(_ card: FSRSCardRecord, rating: FSRSRating) {
        let updated = FSRSScheduler.app.schedule(card: card, rating: rating)
        try? db.saveFSRSCard(updated)
        refreshState()
    }

    func saveVoiceTakeawayFlashcard(_ item: LiveVoiceTakeawayItem) {
        let now = Date()
        let card = FSRSCardRecord(
            id: "voice-card-\(item.id)",
            topicCode: selectedTopicCode,
            chapterNumber: selectedChapterNumber,
            frontPrompt: item.frontPrompt,
            backAnswer: item.backExplanation,
            stability: 1.5,
            difficulty: 5.0,
            elapsedDays: 0,
            scheduledDays: 1,
            reps: 0,
            lapses: 0,
            state: 0,
            dueAt: now,
            lastReviewAt: nil
        )
        try? db.saveFSRSCard(card)

        let journalEntry = LabJournalEntryRecord(
            id: "voice-journal-\(item.id)",
            title: "Live Voice Takeaway · \(item.topicTag)",
            templateKind: "cornell",
            paperStyle: "grid",
            linkedTopicCode: selectedTopicCode,
            linkedChapterNumber: selectedChapterNumber,
            linkedWidgetId: nil,
            cueColumnText: item.frontPrompt,
            bodyNotesText: item.backExplanation,
            summaryText: "Captured from Live Voice & Shared Chalkboard session.",
            hypothesisText: "",
            independentVarText: "",
            dependentVarText: "",
            controlVarsText: "",
            drawingData: nil,
            snapshotPNGData: nil,
            createdAt: now,
            updatedAt: now
        )
        try? db.saveJournalEntry(journalEntry)
        refreshState()
    }

    func stampWidgetChallenge(widget: InteractiveWidgetSpec, note: String) {
        let stamp = WidgetChallengeStampRecord(
            id: widget.id,
            chapterNumber: widget.chapter,
            earnedAt: Date(),
            readoutSnapshot: note
        )
        try? db.saveWidgetStamp(stamp)
        refreshState()
    }

    func recordStageTelemetry(_ telemetry: InteractiveStageTelemetry) {
        if latestStageTelemetry != telemetry {
            latestStageTelemetry = telemetry
        }
        if telemetry.goalReached, stageGoalReachedByChapter[telemetry.chapterNumber] != true {
            stageGoalReachedByChapter[telemetry.chapterNumber] = true
        }
    }

    func recordStageSnapshot(_ snapshot: StageSnapshotRecord) {
        if let existing = stageSnapshots.firstIndex(where: { $0.id == snapshot.id }) {
            stageSnapshots[existing] = snapshot
        } else {
            stageSnapshots.append(snapshot)
            if stageSnapshots.count > 12 {
                stageSnapshots.removeFirst(stageSnapshots.count - 12)
            }
        }
    }

    func saveStageSnapshotToJournal(_ snapshot: StageSnapshotRecord) {
        let now = Date()
        let widgetId = seedPack.widgets.first(where: { $0.chapter == snapshot.chapterNumber })?.id
        let entry = LabJournalEntryRecord(
            id: "journal-snap-\(snapshot.id)",
            title: snapshot.title,
            templateKind: "proof_log",
            paperStyle: "grid",
            linkedTopicCode: selectedTopicCode,
            linkedChapterNumber: snapshot.chapterNumber,
            linkedWidgetId: widgetId,
            cueColumnText: snapshot.title,
            bodyNotesText: snapshot.contextSentence,
            summaryText: snapshot.summary,
            hypothesisText: "",
            independentVarText: "",
            dependentVarText: "",
            controlVarsText: "",
            drawingData: nil,
            snapshotPNGData: snapshot.pngData,
            createdAt: now,
            updatedAt: now
        )
        saveJournalEntry(entry)
    }

    func openLab(with preset: StagePreset) {
        pendingStagePreset = preset
        selectedChapterNumber = preset.chapterNumber
        if let widget = seedPack.widgets.first(where: { $0.chapter == preset.chapterNumber }) {
            selectedWidgetId = widget.id
        }
        activeRoom = .labsAtlas
    }

    func openAtlasWidget(id widgetId: String, chapterNumber: Int? = nil) {
        pendingStagePreset = nil
        if let widget = seedPack.widgets.first(where: { $0.id == widgetId }) {
            selectedWidgetId = widget.id
            selectedChapterNumber = widget.chapter
        } else if let chapterNumber {
            selectedChapterNumber = chapterNumber
            if let widget = seedPack.widgets.first(where: { $0.chapter == chapterNumber }) {
                selectedWidgetId = widget.id
            }
        }
        activeRoom = .labsAtlas
    }

    /// Chapters Kymaia marked as "Still fuzzy" via the end-of-chapter pulse.
    var stillFuzzyChapters: [PatternedWorldChapter] {
        seedPack.chapters.filter { ch in
            calloutResponses[ChapterPulse.calloutId(for: ch.number)]?.responseText == ChapterPulse.stillFuzzy.rawValue
        }
    }

    func fuzzyReviewQueueResult(now: Date = .now, limit: Int = 2) -> FuzzyChapterReviewQueue.QueueResult {
        FuzzyChapterReviewQueue.dueItems(
            chapters: visiblePatternedWorldChapters,
            calloutResponses: calloutResponses,
            boards: WorkedExampleBoardCatalog.all,
            now: now,
            limit: limit
        )
    }

    func fuzzyReviewItems(now: Date = .now, limit: Int = 2) -> [FuzzyChapterReviewItem] {
        fuzzyReviewQueueResult(now: now, limit: limit).items
    }

    func recordFuzzyChapterRevisited(_ chapterNumber: Int, now: Date = .now) {
        let key = FuzzyChapterReviewQueue.revisitCalloutId(for: chapterNumber)
        let pulse = calloutResponses[ChapterPulse.calloutId(for: chapterNumber)]
        let existing = calloutResponses[key]
        // If the learner re-marked this chapter "Still fuzzy" after the previous revisit cycle,
        // reset the revisit count to 0 so the fresh cycle starts on the 1-day interval.
        let isFreshFuzzyCycle: Bool = {
            guard let pulse, let existing else { return false }
            return pulse.updatedAt > existing.updatedAt
        }()
        let current = isFreshFuzzyCycle ? 0 : (Int(existing?.responseText ?? "") ?? 0)
        saveFuzzyMetadataCallout(id: key, chapterNumber: chapterNumber, text: String(current + 1), now: now)
    }

    func markFuzzyChapterClearer(_ chapterNumber: Int) {
        saveCalloutResponse(
            calloutId: ChapterPulse.calloutId(for: chapterNumber),
            chapterNumber: chapterNumber,
            text: ChapterPulse.madeSense.rawValue,
            confidencePercent: ChapterPulse.madeSense.confidencePercent,
            isUnlockedOverride: true
        )
    }

    func snoozeFuzzyChapterForToday(_ chapterNumber: Int, now: Date = .now) {
        let key = FuzzyChapterReviewQueue.snoozeCalloutId(for: chapterNumber)
        saveFuzzyMetadataCallout(
            id: key,
            chapterNumber: chapterNumber,
            text: FuzzyChapterReviewQueue.dayKey(for: now),
            now: now
        )
    }

    private func saveFuzzyMetadataCallout(id: String, chapterNumber: Int, text: String, now: Date) {
        let record = CalloutResponseRecord(
            id: id,
            chapterNumber: chapterNumber,
            responseText: text,
            isUnlocked: true,
            updatedAt: now,
            thinkingWhileReading: "",
            confidencePercent: 50
        )
        do {
            try db.saveCalloutResponse(record)
        } catch {
            #if DEBUG
            print("[KymMaths] Failed to persist fuzzy review metadata \(id): \(error)")
            #endif
        }
        refreshState()
    }

    func boardAskClaraHandler(chapterInvariant: String?) -> @Sendable (String, BoardStepContext) async -> String? {
        { [weak self] question, step in
            guard let self else { return nil }
            return await self.askClaraAboutBoardStep(
                question: question,
                step: step,
                chapterInvariant: chapterInvariant
            )
        }
    }

    func askClaraAboutBoardStep(
        question: String,
        step: BoardStepContext,
        chapterInvariant: String?
    ) async -> String? {
        let trimmed = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        guard aiFeaturePolicy != .localOnly else { return nil }
        let systemInstruction = """
        You are Clara, a warm British English (en-GB) maths coach sitting beside a 12-year-old learner.
        Answer in 2 short plain sentences (max 35 words total). Use "maths", "brackets", "trapezium". No exclamation marks, no jargon.
        Board: \(step.boardTitle). Active Step \(step.stepIndex + 1) of \(step.stepCount): \(step.label).
        Math shown: \(step.plainMath). Step reason: \(step.plainReason). Say it back: \(step.sayBack).
        Chapter rule: \(chapterInvariant ?? "").
        """
        let context = AIRequestContext.learnerDialogue(
            feature: .chat,
            interaction: .tutoringDialogue,
            requestedStyle: requestedGuidanceStyle,
            learnerText: trimmed
        )
        guard let raw = try? await aiRouter.generateLearnerFacingText(
            prompt: "Learner asks about Step \(step.stepIndex + 1): \"\(trimmed)\"",
            systemInstruction: systemInstruction,
            provider: defaultAIProvider,
            model: nil,
            useGrounding: false,
            requestContext: context
        ) else {
            return nil
        }
        let cleaned = NarrationGuard.audit(raw, topic: step.boardTitle).sanitizedText
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? nil : cleaned
    }

    func markChapterRead(chapterNumber: Int, fraction: Double, incrementCounters: Bool = true) {
        let id = String(format: "ch%02d", chapterNumber)
        let current = readingProgressByChapter[chapterNumber]
        let delta = incrementCounters ? 1 : 0
        let record = ChapterReadingProgressRecord(
            id: id,
            chapterNumber: chapterNumber,
            readFraction: max(current?.readFraction ?? 0.0, min(1.0, fraction)),
            predictionsCompleted: (current?.predictionsCompleted ?? 0) + delta,
            checksCompleted: (current?.checksCompleted ?? 0) + delta,
            updatedAt: Date()
        )
        try? db.saveChapterReadingProgress(record)
        refreshState()
    }

    func saveJournalEntry(_ entry: LabJournalEntryRecord) {
        try? db.saveJournalEntry(entry)
        let findings = PropositionGraphEngine.extractFindings(fromJournalEntry: entry)
        let verdicts = PropositionGraphEngine.auditIdentities(
            extracted: findings.propositions,
            existingNodes: propositionNodes
        )
        let merged = PropositionGraphEngine.mergeFindings(
            sourceKind: "journal",
            sourceId: entry.id,
            findings: findings,
            verdicts: verdicts,
            existingNodes: propositionNodes,
            existingChains: derivationChains
        )
        try? db.replacePropositionGraph(nodes: merged.nodes, chains: merged.chains)
        refreshState()
    }

    func deleteJournalEntry(id: String) {
        try? db.deleteJournalEntry(id: id)
        refreshState()
    }

    func recordDiagramRecallAttempt(
        plate: DiagramRecallPlate,
        mode: String,
        correctCount: Int,
        selfScore: Int,
        drawingData: Data? = nil
    ) {
        let attempt = DiagramRecallAttemptRecord(
            id: UUID().uuidString,
            plateId: plate.id,
            mode: mode,
            correctCalloutsCount: correctCount,
            totalCalloutsCount: plate.callouts.count,
            drawingData: drawingData,
            selfScore: selfScore,
            completedAt: Date()
        )
        try? db.saveDiagramAttempt(attempt)
        refreshState()
    }

    func saveScratchpad(
        questionId: String,
        attemptNumber: Int = 1,
        paperStyle: String,
        stampKind: String?,
        drawingData: Data,
        previewPNGData: Data,
        strokeCount: Int
    ) {
        let record = ScratchpadRecord(
            id: "\(questionId)::attempt::\(attemptNumber)",
            questionId: questionId,
            attemptNumber: attemptNumber,
            paperStyle: paperStyle,
            stampKind: stampKind,
            drawingData: drawingData,
            previewPNGData: previewPNGData,
            strokeCount: strokeCount,
            updatedAt: Date()
        )
        try? db.saveScratchpad(record)
    }

    func loadScratchpad(questionId: String) -> ScratchpadRecord? {
        try? db.fetchLatestScratchpad(forQuestionId: questionId)
    }

    func saveCalloutResponse(
        calloutId: String,
        chapterNumber: Int,
        text: String,
        thinkingWhileReading: String = "",
        confidencePercent: Int = 75,
        isUnlockedOverride: Bool? = nil
    ) {
        let unlocked = isUnlockedOverride ?? !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let record = CalloutResponseRecord(
            id: calloutId,
            chapterNumber: chapterNumber,
            responseText: text,
            isUnlocked: unlocked,
            updatedAt: Date(),
            thinkingWhileReading: thinkingWhileReading,
            confidencePercent: confidencePercent
        )
        try? db.saveCalloutResponse(record)
        refreshState()
    }

    func addDeadline(title: String, unitNumbersCSV: String, dueAt: Date, kind: String, notes: String) {
        let record = SchoolDeadlineRecord(
            id: "deadline-\(UUID().uuidString.prefix(8))",
            title: title,
            unitNumbersCSV: unitNumbersCSV,
            dueAt: dueAt,
            kind: kind,
            notes: notes
        )
        try? db.saveDeadline(record)
        refreshState()
    }

    func deleteDeadline(id: String) {
        try? db.deleteDeadline(id: id)
        refreshState()
    }

    func saveCapturedTextbookPage(topicId: String, bookType: String, pageNumber: Int, ocrText: String) {
        let record = CapturedTextbookPageRecord(
            id: "page-\(topicId)-\(bookType)-\(pageNumber)",
            topicId: topicId,
            bookType: bookType,
            pageNumber: pageNumber,
            ocrText: ocrText,
            capturedAt: Date()
        )
        try? db.saveCapturedPage(record)
        refreshState()
    }

    // MARK: - Constitutional AI Mentor & Safety Guardrails (Ported from ../kym_tutor)

    func sendMentorMessage(
        _ rawText: String,
        activeQuestion: SchoolMathsQuestion? = nil,
        learnerDraft: String = ""
    ) async {
        let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let resolvedStyle = MotivationalDialoguePolicy.resolvedStyle(
            requested: requestedGuidanceStyle,
            learnerText: trimmed
        )
        let supportMode = MotivationalDialoguePolicy.supportMode(
            for: resolvedStyle,
            learnerText: trimmed
        )

        // 1. On-device Child-Safety Crisis Gate (never sends crisis text to an AI provider)
        if let concern = safetyService.scan(trimmed) {
            lastSafetyConcern = concern
            mentorTurns.append(
                MathsMentorTurn(
                    role: "learner",
                    text: trimmed,
                    personaId: selectedSoulId,
                    guidanceStyle: resolvedStyle,
                    supportMode: supportMode,
                    understandingPhase: currentUnderstandingPhase,
                    blockedBySafetyCategory: concern.category.rawValue
                )
            )
            let safeMessage = safetyService.supportiveResponse(for: concern)
            safetyService.escalate(concern, channel: "maths_coach")
            mentorTurns.append(
                MathsMentorTurn(
                    role: "safety",
                    text: safeMessage,
                    personaId: selectedSoulId,
                    guidanceStyle: resolvedStyle,
                    supportMode: supportMode,
                    understandingPhase: currentUnderstandingPhase,
                    blockedBySafetyCategory: concern.category.rawValue
                )
            )
            return
        }

        // 2. Append learner turn and advance 4-phase understanding conservatively
        learnerTurnCount += 1
        currentUnderstandingPhase = QuestionTutoringPhasePolicy.phase(
            afterTurn: trimmed,
            learnerTurnCount: learnerTurnCount,
            current: currentUnderstandingPhase
        )
        mentorTurns.append(
            MathsMentorTurn(
                role: "learner",
                text: trimmed,
                personaId: selectedSoulId,
                guidanceStyle: resolvedStyle,
                supportMode: supportMode,
                understandingPhase: currentUnderstandingPhase
            )
        )

        // 3. Ground with the offline knowledge base (LIKE search) + contextual Maths brief + Soul Document + Constitution
        let kbResults = (try? db.searchKnowledgeBase(query: trimmed)) ?? (chapters: [], topics: [])
        let knowledgeContext: String
        if let topTopic = kbResults.topics.first {
            knowledgeContext = "Grounded in OUP Topic \(topTopic.code) \(topTopic.title) (p. \(topTopic.learnersBookPage)): \(topTopic.summary)"
        } else if let topCh = kbResults.chapters.first {
            knowledgeContext = "Grounded in Patterned World Ch \(topCh.chapterNumber) \(topCh.title): \(topCh.hookSummary) · Formula: \(topCh.formulaDisplay)"
        } else {
            knowledgeContext = "Grounded in \(selectedChapter.title) (\(selectedUnit.title)): \(selectedChapter.intuitionToFormula.concreteAction) → \(selectedChapter.intuitionToFormula.formulaDisplay)"
        }

        let liveStageSummary: String? = latestStageTelemetry.map { t in
            "Ch \(t.chapterNumber) (\(t.mode)): \(t.voicing.context) [\(t.readoutPlain)]"
        }
        let liveBrief = MathLiveTutorContext.brief(
            chapterTitle: selectedChapter.title,
            questionId: activeQuestion?.id,
            questionPrompt: activeQuestion?.prompt,
            workedSteps: activeQuestion.map { [$0.workedExample] } ?? [],
            learnerDraft: learnerDraft,
            hasSharedHandwriting: didShareScratchpadWithCoach,
            liveStageContext: liveStageSummary
        )

        let requestContext = AIRequestContext.learnerDialogue(
            feature: activeQuestion != nil ? .questionTutor : .chat,
            interaction: .tutoringDialogue,
            requestedStyle: requestedGuidanceStyle,
            learnerText: trimmed
        )

        let systemInstruction = PromptSegmentComposer.composeSystemInstruction(
            role: activeQuestion != nil ? .practice : activeMentorRole,
            soul: activeSoul,
            guidanceStyle: resolvedStyle,
            switches: promptSegmentSwitches,
            extraContext: liveBrief
        )
        let compositePrompt = "Learner question: \"\(trimmed)\"\n\nCurriculum grounding:\n\(knowledgeContext)"

        let rawReplyText = (try? await aiRouter.generateLearnerFacingText(
            prompt: compositePrompt,
            systemInstruction: systemInstruction,
            provider: defaultAIProvider,
            model: nil,
            useGrounding: true,
            requestContext: requestContext
        )) ?? DevelopmentalResponseValidator.safeFallback
        let replyText = NarrationGuard.audit(rawReplyText, topic: selectedChapter.title).sanitizedText

        mentorTurns.append(
            MathsMentorTurn(
                role: "mentor",
                text: replyText,
                personaId: selectedSoulId,
                guidanceStyle: resolvedStyle,
                supportMode: supportMode,
                understandingPhase: currentUnderstandingPhase
            )
        )
    }

    func shareScratchpadWithCoach(pngData: Data, activeQuestion: SchoolMathsQuestion? = nil) async {
        didShareScratchpadWithCoach = true
        let fallbackQuestion = activeQuestion ?? seedPack.schoolQuestions[0]
        latestAnnotatedScratchpadCanvas = LearnerScratchpadAnnotator.annotateScratchpad(
            pngData: pngData,
            question: fallbackQuestion
        )
        let image = MultimodalImage(data: pngData, mimeType: "image/png")
        let systemInstruction = activeSoul.toSystemInstruction()
        let reply = (try? await aiRouter.generateLearnerFacingFromImage(
            prompt: "The learner explicitly shared her saved working for the current Maths question (\(activeQuestion?.id ?? "scratchpad")). Ask her to confirm any ambiguous handwriting; this is not a submitted final answer.",
            images: [image],
            systemInstruction: systemInstruction,
            requestContext: .questionTutor
        )) ?? "Your saved working was shared with Coach (processed locally on-device)."

        mentorTurns.append(
            MathsMentorTurn(
                role: "mentor",
                text: reply,
                personaId: selectedSoulId,
                guidanceStyle: requestedGuidanceStyle,
                supportMode: .standard,
                understandingPhase: currentUnderstandingPhase
            )
        )
    }

    // MARK: - Deep Link Routing (kymmaths://)

    func openDeepLink(_ url: URL) {
        guard url.scheme == "kymmaths" else { return }
        let host = url.host() ?? ""
        let pathParts = url.pathComponents.filter { $0 != "/" }
        deepLinkTail = Array(pathParts.dropFirst())

        switch host {
        case "today":
            activeRoom = .today
            deepLinkTail = pathParts
            if pathParts.first == "flow" { showDailyFlowSheet = true }
        case "school":
            activeRoom = .schoolMaths
            if let first = pathParts.first, let unitNum = Int(first) {
                selectedUnitNumber = unitNum
            }
        case "proof":
            // `proof/3` opens the first question of unit 3 in the proof studio, over whichever room is open.
            if let first = pathParts.first, let unitNum = Int(first) {
                activePracticeQuestion = questions(forUnit: unitNum).first
            }
        case "chapter":
            activeRoom = .patternedWorld
            if let first = pathParts.first, let chNum = Int(first) {
                selectedChapterNumber = chNum
            }
        case "widget":
            activeRoom = .labsAtlas
            if let first = pathParts.first {
                selectedWidgetId = first
            }
        case "polya":
            activeRoom = .polyaFluency
        case "journal":
            activeRoom = .mathsJournal
        case "coach":
            activeRoom = .coach
        case "euclid":
            // `euclid`, `euclid/I.10`, `euclid/order:I.10`, `euclid/motif:M1` or `euclid/quadrilateral`.
            switch pathParts.first {
            case nil: activeRoom = .euclidWorkshop
            case "quadrilateral": openEuclid(.quadrilateral)
            case let order? where order.hasPrefix("order:"): openEuclid(.stepOrder(PropositionID(String(order.dropFirst(6)))))
            case let motif? where motif.hasPrefix("motif:"): openEuclid(.motif(MotifID(String(motif.dropFirst(6)))))
            case let id?: openEuclid(.board(PropositionID(id)))
            }
        case "deadlines":
            showCalendarSheet = true
        case "settings":
            showSettingsSheet = true
        case "gallery":
            showPatternedGallery = true
        case "concept":
            if let id = pathParts.first { deepLinkedConcept = ConceptRequest(id: id) }
        default:
            break
        }
    }
}
