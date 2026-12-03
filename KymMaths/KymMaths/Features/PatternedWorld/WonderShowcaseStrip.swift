import SwiftUI

// MARK: - Curiosity-First "Figures Worth Poking" Visual Showcase Strip

struct WonderVignette: Identifiable, Equatable, Sendable {
    enum EmblemKind: String, Sendable {
        case aboutTurn
        case primeTree
        case fractionFlip
        case areaBox
        case balanceScale
        case gaussStair
        case circleComb
        case pythagoras
        case bayesSquare
        case tangentSlope
        case riemannArea
        case matrixShear
    }

    let id: String
    let chapterNumber: Int
    let sectionCode: String
    let widgetId: String?
    let caption: String
    let label: String
    let emblem: EmblemKind
}

enum WonderShowcaseCatalog {
    static let all: [WonderVignette] = [
        WonderVignette(
            id: "w-about-turn",
            chapterNumber: 1,
            sectionCode: "1.1",
            widgetId: "w_negative_rotation_line",
            caption: "Two about-turns leave you facing forward, however far you walked.",
            label: "Ch 1 · Minus times minus",
            emblem: .aboutTurn
        ),
        WonderVignette(
            id: "w-prime-tree",
            chapterNumber: 1,
            sectionCode: "1.2",
            widgetId: "w_prime_venn_hcf_lcm",
            caption: "Break any whole number down and you always reach the same unbreakable primes.",
            label: "Ch 1 · Prime ingredients",
            emblem: .primeTree
        ),
        WonderVignette(
            id: "w-fraction-flip",
            chapterNumber: 2,
            sectionCode: "2.3",
            widgetId: "w_fraction_area_division",
            caption: "Count how many thirds fit inside two wholes and the flip explains itself.",
            label: "Ch 2 · Dividing fractions",
            emblem: .fractionFlip
        ),
        WonderVignette(
            id: "w-area-box",
            chapterNumber: 4,
            sectionCode: "4.6",
            widgetId: "w_algebra_area_tiles",
            caption: "Two brackets make a rectangle with four rooms, and none of them may be skipped.",
            label: "Ch 4 · Brackets as area",
            emblem: .areaBox
        ),
        WonderVignette(
            id: "w-balance",
            chapterNumber: 5,
            sectionCode: "5.2",
            widgetId: "w_balance_beam_equations",
            caption: "Keep both pans level while you peel away weights until x stands alone.",
            label: "Ch 5 · Balance equations",
            emblem: .balanceScale
        ),
        WonderVignette(
            id: "w-gauss",
            chapterNumber: 6,
            sectionCode: "6.6",
            widgetId: "w_gauss_staircase_sum",
            caption: "Turn a staircase upside down on top of itself and a tidy rectangle appears.",
            label: "Ch 6 · Gauss staircase",
            emblem: .gaussStair
        ),
        WonderVignette(
            id: "w-circle-comb",
            chapterNumber: 10,
            sectionCode: "10.4",
            widgetId: "w_circle_sector_rearranger",
            caption: "Slice a circle into fine wedges and comb them into a near-rectangle.",
            label: "Ch 10 · Area of a circle",
            emblem: .circleComb
        ),
        WonderVignette(
            id: "w-pythagoras",
            chapterNumber: 12,
            sectionCode: "12.2",
            widgetId: "w_pythagoras_garfield_proof",
            caption: "The two smaller squares shear and pour straight into the square on the slant.",
            label: "Ch 12 · Pythagoras proof",
            emblem: .pythagoras
        ),
        WonderVignette(
            id: "w-bayes-square",
            chapterNumber: 16,
            sectionCode: "16.3",
            widgetId: "w_atlas_bayes_square",
            caption: "In a thousand people, false alarms from the healthy crowd can outnumber true positives.",
            label: "Ch 16 · Updating a belief",
            emblem: .bayesSquare
        ),
        WonderVignette(
            id: "w-tangent",
            chapterNumber: 17,
            sectionCode: "17.1",
            widgetId: "w_atlas_calculus_derivative",
            caption: "Zoom in far enough on any smooth curve and it looks like a straight line.",
            label: "Ch 17 · Slopes of curves",
            emblem: .tangentSlope
        ),
        WonderVignette(
            id: "w-riemann",
            chapterNumber: 18,
            sectionCode: "18.1",
            widgetId: "w_atlas_calculus_integral",
            caption: "Pack thinner and thinner strips under a curve until the staircase becomes smooth area.",
            label: "Ch 18 · Areas under curves",
            emblem: .riemannArea
        ),
        WonderVignette(
            id: "w-matrix",
            chapterNumber: 20,
            sectionCode: "20.3",
            widgetId: "w_atlas_linear_algebra",
            caption: "Move two grid arrows and the whole plane stretches into parallelograms.",
            label: "Ch 20 · Matrix grids",
            emblem: .matrixShear
        ),
    ]

    static func visible(for visibleChapters: Set<Int>) -> [WonderVignette] {
        all.filter { visibleChapters.contains($0.chapterNumber) }
    }
}

struct WonderShowcaseStrip: View {
    let vignettes: [WonderVignette]
    let onOpenVignette: (WonderVignette) -> Void

    @Environment(\.standardTheme) private var theme

    var body: some View {
        if !vignettes.isEmpty {
            VStack(alignment: .leading, spacing: StandardSpacing.sm) {
                Kicker("Figures worth poking · Tap any picture to jump straight in", muted: true)
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: StandardSpacing.md) {
                        ForEach(vignettes) { item in
                            vignetteCard(item)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
    }

    private func vignetteCard(_ item: WonderVignette) -> some View {
        Button {
            onOpenVignette(item)
        } label: {
            VStack(alignment: .leading, spacing: StandardSpacing.xs) {
                WonderEmblemCanvas(kind: item.emblem)
                    .frame(height: 82)
                    .frame(maxWidth: .infinity)
                Text(item.caption)
                    .patternedType(.readingSmall)
                    .foregroundStyle(theme.ink)
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: StandardSpacing.xxs)
                Text(item.label)
                    .standardType(.uiCaption)
                    .foregroundStyle(theme.brass)
            }
            .frame(width: 224, alignment: .topLeading)
            .frame(minHeight: 176, alignment: .topLeading)
            .paperCard(padding: StandardSpacing.sm)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(item.label). \(item.caption)")
        .accessibilityHint("Opens this figure in Chapter \(item.chapterNumber)")
    }
}

private struct WonderEmblemCanvas: View {
    let kind: WonderVignette.EmblemKind
    @Environment(\.standardTheme) private var theme

    var body: some View {
        Canvas { ctx, size in
            let w = size.width
            let h = size.height
            let ink = theme.ink
            let given = theme.patterned.color(.given)
            let moves = theme.patterned.color(.moves)
            let stays = theme.patterned.color(.stays)
            let proven = theme.patterned.provenColor
            let gridColor = theme.hairline()

            // Subtle drafting dot grid matching VolumeFigure
            var gx: CGFloat = 12
            while gx < w - 6 {
                var gy: CGFloat = 12
                while gy < h - 6 {
                    ctx.fill(Path(ellipseIn: CGRect(x: gx - 0.7, y: gy - 0.7, width: 1.4, height: 1.4)), with: .color(gridColor))
                    gy += 14
                }
                gx += 14
            }

            switch kind {
            case .aboutTurn:
                let cy = h * 0.56
                var line = Path()
                line.move(to: CGPoint(x: 16, y: cy))
                line.addLine(to: CGPoint(x: w - 16, y: cy))
                ctx.stroke(line, with: .color(ink), lineWidth: 1.5)
                let r: CGFloat = 24
                let arc = Path(ellipseIn: CGRect(x: w * 0.5 - r, y: cy - r, width: r * 2, height: r * 2))
                ctx.stroke(arc, with: .color(moves), style: StrokeStyle(lineWidth: 1.8, dash: [4, 3]))
                var arr = Path()
                arr.move(to: CGPoint(x: w * 0.5, y: cy))
                arr.addLine(to: CGPoint(x: w * 0.5 + r, y: cy))
                ctx.stroke(arr, with: .color(proven), lineWidth: 3)
            case .primeTree:
                let top = CGPoint(x: w * 0.5, y: 18)
                let l1 = CGPoint(x: w * 0.32, y: 46)
                let r1 = CGPoint(x: w * 0.68, y: 46)
                let l2 = CGPoint(x: w * 0.56, y: 70)
                let r2 = CGPoint(x: w * 0.80, y: 70)
                var branches = Path()
                for (a, b) in [(top, l1), (top, r1), (r1, l2), (r1, r2)] {
                    branches.move(to: a); branches.addLine(to: b)
                }
                ctx.stroke(branches, with: .color(ink), lineWidth: 1.4)
                for (pt, col) in [(top, given), (l1, proven), (r1, given), (l2, proven), (r2, proven)] {
                    let rect = CGRect(x: pt.x - 8, y: pt.y - 8, width: 16, height: 16)
                    ctx.fill(Path(ellipseIn: rect), with: .color(theme.surface))
                    ctx.stroke(Path(ellipseIn: rect), with: .color(col), lineWidth: 1.8)
                }
            case .fractionFlip:
                for i in 0..<6 {
                    let rect = CGRect(x: 20 + CGFloat(i) * 26, y: 24, width: 22, height: 34)
                    let col = i < 3 ? given : moves
                    ctx.fill(Path(roundedRect: rect, cornerRadius: StandardRadius.sm), with: .color(col.opacity(0.2)))
                    ctx.stroke(Path(roundedRect: rect, cornerRadius: StandardRadius.sm), with: .color(col), lineWidth: 1.5)
                }
            case .areaBox:
                let box = CGRect(x: w * 0.22, y: 12, width: w * 0.56, height: h - 24)
                let sx = box.minX + box.width * 0.6
                let sy = box.minY + box.height * 0.58
                ctx.fill(Path(CGRect(x: box.minX, y: box.minY, width: sx - box.minX, height: sy - box.minY)), with: .color(given.opacity(0.2)))
                ctx.fill(Path(CGRect(x: sx, y: box.minY, width: box.maxX - sx, height: sy - box.minY)), with: .color(moves.opacity(0.2)))
                ctx.fill(Path(CGRect(x: box.minX, y: sy, width: sx - box.minX, height: box.maxY - sy)), with: .color(moves.opacity(0.2)))
                ctx.fill(Path(CGRect(x: sx, y: sy, width: box.maxX - sx, height: box.maxY - sy)), with: .color(stays.opacity(0.3)))
                ctx.stroke(Path(box), with: .color(ink), lineWidth: 1.6)
                var cross = Path()
                cross.move(to: CGPoint(x: sx, y: box.minY)); cross.addLine(to: CGPoint(x: sx, y: box.maxY))
                cross.move(to: CGPoint(x: box.minX, y: sy)); cross.addLine(to: CGPoint(x: box.maxX, y: sy))
                ctx.stroke(cross, with: .color(ink), lineWidth: 1.2)
            case .balanceScale:
                var beam = Path()
                beam.move(to: CGPoint(x: 28, y: 46)); beam.addLine(to: CGPoint(x: w - 28, y: 46))
                ctx.stroke(beam, with: .color(ink), lineWidth: 2.2)
                var base = Path()
                base.move(to: CGPoint(x: w * 0.5, y: 46))
                base.addLine(to: CGPoint(x: w * 0.5 - 14, y: 72))
                base.addLine(to: CGPoint(x: w * 0.5 + 14, y: 72))
                base.closeSubpath()
                ctx.stroke(base, with: .color(ink), lineWidth: 1.5)
                ctx.fill(Path(roundedRect: CGRect(x: 34, y: 24, width: 22, height: 18), cornerRadius: StandardRadius.sm), with: .color(given.opacity(0.3)))
                ctx.fill(Path(roundedRect: CGRect(x: w - 56, y: 24, width: 22, height: 18), cornerRadius: StandardRadius.sm), with: .color(proven.opacity(0.3)))
            case .gaussStair:
                for i in 0..<5 {
                    let bh = CGFloat(i + 1) * 11
                    let r1 = CGRect(x: 34 + CGFloat(i) * 26, y: h - 12 - bh, width: 22, height: bh)
                    ctx.fill(Path(r1), with: .color(given.opacity(0.24)))
                    ctx.stroke(Path(r1), with: .color(given), lineWidth: 1.4)
                    let topH = CGFloat(5 - i) * 11
                    let r2 = CGRect(x: 34 + CGFloat(i) * 26, y: h - 12 - bh - topH, width: 22, height: topH)
                    ctx.stroke(Path(r2), with: .color(moves), style: StrokeStyle(lineWidth: 1.2, dash: [3, 2]))
                }
            case .circleComb:
                let c = CGPoint(x: w * 0.34, y: h * 0.5)
                let r: CGFloat = 26
                ctx.stroke(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)), with: .color(given), lineWidth: 1.8)
                for k in 0..<6 {
                    let a = CGFloat(k) * .pi / 3
                    var spoke = Path()
                    spoke.move(to: c)
                    spoke.addLine(to: CGPoint(x: c.x + cos(a) * r, y: c.y + sin(a) * r))
                    ctx.stroke(spoke, with: .color(moves.opacity(0.8)), lineWidth: 1.2)
                }
                let comb = CGRect(x: w * 0.58, y: h * 0.3, width: w * 0.32, height: h * 0.4)
                ctx.fill(Path(comb), with: .color(stays.opacity(0.24)))
                ctx.stroke(Path(comb), with: .color(ink), lineWidth: 1.5)
            case .pythagoras:
                var tri = Path()
                let a = CGPoint(x: w * 0.38, y: h * 0.72)
                let b = CGPoint(x: w * 0.64, y: h * 0.72)
                let c = CGPoint(x: w * 0.64, y: h * 0.32)
                tri.move(to: a); tri.addLine(to: b); tri.addLine(to: c); tri.closeSubpath()
                ctx.fill(tri, with: .color(stays.opacity(0.28)))
                ctx.stroke(tri, with: .color(ink), lineWidth: 1.8)
                ctx.stroke(Path(CGRect(x: b.x, y: c.y, width: 18, height: b.y - c.y)), with: .color(moves), lineWidth: 1.5)
                ctx.stroke(Path(CGRect(x: a.x, y: a.y, width: b.x - a.x, height: 14)), with: .color(given), lineWidth: 1.5)
            case .bayesSquare:
                let sq = CGRect(x: w * 0.26, y: 12, width: w * 0.48, height: h - 24)
                ctx.fill(Path(CGRect(x: sq.minX, y: sq.minY, width: sq.width * 0.22, height: sq.height * 0.75)), with: .color(proven.opacity(0.35)))
                ctx.fill(Path(CGRect(x: sq.minX + sq.width * 0.22, y: sq.minY, width: sq.width * 0.78, height: sq.height * 0.22)), with: .color(moves.opacity(0.28)))
                ctx.stroke(Path(sq), with: .color(ink), lineWidth: 1.6)
            case .tangentSlope:
                var curve = Path()
                curve.move(to: CGPoint(x: 24, y: h - 14))
                curve.addQuadCurve(to: CGPoint(x: w - 24, y: 14), control: CGPoint(x: w * 0.56, y: h - 18))
                ctx.stroke(curve, with: .color(given), lineWidth: 2.2)
                var tanLine = Path()
                tanLine.move(to: CGPoint(x: w * 0.28, y: h - 12))
                tanLine.addLine(to: CGPoint(x: w * 0.86, y: 20))
                ctx.stroke(tanLine, with: .color(moves), style: StrokeStyle(lineWidth: 1.8, dash: [4, 3]))
            case .riemannArea:
                for i in 0..<6 {
                    let frac = CGFloat(i + 1) / 6.0
                    let bh = frac * frac * (h - 24)
                    let r = CGRect(x: 24 + CGFloat(i) * 26, y: h - 12 - bh, width: 24, height: bh)
                    ctx.fill(Path(r), with: .color(given.opacity(0.24)))
                    ctx.stroke(Path(r), with: .color(given), lineWidth: 1.3)
                }
            case .matrixShear:
                var para = Path()
                para.move(to: CGPoint(x: 42, y: h - 16))
                para.addLine(to: CGPoint(x: 118, y: h - 28))
                para.addLine(to: CGPoint(x: 150, y: 20))
                para.addLine(to: CGPoint(x: 74, y: 32))
                para.closeSubpath()
                ctx.fill(para, with: .color(stays.opacity(0.28)))
                ctx.stroke(para, with: .color(ink), lineWidth: 1.6)
            }
        }
        .accessibilityHidden(true)
    }
}
