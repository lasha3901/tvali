//
//  BrowserModel.swift
//  Tvali
//
//  Owns the single live WKWebView and exposes its state to SwiftUI.
//  The web view is created once and never discarded: lenses render
//  next to or on top of it, never instead of it.
//

import AppKit
import Observation
import OSLog
import SwiftUI
import UniformTypeIdentifiers
import WebKit

private let log = Logger(subsystem: "dev.tvali", category: "extraction")

/// A failed page load, shown natively instead of WebKit's blank page.
struct LoadError: Equatable {
    let url: URL?
    let message: String
}

@MainActor
@Observable
final class BrowserModel: NSObject {

    // MARK: Observable state

    private(set) var url: URL?
    private(set) var title: String = ""
    private(set) var canGoBack = false
    private(set) var canGoForward = false
    private(set) var isLoading = false
    private(set) var progress: Double = 0
    private(set) var loadError: LoadError?
    /// Short, transient message shown in a chip (e.g. "Download refused").
    private(set) var statusMessage: String?
    /// Incremented whenever something asks the address field to take focus (⌘L).
    private(set) var addressFocusRequest = 0
    /// Mirrors the address field's focus so the key router never steals typing.
    @ObservationIgnored var isAddressFieldFocused = false
    /// Mirrors the lens-failure note field's focus (same reason as above).
    @ObservationIgnored var isNoteFieldFocused = false

    // MARK: Observation log

    let observations = ObservationStore()
    /// The visit currently being recorded.
    @ObservationIgnored private(set) var visitID: UUID?
    @ObservationIgnored private var visitDocumentKey: String?
    /// A real (provisional) navigation happened since the visit started.
    @ObservationIgnored private var navigationSinceVisit = false
    /// Non-blocking "why back to the page?" chip, shown after leaving a lens.
    private(set) var returnPrompt: ReturnPrompt?
    /// "Lens failed" note panel (⌘⇧L).
    private(set) var failurePrompt: FailurePrompt?
    @ObservationIgnored private var returnPromptTask: Task<Void, Never>?

    // MARK: Extraction state

    /// Latest PageModel for the current page, or nil if none has arrived yet.
    private(set) var pageModel: PageModel?
    /// Raw JSON of `pageModel` (for the debug panel).
    private(set) var pageModelData: Data?
    /// Anything the sanitizer dropped from the latest model.
    private(set) var extractionNotes: [String] = []
    /// Last extractor / decoding error, if any.
    private(set) var extractionError: String?
    /// True while keyboard focus in the page is inside an editable element.
    private(set) var isEditableFocused = false
    /// Debug side panel visibility (⌘⇧D).
    private(set) var isDebugPanelVisible = false

    // MARK: Outline state

    private(set) var isOutlineVisible = false
    /// True while j/k/h/l/Return drive the outline instead of the content.
    private(set) var isOutlineFocused = false
    private(set) var outline = OutlineState()
    /// The section being read (top of the native viewport or of the Reader).
    private(set) var currentSection: NodeRef?
    /// Scroll commands for the Reader; the id makes repeated commands distinct.
    private(set) var readerScrollRequest: ReaderScrollRequest?
    @ObservationIgnored private var readerScrollCounter = 0
    @ObservationIgnored private var sectionAtReaderEntry: NodeRef?
    @ObservationIgnored private var keyRouter: KeyRouter?

    // MARK: Lens state

    enum ViewMode: Equatable {
        case native
        case reader
    }

    /// What the window shows on top of the (always alive) web view.
    private(set) var viewMode: ViewMode = .native
    /// Set when a navigation started from inside the Reader (link, reload,
    /// back/forward): the Reader stays open if the new page is a document.
    @ObservationIgnored private var keepReaderAfterNavigation = false
    @ObservationIgnored private var readerDecisionTask: Task<Void, Never>?

    /// Reader is offered for anything that is not an application and has real content.
    var isReaderAvailable: Bool {
        guard let model = pageModel, model.classification.kind != .application else { return false }
        if model.subject?.video != nil { return true }
        return model.body.contains { block in
            if case .portal = block { return false }
            return true
        }
    }

    /// Quiet "Reader available" hint: only for confident documents, only in native view.
    var shouldHintReader: Bool {
        guard viewMode == .native, isReaderAvailable, let model = pageModel else { return false }
        let kind = model.classification.kind
        return (kind == .document || kind == .video) && model.classification.confidence >= 0.5
    }

    /// The live page. Source of truth for everything the lenses show.
    let webView: WKWebView
    /// Bridge to extractor.js running in its isolated content world.
    let extractor = ExtractorBridge()
    /// Plays the page's video in the Reader (native stream, embed, or page controls).
    @ObservationIgnored private(set) lazy var video = VideoController(extractor: extractor)

    /// Display title: page title, else host, else empty.
    var displayTitle: String {
        if !title.isEmpty { return title }
        return url?.host() ?? ""
    }

    // MARK: Init

    override init() {
        let configuration = WKWebViewConfiguration()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true
        configuration.websiteDataStore = .default()
        // Page-requested full screen (video players' ⛶ button) is off by default in WKWebView.
        configuration.preferences.isElementFullscreenEnabled = true
        configuration.allowsAirPlayForMediaPlayback = true
        // Picture in Picture: macOS has no public switch (the configuration property is
        // iOS-only) and WKWebView reports no PiP support by default. WebKit's own
        // preference is set only if WebKit actually has it, so this can't crash.
        let pipSetter = Selector(("_setAllowsPictureInPictureMediaPlayback:"))
        if configuration.preferences.responds(to: pipSetter) {
            configuration.preferences.setValue(true, forKey: "allowsPictureInPictureMediaPlayback")
        }

        var installError: String?
        do {
            try extractor.install(into: configuration)
        } catch {
            installError = error.localizedDescription
        }

        webView = TvaliWebView(frame: .zero, configuration: configuration)
        super.init()

        extractionError = installError
        extractor.attach(to: webView)
        extractor.onPageModel = { [weak self] model, data, notes in
            self?.receive(model, data: data, notes: notes)
        }
        extractor.onEditableFocus = { [weak self] editable in
            guard let self else { return }
            isEditableFocused = editable
            // Clicking into a page field takes keyboard focus away from the outline.
            if editable { isOutlineFocused = false }
        }
        extractor.onCurrentHeading = { [weak self] ref in
            guard let self, viewMode == .native else { return }
            guard ref == nil || ref?.documentKey == pageModel?.documentKey else { return }
            if currentSection != ref { currentSection = ref }
        }
        (webView as? TvaliWebView)?.onBecomeFirstResponder = { [weak self] in
            self?.isOutlineFocused = false
        }
        extractor.onError = { [weak self] message in
            log.error("extractor error: \(message, privacy: .public)")
            self?.extractionError = message
        }

        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsBackForwardNavigationGestures = true
        webView.allowsMagnification = true
        webView.underPageBackgroundColor = NSColor(Tokens.Colors.background)
        #if DEBUG
        webView.isInspectable = true
        #endif

        for keyPath in Self.observedKeyPaths {
            webView.addObserver(self, forKeyPath: keyPath, options: [.new], context: nil)
        }

        let router = KeyRouter(browser: self)
        router.install()
        keyRouter = router
    }

    // MARK: Actions

    /// Loads whatever the user typed (URL, bare domain, or search terms).
    func load(input: String) {
        guard let url = URLInput.resolve(input) else { return }
        load(url)
    }

    /// Explicit navigation (address field): every new page starts in native view.
    func load(_ url: URL) {
        keepReaderAfterNavigation = false
        loadError = nil
        webView.load(URLRequest(url: url))
    }

    func reload() {
        keepReaderAfterNavigation = viewMode == .reader
        if let failed = loadError?.url {
            loadError = nil
            webView.load(URLRequest(url: failed))
        } else if webView.url != nil {
            webView.reload()
        }
    }

    func stop() {
        webView.stopLoading()
    }

    func goBack() {
        guard webView.canGoBack else { return }
        keepReaderAfterNavigation = viewMode == .reader
        loadError = nil
        webView.goBack()
    }

    func goForward() {
        guard webView.canGoForward else { return }
        keepReaderAfterNavigation = viewMode == .reader
        loadError = nil
        webView.goForward()
    }

    // MARK: Lenses

    func toggleReader() {
        if viewMode == .reader {
            leaveReader(cause: .user)
        } else {
            enterReader()
        }
    }

    func enterReader() {
        guard isReaderAvailable else {
            showStatus(pageModel == nil ? "No page model yet" : "Reader isn't available for this page")
            return
        }
        log.info("lens: enter reader for \(self.url?.absoluteString ?? "-", privacy: .public)")
        recordLensOpened()
        dismissReturnPrompt()
        sectionAtReaderEntry = currentSection
        viewMode = .reader
        // The page must not keep keyboard focus underneath the Reader.
        resignPageFocus()
        // Open the Reader at the section that was being read.
        if let currentSection {
            requestReaderScroll(.heading(currentSection), animated: false)
        }
    }

    /// Why the Reader closed: only user-initiated returns count for the log.
    enum LeaveCause {
        case user
        case automatic
    }

    /// Back to the live page.
    func leaveReader(cause: LeaveCause = .automatic) {
        guard viewMode == .reader else { return }
        if cause == .user { recordReturnToNative() }
        readerDecisionTask?.cancel()
        keepReaderAfterNavigation = false
        bringWebViewHome()
        viewMode = .native
        if !isOutlineFocused { focusPage() }
        // Keep the reading position: if the Reader moved to another section, follow it.
        if let currentSection, currentSection != sectionAtReaderEntry {
            Task { await extractor.scroll(to: currentSection) }
        }
        sectionAtReaderEntry = nil
    }

    /// A link activated inside the Reader: navigate, and stay in Reader if
    /// the destination is a document.
    func openLinkFromReader(_ url: URL) {
        keepReaderAfterNavigation = true
        loadError = nil
        webView.load(URLRequest(url: url))
    }

    /// Reveal & Focus from a Portal card: switch to native, scroll to the
    /// element and focus it. The user acts there with real input.
    func revealFromReader(_ ref: NodeRef) {
        // Going to the page to use a widget/form is a return with a known reason.
        if viewMode == .reader, let visitID {
            observations.update(visitID) { entry in
                entry.returnedToNative = true
                if entry.returnReason == nil { entry.returnReason = .interaction }
            }
        }
        bringWebViewHome()
        viewMode = .native
        keepReaderAfterNavigation = false
        Task {
            let result = await reveal(ref)
            if case .ok = result {
                showStatus("Revealed in the page · ⌘⇧R returns to Reader")
            }
        }
        focusPage()
    }

    /// After a Reader-initiated navigation finishes, decide where to stay.
    private func decideReaderAfterNavigation(_ model: PageModel) {
        guard viewMode == .reader, keepReaderAfterNavigation else { return }
        switch model.classification.kind {
        case .document, .video:
            keepReaderAfterNavigation = false
            readerDecisionTask?.cancel()
        case .application:
            leaveReader()
            showStatus("Back to the page — this isn't a document")
        case .listing, .unknown:
            break // wait for a better revision or the post-load timeout
        }
    }

    private func scheduleReaderDecisionTimeout() {
        guard viewMode == .reader, keepReaderAfterNavigation else { return }
        readerDecisionTask?.cancel()
        readerDecisionTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.5))
            guard let self, !Task.isCancelled, viewMode == .reader, keepReaderAfterNavigation else { return }
            if isReaderAvailable {
                keepReaderAfterNavigation = false
            } else {
                leaveReader()
                showStatus("Back to the page — Reader isn't available here")
            }
        }
    }

    /// Asks the UI to move keyboard focus into the address field.
    func requestAddressFocus() {
        addressFocusRequest += 1
    }

    // MARK: Web view placement (main area ↔ Reader live window)

    @ObservationIgnored private weak var mainHost: WebViewContainer?
    @ObservationIgnored private weak var liveHost: WebViewContainer?
    /// Size of the main area: the web view keeps it in the live window, so the page doesn't re-layout.
    @ObservationIgnored private var mainSize = NSSize(width: 1100, height: 700)
    @ObservationIgnored private var livePositionTask: Task<Void, Never>?
    @ObservationIgnored private var liveCloseObserver: NSObjectProtocol?

    func registerMainHost(_ container: WebViewContainer) {
        mainHost = container
        if liveCloseObserver == nil {
            liveCloseObserver = NotificationCenter.default.addObserver(
                forName: .tvaliLiveWindowDidClose, object: nil, queue: .main
            ) { [weak self] note in
                nonisolated(unsafe) let object = note.object
                MainActor.assumeIsolated {
                    guard let self, let container = object as? WebViewContainer, container === self.liveHost else { return }
                    self.bringWebViewHome()
                }
            }
        }
        if liveHost == nil { bringWebViewHome() }
    }

    func mainHostDidLayout(_ size: NSSize) {
        if size.width > 0 && size.height > 0 { mainSize = size }
        if liveHost == nil, webView.superview === mainHost {
            webView.frame = CGRect(origin: .zero, size: size)
        }
    }

    /// The Reader's live window appeared or resized: move the page into it and crop to the player.
    func liveWindowDidLayout(_ container: WebViewContainer) {
        guard case .live = video.mode, container.bounds.width > 10 else { return }
        if liveHost !== container {
            liveHost = container
            (webView as? TvaliWebView)?.isInLiveWindow = true
            webView.autoresizingMask = []
            container.addSubview(webView)        // moves it; it never leaves the window
            webView.frame = CGRect(origin: .zero, size: mainSize)
        }
        livePositionTask?.cancel()
        livePositionTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(30))
            guard let self, !Task.isCancelled, self.liveHost === container else { return }
            var placed = await self.video.positionLiveWindow(webView: self.webView, in: container)
            if !placed {
                // The player element may have been replaced: re-extract for a fresh ref, try once more.
                await self.extractor.requestExtraction()
                try? await Task.sleep(for: .milliseconds(400))
                guard !Task.isCancelled, self.liveHost === container else { return }
                placed = await self.video.positionLiveWindow(webView: self.webView, in: container)
            }
            if !placed {
                // No measurable player: fall back to the next tier (native stream, embed, controls).
                self.bringWebViewHome()
                self.video.fallBackFromLiveWindow()
                return
            }
            // Keep it aligned if the page shifts (late layout, banners, theater mode).
            while !Task.isCancelled, self.liveHost === container {
                try? await Task.sleep(for: .seconds(2))
                guard !Task.isCancelled, self.liveHost === container else { return }
                _ = await self.video.positionLiveWindow(webView: self.webView, in: container, recenter: false)
            }
        }
    }

    /// Makes the page (in the live window) the key target, so the key being
    /// dispatched reaches the original player as a real key press.
    func routeKeyToLivePlayer() {
        guard let liveHost, webView.superview === liveHost, !isEditableFocused else { return }
        if webView.window?.firstResponder !== webView {
            webView.window?.makeFirstResponder(webView)
        }
    }

    /// Puts the web view back into the main area at full size and normal zoom.
    func bringWebViewHome() {
        livePositionTask?.cancel()
        liveHost = nil
        (webView as? TvaliWebView)?.isInLiveWindow = false
        guard let mainHost else { return }
        if webView.magnification != 1 { webView.setMagnification(1, centeredAt: .zero) }
        if webView.superview !== mainHost { mainHost.addSubview(webView) }
        webView.frame = mainHost.bounds
        webView.autoresizingMask = [.width, .height]
    }

    /// Moves keyboard focus back onto the page.
    func focusPage() {
        webView.window?.makeFirstResponder(webView)
    }

    func toggleDebugPanel() {
        isDebugPanelVisible.toggle()
    }

    private func resignPageFocus() {
        if let window = webView.window,
           let responder = window.firstResponder as? NSView,
           responder.isDescendant(of: webView) {
            window.makeFirstResponder(nil)
        }
    }

    // MARK: Outline

    /// Outline rows: a video's chapters (first, or only on video pages), then headings.
    var outlineSections: [Section] {
        guard let model = pageModel else { return [] }
        guard let video = model.subject?.video, !video.chapters.isEmpty else { return model.outline }
        let chapters = video.chapters.enumerated().map { index, chapter in
            Section(
                heading: [.text("\(VideoTime.string(chapter.time))  \(chapter.title)")],
                level: 1,
                anchor: nil,
                ref: NodeRef(documentKey: model.documentKey, nodeKey: Self.chapterKeyPrefix + String(index)),
                children: []
            )
        }
        return video.dominant ? chapters : chapters + model.outline
    }

    static let chapterKeyPrefix = "chapter:"

    func toggleOutline() {
        if isOutlineVisible {
            isOutlineVisible = false
            focusContent()
        } else {
            isOutlineVisible = true
            recordLensOpened()
            focusOutline()
        }
    }

    func focusOutline() {
        guard isOutlineVisible else { return }
        isOutlineFocused = true
        resignPageFocus()
        if outline.selection == nil {
            outline.reveal(currentSection, in: outlineSections)
        }
    }

    /// Keyboard focus back to the page or the Reader.
    func focusContent() {
        isOutlineFocused = false
        if viewMode == .native { focusPage() }
    }

    /// Mouse: select a row and jump to it; keyboard focus stays with the content.
    func selectOutlineRow(_ ref: NodeRef) {
        outline.select(ref.nodeKey)
        jump(to: ref)
        isOutlineFocused = false
    }

    func toggleOutlineRow(_ nodeKey: String) {
        outline.toggle(nodeKey)
    }

    /// Scrolls the visible view (native or Reader) to a section.
    func jump(to ref: NodeRef) {
        // Chapters seek the video instead of scrolling.
        if ref.nodeKey.hasPrefix(Self.chapterKeyPrefix),
           let index = Int(ref.nodeKey.dropFirst(Self.chapterKeyPrefix.count)),
           let chapters = pageModel?.subject?.video?.chapters, chapters.indices.contains(index) {
            video.seek(to: chapters[index].time)
            return
        }
        log.info("outline: jump to \(ref.nodeKey, privacy: .public) in \(self.viewMode == .reader ? "reader" : "native", privacy: .public)")
        currentSection = ref
        if viewMode == .reader {
            requestReaderScroll(.heading(ref), animated: true)
        } else {
            Task { await scroll(to: ref) }
        }
    }

    /// Reported by the Reader as the user scrolls.
    func setReaderCurrentSection(_ ref: NodeRef?) {
        guard viewMode == .reader, currentSection != ref else { return }
        log.debug("reader: current section \(ref?.nodeKey ?? "-", privacy: .public)")
        currentSection = ref
    }

    private func requestReaderScroll(_ action: ReaderScrollAction, animated: Bool = true) {
        readerScrollCounter += 1
        readerScrollRequest = ReaderScrollRequest(id: readerScrollCounter, action: action, animated: animated)
    }

    // MARK: Keyboard

    /// Who should receive normal-mode keys right now.
    func keyContext(firstResponder: NSResponder?) -> KeyContext {
        if isOutlineVisible && isOutlineFocused { return .outline }
        if viewMode == .reader { return .reader }
        let inPage = (firstResponder as? NSView)?.isDescendant(of: webView) ?? false
        if inPage && isEditableFocused { return .passthrough }
        return .native
    }

    /// Performs a normal-mode action; returns false to let the key through.
    func perform(_ action: KeyAction, in context: KeyContext) -> Bool {
        // Number keys answer the return-reason chip; otherwise they belong to the page.
        if case .chooseReason(let index) = action {
            guard returnPrompt != nil, context != .passthrough,
                  ReturnReason.allCases.indices.contains(index) else { return false }
            chooseReturnReason(ReturnReason.allCases[index])
            return true
        }
        switch context {
        case .passthrough:
            return false
        case .outline:
            return performInOutline(action)
        case .reader:
            switch action {
            case .lineDown: requestReaderScroll(.line(1))
            case .lineUp: requestReaderScroll(.line(-1))
            case .halfDown: requestReaderScroll(.half(1))
            case .halfUp: requestReaderScroll(.half(-1))
            case .top: requestReaderScroll(.top)
            case .bottom: requestReaderScroll(.bottom)
            case .toggleReader, .escape: leaveReader(cause: .user)
            case .togglePlay:
                guard pageModel?.subject?.video != nil else { return false }
                video.togglePlay()
            case .toggleOutline: toggleOutline()
            case .switchFocus:
                guard isOutlineVisible else { return false }
                focusOutline()
            case .collapse, .expand, .activate, .chooseReason:
                return false
            }
            return true
        case .native:
            switch action {
            case .lineDown: scrollPage("down")
            case .lineUp: scrollPage("up")
            case .halfDown: scrollPage("halfDown")
            case .halfUp: scrollPage("halfUp")
            case .top: scrollPage("top")
            case .bottom: scrollPage("bottom")
            case .toggleReader: enterReader()
            case .toggleOutline: toggleOutline()
            case .switchFocus:
                guard isOutlineVisible else { return false }
                focusOutline()
            case .escape, .collapse, .expand, .activate, .chooseReason, .togglePlay:
                return false // the page may use these
            }
            return true
        }
    }

    private func performInOutline(_ action: KeyAction) -> Bool {
        let sections = outlineSections
        switch action {
        case .lineDown: outline.move(1, in: sections, current: currentSection)
        case .lineUp: outline.move(-1, in: sections, current: currentSection)
        case .halfDown: outline.move(8, in: sections, current: currentSection)
        case .halfUp: outline.move(-8, in: sections, current: currentSection)
        case .top: outline.selectFirst(in: sections)
        case .bottom: outline.selectLast(in: sections)
        case .collapse: outline.collapseOrParent(in: sections)
        case .expand: outline.expandOrChild(in: sections)
        case .activate:
            if let ref = outline.selectedRef(in: sections) {
                jump(to: ref)
                focusContent()
            }
        case .escape, .switchFocus: focusContent()
        case .toggleOutline: toggleOutline()
        case .toggleReader: toggleReader()
        case .chooseReason, .togglePlay: return false
        }
        return true
    }

    private func scrollPage(_ action: String) {
        guard url != nil, loadError == nil else { return }
        Task { await extractor.scrollPage(action) }
    }

    /// Asks the extractor to run again immediately.
    func requestExtraction() {
        Task { await extractor.requestExtraction() }
    }

    /// Scrolls the native view to an element from the PageModel.
    @discardableResult
    func scroll(to ref: NodeRef) async -> RefActionResult {
        let result = await extractor.scroll(to: ref)
        reportIfStale(result)
        return result
    }

    /// Reveal & Focus: scroll to the element, focus it, let the user act there.
    @discardableResult
    func reveal(_ ref: NodeRef) async -> RefActionResult {
        let result = await extractor.reveal(ref)
        reportIfStale(result)
        return result
    }

    private func reportIfStale(_ result: RefActionResult) {
        switch result {
        case .staleDocument: showStatus("That element belongs to a previous version of the page")
        case .staleNode: showStatus("That element is no longer on the page")
        case .failed(let reason): showStatus("Couldn't reach the element (\(reason))")
        case .ok: break
        }
    }

    #if DEBUG
    /// Preview / test aid: a model pre-loaded with a PageModel and shown in Reader.
    static func preview(json: String) -> BrowserModel {
        let model = BrowserModel()
        if let (page, notes) = try? PageModelDecoder.decode(Data(json.utf8)) {
            model.receive(page, data: Data(json.utf8), notes: notes)
            model.viewMode = .reader
        }
        return model
    }

    /// Development aid (⌥⌘⇧W): snapshot of what the live window shows → clipboard (PNG).
    /// Without a live window: snapshot of the whole visible page.
    func snapshotLiveWindow() {
        let rect: CGRect
        if let liveHost, webView.superview === liveHost {
            rect = liveHost.convert(liveHost.bounds, to: webView)
        } else {
            rect = webView.bounds
        }
        let configuration = WKSnapshotConfiguration()
        configuration.rect = rect
        webView.takeSnapshot(with: configuration) { [weak self] image, error in
            MainActor.assumeIsolated {
                guard let image, let tiff = image.tiffRepresentation,
                      let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else {
                    log.error("snapshot failed: \(error?.localizedDescription ?? "-", privacy: .public)")
                    return
                }
                let pasteboard = NSPasteboard.general
                pasteboard.clearContents()
                pasteboard.setData(png, forType: .png)
                log.notice("snapshot \(Int(rect.width))x\(Int(rect.height)) at \(Int(rect.minX)),\(Int(rect.minY)) live=\(self?.liveHost != nil)")
            }
        }
    }

    /// Development aid (⌥⌘⇧S): writes lens / focus state to the log.
    func logLensState() {
        let responder = webView.window?.firstResponder
        let responderName = responder.map { String(describing: type(of: $0)) } ?? "nil"
        let mode = viewMode == .reader ? "reader" : "native"
        let selection = outline.selection ?? "-"
        let current = currentSection?.nodeKey ?? "-"
        let rows = outline.rows(for: outlineSections).count
        let context = String(describing: keyContext(firstResponder: responder))
        log.notice("state: mode=\(mode, privacy: .public) outlineVisible=\(self.isOutlineVisible) outlineFocused=\(self.isOutlineFocused) selection=\(selection, privacy: .public) current=\(current, privacy: .public) rows=\(rows) addressFocused=\(self.isAddressFieldFocused) editable=\(self.isEditableFocused) responder=\(responderName, privacy: .public) context=\(context, privacy: .public)")
    }

    /// Development aid (⌥⌘⇧C): puts the current PageModel JSON on the clipboard.
    func copyPageModelJSON() {
        guard let data = pageModelData, let string = String(data: data, encoding: .utf8) else {
            showStatus("No page model to copy")
            return
        }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(string, forType: .string)
        showStatus("Page model JSON copied (\(data.count / 1024) KB)")
    }

    /// Development aid (⌘⇧P): runs the JavaScript currently on the clipboard
    /// inside the extractor world and writes the result to the log.
    func runProbeScript() {
        guard let code = NSPasteboard.general.string(forType: .string), !code.isEmpty else {
            log.error("probe: clipboard has no text")
            showStatus("Probe: clipboard is empty")
            return
        }
        Task {
            let result = await extractor.probe(code)
            log.notice("probe result:\n\(result, privacy: .public)")
            showStatus("Probe finished — see log")
        }
    }
    #endif

    // MARK: Extraction results

    private func receive(_ model: PageModel, data: Data, notes: [String]) {
        pageModel = model
        pageModelData = data
        extractionNotes = notes
        extractionError = nil
        outline.sync(documentKey: model.documentKey)
        video.attach(model.subject?.video, pageURL: URL(string: model.meta.url))
        recordVisit(for: model)
        decideReaderAfterNavigation(model)

        let stats = model.stats
        log.info("""
            PageModel r\(model.revision) \(model.trigger ?? "?", privacy: .public) \
            kind=\(model.classification.kind.rawValue, privacy: .public) \
            conf=\(model.classification.confidence, format: .fixed(precision: 2)) \
            root=\(stats?.rootTag ?? "?", privacy: .public) (\(stats?.rootReason ?? "?", privacy: .public)) \
            blocks=\(stats?.blocks ?? 0) chars=\(stats?.textChars ?? 0) ms=\(stats?.durationMs ?? 0) \
            H=\(stats?.headings ?? 0) code=\(stats?.code ?? 0) tables=\(stats?.tables ?? 0) portals=\(stats?.portals ?? 0) \
            outline=\(model.outline.count) truncated=\(model.limits.truncated) \
            signals=\(model.classification.signals.joined(separator: ","), privacy: .public) \
            url=\(model.meta.url, privacy: .public) title=\(model.meta.title, privacy: .public)
            """)
        if !notes.isEmpty {
            log.notice("sanitizer notes: \(notes.joined(separator: " | "), privacy: .public)")
        }
    }

    private func clearExtraction() {
        video.detach()
        currentSection = nil
        outline.sync(documentKey: nil)
        pageModel = nil
        pageModelData = nil
        extractionNotes = []
        extractionError = nil
        isEditableFocused = false
    }

    // MARK: Observation log

    /// A new document starts a visit; later revisions refine the page-type guess.
    private func recordVisit(for model: PageModel) {
        guard let url = URL(string: model.meta.url), let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else { return }
        let guess = PageTypeGuesser.guess(url: url, classification: model.classification)
        // What counts as the same visit:
        // - the same extractor document (revisions of one page),
        // - a reload of the same page,
        // - in-page (SPA) URL changes that keep the path, or any in-page change
        //   on an application (map panning rewrites the path on every move).
        let previousURL = visitID.flatMap { observations.entry($0) }.flatMap { URL(string: $0.url) }
        let samePath = previousURL.map { Self.visitKey($0) == Self.visitKey(url) } ?? false
        let sameVisit: Bool
        if model.documentKey == visitDocumentKey {
            sameVisit = true
        } else if navigationSinceVisit {
            sameVisit = samePath
        } else {
            sameVisit = samePath || model.classification.kind == .application
        }
        navigationSinceVisit = false
        if sameVisit, let visitID {
            visitDocumentKey = model.documentKey
            observations.update(visitID) { entry in
                entry.url = model.meta.url
                if !entry.pageTypeEdited { entry.pageType = guess }
            }
            return
        }
        visitDocumentKey = model.documentKey
        let entry = ObservationEntry(url: model.meta.url, pageType: guess,
                                     theme: Tokens.theme.id.rawValue, readerTheme: ReaderTokens.theme.id.rawValue)
        visitID = entry.id
        observations.save(entry)
        dismissReturnPrompt()
        failurePrompt = nil
    }

    /// host + path, lowercased host, no trailing slash: what makes a "page".
    private static func visitKey(_ url: URL) -> String {
        var path = url.path()
        if path.count > 1, path.hasSuffix("/") { path.removeLast() }
        return (url.host()?.lowercased() ?? "") + path
    }

    private func recordLensOpened() {
        guard let visitID else { return }
        observations.update(visitID) { $0.openedLens = true }
    }

    private func recordReturnToNative() {
        guard let visitID else { return }
        observations.update(visitID) { $0.returnedToNative = true }
        returnPrompt = ReturnPrompt(visitID: visitID)
        returnPromptTask?.cancel()
        returnPromptTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(12))
            guard !Task.isCancelled, self?.returnPrompt?.visitID == visitID else { return }
            self?.returnPrompt = nil
        }
    }

    func chooseReturnReason(_ reason: ReturnReason) {
        guard let prompt = returnPrompt else { return }
        observations.update(prompt.visitID) { $0.returnReason = reason }
        dismissReturnPrompt()
        showStatus("Noted: \(reason.chipLabel)")
    }

    func dismissReturnPrompt() {
        returnPromptTask?.cancel()
        returnPrompt = nil
    }

    /// ⌘⇧L: mark the lens as failed on this page, with an optional note.
    func markLensFailed() {
        guard let visitID, let entry = observations.entry(visitID) else {
            showStatus("Nothing to mark — no page visit recorded yet")
            return
        }
        observations.update(visitID) { $0.lensFailed = true }
        failurePrompt = FailurePrompt(visitID: visitID, note: entry.note, pageType: entry.pageType)
    }

    func saveFailureNote(_ note: String, pageType: PageType) {
        guard let prompt = failurePrompt else { return }
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        observations.update(prompt.visitID) { entry in
            entry.note = trimmed
            if entry.pageType != pageType {
                entry.pageType = pageType
                entry.pageTypeEdited = true
            }
        }
        failurePrompt = nil
        isNoteFieldFocused = false
        showStatus("Marked: lens failed on this page")
        focusContent()
    }

    func cancelFailureNote() {
        failurePrompt = nil
        isNoteFieldFocused = false
        focusContent()
    }

    /// Writes the log as CSV, columns in the tracking sheet's order.
    func exportObservations() {
        let panel = NSSavePanel()
        panel.title = "Export Observations"
        panel.allowedContentTypes = [.commaSeparatedText]
        let day = Date().formatted(.iso8601.year().month().day())
        panel.nameFieldStringValue = "tvali-observations-\(day).csv"
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try observations.exportCSV(to: url)
            showStatus("Exported \(observations.entries.count) visits")
        } catch {
            showStatus("Export failed: \(error.localizedDescription)")
        }
    }

    /// Shows a transient status chip; it clears itself after a few seconds.
    func showStatus(_ message: String) {
        statusMessage = message
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(3))
            if self?.statusMessage == message {
                self?.statusMessage = nil
            }
        }
    }

    // MARK: KVO

    private static let observedKeyPaths: [String] = [
        #keyPath(WKWebView.url),
        #keyPath(WKWebView.title),
        #keyPath(WKWebView.canGoBack),
        #keyPath(WKWebView.canGoForward),
        #keyPath(WKWebView.isLoading),
        #keyPath(WKWebView.estimatedProgress),
        "fullscreenState",
    ]

    nonisolated override func observeValue(
        forKeyPath keyPath: String?,
        of object: Any?,
        change: [NSKeyValueChangeKey: Any]?,
        context: UnsafeMutableRawPointer?
    ) {
        // WKWebView posts KVO notifications on the main thread.
        MainActor.assumeIsolated {
            refreshState()
        }
    }

    /// Full screen takes the web view out of our hierarchy (WebKit's own window).
    /// The live window must not fight it: zoom back to 1 while full screen, re-crop after.
    private var lastFullscreenState: WKWebView.FullscreenState = .notInFullscreen

    private func handleFullscreenChange() {
        let state = webView.fullscreenState
        guard state != lastFullscreenState else { return }
        lastFullscreenState = state
        log.info("fullscreen: \(String(describing: state.rawValue)) live=\(self.liveHost != nil)")
        switch state {
        case .enteringFullscreen, .inFullscreen:
            livePositionTask?.cancel()
            if webView.magnification != 1 { webView.setMagnification(1, centeredAt: .zero) }
        case .notInFullscreen:
            // WebKit puts the view back where it was; re-crop if that is the live window.
            if let liveHost, webView.superview === liveHost {
                webView.frame = CGRect(origin: .zero, size: mainSize)
                // Let WebKit finish its exit animation and the page settle before measuring.
                Task { [weak self] in
                    try? await Task.sleep(for: .milliseconds(350))
                    guard let self, let host = self.liveHost, self.webView.superview === host else { return }
                    self.liveWindowDidLayout(host)
                }
            } else if let mainHost, webView.superview === mainHost {
                webView.frame = mainHost.bounds
            }
        case .exitingFullscreen:
            break
        @unknown default:
            break
        }
    }

    private func refreshState() {
        handleFullscreenChange()
        url = webView.url
        title = webView.title ?? ""
        canGoBack = webView.canGoBack
        canGoForward = webView.canGoForward
        isLoading = webView.isLoading
        progress = webView.estimatedProgress
    }

    // MARK: Errors

    private func handleFailure(_ error: Error) {
        let nsError = error as NSError
        // Cancelled loads and interrupted frame loads (e.g. a refused download) are not errors to show.
        if nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled { return }
        if nsError.domain == "WebKitErrorDomain" && nsError.code == 102 { return }

        let failingURL = (nsError.userInfo[NSURLErrorFailingURLErrorKey] as? URL) ?? webView.url
        loadError = LoadError(url: failingURL, message: nsError.localizedDescription)
        refreshState()
    }

    /// External schemes (mailto:, x-apple…, vscode:, …) are handed to the
    /// system only after an explicit confirmation.
    private func confirmAndOpenExternally(_ url: URL) {
        let alert = NSAlert()
        alert.messageText = "Open link in another app?"
        alert.informativeText = url.absoluteString
        alert.alertStyle = .informational
        alert.addButton(withTitle: "Open")
        alert.addButton(withTitle: "Cancel")
        if alert.runModal() == .alertFirstButtonReturn {
            NSWorkspace.shared.open(url)
        }
    }
}

// MARK: - WKNavigationDelegate

extension BrowserModel: WKNavigationDelegate {

    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void
    ) {
        guard let url = navigationAction.request.url else {
            decisionHandler(.cancel)
            return
        }
        let scheme = url.scheme?.lowercased() ?? ""
        if ["http", "https", "about", "blob", "data"].contains(scheme) {
            decisionHandler(.allow)
            return
        }
        decisionHandler(.cancel)
        confirmAndOpenExternally(url)
    }

    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationResponse: WKNavigationResponse,
        decisionHandler: @escaping @MainActor (WKNavigationResponsePolicy) -> Void
    ) {
        if navigationResponse.canShowMIMEType {
            decisionHandler(.allow)
        } else {
            // Downloads are out of scope for the spike; refuse them visibly.
            decisionHandler(.cancel)
            showStatus("Downloads are not supported")
        }
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        loadError = nil
        navigationSinceVisit = true
        clearExtraction()
        // Default for every new page is native, unless the Reader itself started this navigation.
        if viewMode == .reader && !keepReaderAfterNavigation {
            bringWebViewHome()
            viewMode = .native
        }
        refreshState()
    }

    func webView(_ webView: WKWebView, didReceiveServerRedirectForProvisionalNavigation navigation: WKNavigation!) {
        refreshState()
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        refreshState()
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        refreshState()
        scheduleReaderDecisionTimeout()
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        handleFailure(error)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        handleFailure(error)
        if loadError != nil { leaveReader() }
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        loadError = LoadError(url: webView.url, message: "The page's web content process stopped unexpectedly.")
    }
}

// MARK: - WKUIDelegate

extension BrowserModel: WKUIDelegate {

    /// There is one page at a time: `target="_blank"` links load in place.
    func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        if navigationAction.targetFrame == nil {
            webView.load(navigationAction.request)
        }
        return nil
    }
}

// MARK: - Reader scroll commands

nonisolated enum ReaderScrollAction: Equatable, Sendable {
    case line(Int)
    case half(Int)
    case top
    case bottom
    case heading(NodeRef)
}

nonisolated struct ReaderScrollRequest: Equatable, Sendable {
    let id: Int
    let action: ReaderScrollAction
    let animated: Bool
}


// MARK: - Observation prompts

nonisolated struct ReturnPrompt: Equatable, Sendable {
    let visitID: UUID
}

nonisolated struct FailurePrompt: Equatable, Sendable {
    let visitID: UUID
    var note: String
    var pageType: PageType
}
