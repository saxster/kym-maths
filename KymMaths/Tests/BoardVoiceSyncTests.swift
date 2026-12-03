import XCTest
@testable import KymMaths

@MainActor
final class BoardVoiceSyncTests: XCTestCase {
    private func sampleStep(
        index: Int = 0,
        label: String = "Flip the sign",
        waitingForPredict: Bool = false,
        predictPrompt: String = ""
    ) -> BoardStepContext {
        BoardStepContext(
            boardId: "ch05-inequality-flip",
            boardTitle: "Why −2x < 6 flips to x > −3",
            stepIndex: index,
            stepCount: 3,
            label: label,
            plainMath: "-2x < 6 gives x > -3",
            plainReason: "Dividing by a negative reverses order on the number line.",
            plainCaption: "Dividing both sides by minus two turns the inequality round.",
            sayBack: "Multiplying or dividing an inequality by a negative flips its sign.",
            kind: waitingForPredict ? "predict-gate" : "step",
            waitingForPredict: waitingForPredict,
            predictPrompt: predictPrompt,
            variantIndex: 0
        )
    }

    func testNarratorFiresOnFinishedOnlyOnNaturalFinishNeverOnCancelOrStop() {
        let narrator = ChapterAudioNarrator(allowsHardwareSpeech: false)
        var finishedCount = 0

        narrator.speak(text: "Step one.", onFinished: { finishedCount += 1 })
        XCTAssertTrue(narrator.isSpeaking)
        narrator.handleUtteranceDidFinish()
        XCTAssertEqual(finishedCount, 1)
        XCTAssertFalse(narrator.isSpeaking)

        // Cancel must NOT trigger onFinished
        narrator.speak(text: "Step two.", onFinished: { finishedCount += 1 })
        narrator.handleUtteranceDidCancel()
        XCTAssertEqual(finishedCount, 1)
        XCTAssertFalse(narrator.isSpeaking)

        // Explicit stop must NOT trigger onFinished
        narrator.speak(text: "Step three.", onFinished: { finishedCount += 1 })
        narrator.stop()
        XCTAssertEqual(finishedCount, 1)
    }

    func testMultiBoardPreemptionStopsPreviousBoardCleanly() {
        let narrator = ChapterAudioNarrator(allowsHardwareSpeech: false)
        let boardA = WorkedExampleBoardVoiceController(boardId: "ch01-directed", advanceDelayNanoseconds: 0)
        let boardB = WorkedExampleBoardVoiceController(boardId: "ch01-directed-trap", advanceDelayNanoseconds: 0)
        var jsA: [String] = []
        var jsB: [String] = []
        boardA.onEvaluateJS = { jsA.append($0) }
        boardB.onEvaluateJS = { jsB.append($0) }

        boardA.toggleVoiceSync(narrator: narrator)
        XCTAssertTrue(boardA.isVoiceSyncEnabled)
        XCTAssertEqual(narrator.activeOwnerID, boardA.ownerID)

        // Activating Board B must preempt Board A immediately
        boardB.toggleVoiceSync(narrator: narrator)
        XCTAssertFalse(boardA.isVoiceSyncEnabled)
        XCTAssertFalse(boardA.isBoardPlaying)
        XCTAssertTrue(jsA.last?.contains("setBoardVoiceSync(false)") == true)
        XCTAssertTrue(boardB.isVoiceSyncEnabled)
        XCTAssertEqual(narrator.activeOwnerID, boardB.ownerID)
        XCTAssertTrue(jsB.last?.contains("setBoardVoiceSync(true)") == true)
    }

    func testSyncedVoiceControllerAutoAdvancesOnNaturalFinishAndRespectsPredictGate() async {
        let narrator = ChapterAudioNarrator(allowsHardwareSpeech: false)
        let ctrl = WorkedExampleBoardVoiceController(boardId: "ch05-inequality-flip", advanceDelayNanoseconds: 0)
        var evaluated: [String] = []
        ctrl.onEvaluateJS = { evaluated.append($0) }

        ctrl.toggleVoiceSync(narrator: narrator)
        ctrl.handleStepChanged(sampleStep(index: 0, waitingForPredict: false))
        narrator.handleUtteranceDidFinish()
        await ctrl.waitForPendingVoiceAdvance()

        XCTAssertTrue(evaluated.contains { $0.contains("boardAdvanceFromVoice()") })

        // On an unanswered predict-gate, finishing the prompt utterance must HOLD (not auto-advance)
        evaluated.removeAll()
        ctrl.handleStepChanged(sampleStep(index: 1, waitingForPredict: true, predictPrompt: "Will the sign flip?"))
        XCTAssertTrue(narrator.lastSpokenText.contains("Will the sign flip?"))
        narrator.handleUtteranceDidFinish()
        await ctrl.waitForPendingVoiceAdvance()
        XCTAssertFalse(evaluated.contains { $0.contains("boardAdvanceFromVoice()") })

        // Answering the gate speaks feedback, then natural finish advances into the reveal
        ctrl.handlePredictAnswered(skipped: false, feedbackPlain: "Spot on, dividing by a negative reverses the line.")
        narrator.handleUtteranceDidFinish()
        await ctrl.waitForPendingVoiceAdvance()
        XCTAssertTrue(evaluated.contains { $0.contains("boardAdvanceFromVoice()") })

        // Speed sync
        ctrl.handleSpeedChanged(1.25)
        XCTAssertEqual(narrator.playbackSpeedMultiplier, 1.25, accuracy: 0.001)
    }

    func testOfflineAskClaraInterrogationGroundedInActiveStep() async throws {
        let ctrl = WorkedExampleBoardVoiceController(boardId: "ch05-inequality-flip", advanceDelayNanoseconds: 0)
        ctrl.handleStepChanged(sampleStep(index: 1, label: "Divide by −2"))
        ctrl.openInterrogation()
        XCTAssertTrue(ctrl.isAskingClara)

        await ctrl.submitInterrogation(
            question: "Why does Step 2 work?",
            chapterInvariant: "Doing the same to both sides keeps the relationship true.",
            onAskAI: nil
        )
        let reply = try XCTUnwrap(ctrl.claraReply)
        XCTAssertTrue(reply.contains("Step 2"))
        XCTAssertTrue(reply.contains("Dividing by a negative"))
    }
}
