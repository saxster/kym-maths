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

    private static let fallback: [WorkedExampleBoardDescriptor] = [
        WorkedExampleBoardDescriptor(
            id: "ch01-directed",
            chapter: 1,
            sectionCode: "1.1",
            kind: .example,
            title: "Work out (−4) × 6 ÷ (−3)",
            volumeModule: "./vol1.js",
            schoolTopicCodes: ["1.1", "1.2"]
        ),
        WorkedExampleBoardDescriptor(
            id: "ch01-primes",
            chapter: 1,
            sectionCode: "1.2",
            kind: .example,
            title: "Write 84 as a product of prime factors",
            volumeModule: "./vol1.js",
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
}

enum WorkedExampleBoardBridge {
    static func schemeURL(for board: WorkedExampleBoardDescriptor, isDark: Bool) -> URL? {
        var components = URLComponents()
        components.scheme = PatternedWorldBookSchemeHandler.scheme
        components.host = "book"
        components.path = "/" + board.relativePath.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        components.queryItems = [
            URLQueryItem(name: "board", value: board.id),
            URLQueryItem(name: "theme", value: isDark ? "dark" : "light"),
            URLQueryItem(name: "variant", value: board.kind == .mistake ? "micro" : "full"),
        ]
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

    static func bundledResourceExists(for board: WorkedExampleBoardDescriptor) -> Bool {
        guard let root = PatternedWorldWebStageBridge.resolveIndexURL()?.deletingLastPathComponent() else {
            return false
        }
        let target = root.appendingPathComponent(board.relativePath)
        return FileManager.default.fileExists(atPath: target.path)
    }
}

/// Inline disclosure button + auto-sizing offline Byrne board for `.example` ("Play the board")
/// and `.mistake` ("See why it breaks") steps, plus Practice Studio worked examples.
struct WorkedExampleBoardDisclosure: View {
    let board: WorkedExampleBoardDescriptor
    var onAssisted: ((String) -> Void)? = nil
    var onSpeakStep: ((String) -> Void)? = nil
    var onStopSpeaking: (() -> Void)? = nil

    @Environment(\.standardTheme) private var theme
    @State private var isExpanded = false
    @State private var readAloud = false
    @State private var contentHeight: CGFloat = 540

    private var openLabel: String {
        board.kind == .mistake ? "See why it breaks" : "Play the board"
    }

    private var closeLabel: String {
        board.kind == .mistake ? "Hide check" : "Hide the board"
    }

    private var hintLine: String {
        board.kind == .mistake
            ? "Try the tempting mistake and watch what goes wrong."
            : "Watch it step by step, or scrub back and forth."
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
                    onContentHeight: { nextHeight in
                        let floor: CGFloat = board.kind == .mistake ? 280 : 360
                        let clamped = min(max(nextHeight, floor), 1200)
                        if abs(clamped - contentHeight) >= 2 {
                            contentHeight = clamped
                        }
                    },
                    onAssisted: onAssisted,
                    onStepCaption: { caption in
                        if readAloud, !caption.isEmpty {
                            onSpeakStep?(caption)
                        }
                    }
                )
                .frame(height: contentHeight)
                .frame(maxWidth: .infinity)
            }
        }
        .onDisappear {
            if readAloud {
                readAloud = false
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
                onAssisted?("expand")
            } else if readAloud {
                readAloud = false
                onStopSpeaking?()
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
        } else if onSpeakStep != nil {
            PatternedChip(readAloud ? "Reading aloud" : "Read board aloud", isSelected: readAloud) {
                readAloud.toggle()
                if !readAloud {
                    onStopSpeaking?()
                }
            }
        }
    }
}

private final class WorkedExampleBoardCoordinator: NSObject, WKScriptMessageHandler {
    var onContentHeight: ((CGFloat) -> Void)?
    var onAssisted: ((String) -> Void)?
    var onStepCaption: ((String) -> Void)?
    var lastBoardID: String?
    var lastIsDark: Bool?

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let dict = message.body as? [String: Any] else { return }
        let type = (dict["type"] as? String) ?? ""
        Task { @MainActor in
            if type == "contentHeight", let h = dict["height"] as? Double {
                onContentHeight?(CGFloat(h))
            } else if type == "boardAssisted", let source = dict["source"] as? String {
                onAssisted?(source)
            } else if type == "boardStep", let caption = dict["plainCaption"] as? String {
                onStepCaption?(caption)
            }
        }
    }
}

@MainActor
private enum WorkedExampleBoardFactory {
    static func makeWebView(
        board: WorkedExampleBoardDescriptor,
        isDark: Bool,
        coordinator: WorkedExampleBoardCoordinator
    ) -> WKWebView {
        let config = WKWebViewConfiguration()
        if config.urlSchemeHandler(forURLScheme: PatternedWorldBookSchemeHandler.scheme) == nil {
            config.setURLSchemeHandler(PatternedWorldBookSchemeHandler(), forURLScheme: PatternedWorldBookSchemeHandler.scheme)
        }
        config.userContentController.add(coordinator, name: "kymmathsBridge")
        config.userContentController.addUserScript(
            WKUserScript(
                source: WorkedExampleBoardBridge.themeScript(isDark: isDark),
                injectionTime: .atDocumentStart,
                forMainFrameOnly: true
            )
        )
        let webView = WKWebView(frame: .zero, configuration: config)
        coordinator.lastBoardID = board.id
        coordinator.lastIsDark = isDark
        if let url = WorkedExampleBoardBridge.schemeURL(for: board, isDark: isDark) {
            webView.load(URLRequest(url: url))
        }
        return webView
    }

    static func sync(
        _ webView: WKWebView,
        board: WorkedExampleBoardDescriptor,
        isDark: Bool,
        coordinator: WorkedExampleBoardCoordinator
    ) {
        if coordinator.lastBoardID != board.id {
            coordinator.lastBoardID = board.id
            coordinator.lastIsDark = isDark
            if let url = WorkedExampleBoardBridge.schemeURL(for: board, isDark: isDark) {
                webView.load(URLRequest(url: url))
            }
            return
        }
        if coordinator.lastIsDark != isDark {
            coordinator.lastIsDark = isDark
            webView.evaluateJavaScript(WorkedExampleBoardBridge.themeScript(isDark: isDark), completionHandler: nil)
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
    var onContentHeight: ((CGFloat) -> Void)?
    var onAssisted: ((String) -> Void)?
    var onStepCaption: ((String) -> Void)?

    func makeCoordinator() -> WorkedExampleBoardCoordinator {
        WorkedExampleBoardCoordinator()
    }

    func makeNSView(context: Context) -> WKWebView {
        context.coordinator.onContentHeight = onContentHeight
        context.coordinator.onAssisted = onAssisted
        context.coordinator.onStepCaption = onStepCaption
        let webView = WorkedExampleBoardFactory.makeWebView(board: board, isDark: isDark, coordinator: context.coordinator)
        webView.setValue(false, forKey: "drawsBackground")
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        context.coordinator.onContentHeight = onContentHeight
        context.coordinator.onAssisted = onAssisted
        context.coordinator.onStepCaption = onStepCaption
        WorkedExampleBoardFactory.sync(webView, board: board, isDark: isDark, coordinator: context.coordinator)
    }

    static func dismantleNSView(_ webView: WKWebView, coordinator: WorkedExampleBoardCoordinator) {
        coordinator.onContentHeight = nil
        coordinator.onAssisted = nil
        coordinator.onStepCaption = nil
        WorkedExampleBoardFactory.teardown(webView)
    }
}
#else
private struct WorkedExampleBoardWebView: UIViewRepresentable {
    let board: WorkedExampleBoardDescriptor
    let isDark: Bool
    var onContentHeight: ((CGFloat) -> Void)?
    var onAssisted: ((String) -> Void)?
    var onStepCaption: ((String) -> Void)?

    func makeCoordinator() -> WorkedExampleBoardCoordinator {
        WorkedExampleBoardCoordinator()
    }

    func makeUIView(context: Context) -> WKWebView {
        context.coordinator.onContentHeight = onContentHeight
        context.coordinator.onAssisted = onAssisted
        context.coordinator.onStepCaption = onStepCaption
        let webView = WorkedExampleBoardFactory.makeWebView(board: board, isDark: isDark, coordinator: context.coordinator)
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.isScrollEnabled = false
        webView.scrollView.bounces = false
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        context.coordinator.onContentHeight = onContentHeight
        context.coordinator.onAssisted = onAssisted
        context.coordinator.onStepCaption = onStepCaption
        WorkedExampleBoardFactory.sync(webView, board: board, isDark: isDark, coordinator: context.coordinator)
    }

    static func dismantleUIView(_ webView: WKWebView, coordinator: WorkedExampleBoardCoordinator) {
        coordinator.onContentHeight = nil
        coordinator.onAssisted = nil
        coordinator.onStepCaption = nil
        WorkedExampleBoardFactory.teardown(webView)
    }
}
#endif
