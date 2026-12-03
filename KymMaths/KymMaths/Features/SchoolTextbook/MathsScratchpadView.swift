import SwiftUI
#if canImport(PencilKit) && os(iOS)
import PencilKit
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

// MARK: - Scratchpad: paper, drawing stamps, PencilKit ink & v2 persistent working for one question

enum MathsScratchpadStamp: String, CaseIterable, Identifiable, Sendable {
    case singaporeBar = "singapore_bar"
    case numberLine = "number_line"
    case cartesianAxes = "cartesian_axes"
    case unitCircle = "unit_circle"
    case venn2Set = "venn_2set"
    case primeTree = "prime_tree"
    case truthTable = "truth_table"
    case matrixGrid = "matrix_grid"
    case doubleNumberLine = "double_number_line"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .singaporeBar: return "Bar model"
        case .cartesianAxes: return "Axes"
        case .unitCircle: return "Unit circle"
        case .venn2Set: return "Venn"
        case .primeTree: return "Factor tree"
        case .truthTable: return "Truth table"
        case .matrixGrid: return "2×2 matrix"
        case .numberLine: return "Number line"
        case .doubleNumberLine: return "Double line"
        }
    }

    /// One line under the paper that says how to use the stamp.
    var hint: String {
        switch self {
        case .singaporeBar: return "Bar model: equal boxes are equal units. Find one unit first."
        case .cartesianAxes: return "Axes: the origin is (0, 0). Gradient m = Δy ÷ Δx, and y = mx + c."
        case .unitCircle: return "Unit circle: P = (cos θ, sin θ), cos²θ + sin²θ = 1, and π rad = 180°."
        case .venn2Set: return "Venn: |A ∪ B| = |A| + |B| − |A ∩ B|. The HCF sits in the overlap."
        case .primeTree: return "Factor tree: split until every branch ends in a prime: 2, 3, 5, 7, 11…"
        case .truthTable: return "Truth table: P | Q | P ∧ Q | P ∨ Q, one row for each case."
        case .matrixGrid: return "2×2 matrix: det = ad − bc, and the trace is a + d."
        case .numberLine: return "Number line: an open ○ for < and >, a filled ● for ≤ and ≥."
        case .doubleNumberLine: return "Double number line: line up 0 on both rails. Scale both rails by the same factor to find 1 unit."
        }
    }
}

/// The colours a reader can write in: ink, or one of Byrne's three for the maths.
enum ScratchInk: String, CaseIterable, Identifiable, Sendable {
    case ink, red, yellow, blue

    var id: String { rawValue }

    var name: String {
        switch self {
        case .ink: "Ink"
        case .red: "Red, for what moves"
        case .yellow: "Yellow, for what stays"
        case .blue: "Blue, for what is given"
        }
    }

    func color(_ theme: StandardTheme) -> Color {
        switch self {
        case .ink: theme.ink
        case .red: theme.patterned.color(.moves)
        case .yellow: theme.patterned.color(.stays)
        case .blue: theme.patterned.color(.given)
        }
    }
}

struct ScratchStroke: Equatable, Sendable {
    var points: [CGPoint]
    var ink: ScratchInk
}

struct SerializedScratchStroke: Codable, Equatable, Sendable {
    var points: [[Double]]
    var ink: String

    init(stroke: ScratchStroke) {
        self.points = stroke.points.map { [Double($0.x), Double($0.y)] }
        self.ink = stroke.ink.rawValue
    }

    func toScratchStroke() -> ScratchStroke? {
        let pts = points.compactMap { pair -> CGPoint? in
            guard pair.count == 2 else { return nil }
            return CGPoint(x: pair[0], y: pair[1])
        }
        guard pts.count >= 2 else { return nil }
        return ScratchStroke(points: pts, ink: ScratchInk(rawValue: ink) ?? .ink)
    }
}

/// Backwards-compatible v2 persistence envelope stored inside `ScratchpadRecord.drawingData`
/// (zero SQLite migration). Legacy v1 UTF-8 plain text decodes cleanly into `notes`.
struct ScratchpadPayload: Codable, Equatable, Sendable {
    var version: Int = 2
    var notes: String
    var pkDrawingBase64: String?
    var macStrokes: [SerializedScratchStroke]?
    var canvasWidth: Double? = nil
    var canvasHeight: Double? = nil

    static func decode(from data: Data) -> ScratchpadPayload {
        if let decoded = try? JSONDecoder().decode(ScratchpadPayload.self, from: data),
           decoded.version >= 2 {
            return decoded
        }
        let legacyText = String(data: data, encoding: .utf8) ?? ""
        return ScratchpadPayload(version: 2, notes: legacyText, pkDrawingBase64: nil, macStrokes: nil)
    }

    func encode() -> Data {
        (try? JSONEncoder().encode(self)) ?? Data(notes.utf8)
    }
}

/// Renders a crisp composite PNG (`1000 × 640`) of paper + stamp + drawings + notes
/// so saved scratchpads can be shared directly with Coach (`MathsCoachView`).
@MainActor
enum ScratchpadPreviewRenderer {
    static func renderPNG(
        paperStyle: String,
        stamp: MathsScratchpadStamp?,
        notes: String,
        inkStrokes: [ScratchStroke],
        pkDrawingData: Data? = nil,
        sourceCanvasSize: CGSize? = nil,
        size: CGSize = CGSize(width: 1000, height: 640)
    ) -> Data {
        let preview = ZStack(alignment: .topLeading) {
            ScratchPaper(
                style: paperStyle,
                line: StandardTheme.parchment.hairline(),
                accent: StandardTheme.parchment.brass.opacity(0.45)
            )
            MathsStampBlueprintCanvas(
                stamp: stamp,
                inkStrokes: inkStrokes,
                activeInkStroke: [],
                activeInk: .ink
            )
            #if canImport(PencilKit) && os(iOS)
            if let pkDrawingData, let drawing = try? PKDrawing(data: pkDrawingData), !drawing.strokes.isEmpty {
                let captureRect: CGRect = {
                    if let sourceCanvasSize, sourceCanvasSize.width >= 100, sourceCanvasSize.height >= 100 {
                        return CGRect(origin: .zero, size: sourceCanvasSize)
                    }
                    let bounds = drawing.bounds
                    return CGRect(
                        x: 0,
                        y: 0,
                        width: max(bounds.maxX + 24, size.width),
                        height: max(bounds.maxY + 24, size.height)
                    )
                }()
                let uiImg = drawing.image(from: captureRect, scale: 2.0)
                Image(uiImage: uiImg)
                    .resizable()
                    .scaledToFit()
                    .frame(width: size.width, height: size.height, alignment: .topLeading)
            }
            #endif
            if !notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(notes)
                    .patternedType(.hand)
                    .foregroundStyle(StandardTheme.parchment.ink)
                    .padding(.top, 52)
                    .padding(.horizontal, StandardSpacing.lg)
            }
        }
        .frame(width: size.width, height: size.height)
        .background(StandardTheme.parchment.surface)
        .environment(\.standardTheme, .parchment)
        .environment(\.dynamicTypeSize, .large)
        .environment(\.padScale, 1.0)

        let renderer = ImageRenderer(content: preview)
        renderer.scale = 1.0
        #if canImport(UIKit)
        return renderer.uiImage?.pngData() ?? Data()
        #elseif canImport(AppKit)
        guard let nsImage = renderer.nsImage,
              let tiff = nsImage.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:])
        else { return Data() }
        return png
        #else
        return Data()
        #endif
    }
}

struct MathsScratchpadView: View {
    let question: SchoolMathsQuestion
    @Bindable var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.standardTheme) private var theme
    @State private var sheetHeight: CGFloat = 0

    var body: some View {
        ScrollView {
            MathsScratchpadPanel(
                question: question,
                store: store,
                compactChrome: false,
                minPaperHeight: max(420, sheetHeight - 340),
                onClose: { dismiss() }
            )
            .padding(StandardSpacing.xl)
        }
        .readHeight($sheetHeight)
        .background(theme.bg)
    }
}

/// Reusable scratchpad panel used both inside the full-sheet `MathsScratchpadView`
/// and docked side-by-side beside Practice Studio on wide iPad layouts (`pageWidth >= 960`).
struct MathsScratchpadPanel: View {
    let question: SchoolMathsQuestion
    @Bindable var store: AppStore
    var compactChrome: Bool = false
    var minPaperHeight: CGFloat = 440
    var onClose: (() -> Void)? = nil

    @Environment(\.standardTheme) private var theme

    @State private var paperStyle: String = "grid"
    @State private var selectedStamp: MathsScratchpadStamp? = .singaporeBar
    @State private var textScratchNotes: String = ""
    @State private var savedStrokeCount: Int = 0
    @State private var isSketchMode: Bool = true
    @State private var isEraserActive: Bool = false
    @State private var pencilOnly: Bool = false
    @State private var inkStrokes: [ScratchStroke] = []
    @State private var activeInkStroke: [CGPoint] = []
    @State private var currentInk: ScratchInk = .ink
    @State private var pkDrawingData: Data? = nil
    @State private var pkUndoToken: Int = 0
    @State private var pkClearToken: Int = 0
    @State private var pkReloadToken: Int = 0
    @State private var paperWidth: CGFloat = 440
    @State private var showClearConfirm: Bool = false

    private static let paperStyles: [(id: String, title: String)] = [
        ("grid", "Grid"), ("dots", "Dots"), ("lined", "Lined"), ("blank", "Blank"), ("cornell", "Cornell"),
    ]

    private var hasInk: Bool {
        if !inkStrokes.isEmpty { return true }
        if let pkDrawingData, !pkDrawingData.isEmpty { return true }
        return false
    }

    var body: some View {
        VStack(alignment: .leading, spacing: compactChrome ? StandardSpacing.md : StandardSpacing.lg) {
            header
            paper
            stamps
            footer
        }
        .onAppear(perform: load)
        .onChange(of: question.id) { _, _ in
            load()
        }
        .confirmationDialog("Clear all drawings on this scratchpad?", isPresented: $showClearConfirm, titleVisibility: .visible) {
            Button("Clear drawings", role: .destructive) {
                inkStrokes.removeAll()
                activeInkStroke.removeAll()
                pkDrawingData = nil
                pkClearToken += 1
            }
            Button("Keep drawings", role: .cancel) {}
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .bottom, spacing: StandardSpacing.md) {
            VStack(alignment: .leading, spacing: StandardSpacing.xs) {
                Kicker("Scratchpad · Topic \(question.topicCode)")
                if !compactChrome {
                    Text("Think on paper")
                        .standardType(.display)
                        .foregroundStyle(theme.ink)
                        .accessibilityAddTraits(.isHeader)
                    Text(question.prompt)
                        .patternedType(.readingDefault)
                        .foregroundStyle(theme.mute(theme.ink))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(alignment: .trailing, spacing: StandardSpacing.xxs) {
                if !compactChrome {
                    Kicker("Paper", muted: true)
                }
                FlowLayout(spacing: StandardSpacing.xs) {
                    ForEach(Self.paperStyles, id: \.id) { style in
                        PatternedChip(style.title, isSelected: paperStyle == style.id) {
                            paperStyle = style.id
                        }
                    }
                }
                .frame(maxWidth: compactChrome ? 260 : 420)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .overlay(alignment: .topTrailing) {
            if let onClose {
                SheetCloseButton(action: onClose)
                    .offset(x: StandardSpacing.sm, y: compactChrome ? -StandardSpacing.xs : -StandardSpacing.lg)
            }
        }
    }

    // MARK: Paper

    private var paper: some View {
        ZStack(alignment: .topLeading) {
            ScratchPaper(style: paperStyle, line: theme.hairline(), accent: theme.brass.opacity(0.45))

            MathsStampBlueprintCanvas(
                stamp: selectedStamp,
                inkStrokes: inkStrokes,
                activeInkStroke: activeInkStroke,
                activeInk: currentInk
            )
            .allowsHitTesting(false)

            if isSketchMode {
                #if canImport(PencilKit) && os(iOS)
                MathsPencilKitCanvas(
                    questionId: question.id,
                    reloadToken: pkReloadToken,
                    drawingData: $pkDrawingData,
                    inkColor: currentInk.color(theme),
                    isEraserActive: $isEraserActive,
                    pencilOnly: pencilOnly,
                    undoToken: pkUndoToken,
                    clearToken: pkClearToken
                )
                .accessibilityLabel("Apple Pencil drawing area")
                #else
                Color.clear
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 2)
                            .onChanged { value in
                                activeInkStroke.append(value.location)
                            }
                            .onEnded { _ in
                                if activeInkStroke.count >= 2 {
                                    inkStrokes.append(ScratchStroke(points: activeInkStroke, ink: currentInk))
                                }
                                activeInkStroke.removeAll()
                            }
                    )
                    .accessibilityLabel("Drawing area")
                #endif
            } else {
                TextEditor(text: $textScratchNotes)
                    .scrollContentBackground(.hidden)
                    .patternedType(.hand)
                    .foregroundStyle(theme.ink)
                    .padding(.top, 64)
                    .padding(.horizontal, StandardSpacing.lg)
                    .accessibilityLabel("Your working")
            }
        }
        .frame(height: minPaperHeight)
        .readWidth($paperWidth)
        .background(theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: StandardRadius.xl, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: StandardRadius.xl, style: .continuous)
                .strokeBorder(theme.hairline(), lineWidth: 1)
        )
        .overlay(alignment: .topTrailing) { toolbar.padding(StandardSpacing.sm) }
        .overlay(alignment: .bottomLeading) {
            if let stamp = selectedStamp {
                Text(stamp.hint)
                    .standardType(.uiCaption)
                    .foregroundStyle(theme.mute(theme.ink))
                    .padding(StandardSpacing.md)
            }
        }
    }

    private var toolbar: some View {
        HStack(spacing: 0) {
            ToolIconButton(
                isSketchMode ? "Drawing. Switch to typing" : "Typing. Switch to drawing",
                systemImage: isSketchMode ? "pencil.tip" : "keyboard",
                isOn: isSketchMode
            ) {
                isSketchMode.toggle()
            }
            ForEach(ScratchInk.allCases) { ink in
                Button {
                    currentInk = ink
                    isEraserActive = false
                    isSketchMode = true
                } label: {
                    Circle()
                        .fill(ink.color(theme))
                        .frame(width: 18, height: 18)
                        .overlay(
                            Circle()
                                .strokeBorder(theme.ink, lineWidth: currentInk == ink && isSketchMode && !isEraserActive ? 2 : 0)
                                .padding(-4)
                        )
                        .frame(width: StandardAccessibility.touchTarget, height: StandardAccessibility.touchTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(ink.name)
                .accessibilityAddTraits(currentInk == ink && !isEraserActive ? .isSelected : [])
            }
            #if canImport(PencilKit) && os(iOS)
            ToolIconButton(
                isEraserActive ? "Eraser active. Switch to pen" : "Eraser",
                systemImage: "eraser",
                isOn: isEraserActive && isSketchMode
            ) {
                isSketchMode = true
                isEraserActive.toggle()
            }
            ToolIconButton(
                pencilOnly ? "Apple Pencil only (palm rejection on)" : "Allow finger and Apple Pencil",
                systemImage: pencilOnly ? "pencil.and.scribble" : "hand.draw",
                isOn: pencilOnly
            ) {
                pencilOnly.toggle()
            }
            #endif
            ToolIconButton("Undo the last line", systemImage: "arrow.uturn.backward") {
                #if canImport(PencilKit) && os(iOS)
                pkUndoToken += 1
                #else
                if !inkStrokes.isEmpty { inkStrokes.removeLast() }
                #endif
            }
            .disabled(!hasInk)
        }
        .padding(.horizontal, StandardSpacing.xs)
        .background(Capsule().fill(theme.surface))
        .overlay(Capsule().strokeBorder(theme.hairline(), lineWidth: 1))
    }

    // MARK: Stamps and saving

    private var stamps: some View {
        HStack(alignment: .center, spacing: StandardSpacing.sm) {
            Kicker("Stamps", muted: true)
            FlowLayout(spacing: StandardSpacing.xs) {
                ForEach(MathsScratchpadStamp.allCases) { stamp in
                    PatternedChip(stamp.title, isSelected: selectedStamp == stamp) {
                        selectedStamp = (selectedStamp == stamp) ? nil : stamp
                    }
                }
            }
        }
    }

    private var footer: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: StandardSpacing.sm) {
                footerNote
                footerActions
            }
            VStack(alignment: .leading, spacing: StandardSpacing.xs) {
                footerNote
                footerActions
            }
        }
    }

    private var footerNote: some View {
        Text(savedStrokeCount > 0
             ? "Saved. Your typed working and drawings stay with this question."
             : "Your typed working and drawings both save with this question for next time.")
            .standardType(.uiBody)
            .foregroundStyle(theme.mute(theme.ink))
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var footerActions: some View {
        HStack(spacing: StandardSpacing.xs) {
            Button("Clear ink") {
                showClearConfirm = true
            }
            .buttonStyle(OutlineButtonStyle())
            .disabled(!hasInk)

            if compactChrome {
                Button("Save working") {
                    save()
                }
                .buttonStyle(OutlineButtonStyle())
            } else {
                Button {
                    save()
                } label: {
                    HStack(spacing: StandardSpacing.xs) {
                        Text("Save working")
                        Image(systemName: "arrow.right")
                    }
                }
                .buttonStyle(InkButtonStyle())
            }
        }
    }

    private func save() {
        let serializedStrokes = inkStrokes.map(SerializedScratchStroke.init(stroke:))
        let canvasSize = CGSize(width: max(200, paperWidth), height: max(200, minPaperHeight))
        let payload = ScratchpadPayload(
            version: 2,
            notes: textScratchNotes,
            pkDrawingBase64: pkDrawingData?.base64EncodedString(),
            macStrokes: serializedStrokes.isEmpty ? nil : serializedStrokes,
            canvasWidth: Double(canvasSize.width),
            canvasHeight: Double(canvasSize.height)
        )
        let data = payload.encode()
        let previewPNG = ScratchpadPreviewRenderer.renderPNG(
            paperStyle: paperStyle,
            stamp: selectedStamp,
            notes: textScratchNotes,
            inkStrokes: inkStrokes,
            pkDrawingData: pkDrawingData,
            sourceCanvasSize: canvasSize
        )
        let totalCount = max(1, textScratchNotes.count + inkStrokes.count + (pkDrawingData == nil ? 0 : 1))
        store.saveScratchpad(
            questionId: question.id,
            paperStyle: paperStyle,
            stampKind: selectedStamp?.rawValue,
            drawingData: data,
            previewPNGData: previewPNG,
            strokeCount: totalCount
        )
        savedStrokeCount = totalCount
    }

    private func load() {
        paperStyle = store.defaultScratchpadPaperStyle
        selectedStamp = .singaporeBar
        inkStrokes = []
        activeInkStroke = []
        pkDrawingData = nil
        textScratchNotes = ""
        savedStrokeCount = 0

        if let existing = store.loadScratchpad(questionId: question.id) {
            let payload = ScratchpadPayload.decode(from: existing.drawingData)
            textScratchNotes = payload.notes
            paperStyle = existing.paperStyle
            selectedStamp = existing.stampKind.flatMap(MathsScratchpadStamp.init(rawValue:))
            if let b64 = payload.pkDrawingBase64, let raw = Data(base64Encoded: b64) {
                pkDrawingData = raw
            }
            if let savedStrokes = payload.macStrokes {
                inkStrokes = savedStrokes.compactMap { $0.toScratchStroke() }
            }
            savedStrokeCount = existing.strokeCount
        }
        pkReloadToken += 1
    }
}

#if canImport(PencilKit) && os(iOS)
private struct MathsPencilKitCanvas: UIViewRepresentable {
    let questionId: String
    let reloadToken: Int
    @Binding var drawingData: Data?
    let inkColor: Color
    @Binding var isEraserActive: Bool
    let pencilOnly: Bool
    let undoToken: Int
    let clearToken: Int

    func makeCoordinator() -> Coordinator {
        Coordinator(drawingData: $drawingData, isEraserActive: $isEraserActive)
    }

    func makeUIView(context: Context) -> PKCanvasView {
        let view = PKCanvasView()
        view.backgroundColor = .clear
        view.isOpaque = false
        view.drawingPolicy = pencilOnly ? .pencilOnly : .anyInput
        view.tool = makeTool()
        view.delegate = context.coordinator
        let interaction = UIPencilInteraction()
        interaction.delegate = context.coordinator
        view.addInteraction(interaction)
        applyStoredDrawing(to: view, context: context)
        context.coordinator.loadedQuestionId = questionId
        context.coordinator.lastReloadToken = reloadToken
        context.coordinator.lastUndoToken = undoToken
        context.coordinator.lastClearToken = clearToken
        return view
    }

    func updateUIView(_ uiView: PKCanvasView, context: Context) {
        uiView.drawingPolicy = pencilOnly ? .pencilOnly : .anyInput
        uiView.tool = makeTool()

        if context.coordinator.loadedQuestionId != questionId || context.coordinator.lastReloadToken != reloadToken {
            context.coordinator.loadedQuestionId = questionId
            context.coordinator.lastReloadToken = reloadToken
            context.coordinator.lastUndoToken = undoToken
            context.coordinator.lastClearToken = clearToken
            applyStoredDrawing(to: uiView, context: context)
            return
        }
        if context.coordinator.lastUndoToken != undoToken {
            context.coordinator.lastUndoToken = undoToken
            uiView.undoManager?.undo()
            return
        }
        if context.coordinator.lastClearToken != clearToken {
            context.coordinator.lastClearToken = clearToken
            context.coordinator.isProgrammaticUpdate = true
            uiView.drawing = PKDrawing()
            context.coordinator.isProgrammaticUpdate = false
            return
        }
    }

    private func applyStoredDrawing(to canvas: PKCanvasView, context: Context) {
        context.coordinator.isProgrammaticUpdate = true
        if let drawingData, let restored = try? PKDrawing(data: drawingData) {
            canvas.drawing = restored
        } else {
            canvas.drawing = PKDrawing()
        }
        context.coordinator.isProgrammaticUpdate = false
    }

    private func makeTool() -> PKTool {
        if isEraserActive {
            return PKEraserTool(.vector)
        }
        return PKInkingTool(.pen, color: UIColor(inkColor), width: 3.0)
    }

    final class Coordinator: NSObject, PKCanvasViewDelegate, UIPencilInteractionDelegate {
        @Binding var drawingData: Data?
        @Binding var isEraserActive: Bool
        var isProgrammaticUpdate = false
        var loadedQuestionId = ""
        var lastReloadToken = -1
        var lastUndoToken = 0
        var lastClearToken = 0

        init(drawingData: Binding<Data?>, isEraserActive: Binding<Bool>) {
            _drawingData = drawingData
            _isEraserActive = isEraserActive
        }

        func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
            guard !isProgrammaticUpdate else { return }
            let drawing = canvasView.drawing
            drawingData = drawing.strokes.isEmpty ? nil : drawing.dataRepresentation()
        }

        func pencilInteractionDidTap(_ interaction: UIPencilInteraction) {
            Task { @MainActor in
                isEraserActive.toggle()
            }
        }
    }
}
#endif

// MARK: - Paper

/// Ruled paper in the theme's hairline: grid, dots, lined, blank or Cornell.
private struct ScratchPaper: View {
    let style: String
    let line: Color
    let accent: Color

    var body: some View {
        Canvas { context, size in
            let step: CGFloat = 24
            switch style {
            case "grid":
                var path = Path()
                var x = step
                while x < size.width { path.move(to: CGPoint(x: x, y: 0)); path.addLine(to: CGPoint(x: x, y: size.height)); x += step }
                var y = step
                while y < size.height { path.move(to: CGPoint(x: 0, y: y)); path.addLine(to: CGPoint(x: size.width, y: y)); y += step }
                context.stroke(path, with: .color(line), lineWidth: 1)
            case "dots":
                var y = step
                while y < size.height {
                    var x = step
                    while x < size.width {
                        context.fill(Path(ellipseIn: CGRect(x: x - 1.25, y: y - 1.25, width: 2.5, height: 2.5)), with: .color(line.opacity(2.5)))
                        x += step
                    }
                    y += step
                }
            case "lined", "cornell":
                var path = Path()
                var y: CGFloat = 32
                while y < size.height { path.move(to: CGPoint(x: 0, y: y)); path.addLine(to: CGPoint(x: size.width, y: y)); y += 32 }
                context.stroke(path, with: .color(line), lineWidth: 1)
                let marginX = style == "cornell" ? size.width * 0.28 : 44
                var margin = Path()
                margin.move(to: CGPoint(x: marginX, y: 0)); margin.addLine(to: CGPoint(x: marginX, y: size.height))
                context.stroke(margin, with: .color(accent), lineWidth: 1)
            default:
                break
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Stamp figures, drawn in Byrne's colours, with the reader's ink on top

struct MathsStampBlueprintCanvas: View {
    let stamp: MathsScratchpadStamp?
    let inkStrokes: [ScratchStroke]
    let activeInkStroke: [CGPoint]
    let activeInk: ScratchInk

    @Environment(\.standardTheme) private var theme

    var body: some View {
        let palette = theme.patterned
        let cRed = palette.color(.moves)
        let cBlue = palette.color(.given)
        let cAmber = palette.color(.stays)
        let cGreen = palette.provenColor
        let inkColors = Dictionary(uniqueKeysWithValues: ScratchInk.allCases.map { ($0, $0.color(theme)) })

        Canvas { context, size in
            let w = size.width
            let h = size.height

            switch stamp {
            case nil:
                break

            case .singaporeBar?:
                let x0 = w * 0.46
                let uW = w * 0.085
                for i in 0..<5 {
                    let r = CGRect(x: x0 + CGFloat(i) * uW, y: h * 0.28, width: uW - 2, height: 34)
                    let col = i < 3 ? cRed : cAmber
                    context.fill(Path(roundedRect: r, cornerRadius: MathsFigureRadius.tile), with: .color(col.opacity(0.14)))
                    context.stroke(Path(roundedRect: r, cornerRadius: MathsFigureRadius.tile), with: .color(col.opacity(0.7)), lineWidth: 1.5)
                    context.draw(Text("1u").font(MathsFigureType.unitTile).foregroundStyle(col), at: CGPoint(x: r.midX, y: r.midY))
                }
                for i in 0..<3 {
                    let r = CGRect(x: x0 + CGFloat(i) * uW, y: h * 0.56, width: uW - 2, height: 34)
                    context.fill(Path(roundedRect: r, cornerRadius: MathsFigureRadius.tile), with: .color(cBlue.opacity(0.14)))
                    context.stroke(Path(roundedRect: r, cornerRadius: MathsFigureRadius.tile), with: .color(cBlue.opacity(0.7)), lineWidth: 1.5)
                    context.draw(Text("1u").font(MathsFigureType.unitTile).foregroundStyle(cBlue), at: CGPoint(x: r.midX, y: r.midY))
                }

            case .cartesianAxes?:
                let ox = w * 0.68, oy = h * 0.56
                var axes = Path()
                axes.move(to: CGPoint(x: w * 0.44, y: oy)); axes.addLine(to: CGPoint(x: w * 0.94, y: oy))
                axes.move(to: CGPoint(x: ox, y: h * 0.16)); axes.addLine(to: CGPoint(x: ox, y: h * 0.90))
                context.stroke(axes, with: .color(cBlue.opacity(0.6)), lineWidth: 1.8)
                var line = Path()
                line.move(to: CGPoint(x: w * 0.50, y: h * 0.80)); line.addLine(to: CGPoint(x: w * 0.88, y: h * 0.24))
                context.stroke(line, with: .color(cRed.opacity(0.6)), style: StrokeStyle(lineWidth: 1.8, dash: [5, 3]))

            case .unitCircle?:
                let cx = w * 0.70, cy = h * 0.56, r = min(w, h) * 0.30
                let cRect = CGRect(x: cx - r, y: cy - r, width: 2 * r, height: 2 * r)
                context.stroke(Path(ellipseIn: cRect), with: .color(cBlue.opacity(0.6)), lineWidth: 1.8)
                let px = cx + r * cos(.pi / 5), py = cy - r * sin(.pi / 5)
                var tri = Path()
                tri.move(to: CGPoint(x: cx, y: cy)); tri.addLine(to: CGPoint(x: px, y: cy)); tri.addLine(to: CGPoint(x: px, y: py)); tri.closeSubpath()
                context.fill(tri, with: .color(cRed.opacity(0.12)))
                context.stroke(tri, with: .color(cRed.opacity(0.7)), lineWidth: 1.8)

            case .venn2Set?:
                let r = min(w, h) * 0.25
                let cA = CGRect(x: w * 0.62 - r, y: h * 0.55 - r, width: 2 * r, height: 2 * r)
                let cB = CGRect(x: w * 0.76 - r, y: h * 0.55 - r, width: 2 * r, height: 2 * r)
                context.fill(Path(ellipseIn: cA), with: .color(cRed.opacity(0.10)))
                context.fill(Path(ellipseIn: cB), with: .color(cBlue.opacity(0.10)))
                context.stroke(Path(ellipseIn: cA), with: .color(cRed.opacity(0.7)), lineWidth: 1.8)
                context.stroke(Path(ellipseIn: cB), with: .color(cBlue.opacity(0.7)), lineWidth: 1.8)

            case .primeTree?:
                let top = CGPoint(x: w * 0.70, y: h * 0.24)
                let l1 = CGPoint(x: w * 0.58, y: h * 0.50)
                let r1 = CGPoint(x: w * 0.82, y: h * 0.50)
                let r2L = CGPoint(x: w * 0.74, y: h * 0.76)
                let r2R = CGPoint(x: w * 0.88, y: h * 0.76)
                var branches = Path()
                branches.move(to: top); branches.addLine(to: l1)
                branches.move(to: top); branches.addLine(to: r1)
                branches.move(to: r1); branches.addLine(to: r2L)
                branches.move(to: r1); branches.addLine(to: r2R)
                context.stroke(branches, with: .color(theme.mute(theme.ink)), lineWidth: 1.5)
                for (pt, col) in [(top, cBlue), (l1, cGreen), (r1, cBlue), (r2L, cGreen), (r2R, cGreen)] {
                    let nr = CGRect(x: pt.x - 16, y: pt.y - 12, width: 32, height: 24)
                    context.fill(Path(ellipseIn: nr), with: .color(col.opacity(0.14)))
                    context.stroke(Path(ellipseIn: nr), with: .color(col.opacity(0.7)), lineWidth: 1.5)
                }

            case .truthTable?:
                let x0 = w * 0.48, y0 = h * 0.24, tw = w * 0.46, th = h * 0.64
                let rect = CGRect(x: x0, y: y0, width: tw, height: th)
                context.stroke(Path(rect), with: .color(cBlue.opacity(0.6)), lineWidth: 1.6)
                for rIdx in 1...4 {
                    let ry = y0 + CGFloat(rIdx) * (th / 5.0)
                    var row = Path(); row.move(to: CGPoint(x: x0, y: ry)); row.addLine(to: CGPoint(x: x0 + tw, y: ry))
                    context.stroke(row, with: .color(cBlue.opacity(0.35)), lineWidth: 1.0)
                }
                for cIdx in 1...3 {
                    let cx = x0 + CGFloat(cIdx) * (tw / 4.0)
                    var col = Path(); col.move(to: CGPoint(x: cx, y: y0)); col.addLine(to: CGPoint(x: cx, y: y0 + th))
                    context.stroke(col, with: .color(cBlue.opacity(0.35)), lineWidth: 1.0)
                }

            case .matrixGrid?:
                let x0 = w * 0.56, y0 = h * 0.28, mw = w * 0.30, mh = h * 0.52
                var brackets = Path()
                brackets.move(to: CGPoint(x: x0 + 10, y: y0)); brackets.addLine(to: CGPoint(x: x0, y: y0))
                brackets.addLine(to: CGPoint(x: x0, y: y0 + mh)); brackets.addLine(to: CGPoint(x: x0 + 10, y: y0 + mh))
                brackets.move(to: CGPoint(x: x0 + mw - 10, y: y0)); brackets.addLine(to: CGPoint(x: x0 + mw, y: y0))
                brackets.addLine(to: CGPoint(x: x0 + mw, y: y0 + mh)); brackets.addLine(to: CGPoint(x: x0 + mw - 10, y: y0 + mh))
                context.stroke(brackets, with: .color(cRed.opacity(0.7)), lineWidth: 2.2)
                var diag1 = Path(); diag1.move(to: CGPoint(x: x0 + 24, y: y0 + 24)); diag1.addLine(to: CGPoint(x: x0 + mw - 24, y: y0 + mh - 24))
                var diag2 = Path(); diag2.move(to: CGPoint(x: x0 + mw - 24, y: y0 + 24)); diag2.addLine(to: CGPoint(x: x0 + 24, y: y0 + mh - 24))
                context.stroke(diag1, with: .color(cGreen.opacity(0.6)), style: StrokeStyle(lineWidth: 1.6, dash: [4, 3]))
                context.stroke(diag2, with: .color(cAmber), style: StrokeStyle(lineWidth: 1.6, dash: [4, 3]))

            case .numberLine?:
                let y = h * 0.56, x0 = w * 0.42, x1 = w * 0.94
                var axis = Path(); axis.move(to: CGPoint(x: x0, y: y)); axis.addLine(to: CGPoint(x: x1, y: y))
                context.stroke(axis, with: .color(cBlue.opacity(0.7)), lineWidth: 2.0)
                for i in -5...5 {
                    let tx = x0 + CGFloat(i + 5) / 10.0 * (x1 - x0)
                    var tick = Path(); tick.move(to: CGPoint(x: tx, y: y - 6)); tick.addLine(to: CGPoint(x: tx, y: y + 6))
                    context.stroke(tick, with: .color(cBlue.opacity(0.7)), lineWidth: 1.5)
                    context.draw(Text("\(i)").font(MathsFigureType.axisTick).foregroundStyle(cBlue), at: CGPoint(x: tx, y: y + 16))
                }

            case .doubleNumberLine?:
                let x0 = w * 0.44, x1 = w * 0.94
                let yTop = h * 0.38, yBot = h * 0.66
                var topRail = Path()
                topRail.move(to: CGPoint(x: x0, y: yTop)); topRail.addLine(to: CGPoint(x: x1, y: yTop))
                context.stroke(topRail, with: .color(cRed.opacity(0.75)), lineWidth: 2.0)
                var botRail = Path()
                botRail.move(to: CGPoint(x: x0, y: yBot)); botRail.addLine(to: CGPoint(x: x1, y: yBot))
                context.stroke(botRail, with: .color(cBlue.opacity(0.75)), lineWidth: 2.0)

                var zeroAnchor = Path()
                zeroAnchor.move(to: CGPoint(x: x0, y: yTop - 12)); zeroAnchor.addLine(to: CGPoint(x: x0, y: yBot + 12))
                context.stroke(zeroAnchor, with: .color(cAmber.opacity(0.85)), lineWidth: 2.0)

                let labels = ["0", "1u", "2u", "3u", "4u"]
                for i in 0...4 {
                    let tx = x0 + CGFloat(i) / 4.0 * (x1 - x0)
                    if i > 0 {
                        var guide = Path()
                        guide.move(to: CGPoint(x: tx, y: yTop)); guide.addLine(to: CGPoint(x: tx, y: yBot))
                        context.stroke(guide, with: .color(theme.hairline()), style: StrokeStyle(lineWidth: 1.0, dash: [4, 3]))
                    }
                    var topTick = Path()
                    topTick.move(to: CGPoint(x: tx, y: yTop - 6)); topTick.addLine(to: CGPoint(x: tx, y: yTop + 6))
                    context.stroke(topTick, with: .color(cRed.opacity(0.8)), lineWidth: 1.5)
                    context.draw(Text(labels[i]).font(MathsFigureType.axisTick).foregroundStyle(cRed), at: CGPoint(x: tx, y: yTop - 15))

                    var botTick = Path()
                    botTick.move(to: CGPoint(x: tx, y: yBot - 6)); botTick.addLine(to: CGPoint(x: tx, y: yBot + 6))
                    context.stroke(botTick, with: .color(cBlue.opacity(0.8)), lineWidth: 1.5)
                    context.draw(Text(labels[i]).font(MathsFigureType.axisTick).foregroundStyle(cBlue), at: CGPoint(x: tx, y: yBot + 15))
                }
            }

            // The reader's own lines, in the colour each was drawn with.
            for stroke in inkStrokes where stroke.points.count >= 2 {
                var p = Path()
                p.move(to: stroke.points[0])
                for pt in stroke.points.dropFirst() { p.addLine(to: pt) }
                context.stroke(p, with: .color(inkColors[stroke.ink] ?? cBlue), style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
            }
            if activeInkStroke.count >= 2 {
                var p = Path()
                p.move(to: activeInkStroke[0])
                for pt in activeInkStroke.dropFirst() { p.addLine(to: pt) }
                context.stroke(p, with: .color(inkColors[activeInk] ?? cBlue), style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
            }
        }
    }
}
