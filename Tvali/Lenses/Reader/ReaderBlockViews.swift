//
//  ReaderBlockViews.swift
//  Tvali
//
//  Native rendering of PageModel blocks.
//

import AppKit
import SwiftUI

/// Renders a list of blocks vertically. Used at the top level and inside
/// quotes, callouts, list items and definitions.
struct BlockListView: View {
    let blocks: [Block]
    var spacing: CGFloat = ReaderTokens.Spacing.l

    var body: some View {
        VStack(alignment: .leading, spacing: spacing) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                BlockView(block: block)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct BlockView: View {
    let block: Block

    var body: some View {
        switch block {
        case .heading(let heading):
            HeadingView(heading: heading)
        case .paragraph(let inlines):
            ProseText(inlines: inlines)
        case .list(let list):
            ListBlockView(list: list)
        case .code(let code):
            CodeBlockView(code: code)
        case .quote(let blocks):
            QuoteView(blocks: blocks)
        case .table(let table):
            TableBlockView(table: table)
        case .figure(let figure):
            FigureView(figure: figure)
        case .callout(let callout):
            CalloutView(callout: callout)
        case .definition(let items):
            DefinitionView(items: items)
        case .divider:
            Rectangle()
                .fill(ReaderTokens.Colors.border)
                .frame(height: 1)
                .padding(.vertical, ReaderTokens.Spacing.s)
        case .portal(let portal):
            PortalCard(portal: portal)
        }
    }
}

// MARK: - Text

/// A paragraph of prose.
struct ProseText: View {
    let inlines: [Inline]
    var style: InlineStyle = .prose

    var body: some View {
        Text(InlineRenderer.attributedString(inlines, style: style))
            .lineSpacing(ReaderTokens.Reader.proseLineSpacing)
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct HeadingView: View {
    let heading: HeadingBlock
    @Environment(\.readerHeadingTracker) private var tracker

    /// "## " marker (Terminal theme) in muted color, then the heading text.
    private var text: AttributedString {
        let style = InlineStyle.heading(level: heading.level)
        var result = AttributedString()
        if ReaderTokens.theme.headingMarkers {
            var marker = AttributedString(String(repeating: "#", count: heading.level) + " ")
            marker.font = ReaderTokens.Typography.prose(style.size, weight: style.weight)
            marker.foregroundColor = ReaderTokens.Colors.textMuted
            result.append(marker)
        }
        result.append(InlineRenderer.attributedString(heading.inlines, style: style))
        return result
    }

    var body: some View {
        Text(text)
            .lineSpacing(2)
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, ReaderTokens.Reader.headingTopPadding(level: heading.level))
            .id(ReaderID.heading(heading.ref))
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.frame(in: .scrollView).minY
            } action: { minY in
                tracker?.update(heading.ref, minY: minY)
            }
            .accessibilityAddTraits(.isHeader)
            .accessibilityHeading(accessibilityLevel)
    }

    private var accessibilityLevel: AccessibilityHeadingLevel {
        switch heading.level {
        case 1: .h1
        case 2: .h2
        case 3: .h3
        case 4: .h4
        case 5: .h5
        default: .h6
        }
    }
}

/// Stable scroll targets inside the Reader.
enum ReaderID {
    static func heading(_ ref: NodeRef) -> String { "ref:\(ref.nodeKey)" }
    static let top = "reader-top"
}

// MARK: - Lists

struct ListBlockView: View {
    let list: ListBlock

    var body: some View {
        VStack(alignment: .leading, spacing: ReaderTokens.Spacing.s) {
            ForEach(Array(list.items.enumerated()), id: \.offset) { index, item in
                HStack(alignment: .firstTextBaseline, spacing: ReaderTokens.Spacing.m) {
                    Text(marker(for: index))
                        .font(ReaderTokens.Typography.code(13))
                        .foregroundStyle(ReaderTokens.Colors.textMuted)
                        .frame(minWidth: 22, alignment: .trailing)
                        .accessibilityHidden(true)
                    BlockListView(blocks: item, spacing: ReaderTokens.Spacing.s)
                }
            }
        }
        .padding(.leading, ReaderTokens.Spacing.xs)
    }

    private func marker(for index: Int) -> String {
        if list.ordered {
            return "\((list.start ?? 1) + index)."
        }
        return ReaderTokens.theme.bulletMarker
    }
}

// MARK: - Code

struct CodeBlockView: View {
    let code: CodeBlock
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: ReaderTokens.Spacing.s) {
                if let lang = code.lang {
                    Text(lang)
                        .font(ReaderTokens.Typography.chromeSmall)
                        .foregroundStyle(ReaderTokens.Colors.textMuted)
                }
                if code.truncated == true {
                    Text("truncated")
                        .font(ReaderTokens.Typography.chromeSmall)
                        .foregroundStyle(ReaderTokens.Colors.danger)
                }
                Spacer()
                Button {
                    copy()
                } label: {
                    HStack(spacing: ReaderTokens.Spacing.xs) {
                        Image(systemName: copied ? "checkmark" : "doc.on.doc")
                        Text(copied ? "Copied" : "Copy")
                    }
                    .font(ReaderTokens.Typography.chromeSmall)
                    .foregroundStyle(copied ? ReaderTokens.Colors.accent : ReaderTokens.Colors.textSecondary)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Copy code")
                .accessibilityLabel(copied ? "Copied" : "Copy code")
            }
            .padding(.horizontal, ReaderTokens.Spacing.m)
            .padding(.vertical, ReaderTokens.Spacing.s)

            ScrollView(.horizontal, showsIndicators: true) {
                Text(highlighted)
                    .lineSpacing(3)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: true, vertical: true)
                    .padding(.horizontal, ReaderTokens.Spacing.m)
                    .padding(.bottom, ReaderTokens.Spacing.m)
            }
        }
        .background(
            RoundedRectangle(cornerRadius: ReaderTokens.Radius.medium)
                .fill(ReaderTokens.Colors.codeBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: ReaderTokens.Radius.medium)
                .strokeBorder(ReaderTokens.Colors.border, lineWidth: 1)
        )
    }

    /// Syntax-colored text in the Reader style's palette (plain when the language is unknown).
    private var highlighted: AttributedString {
        let size = ReaderTokens.Reader.codeSize
        return SyntaxHighlighter.attributed(
            code.text,
            language: code.lang,
            palette: ReaderTokens.theme.syntax,
            font: ReaderTokens.Typography.code(size),
            boldFont: ReaderTokens.Typography.code(size, weight: ReaderTokens.theme.syntax.keywordWeight),
            plainColor: ReaderTokens.Colors.textPrimary
        )
    }

    private func copy() {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(code.text, forType: .string)
        copied = true
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            copied = false
        }
    }
}

// MARK: - Quote and callout

struct QuoteView: View {
    let blocks: [Block]

    var body: some View {
        HStack(alignment: .top, spacing: ReaderTokens.Spacing.l) {
            RoundedRectangle(cornerRadius: min(1.5, ReaderTokens.Radius.small))
                .fill(ReaderTokens.Colors.textMuted.opacity(0.6))
                .frame(width: 3)
            BlockListView(blocks: blocks, spacing: ReaderTokens.Spacing.m)
        }
        .padding(.vertical, ReaderTokens.Spacing.xs)
    }
}

struct CalloutView: View {
    let callout: CalloutBlock

    var body: some View {
        VStack(alignment: .leading, spacing: ReaderTokens.Spacing.s) {
            Text(label)
                .font(ReaderTokens.Typography.mono(11, weight: .semibold))
                .foregroundStyle(tint)
                .accessibilityLabel("\(label) callout")
            BlockListView(blocks: callout.blocks, spacing: ReaderTokens.Spacing.m)
        }
        .padding(ReaderTokens.Spacing.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: ReaderTokens.Radius.medium)
                .fill(ReaderTokens.Colors.surface1)
        )
        .overlay(alignment: .leading) {
            RoundedRectangle(cornerRadius: ReaderTokens.Radius.medium)
                .fill(tint)
                .frame(width: 3)
                .padding(.vertical, ReaderTokens.Spacing.s)
        }
        .overlay(
            RoundedRectangle(cornerRadius: ReaderTokens.Radius.medium)
                .strokeBorder(ReaderTokens.Colors.border, lineWidth: 1)
        )
    }

    private var label: String {
        let word = switch callout.variant {
        case .note: "NOTE"
        case .warning: "WARNING"
        case .tip: "TIP"
        case .danger: "DANGER"
        }
        return ReaderTokens.theme.bracketLabels ? "[\(word)]" : word
    }

    private var tint: Color {
        switch callout.variant {
        case .note: ReaderTokens.Colors.accent
        case .warning: ReaderTokens.Colors.warning
        case .tip: ReaderTokens.Colors.tip
        case .danger: ReaderTokens.Colors.danger
        }
    }
}

// MARK: - Definitions

struct DefinitionView: View {
    let items: [DefinitionItem]

    private static var termStyle: InlineStyle {
        var style = InlineStyle.prose
        style.weight = .semibold
        return style
    }

    var body: some View {
        VStack(alignment: .leading, spacing: ReaderTokens.Spacing.m) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                VStack(alignment: .leading, spacing: ReaderTokens.Spacing.xs) {
                    if !item.term.isEmpty {
                        ProseText(inlines: item.term, style: Self.termStyle)
                    }
                    BlockListView(blocks: item.details, spacing: ReaderTokens.Spacing.s)
                        .padding(.leading, ReaderTokens.Spacing.xl)
                }
            }
        }
    }
}

// MARK: - Tables

/// Tables are laid out with explicit column widths derived from content
/// length (SwiftUI's Grid mis-measures wrapping text, producing overlaps).
struct TableBlockView: View {
    let table: TableBlock

    private struct Row {
        let cells: [Cell]
        let isHead: Bool
    }

    private var allRows: [Row] {
        table.head.map { Row(cells: $0, isHead: true) } + table.rows.map { Row(cells: $0, isHead: false) }
    }

    /// One width per column: proportional to the longest text, clamped.
    private func columnWidths(for rows: [Row]) -> [CGFloat] {
        var longest: [Int] = []
        for row in rows {
            var column = 0
            for cell in row.cells {
                let span = max(1, cell.colspan ?? 1)
                if span == 1 {
                    while longest.count <= column { longest.append(0) }
                    longest[column] = max(longest[column], cell.inlines.plainText.count)
                }
                column += span
            }
            while longest.count < column { longest.append(0) }
        }
        // Average glyph width: monospaced fonts are ~0.6 em, proportional ~0.52 em;
        // +12 % leaves room for bold header text.
        let size = ReaderTokens.Reader.smallSize
        let glyph = size * (ReaderTokens.theme.proseDesign == .monospaced ? 0.62 : 0.52) * 1.12
        return longest.map { chars in
            let estimated = CGFloat(chars) * glyph + ReaderTokens.Spacing.m * 2 + 4
            return min(340, max(72, estimated))
        }
    }

    var body: some View {
        let rows = allRows
        let widths = columnWidths(for: rows)
        VStack(alignment: .leading, spacing: ReaderTokens.Spacing.s) {
            if let caption = table.caption {
                Text(caption)
                    .font(ReaderTokens.Typography.prose(ReaderTokens.Reader.smallSize, weight: .medium))
                    .foregroundStyle(ReaderTokens.Colors.textSecondary)
            }
            ScrollView(.horizontal, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.offset) { rowIndex, row in
                        TableRowView(row: row.cells, isHead: row.isHead, widths: widths)
                        if rowIndex < rows.count - 1 {
                            Rectangle().fill(ReaderTokens.Colors.border).frame(height: 1)
                        }
                    }
                }
                .background(
                    RoundedRectangle(cornerRadius: ReaderTokens.Radius.small)
                        .fill(ReaderTokens.Colors.surface1)
                )
                .clipShape(RoundedRectangle(cornerRadius: ReaderTokens.Radius.small))
                .overlay(
                    RoundedRectangle(cornerRadius: ReaderTokens.Radius.small)
                        .strokeBorder(ReaderTokens.Colors.border, lineWidth: 1)
                )
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(table.caption.map { "Table: \($0)" } ?? "Table")
    }
}

private struct TableRowView: View {
    let row: [Cell]
    let isHead: Bool
    let widths: [CGFloat]

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(Array(cellsWithWidths().enumerated()), id: \.offset) { _, item in
                TableCellView(cell: item.cell, isHeadRow: isHead)
                    .frame(width: item.width, alignment: .topLeading)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func cellsWithWidths() -> [(cell: Cell, width: CGFloat)] {
        var result: [(Cell, CGFloat)] = []
        var column = 0
        for cell in row {
            let span = max(1, cell.colspan ?? 1)
            var width: CGFloat = 0
            for index in column..<(column + span) {
                width += index < widths.count ? widths[index] : 72
            }
            result.append((cell, width))
            column += span
        }
        return result
    }
}

private struct TableCellView: View {
    let cell: Cell
    let isHeadRow: Bool

    private var isHeader: Bool { cell.header || isHeadRow }

    private var style: InlineStyle {
        var style = InlineStyle.small
        style.color = isHeader ? ReaderTokens.Colors.textPrimary : ReaderTokens.Colors.textSecondary
        style.weight = isHeader ? .semibold : .regular
        return style
    }

    var body: some View {
        Text(InlineRenderer.attributedString(cell.inlines, style: style))
            .lineSpacing(3)
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, ReaderTokens.Spacing.m)
            .padding(.vertical, ReaderTokens.Spacing.s)
            .frame(maxHeight: .infinity, alignment: .topLeading)
            .background(isHeader ? ReaderTokens.Colors.surface2 : .clear)
    }
}

// MARK: - Figures

struct FigureView: View {
    let figure: FigureBlock

    var body: some View {
        VStack(alignment: .leading, spacing: ReaderTokens.Spacing.s) {
            ReaderImageView(image: figure.image)
            if let caption = figure.caption, !caption.isEmpty {
                ProseText(inlines: caption, style: .caption)
            }
        }
    }
}

struct ReaderImageView: View {
    let image: ImageResource

    private enum LoadState {
        case loading
        case loaded(NSImage)
        case failed(String)
    }

    @State private var state: LoadState = .loading

    var body: some View {
        Group {
            switch state {
            case .loading:
                placeholder
            case .loaded(let nsImage):
                Image(nsImage: nsImage)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(maxWidth: displayWidth, maxHeight: 640, alignment: .leading)
                    .clipShape(RoundedRectangle(cornerRadius: ReaderTokens.Radius.small))
                    .accessibilityLabel(image.alt ?? "Image")
            case .failed(let message):
                PortalCard(portal: PortalBlock(
                    reason: .media,
                    label: image.alt.map { "Image: \($0)" } ?? "Image couldn't be loaded",
                    ref: image.ref
                ))
                .help(message)
            }
        }
        .task(id: image.src) {
            await load()
        }
    }

    private var displayWidth: CGFloat? {
        guard let width = image.width else { return nil }
        return CGFloat(min(width, Int(ReaderTokens.Reader.columnWidth)))
    }

    private var placeholder: some View {
        RoundedRectangle(cornerRadius: ReaderTokens.Radius.small)
            .fill(ReaderTokens.Colors.surface1)
            .frame(width: displayWidth, height: placeholderHeight)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay {
                ProgressView()
                    .controlSize(.small)
                    .tint(ReaderTokens.Colors.textMuted)
            }
            .accessibilityLabel("Loading image")
    }

    private var placeholderHeight: CGFloat {
        guard let width = image.width, let height = image.height, width > 0 else { return 160 }
        let shownWidth = displayWidth ?? ReaderTokens.Reader.columnWidth
        return min(640, max(48, shownWidth * CGFloat(height) / CGFloat(width)))
    }

    private func load() async {
        guard let url = URL(string: image.src) else {
            state = .failed("Invalid URL")
            return
        }
        do {
            let nsImage = try await ReaderImageLoader.shared.image(for: url)
            state = .loaded(nsImage)
        } catch {
            state = .failed(error.localizedDescription)
        }
    }
}
