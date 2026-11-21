//
//  ReaderView.swift
//  Tvali
//
//  The Reader lens: a native, centered reading column rendered from the
//  PageModel. The live page stays alive underneath; Esc returns to it.
//

import SwiftUI

struct ReaderView: View {
    @Environment(BrowserModel.self) private var browser
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var recentlyUpdated = false
    @State private var position = ScrollPosition()
    @State private var metrics = ScrollMetrics()
    @State private var handledScrollRequest = 0
    @State private var headingTracker = ReaderHeadingTracker()

    var body: some View {
        Group {
            if let model = browser.pageModel {
                content(model)
            } else {
                loading
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(ReaderTokens.Colors.background)
        .tint(ReaderTokens.Colors.accent)
        // Scroll indicators, progress views and text selection follow the Reader style.
        .environment(\.colorScheme, ReaderTokens.theme.colorScheme)
        .onChange(of: browser.pageModel?.revision) { old, new in
            guard old != nil, new != nil, old != new else { return }
            flashLiveIndicator()
        }
        .accessibilityLabel("Reader")
    }

    // MARK: Content

    private func content(_ model: PageModel) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: ReaderTokens.Spacing.l) {
                    Color.clear.frame(height: 1).id(ReaderID.top)
                    ReaderHeader(model: model, live: recentlyUpdated, showsTitle: model.subject?.video == nil)
                    if model.limits.truncated {
                        TruncationBanner(reasons: model.limits.reasons)
                    }
                    if let video = model.subject?.video {
                        VideoSection(video: video)
                        if video.dominant {
                            // On a video page the rest is secondary (comments, suggestions).
                            PageRemainder(blocks: model.body)
                        } else {
                            BlockListView(blocks: model.body)
                        }
                    } else {
                        BlockListView(blocks: model.body)
                    }
                    Color.clear.frame(height: ReaderTokens.Spacing.xxl * 2)
                }
                // Terminal theme: soft phosphor glow around the text.
                .shadow(color: ReaderTokens.theme.glow ? ReaderTokens.Colors.textPrimary.opacity(0.28) : .clear,
                        radius: ReaderTokens.theme.glow ? 3 : 0)
                .frame(maxWidth: ReaderTokens.Reader.columnWidth, alignment: .leading)
                .padding(.horizontal, ReaderTokens.Spacing.xxl)
                .padding(.top, ReaderTokens.Spacing.xl)
                .frame(maxWidth: .infinity)
            }
            .scrollPosition($position)
            .onScrollGeometryChange(for: ScrollMetrics.self) { geometry in
                ScrollMetrics(
                    offset: geometry.contentOffset.y,
                    viewport: geometry.containerSize.height,
                    content: geometry.contentSize.height
                )
            } action: { _, new in
                metrics = new
            }
            .environment(\.openURL, OpenURLAction { url in
                handle(url, in: model, proxy: proxy)
                return .handled
            })
            .environment(\.layoutDirection, model.meta.dir == .rtl ? .rightToLeft : .leftToRight)
            .environment(\.readerHeadingTracker, headingTracker)
            .onAppear {
                let browserModel = browser
                headingTracker.onCurrentChange = { [weak browserModel] ref in
                    browserModel?.setReaderCurrentSection(ref)
                }
                // A request made while entering the Reader (open at the current section).
                if let request = browser.readerScrollRequest {
                    Task { @MainActor in
                        await Task.yield()
                        apply(request, proxy: proxy)
                    }
                }
            }
            .onChange(of: browser.readerScrollRequest) { _, request in
                if let request { apply(request, proxy: proxy) }
            }
        }
    }

    // MARK: Keyboard scrolling

    private func apply(_ request: ReaderScrollRequest, proxy: ScrollViewProxy) {
        guard request.id != handledScrollRequest else { return }
        handledScrollRequest = request.id
        let animate = request.animated && !reduceMotion
        let line: CGFloat = 64
        let half = max(80, metrics.viewport / 2)
        let maxOffset = max(0, metrics.content - metrics.viewport)

        func clamped(_ y: CGFloat) -> CGFloat { min(max(0, y), maxOffset) }

        switch request.action {
        case .line(let direction):
            position.scrollTo(y: clamped(metrics.offset + line * CGFloat(direction)))
        case .half(let direction):
            withAnimation(animate ? .easeOut(duration: 0.18) : nil) {
                position.scrollTo(y: clamped(metrics.offset + half * CGFloat(direction)))
            }
        case .top:
            withAnimation(animate ? .easeOut(duration: 0.22) : nil) {
                position.scrollTo(edge: .top)
            }
        case .bottom:
            withAnimation(animate ? .easeOut(duration: 0.22) : nil) {
                position.scrollTo(edge: .bottom)
            }
        case .heading(let ref):
            withAnimation(animate ? .easeInOut(duration: 0.25) : nil) {
                proxy.scrollTo(ReaderID.heading(ref), anchor: .top)
            }
        }
    }

    private var loading: some View {
        VStack(spacing: ReaderTokens.Spacing.m) {
            ProgressView()
                .controlSize(.small)
                .tint(ReaderTokens.Colors.textMuted)
            Text("Reading the page…")
                .font(ReaderTokens.Typography.chrome)
                .foregroundStyle(ReaderTokens.Colors.textMuted)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: Links

    /// Internal anchors scroll within the Reader; everything else goes to the page.
    private func handle(_ url: URL, in model: PageModel, proxy: ScrollViewProxy) {
        if let fragment = url.fragment(percentEncoded: false),
           isSameDocument(url, as: model.meta.url),
           let ref = ReaderAnchors.ref(forAnchor: fragment, in: model) {
            if reduceMotion {
                proxy.scrollTo(ReaderID.heading(ref), anchor: .top)
            } else {
                withAnimation(.easeInOut(duration: 0.25)) {
                    proxy.scrollTo(ReaderID.heading(ref), anchor: .top)
                }
            }
            return
        }
        browser.openLinkFromReader(url)
    }

    private func isSameDocument(_ url: URL, as pageURL: String) -> Bool {
        guard let page = URL(string: pageURL) else { return false }
        return stripped(url) == stripped(page)
    }

    private func stripped(_ url: URL) -> String {
        var components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        components?.fragment = nil
        return components?.string ?? url.absoluteString
    }

    private func flashLiveIndicator() {
        recentlyUpdated = true
        Task {
            try? await Task.sleep(for: .seconds(4))
            recentlyUpdated = false
        }
    }
}

// MARK: - Anchors

enum ReaderAnchors {
    /// Finds the heading whose anchor matches a URL fragment.
    static func ref(forAnchor anchor: String, in model: PageModel) -> NodeRef? {
        var found: NodeRef?
        func visit(_ blocks: [Block]) {
            for block in blocks where found == nil {
                switch block {
                case .heading(let heading):
                    if heading.anchor == anchor || heading.anchor?.removingPercentEncoding == anchor {
                        found = heading.ref
                    }
                case .quote(let inner): visit(inner)
                case .callout(let callout): visit(callout.blocks)
                case .list(let list): list.items.forEach(visit)
                case .definition(let items): items.forEach { visit($0.details) }
                default: break
                }
            }
        }
        visit(model.body)
        return found
    }
}

// MARK: - Header

private struct ReaderHeader: View {
    let model: PageModel
    let live: Bool
    var showsTitle = true

    var body: some View {
        VStack(alignment: .leading, spacing: ReaderTokens.Spacing.s) {
            HStack(spacing: ReaderTokens.Spacing.s) {
                Text(sourceLine)
                    .font(ReaderTokens.Typography.chrome)
                    .foregroundStyle(ReaderTokens.Colors.textMuted)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if live {
                    HStack(spacing: ReaderTokens.Spacing.xs) {
                        Circle().fill(ReaderTokens.Colors.accent).frame(width: 6, height: 6)
                        Text("live")
                    }
                    .font(ReaderTokens.Typography.chromeSmall)
                    .foregroundStyle(ReaderTokens.Colors.accent)
                    .transition(.opacity)
                    .accessibilityLabel("Page content updated")
                }
            }
            .animation(.easeOut(duration: 0.2), value: live)

            if showsTitle && !model.meta.title.isEmpty && !titleDuplicatesFirstHeading {
                Text(model.meta.title)
                    .font(ReaderTokens.Typography.prose(ReaderTokens.Reader.headingSize(level: 1), weight: .semibold))
                    .foregroundStyle(ReaderTokens.Colors.textPrimary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.bottom, ReaderTokens.Spacing.s)
        .accessibilityElement(children: .combine)
    }

    private var sourceLine: String {
        var parts: [String] = []
        if let site = model.meta.siteName, !site.isEmpty { parts.append(site) }
        if let host = URL(string: model.meta.url)?.host(), parts.first?.lowercased() != host.lowercased() {
            parts.append(host)
        }
        if let lang = model.meta.lang, !lang.isEmpty { parts.append(lang) }
        return parts.joined(separator: "  ·  ")
    }

    /// Most documentation pages start with a heading equal to the title
    /// (mdBook uses an h2); show it once.
    private var titleDuplicatesFirstHeading: Bool {
        for block in model.body.prefix(3) {
            if case .heading(let heading) = block, heading.level <= 2 {
                let headingText = heading.inlines.plainText.trimmingCharacters(in: .whitespaces)
                let title = model.meta.title
                return !headingText.isEmpty &&
                    (title.localizedCaseInsensitiveContains(headingText) || headingText.localizedCaseInsensitiveContains(title))
            }
        }
        return false
    }
}

private struct TruncationBanner: View {
    let reasons: [String]

    var body: some View {
        HStack(spacing: ReaderTokens.Spacing.s) {
            Image(systemName: "exclamationmark.triangle")
                .foregroundStyle(ReaderTokens.Colors.danger)
            Text("Partial content — extraction stopped early (\(reasons.joined(separator: ", "))). The rest is in the live page.")
                .font(ReaderTokens.Typography.prose(ReaderTokens.Reader.smallSize))
                .foregroundStyle(ReaderTokens.Colors.textSecondary)
        }
        .padding(ReaderTokens.Spacing.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: ReaderTokens.Radius.small)
                .fill(ReaderTokens.Colors.surface1)
        )
        .overlay(
            RoundedRectangle(cornerRadius: ReaderTokens.Radius.small)
                .strokeBorder(ReaderTokens.Colors.danger.opacity(0.4), lineWidth: 1)
        )
    }
}

// MARK: - Scroll tracking

nonisolated struct ScrollMetrics: Equatable, Sendable {
    var offset: CGFloat = 0
    var viewport: CGFloat = 0
    var content: CGFloat = 0
}

/// Collects heading positions inside the Reader's scroll view and reports
/// the current section: the last heading at or above the reading line.
@MainActor
final class ReaderHeadingTracker {
    /// Distance from the top of the viewport that counts as "being read".
    static let readingLine: CGFloat = 120

    var onCurrentChange: ((NodeRef?) -> Void)?
    private var positions: [String: (ref: NodeRef, minY: CGFloat)] = [:]
    private var current: NodeRef?

    func update(_ ref: NodeRef, minY: CGFloat) {
        positions[ref.nodeKey] = (ref, minY)
        var best: (ref: NodeRef, minY: CGFloat)?
        for entry in positions.values where entry.minY <= Self.readingLine {
            if best == nil || entry.minY > best!.minY { best = entry }
        }
        let next = best?.ref
        if next != current {
            current = next
            onCurrentChange?(next)
        }
    }
}

extension EnvironmentValues {
    @Entry var readerHeadingTracker: ReaderHeadingTracker? = nil
}

// MARK: - Video page remainder

/// The rest of a video page, collapsed by default.
private struct PageRemainder: View {
    let blocks: [Block]
    @State private var expanded = false

    var body: some View {
        if !blocks.isEmpty {
            VStack(alignment: .leading, spacing: ReaderTokens.Spacing.l) {
                Button {
                    expanded.toggle()
                } label: {
                    HStack(spacing: ReaderTokens.Spacing.s) {
                        Image(systemName: expanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 10, weight: .semibold))
                        Text("More from the page")
                            .font(ReaderTokens.Typography.prose(ReaderTokens.Reader.headingSize(level: 3), weight: .medium))
                        Text("\(blocks.count) blocks")
                            .font(ReaderTokens.Typography.chromeSmall)
                            .foregroundStyle(ReaderTokens.Colors.textMuted)
                    }
                    .foregroundStyle(ReaderTokens.Colors.textPrimary)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(expanded ? "Hide the rest of the page" : "Show the rest of the page")

                if expanded {
                    BlockListView(blocks: blocks)
                }
            }
            .padding(.top, ReaderTokens.Spacing.m)
        }
    }
}
