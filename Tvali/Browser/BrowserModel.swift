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

        webView = WKWebView(frame: .zero, configuration: configuration)
        super.init()

        extractionError = installError
        extractor.attach(to: webView)
        extractor.onPageModel = { [weak self] model, data, notes in
            self?.receive(model, data: data, notes: notes)
        }
        extractor.onEditableFocus = { [weak self] editable in
            self?.isEditableFocused = editable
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
    }

    // MARK: Actions

    /// Loads whatever the user typed (URL, bare domain, or search terms).
    func load(input: String) {
        guard let url = URLInput.resolve(input) else { return }
        load(url)
    }

    func load(_ url: URL) {
        loadError = nil
        webView.load(URLRequest(url: url))
    }

    func reload() {
        if let failed = loadError?.url {
            load(failed)
        } else if webView.url != nil {
            webView.reload()
        }
    }

    func stop() {
        webView.stopLoading()
    }

    func goBack() {
        guard webView.canGoBack else { return }
        loadError = nil
        webView.goBack()
    }

    func goForward() {
        guard webView.canGoForward else { return }
        loadError = nil
        webView.goForward()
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
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        handleFailure(error)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        handleFailure(error)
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
