//
//  VideoViews.swift
//  Tvali
//
//  The video part of the Reader: player (native / embed / page controls),
//  title line, chapters, description and transcript. Uses ReaderTokens so
//  it follows the Reader style.
//

import AVKit
import OSLog
import SwiftUI
import WebKit

private let embedLog = Logger(subsystem: "dev.tvali", category: "video")

struct VideoSection: View {
    @Environment(BrowserModel.self) private var browser
    let video: VideoSubject

    @State private var descriptionExpanded = false
    @State private var transcriptExpanded = false

    private var controller: VideoController { browser.video }

    var body: some View {
        VStack(alignment: .leading, spacing: ReaderTokens.Spacing.l) {
            player
            header
            if !video.chapters.isEmpty {
                ChapterList(chapters: video.chapters, canSeek: controller.canSeek, current: currentTime) { time in
                    controller.seek(to: time)
                }
            }
            if let description = video.description, !description.isEmpty {
                descriptionView(description)
            }
            if !video.transcript.isEmpty {
                transcriptView
            }
        }
        .onAppear { controller.readerDidAppear() }
        .onDisappear { controller.readerDidDisappear() }
    }

    private var currentTime: Double? {
        switch controller.mode {
        case .page, .live: controller.pageState?.time
        default: nil
        }
    }

    // MARK: Player

    @ViewBuilder
    private var player: some View {
        let aspect: CGFloat = 16.0 / 9.0
        switch controller.mode {
        case .native:
            if let avPlayer = controller.player {
                NativePlayerView(player: avPlayer)
                    .aspectRatio(aspect, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: ReaderTokens.Radius.medium))
                    .accessibilityLabel("Video: \(video.title)")
            }
        case .embed(let url):
            EmbedPlayerView(
                embedURL: url,
                baseURL: controller.embedBaseURL,
                load: controller.embedLoad,
                onExternalLink: { browser.openLinkFromReader($0) }
            )
            .aspectRatio(aspect, contentMode: .fit)
            .background(Color.black)
            .clipShape(RoundedRectangle(cornerRadius: ReaderTokens.Radius.medium))
            .accessibilityLabel("Embedded video player: \(video.title)")
        case .live:
            LiveWindowSlot(browser: browser)
                .aspectRatio(controller.liveAspect, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: ReaderTokens.Radius.medium))
                .accessibilityLabel("Video player: \(video.title)")
        case .page(let ref):
            PagePlayerShell(video: video, ref: ref)
        case .none:
            PortalCard(portal: PortalBlock(reason: .media, label: "Video: \(video.title)", ref: video.ref))
        }
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: ReaderTokens.Spacing.xs) {
            Text(video.title)
                .font(ReaderTokens.Typography.prose(ReaderTokens.Reader.headingSize(level: 2), weight: .semibold))
                .foregroundStyle(ReaderTokens.Colors.textPrimary)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
            Text(metaLine)
                .font(ReaderTokens.Typography.chromeSmall)
                .foregroundStyle(ReaderTokens.Colors.textMuted)
        }
        .accessibilityElement(children: .combine)
    }

    private var metaLine: String {
        var parts: [String] = []
        if let channel = video.channel, !channel.isEmpty { parts.append(channel) }
        if let published = video.published, let date = Self.date(published) { parts.append(date) }
        if let duration = video.duration { parts.append(VideoTime.string(duration)) }
        switch controller.mode {
        case .native: parts.append("native stream")
        case .embed(let url): parts.append("player: \(url.host() ?? "embed")")
        case .page: parts.append("page player")
        case .live: parts.append("original player")
        case .none: break
        }
        return parts.joined(separator: "  ·  ")
    }

    private static func date(_ string: String) -> String? {
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime]
        let short = ISO8601DateFormatter()
        short.formatOptions = [.withFullDate]
        guard let date = iso.date(from: string) ?? short.date(from: String(string.prefix(10))) else { return nil }
        return date.formatted(date: .abbreviated, time: .omitted)
    }

    // MARK: Description

    private func descriptionView(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: ReaderTokens.Spacing.s) {
            Text(Linkifier.attributed(text, size: ReaderTokens.Reader.smallSize + 1))
                .lineSpacing(ReaderTokens.Reader.proseLineSpacing - 2)
                .lineLimit(descriptionExpanded ? nil : 6)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            if text.count > 400 || text.filter({ $0 == "\n" }).count > 5 {
                Button(descriptionExpanded ? "Show less" : "Show more") {
                    descriptionExpanded.toggle()
                }
                .buttonStyle(LensButtonStyle())
            }
        }
        .padding(ReaderTokens.Spacing.m)
        .background(
            RoundedRectangle(cornerRadius: ReaderTokens.Radius.medium)
                .fill(ReaderTokens.Colors.surface1)
        )
    }

    // MARK: Transcript

    private var transcriptView: some View {
        VStack(alignment: .leading, spacing: ReaderTokens.Spacing.s) {
            Button {
                transcriptExpanded.toggle()
            } label: {
                HStack(spacing: ReaderTokens.Spacing.s) {
                    Image(systemName: transcriptExpanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                    Text("Transcript")
                        .font(ReaderTokens.Typography.prose(ReaderTokens.Reader.headingSize(level: 3), weight: .medium))
                    Text("\(video.transcript.count) lines")
                        .font(ReaderTokens.Typography.chromeSmall)
                        .foregroundStyle(ReaderTokens.Colors.textMuted)
                }
                .foregroundStyle(ReaderTokens.Colors.textPrimary)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(transcriptExpanded ? "Hide transcript" : "Show transcript")

            if transcriptExpanded {
                LazyVStack(alignment: .leading, spacing: ReaderTokens.Spacing.s) {
                    ForEach(Array(video.transcript.enumerated()), id: \.offset) { _, line in
                        HStack(alignment: .firstTextBaseline, spacing: ReaderTokens.Spacing.m) {
                            if let time = line.time {
                                Button(VideoTime.string(time)) { controller.seek(to: time) }
                                    .buttonStyle(.plain)
                                    .font(ReaderTokens.Typography.code(12))
                                    .foregroundStyle(ReaderTokens.Colors.accent)
                                    .disabled(!controller.canSeek)
                                    .frame(minWidth: 44, alignment: .trailing)
                            }
                            Text(line.text)
                                .font(ReaderTokens.Typography.prose(ReaderTokens.Reader.proseSize))
                                .foregroundStyle(ReaderTokens.Colors.textSecondary)
                                .lineSpacing(ReaderTokens.Reader.proseLineSpacing - 2)
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Chapters

struct ChapterList: View {
    let chapters: [VideoChapter]
    let canSeek: Bool
    let current: Double?
    let onSelect: (Double) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(ReaderTokens.theme.bracketLabels ? "[CHAPTERS]" : "Chapters")
                .font(ReaderTokens.Typography.mono(11, weight: .semibold))
                .foregroundStyle(ReaderTokens.Colors.textMuted)
                .padding(.bottom, ReaderTokens.Spacing.xs)
            ForEach(Array(chapters.enumerated()), id: \.offset) { index, chapter in
                let isCurrent = isCurrent(index)
                Button {
                    onSelect(chapter.time)
                } label: {
                    HStack(alignment: .firstTextBaseline, spacing: ReaderTokens.Spacing.m) {
                        Text(timeLabel(chapter.time))
                            .font(ReaderTokens.Typography.code(12.5))
                            .foregroundStyle(ReaderTokens.Colors.accent)
                            .frame(minWidth: 56, alignment: .leading)
                        Text(chapter.title)
                            .font(ReaderTokens.Typography.prose(ReaderTokens.Reader.smallSize + 1, weight: isCurrent ? .semibold : .regular))
                            .foregroundStyle(isCurrent ? ReaderTokens.Colors.textPrimary : ReaderTokens.Colors.textSecondary)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 5)
                    .padding(.horizontal, ReaderTokens.Spacing.s)
                    .background(
                        RoundedRectangle(cornerRadius: ReaderTokens.Radius.small)
                            .fill(isCurrent ? ReaderTokens.Colors.surface2 : .clear)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!canSeek)
                .help(canSeek ? "Play from \(VideoTime.string(chapter.time))" : "This player can't jump to a time")
                .accessibilityLabel("Chapter \(chapter.title), at \(VideoTime.string(chapter.time))")
            }
        }
    }

    private func timeLabel(_ time: Double) -> String {
        ReaderTokens.theme.bracketLabels ? "[\(VideoTime.string(time))]" : VideoTime.string(time)
    }

    private func isCurrent(_ index: Int) -> Bool {
        guard let current else { return false }
        let start = chapters[index].time
        let end = index + 1 < chapters.count ? chapters[index + 1].time : .infinity
        return current >= start && current < end
    }
}

// MARK: - Page player shell (mode 3)

/// Our own controls for the page's <video>: the picture stays in the page,
/// the Reader drives it (play / pause / skip / chapters) and can reveal it.
struct PagePlayerShell: View {
    @Environment(BrowserModel.self) private var browser
    let video: VideoSubject
    let ref: NodeRef

    var body: some View {
        let state = browser.video.pageState
        VStack(alignment: .leading, spacing: 0) {
            ZStack {
                if let poster = video.poster {
                    ReaderImageView(image: ImageResource(src: poster, alt: video.title, width: nil, height: nil, ref: ref, decorative: false))
                } else {
                    Rectangle().fill(ReaderTokens.Colors.surface2)
                }
            }
            .frame(maxWidth: .infinity)
            .aspectRatio(16.0 / 9.0, contentMode: .fit)
            .clipped()

            HStack(spacing: ReaderTokens.Spacing.m) {
                controlButton(state?.paused == false ? "pause.fill" : "play.fill",
                              state?.paused == false ? "Pause" : "Play") { browser.video.togglePlay() }
                controlButton("gobackward.10", "Back 10 seconds") { browser.video.skip(-10) }
                controlButton("goforward.10", "Forward 10 seconds") { browser.video.skip(10) }
                Text(timeText(state))
                    .font(ReaderTokens.Typography.code(12))
                    .foregroundStyle(ReaderTokens.Colors.textSecondary)
                Spacer()
                Button {
                    browser.revealFromReader(ref)
                } label: {
                    HStack(spacing: ReaderTokens.Spacing.xs) {
                        Text("Watch in page")
                        Image(systemName: "arrow.up.right")
                    }
                }
                .buttonStyle(LensButtonStyle())
            }
            .padding(ReaderTokens.Spacing.m)
            .background(ReaderTokens.Colors.surface1)
        }
        .clipShape(RoundedRectangle(cornerRadius: ReaderTokens.Radius.medium))
        .overlay(
            RoundedRectangle(cornerRadius: ReaderTokens.Radius.medium)
                .strokeBorder(ReaderTokens.Colors.border, lineWidth: 1)
        )
    }

    private func timeText(_ state: PageMediaState?) -> String {
        guard let state else { return "—" }
        let duration = state.duration ?? video.duration
        return VideoTime.string(state.time) + (duration.map { " / " + VideoTime.string($0) } ?? "")
    }

    private func controlButton(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(ReaderTokens.Colors.textPrimary)
                .frame(width: 30, height: 30)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
    }
}

// MARK: - Native player (mode 1)

struct NativePlayerView: NSViewRepresentable {
    let player: AVPlayer

    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.player = player
        view.controlsStyle = .inline
        view.allowsPictureInPicturePlayback = true
        view.showsFullScreenToggleButton = true
        return view
    }

    func updateNSView(_ view: AVPlayerView, context: Context) {
        if view.player !== player { view.player = player }
    }
}

// MARK: - Embedded player (mode 2)

/// The provider's own player in an isolated web view: non-persistent data
/// store (no cookies), no extractor, no message handlers. It is wrapped in a
/// tiny local page whose origin is the page being read, so providers that
/// check the embedding site (YouTube's "Error 153") accept it.
struct EmbedPlayerView: NSViewRepresentable {
    let embedURL: URL
    let baseURL: URL?
    let load: EmbedLoad
    let onExternalLink: (URL) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onExternalLink: onExternalLink)
    }

    func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.mediaTypesRequiringUserActionForPlayback = []
        configuration.preferences.isElementFullscreenEnabled = true
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.navigationDelegate = context.coordinator
        view.uiDelegate = context.coordinator
        view.underPageBackgroundColor = .black
        reload(view, coordinator: context.coordinator)
        return view
    }

    func updateNSView(_ view: WKWebView, context: Context) {
        guard context.coordinator.loaded != load || context.coordinator.loadedURL != embedURL else { return }
        reload(view, coordinator: context.coordinator)
    }

    private func reload(_ view: WKWebView, coordinator: Coordinator) {
        coordinator.loaded = load
        coordinator.loadedURL = embedURL
        let src = EmbedStartTime.url(embedURL, start: load.start, autoplay: load.autoplay)
        let escaped = src.absoluteString
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "\"", with: "&quot;")
        let html = """
        <!doctype html><html><head><meta name="referrer" content="strict-origin-when-cross-origin">
        <style>html,body{margin:0;height:100%;background:#000}iframe{border:0;width:100%;height:100%}</style></head>
        <body><iframe src="\(escaped)" allow="autoplay; encrypted-media; picture-in-picture; fullscreen"
        allowfullscreen referrerpolicy="strict-origin-when-cross-origin"></iframe></body></html>
        """
        view.loadHTMLString(html, baseURL: baseURL)
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        let onExternalLink: (URL) -> Void
        var loaded: EmbedLoad?
        var loadedURL: URL?

        init(onExternalLink: @escaping (URL) -> Void) {
            self.onExternalLink = onExternalLink
        }

        /// Frames inside the player load freely; any attempt to navigate the
        /// wrapper itself (e.g. clicking the provider logo) opens in the main browser.
        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void
        ) {
            let isMainFrame = navigationAction.targetFrame?.isMainFrame ?? true
            #if DEBUG
            if !isMainFrame, let frame = navigationAction.targetFrame, playerFrame == nil { playerFrame = frame }
            #endif
            if !isMainFrame || navigationAction.navigationType == .other {
                decisionHandler(.allow)
                return
            }
            decisionHandler(.cancel)
            if let url = navigationAction.request.url, let scheme = url.scheme, scheme.hasPrefix("http") {
                onExternalLink(url)
            }
        }

        #if DEBUG
        /// Development aid: log what the player frame shows (e.g. YouTube's "Error 153").
        private var playerFrame: WKFrameInfo?

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(4))
                guard let frame = self.playerFrame else { return }
                let text = try? await webView.evaluateJavaScript(
                    "document.body ? document.body.innerText.replace(/\\s+/g, ' ').slice(0, 160) : ''",
                    in: frame, contentWorld: .defaultClient
                )
                embedLog.notice("embed frame \(frame.request.url?.host() ?? "?", privacy: .public): \(String(describing: text ?? "—"), privacy: .public)")
            }
        }
        #endif

        func webView(
            _ webView: WKWebView,
            createWebViewWith configuration: WKWebViewConfiguration,
            for navigationAction: WKNavigationAction,
            windowFeatures: WKWindowFeatures
        ) -> WKWebView? {
            if let url = navigationAction.request.url { onExternalLink(url) }
            return nil
        }
    }
}

// MARK: - Description links

/// Plain text with http(s) URLs turned into links (no HTML involved).
nonisolated enum Linkifier {
    static func attributed(_ text: String, size: CGFloat) -> AttributedString {
        var result = AttributedString(text)
        result.font = ReaderTokens.Typography.prose(size)
        result.foregroundColor = ReaderTokens.Colors.textSecondary
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return result }
        let ns = text as NSString
        for match in detector.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            guard let url = match.url, let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http",
                  let range = Range(match.range, in: text),
                  let lower = AttributedString.Index(range.lowerBound, within: result),
                  let upper = AttributedString.Index(range.upperBound, within: result) else { continue }
            result[lower..<upper].link = url
            result[lower..<upper].foregroundColor = ReaderTokens.Colors.accent
            if ReaderTokens.theme.linkUnderline { result[lower..<upper].underlineStyle = .single }
        }
        return result
    }
}
