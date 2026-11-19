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
    @FocusState private var focused: Bool
    @State private var recentlyUpdated = false

    var body: some View {
        Group {
            if let model = browser.pageModel {
                content(model)
            } else {
                loading
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Tokens.Colors.background)
        .tint(Tokens.Colors.accent)
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onExitCommand {
            browser.leaveReader()
        }
        .onAppear {
            focused = true
        }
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
                LazyVStack(alignment: .leading, spacing: Tokens.Spacing.l) {
                    Color.clear.frame(height: 1).id(ReaderID.top)
                    ReaderHeader(model: model, live: recentlyUpdated)
                    if model.limits.truncated {
                        TruncationBanner(reasons: model.limits.reasons)
                    }
                    BlockListView(blocks: model.body)
                    Color.clear.frame(height: Tokens.Spacing.xxl * 2)
                }
                .frame(maxWidth: Tokens.Reader.columnWidth, alignment: .leading)
                .padding(.horizontal, Tokens.Spacing.xxl)
                .padding(.top, Tokens.Spacing.xl)
                .frame(maxWidth: .infinity)
            }
            .environment(\.openURL, OpenURLAction { url in
                handle(url, in: model, proxy: proxy)
                return .handled
            })
            .environment(\.layoutDirection, model.meta.dir == .rtl ? .rightToLeft : .leftToRight)
        }
    }

    private var loading: some View {
        VStack(spacing: Tokens.Spacing.m) {
            ProgressView()
                .controlSize(.small)
                .tint(Tokens.Colors.textMuted)
            Text("Reading the page…")
                .font(Tokens.Typography.chrome)
                .foregroundStyle(Tokens.Colors.textMuted)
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

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s) {
            HStack(spacing: Tokens.Spacing.s) {
                Text(sourceLine)
                    .font(Tokens.Typography.chrome)
                    .foregroundStyle(Tokens.Colors.textMuted)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if live {
                    HStack(spacing: Tokens.Spacing.xs) {
                        Circle().fill(Tokens.Colors.accent).frame(width: 6, height: 6)
                        Text("live")
                    }
                    .font(Tokens.Typography.chromeSmall)
                    .foregroundStyle(Tokens.Colors.accent)
                    .transition(.opacity)
                    .accessibilityLabel("Page content updated")
                }
            }
            .animation(.easeOut(duration: 0.2), value: live)

            if !model.meta.title.isEmpty && !titleDuplicatesFirstHeading {
                Text(model.meta.title)
                    .font(Tokens.Typography.prose(Tokens.Reader.headingSize(level: 1), weight: .semibold))
                    .foregroundStyle(Tokens.Colors.textPrimary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.bottom, Tokens.Spacing.s)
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
        HStack(spacing: Tokens.Spacing.s) {
            Image(systemName: "exclamationmark.triangle")
                .foregroundStyle(Tokens.Colors.danger)
            Text("Partial content — extraction stopped early (\(reasons.joined(separator: ", "))). The rest is in the live page.")
                .font(Tokens.Typography.prose(Tokens.Reader.smallSize))
                .foregroundStyle(Tokens.Colors.textSecondary)
        }
        .padding(Tokens.Spacing.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: Tokens.Radius.small)
                .fill(Tokens.Colors.surface1)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Tokens.Radius.small)
                .strokeBorder(Tokens.Colors.danger.opacity(0.4), lineWidth: 1)
        )
    }
}
