//
//  VideoController.swift
//  Tvali
//
//  Drives the video on a video page from the Reader. Three ways, best first
//  (decision D1, see docs/PLAN-CONTENT-KINDS.md):
//
//  1. native  — the page publishes a direct stream (mp4 / HLS): AVPlayer.
//  2. embed   — the page publishes an embed player (og:video, embedUrl):
//               an isolated, cookie-less web view inside our own wrapper.
//  3. page    — neither: our own controls drive the page's <video> element
//               (decision D2: play, pause, seek). The picture stays in the page.
//

import AVFoundation
import Foundation
import Observation
import OSLog

private let log = Logger(subsystem: "dev.tvali", category: "video")

@MainActor
@Observable
final class VideoController {

    enum Mode: Equatable {
        case none
        case native(URL)
        case embed(URL)
        case page(NodeRef)
    }

    private(set) var mode: Mode = .none
    private(set) var subject: VideoSubject?
    /// The page's own video state (page mode).
    private(set) var pageState: PageMediaState?
    /// Each new value reloads the embedded player.
    private(set) var embedLoad = EmbedLoad(token: 0, start: 0, autoplay: false)

    @ObservationIgnored private(set) var player: AVPlayer?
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
            return
        }
        detach()
        self.subject = subject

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
        guard let ref = subject?.ref else { return }
        switch mode {
        case .native, .embed:
            Task { _ = await extractor?.mediaControl(ref, action: "pause") }
        case .page(let pageRef):
            startPolling(pageRef)
        case .none:
            break
        }
    }

    /// Called when the Reader closes: our players stop; the page video is left alone.
    func readerDidDisappear() {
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
        case .page(let ref):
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
        case .page(let ref):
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
        case .page(let ref):
            control(ref, "seek", seconds)
            control(ref, "play")
        case .none:
            break
        }
    }

    /// Whether chapter clicks can move playback in the current mode.
    var canSeek: Bool {
        switch mode {
        case .native, .page: true
        case .embed(let url): EmbedStartTime.supports(url)
        case .none: false
        }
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
