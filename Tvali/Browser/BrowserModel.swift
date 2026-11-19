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
        return model.body.contains { block in
            if case .portal = block { return false }
            return true
        }
    }

    /// Quiet "Reader available" hint: only for confident documents, only in native view.
    var shouldHintReader: Bool {
        guard viewMode == .native, isReaderAvailable, let model = pageModel else { return false }
        return model.classification.kind == .document && model.classification.confidence >= 0.5
    }

    /// The live page. Source of truth for everything the lenses show.
    let webView: WKWebView
    /// Bridge to extractor.js running in its isolated content world.
    let extractor = ExtractorBridge()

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
            leaveReader()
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
        sectionAtReaderEntry = currentSection
        viewMode = .reader
        // The page must not keep keyboard focus underneath the Reader.
        resignPageFocus()
        // Open the Reader at the section that was being read.
        if let currentSection {
            requestReaderScroll(.heading(currentSection), animated: false)
        }
    }

    /// Back to the live page. (The observation log hooks in here in M5.)
    func leaveReader() {
        guard viewMode == .reader else { return }
        readerDecisionTask?.cancel()
        keepReaderAfterNavigation = false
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
        case .document:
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

    func toggleOutline() {
        if isOutlineVisible {
            isOutlineVisible = false
            focusContent()
        } else {
            isOutlineVisible = true
            focusOutline()
        }
    }

    func focusOutline() {
        guard isOutlineVisible else { return }
        isOutlineFocused = true
        resignPageFocus()
        if outline.selection == nil {
            outline.reveal(currentSection, in: pageModel?.outline ?? [])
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
            case .toggleReader, .escape: leaveReader()
            case .toggleOutline: toggleOutline()
            case .switchFocus:
                guard isOutlineVisible else { return false }
                focusOutline()
            case .collapse, .expand, .activate:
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
            case .escape, .collapse, .expand, .activate:
                return false // the page may use these
            }
            return true
        }
    }

    private func performInOutline(_ action: KeyAction) -> Bool {
        let sections = pageModel?.outline ?? []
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

    /// Development aid (⌥⌘⇧S): writes lens / focus state to the log.
    func logLensState() {
        let responder = webView.window?.firstResponder
        let responderName = responder.map { String(describing: type(of: $0)) } ?? "nil"
        let mode = viewMode == .reader ? "reader" : "native"
        let selection = outline.selection ?? "-"
        let current = currentSection?.nodeKey ?? "-"
        let rows = outline.rows(for: pageModel?.outline ?? []).count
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
        currentSection = nil
        outline.sync(documentKey: nil)
        pageModel = nil
        pageModelData = nil
        extractionNotes = []
        extractionError = nil
        isEditableFocused = false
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

    private func refreshState() {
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
        clearExtraction()
        // Default for every new page is native, unless the Reader itself started this navigation.
        if viewMode == .reader && !keepReaderAfterNavigation {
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
