//
//  PageModelDebugView.swift
//  Tvali
//
//  Side panel that shows the current PageModel: classification, meta,
//  stats, outline, block list and (optionally) the raw JSON.
//

import SwiftUI

struct PageModelDebugView: View {
    @Environment(BrowserModel.self) private var browser
    @State private var showRawJSON = false
    @State private var prettyJSON: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Rectangle().fill(Tokens.Colors.border).frame(height: 1)

            if let model = browser.pageModel {
                ScrollView {
                    VStack(alignment: .leading, spacing: Tokens.Spacing.l) {
                        classificationSection(model)
                        metaSection(model)
                        statsSection(model)
                        if model.limits.truncated || !model.limits.reasons.isEmpty {
                            limitsSection(model)
                        }
                        if !browser.extractionNotes.isEmpty {
                            notesSection
                        }
                        outlineSection(model)
                        blocksSection(model)
                        if showRawJSON {
                            rawSection
                        }
                    }
                    .padding(Tokens.Spacing.m)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                VStack(alignment: .leading, spacing: Tokens.Spacing.s) {
                    Text(browser.extractionError ?? "No page model yet.")
                        .font(Tokens.Typography.chrome)
                        .foregroundStyle(browser.extractionError == nil ? Tokens.Colors.textMuted : Tokens.Colors.danger)
                        .textSelection(.enabled)
                }
                .padding(Tokens.Spacing.m)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .frame(width: 400)
        .background(Tokens.Colors.surface1)
        .onChange(of: browser.pageModelData) {
            if showRawJSON { prettyJSON = makePrettyJSON() }
        }
        .onChange(of: showRawJSON) {
            prettyJSON = showRawJSON ? makePrettyJSON() : ""
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: Tokens.Spacing.s) {
            Text("Page Model")
                .font(Tokens.Typography.mono(12, weight: .semibold))
                .foregroundStyle(Tokens.Colors.textPrimary)
            if let error = browser.extractionError, browser.pageModel != nil {
                Image(systemName: "exclamationmark.triangle")
                    .foregroundStyle(Tokens.Colors.danger)
                    .help(error)
            }
            Spacer()
            Toggle(isOn: $showRawJSON) {
                Text("JSON")
            }
            .toggleStyle(.button)
            .buttonStyle(ChromeButtonStyle())
            .help("Show raw JSON")

            ChromeIconButton(systemImage: "arrow.triangle.2.circlepath", label: "Re-extract") {
                browser.requestExtraction()
            }
            ChromeIconButton(systemImage: "xmark", label: "Close") {
                browser.toggleDebugPanel()
            }
        }
        .padding(.horizontal, Tokens.Spacing.m)
        .frame(height: Tokens.Layout.chromeBarHeight)
    }

    // MARK: Sections

    private func classificationSection(_ model: PageModel) -> some View {
        section("Classification") {
            row("kind", model.classification.kind.rawValue)
            row("confidence", String(format: "%.2f", model.classification.confidence))
            row("signals", model.classification.signals.isEmpty ? "—" : model.classification.signals.joined(separator: "  "))
            row("revision", "\(model.revision)  (\(model.trigger ?? "?"))")
            row("documentKey", String(model.documentKey.prefix(8)))
        }
    }

    private func metaSection(_ model: PageModel) -> some View {
        section("Meta") {
            row("title", model.meta.title)
            row("url", model.meta.url)
            if let canonical = model.meta.canonicalUrl, canonical != model.meta.url {
                row("canonical", canonical)
            }
            if let site = model.meta.siteName { row("site", site) }
            row("lang / dir", "\(model.meta.lang ?? "—") / \(model.meta.dir.rawValue)")
            if let description = model.meta.description { row("description", description) }
        }
    }

    private func statsSection(_ model: PageModel) -> some View {
        section("Stats") {
            if let stats = model.stats {
                row("root", stats.rootTag)
                row("time", "\(stats.durationMs) ms")
                row("blocks", "\(stats.blocks)  ·  \(stats.textChars) chars")
                row("counts", "¶ \(stats.paragraphs)  H \(stats.headings)  code \(stats.code)  table \(stats.tables)  list \(stats.lists)  callout \(stats.callouts)  fig \(stats.figures)  portal \(stats.portals)  revealed \(stats.revealed ?? 0)")
            }
            row("links", "\(model.resources.links.filter(\.inMain).count) in main  ·  \(model.resources.links.count) total")
            row("images", "\(model.resources.images.filter { !$0.decorative }.count) content  ·  \(model.resources.images.count) total")
        }
    }

    private func limitsSection(_ model: PageModel) -> some View {
        section("Limits") {
            row("truncated", model.limits.truncated ? "TRUE" : "FALSE", tint: model.limits.truncated ? Tokens.Colors.danger : nil)
            row("reasons", model.limits.reasons.isEmpty ? "—" : model.limits.reasons.joined(separator: ", "))
        }
    }

    private var notesSection: some View {
        section("Sanitizer notes") {
            ForEach(Array(browser.extractionNotes.prefix(20).enumerated()), id: \.offset) { _, note in
                Text(note)
                    .font(Tokens.Typography.chromeSmall)
                    .foregroundStyle(Tokens.Colors.danger)
            }
        }
    }

    private func outlineSection(_ model: PageModel) -> some View {
        section("Outline (\(countSections(model.outline)))") {
            if model.outline.isEmpty {
                Text("—").font(Tokens.Typography.chromeSmall).foregroundStyle(Tokens.Colors.textMuted)
            } else {
                ForEach(Array(flatten(model.outline).prefix(300).enumerated()), id: \.offset) { _, item in
                    HStack(alignment: .firstTextBaseline, spacing: Tokens.Spacing.s) {
                        Text("H\(item.section.level)")
                            .font(Tokens.Typography.chromeSmall)
                            .foregroundStyle(Tokens.Colors.textMuted)
                            .frame(width: 22, alignment: .leading)
                        Text(item.section.heading.plainText)
                            .font(Tokens.Typography.chromeSmall)
                            .foregroundStyle(Tokens.Colors.textSecondary)
                            .lineLimit(1)
                    }
                    .padding(.leading, CGFloat(item.depth) * Tokens.Spacing.m)
                }
            }
        }
    }

    private func blocksSection(_ model: PageModel) -> some View {
        section("Blocks (\(model.body.count))") {
            ForEach(Array(model.body.prefix(400).enumerated()), id: \.offset) { index, block in
                HStack(alignment: .firstTextBaseline, spacing: Tokens.Spacing.s) {
                    Text(String(index))
                        .font(Tokens.Typography.chromeSmall)
                        .foregroundStyle(Tokens.Colors.textMuted)
                        .frame(width: 30, alignment: .trailing)
                    Text(block.typeName)
                        .font(Tokens.Typography.chromeSmall)
                        .foregroundStyle(blockTint(block))
                        .frame(width: 70, alignment: .leading)
                    Text(summary(of: block))
                        .font(Tokens.Typography.chromeSmall)
                        .foregroundStyle(Tokens.Colors.textSecondary)
                        .lineLimit(1)
                }
            }
            if model.body.count > 400 {
                Text("… \(model.body.count - 400) more")
                    .font(Tokens.Typography.chromeSmall)
                    .foregroundStyle(Tokens.Colors.textMuted)
            }
        }
    }

    private var rawSection: some View {
        section("JSON") {
            Text(prettyJSON)
                .font(Tokens.Typography.mono(10.5))
                .foregroundStyle(Tokens.Colors.textSecondary)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(Tokens.Spacing.s)
                .background(
                    RoundedRectangle(cornerRadius: Tokens.Radius.small)
                        .fill(Tokens.Colors.codeBackground)
                )
        }
    }

    // MARK: Building blocks

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.xs) {
            Text(title.uppercased())
                .font(Tokens.Typography.mono(10, weight: .semibold))
                .foregroundStyle(Tokens.Colors.textMuted)
                .padding(.bottom, 2)
            content()
        }
    }

    private func row(_ label: String, _ value: String, tint: Color? = nil) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Tokens.Spacing.s) {
            Text(label)
                .font(Tokens.Typography.chromeSmall)
                .foregroundStyle(Tokens.Colors.textMuted)
                .frame(width: 84, alignment: .trailing)
            Text(value)
                .font(Tokens.Typography.chromeSmall)
                .foregroundStyle(tint ?? Tokens.Colors.textSecondary)
                .textSelection(.enabled)
                .lineLimit(4)
        }
    }

    private func blockTint(_ block: Block) -> Color {
        switch block {
        case .portal: Tokens.Colors.danger
        case .heading: Tokens.Colors.accent
        default: Tokens.Colors.textPrimary
        }
    }

    private func summary(of block: Block) -> String {
        switch block {
        case .heading(let heading): "L\(heading.level)  \(heading.inlines.plainText)"
        case .paragraph(let inlines): inlines.plainText
        case .list(let list): "\(list.ordered ? "ordered" : "bulleted"), \(list.items.count) items"
        case .code(let code): "\(code.lang ?? "no lang")  \(code.text.split(separator: "\n").count) lines\(code.truncated == true ? " (truncated)" : "")"
        case .quote(let blocks): "\(blocks.count) blocks"
        case .table(let table): "\(table.head.count) head, \(table.rows.count) rows\(table.caption.map { "  “\($0)”" } ?? "")"
        case .figure(let figure): figure.image.alt ?? figure.image.src
        case .callout(let callout): "\(callout.variant.rawValue), \(callout.blocks.count) blocks"
        case .definition(let items): "\(items.count) items"
        case .divider: ""
        case .portal(let portal): "\(portal.reason.rawValue)  \(portal.label)"
        }
    }

    private struct FlatSection {
        let section: Section
        let depth: Int
    }

    private func flatten(_ sections: [Section], depth: Int = 0) -> [FlatSection] {
        sections.flatMap { [FlatSection(section: $0, depth: depth)] + flatten($0.children, depth: depth + 1) }
    }

    private func countSections(_ sections: [Section]) -> Int {
        sections.reduce(0) { $0 + 1 + countSections($1.children) }
    }

    private func makePrettyJSON() -> String {
        guard let data = browser.pageModelData else { return "" }
        guard let object = try? JSONSerialization.jsonObject(with: data),
              let pretty = try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys]),
              var string = String(data: pretty, encoding: .utf8) else {
            return String(decoding: data.prefix(200_000), as: UTF8.self)
        }
        let limit = 300_000
        if string.utf8.count > limit {
            string = String(string.prefix(limit)) + "\n… (truncated for display)"
        }
        return string
    }
}
