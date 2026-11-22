//
//  VideoController.swift
//  Tvali
//
//  Drives the video on a video page from the Reader. Best first
//  (decisions D1/D2, see docs/PLAN-CONTENT-KINDS.md):
//
//  0. live    — the page's own player, shown in a window cut out of the live
//               page (no second player; playback continues when switching).
//  1. native  — the page publishes a direct stream (mp4 / HLS): AVPlayer.
//  2. embed   — the page publishes an embed player (og:video, embedUrl):
//               an isolated, cookie-less web view inside our own wrapper.
//  3. page    — neither: our own controls drive the page's <video> element
//               (decision D2: play, pause, seek). The picture stays in the page.
//

import AVFoundation
import Foundation
import WebKit
import Observation
import OSLog

private let log = Logger(subsystem: "dev.tvali", category: "video")

@MainActor
@Observable
final class VideoController {

    enum Mode: Equatable {
        case none
        case live(NodeRef)
        case native(URL)
        case embed(URL)
        case page(NodeRef)
    }

    private(set) var mode: Mode = .none
    private(set) var subject: VideoSubject?
    /// The page's own video state (page mode).
    private(set) var pageState: PageMediaState?
    /// Width ÷ height of the page player, so the live window matches it (no page around it).
    private(set) var liveAspect: CGFloat = 16.0 / 9.0
    /// Each new value reloads the embedded player.
    private(set) var embedLoad = EmbedLoad(token: 0, start: 0, autoplay: false)

    @ObservationIgnored private(set) var player: AVPlayer?
    /// True while the Reader shows this video.
    @ObservationIgnored private var readerVisible = false
    @ObservationIgnored private var pollTask: Task<Void, Never>?
    @ObservationIgnored private weak var extractor: ExtractorBridge?

    init(extractor: ExtractorBridge) {
        self.extractor = extractor
    }

    /// The origin the embed wrapper identifies as: the app itself
    /// (`https://<bundle id>`), which is what YouTube asks native apps to send.
    /// Using the provider's own origin is rejected ("Error 152"), and no
    /// origin at all is rejected too ("Error 153").
    nonisolated static let appOrigin: URL = {
        let id = (Bundle.main.bundleIdentifier ?? "tvali.app").lowercased()
        return URL(string: "https://\(id)/") ?? URL(string: "https://tvali.app/")!
    }()

    var embedBaseURL: URL? { Self.appOrigin }

    // MARK: Lifecycle

    /// Prepares the best available mode for the page's video.
    func attach(_ subject: VideoSubject?, pageURL: URL?) {
        guard let subject else {
            detach()
            return
        }
        // Same video (a new revision of the page): keep playback as is.
        if let current = self.subject, Self.identity(current) == Self.identity(subject), mode != .none {
            self.subject = subject
            if case .live = mode, let ref = subject.ref {
                // Players often replace their <video> element after the first load.
                mode = .live(ref)
            } else if !readerVisible, subject.dominant, let ref = subject.ref {
                // The page's player appeared later than its metadata (TED): prefer it.
                player?.pause()
                player = nil
                mode = .live(ref)
                log.info("video: upgraded to live(page player)")
            }
            return
        }
        detach()
        self.subject = subject

        // The page's own, visible player first.
        if subject.dominant, let ref = subject.ref {
            mode = .live(ref)
            log.info("video: live(page player) chapters=\(subject.chapters.count) title=\(subject.title, privacy: .public)")
            return
        }
        setUpFallback(subject)
    }

    /// The live window couldn't find the player on screen: use the next tier.
    func fallBackFromLiveWindow() {
        guard case .live = mode, let subject else { return }
        log.info("video: live window unavailable, falling back")
        setUpFallback(subject)
    }

    private func setUpFallback(_ subject: VideoSubject) {
        if let direct = subject.directSources.first.flatMap({ URL(string: $0.url) }) {
            let player = AVPlayer(url: direct)
            player.automaticallyWaitsToMinimizeStalling = true
            self.player = player
            mode = .native(direct)
        } else if let embed = subject.embedUrl.flatMap(URL.init(string:)) {
            embedLoad = EmbedLoad(token: embedLoad.token + 1, start: 0, autoplay: false)
            mode = .embed(embed)
        } else if let ref = subject.ref {
            mode = .page(ref)
            startPolling(ref)
        } else {
            mode = .none
        }
        log.info("video: \(String(describing: self.mode), privacy: .public) chapters=\(subject.chapters.count) transcript=\(subject.transcript.count) dominant=\(subject.dominant) title=\(subject.title, privacy: .public)")
    }

    /// What makes two extractions "the same video": the title and the main URL.
    /// Later revisions often add sources or transcript lines; that must not restart playback.
    nonisolated static func identity(_ video: VideoSubject) -> String {
        video.title + "|" + (video.directSources.first?.url ?? video.embedUrl ?? video.ref?.nodeKey ?? "")
    }

    /// Stops our players. The page's own video keeps whatever state it had.
    func detach() {
        player?.pause()
        player = nil
        pollTask?.cancel()
        pollTask = nil
        pageState = nil
        mode = .none
        subject = nil
    }

    /// Called when the Reader opens: avoid two videos playing at once.
    func readerDidAppear() {
        readerVisible = true
        guard let ref = subject?.ref else { return }
        switch mode {
        case .native, .embed:
            Task { _ = await extractor?.mediaControl(ref, action: "pause") }
        case .page(let pageRef), .live(let pageRef):
            startPolling(pageRef)
        case .none:
            break
        }
    }

    /// Called when the Reader closes: our players stop; the page video is left alone.
    func readerDidDisappear() {
        readerVisible = false
        player?.pause()
        pollTask?.cancel()
        pollTask = nil
        if case .embed = mode {
            // Reloading without autoplay stops the embedded player's audio.
            embedLoad = EmbedLoad(token: embedLoad.token + 1, start: 0, autoplay: false)
        }
    }

    // MARK: Controls

    func togglePlay() {
        log.info("video: toggle play in \(String(describing: self.mode).prefix(12), privacy: .public)")
        switch mode {
        case .native:
            guard let player else { return }
            if player.timeControlStatus == .paused { player.play() } else { player.pause() }
        case .page(let ref), .live(let ref):
            control(ref, "toggle")
        case .embed, .none:
            break // the embedded player has its own controls
        }
    }

    func skip(_ seconds: Double) {
        switch mode {
        case .native:
            guard let player else { return }
            let target = max(0, player.currentTime().seconds + seconds)
            player.seek(to: CMTime(seconds: target, preferredTimescale: 600))
        case .page(let ref), .live(let ref):
            control(ref, "skip", seconds)
        case .embed, .none:
            break
        }
    }

    /// Jump to a chapter / transcript line.
    func seek(to seconds: Double) {
        log.info("video: seek to \(seconds) in \(String(describing: self.mode).prefix(12), privacy: .public)")
        switch mode {
        case .native:
            guard let player else { return }
            player.seek(to: CMTime(seconds: seconds, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
            player.play()
        case .embed:
            embedLoad = EmbedLoad(token: embedLoad.token + 1, start: seconds, autoplay: true)
        case .page(let ref), .live(let ref):
            control(ref, "seek", seconds)
            control(ref, "play")
        case .none:
            break
        }
    }

    /// Whether chapter clicks can move playback in the current mode.
    var canSeek: Bool {
        switch mode {
        case .native, .page, .live: true
        case .embed(let url): EmbedStartTime.supports(url)
        case .none: false
        }
    }

    // MARK: Live window

    /// Zooms and offsets the live page so its player fills `container`.
    /// Returns false when the player can't be measured (hidden, gone).
    func positionLiveWindow(webView: WKWebView, in container: NSView, recenter: Bool = true) async -> Bool {
        guard case .live(let ref) = mode, let extractor else { return false }
        let slot = container.bounds.size
        guard slot.width > 10, slot.height > 10 else { return true }

        if recenter, webView.magnification != 1 { webView.setMagnification(1, centeredAt: .zero) }
        guard let measured = await extractor.mediaRect(ref, center: recenter), measured.width > 0, measured.height > 0 else {
            return false
        }
        // getBoundingClientRect is in CSS px, unaffected by magnification.
        let first = measured

        // The window takes the player's shape (clamped 4:3 … 21:9); the slot re-lays out when it changes.
        let aspect = min(21.0 / 9.0, max(4.0 / 3.0, first.width / first.height))
        if abs(aspect - liveAspect) > 0.02 {
            liveAspect = aspect
            return true
        }
        let fit = min(slot.width / first.width, slot.height / first.height)
        let magnification = min(4, max(0.25, fit))
        // Re-checks only touch the zoom when it really changed (avoids flicker).
        if recenter || abs(webView.magnification - magnification) > 0.01 {
            webView.setMagnification(magnification, centeredAt: .zero)
            try? await Task.sleep(for: .milliseconds(60))
        }
        guard case .live = mode, let rect = await extractor.mediaRect(ref, center: false) else { return false }

        // Element position in web view points: CSS px relative to the visual viewport × scale.
        let scale = rect.scale > 0 ? rect.scale : magnification
        let x = (rect.x - rect.viewportLeft) * scale
        let y = (rect.y - rect.viewportTop) * scale
        let width = rect.width * scale
        let height = rect.height * scale
        let origin = CGPoint(x: (slot.width - width) / 2 - x, y: (slot.height - height) / 2 - y)
        let moved = abs(origin.x - webView.frame.origin.x) > 0.5 || abs(origin.y - webView.frame.origin.y) > 0.5
        webView.setFrameOrigin(origin)
        if recenter || moved { log.info("video: live window slot=\(Int(slot.width))x\(Int(slot.height)) player=\(Int(first.width))x\(Int(first.height)) zoom=\(scale, format: .fixed(precision: 2)) at \(Int(x)),\(Int(y))") }
        return true
    }

    // MARK: Page mode

    private func control(_ ref: NodeRef, _ action: String, _ value: Double = 0) {
        Task {
            if let state = await extractor?.mediaControl(ref, action: action, value: value) {
                pageState = state
            }
        }
    }

    private func startPolling(_ ref: NodeRef) {
        pollTask?.cancel()
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                if let state = await self.extractor?.mediaControl(ref, action: "state") {
                    if self.pageState != state { self.pageState = state }
                }
                try? await Task.sleep(for: .milliseconds(500))
            }
        }
    }
}

/// One load of the embedded player.
nonisolated struct EmbedLoad: Equatable, Sendable {
    let token: Int
    let start: Double
    let autoplay: Bool
}

// MARK: - Embed start times

/// How to start a provider's embed player at a time. Providers without a
/// known parameter simply restart from the beginning.
nonisolated enum EmbedStartTime {

    static func supports(_ url: URL) -> Bool {
        let host = url.host()?.lowercased() ?? ""
        return host.contains("youtube") || host.contains("vimeo")
    }

    /// The embed URL with autoplay and the start time applied.
    static func url(_ base: URL, start: Double, autoplay: Bool) -> URL {
        guard var components = URLComponents(url: base, resolvingAgainstBaseURL: false) else { return base }
        let host = base.host()?.lowercased() ?? ""
        var items = components.queryItems ?? []
        func set(_ name: String, _ value: String) {
            items.removeAll { $0.name == name }
            items.append(URLQueryItem(name: name, value: value))
        }
        if autoplay { set("autoplay", "1") }
        if host.contains("youtube") {
            if start > 0 { set("start", String(Int(start))) }
            set("playsinline", "1")
            set("origin", VideoController.appOrigin.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/")))
        } else if host.contains("vimeo"), start > 0 {
            components.fragment = "t=\(Int(start))s"
        }
        components.queryItems = items.isEmpty ? nil : items
        return components.url ?? base
    }
}

// MARK: - Formatting

nonisolated enum VideoTime {
    /// 75 → "1:15", 3725 → "1:02:05".
    static func string(_ seconds: Double) -> String {
        let total = max(0, Int(seconds.rounded(.down)))
        let h = total / 3600, m = (total % 3600) / 60, s = total % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }
}
