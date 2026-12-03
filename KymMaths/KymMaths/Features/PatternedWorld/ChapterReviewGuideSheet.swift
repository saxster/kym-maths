import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
import UniformTypeIdentifiers
#endif

// MARK: - Interactive Visual Chapter Review Guide (one-page navigable map + A4 vector PDF export)

/// One-page visual map of a chapter's sections: each tile shows the section's plain-English
/// "say it back" rule, its linked concept cards (`section.teaches`), its tempting mistake,
/// a direct jump straight to that exact section in the chapter, and offline A4 PDF / Print export.
struct ChapterReviewGuideSheet: View {
    let chapter: PatternedWorldChapter
    var learnerName: String = "Kym"
    let onJumpToSection: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.standardTheme) private var theme
    @Environment(\.conceptLibrary) private var library
    @State private var openConcept: ConceptRequest?
    @State private var exportNotice: String?
    @State private var exportError: String?
    #if os(iOS)
    @State private var sharePDFURL: IdentifiablePDFURL?
    #endif

    private var terms: [FormulaTermMapping] { chapter.intuitionToFormula.termMappings }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: StandardSpacing.lg) {
                header
                if let exportNotice {
                    Text(exportNotice)
                        .standardType(.uiCaption)
                        .foregroundStyle(theme.patterned.provenColor)
                }
                if let exportError {
                    Text(exportError)
                        .standardType(.uiCaption)
                        .foregroundStyle(theme.patterned.assistedColor)
                }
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
        #if os(iOS)
        .sheet(item: $sharePDFURL) { item in
            ActivityShareSheet(items: [item.url])
        }
        #endif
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
            HStack(spacing: StandardSpacing.xs) {
                exportMenu
                SheetCloseButton { dismiss() }
            }
        }
    }

    private var exportMenu: some View {
        Menu {
            #if os(iOS)
            Button {
                exportAndSharePDF()
            } label: {
                Label("Share / GoodNotes PDF", systemImage: "square.and.arrow.up")
            }
            Button {
                exportAndPrintPDF()
            } label: {
                Label("Print revision sheet", systemImage: "printer")
            }
            #else
            Button {
                exportAndSavePDFMac()
            } label: {
                Label("Save PDF…", systemImage: "arrow.down.doc")
            }
            Button {
                exportAndOpenPDFMac()
            } label: {
                Label("Open in Preview to Print", systemImage: "printer")
            }
            #endif
        } label: {
            Label("Save PDF / Print", systemImage: "doc.text")
        }
        .buttonStyle(OutlineButtonStyle())
        .accessibilityLabel("Save PDF or print chapter \(chapter.number) revision sheet")
    }

    private func generatePDF() -> URL? {
        exportNotice = nil
        exportError = nil
        do {
            let url = try ChapterRevisionPDFExporter.exportPDF(
                chapter: chapter,
                learnerName: learnerName,
                library: library
            )
            exportNotice = "Ready: \(url.lastPathComponent)"
            return url
        } catch {
            exportError = error.localizedDescription
            return nil
        }
    }

    #if os(iOS)
    private func exportAndSharePDF() {
        guard let url = generatePDF() else { return }
        sharePDFURL = IdentifiablePDFURL(url: url)
    }

    private func exportAndPrintPDF() {
        guard let url = generatePDF() else { return }
        let controller = UIPrintInteractionController.shared
        let info = UIPrintInfo(dictionary: nil)
        info.outputType = .general
        info.jobName = "Chapter \(chapter.number) — \(chapter.title)"
        controller.printInfo = info
        controller.printingItem = url
        controller.present(animated: true)
    }
    #else
    private func exportAndSavePDFMac() {
        guard let tempURL = generatePDF() else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.nameFieldStringValue = ChapterRevisionPDFExporter.suggestedFilename(for: chapter)
        panel.begin { response in
            guard response == .OK, let dest = panel.url else { return }
            do {
                if FileManager.default.fileExists(atPath: dest.path) {
                    try FileManager.default.removeItem(at: dest)
                }
                try FileManager.default.copyItem(at: tempURL, to: dest)
                Task { @MainActor in
                    exportNotice = "Saved \(dest.lastPathComponent)"
                }
            } catch {
                Task { @MainActor in
                    exportNotice = error.localizedDescription
                }
            }
        }
    }

    private func exportAndOpenPDFMac() {
        guard let tempURL = generatePDF() else { return }
        NSWorkspace.shared.open(tempURL)
    }
    #endif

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

#if os(iOS)
private struct IdentifiablePDFURL: Identifiable {
    let url: URL
    var id: String { url.absoluteString }
}

private struct ActivityShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
#endif
