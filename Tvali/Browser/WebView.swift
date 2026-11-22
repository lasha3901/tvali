//
//  WebView.swift
//  Tvali
//
//  The one long-lived WKWebView and the two places it can live:
//  - the main host (the normal, full page), and
//  - the Reader's live window, which shows only the page's own video player.
//  Moving between them is a single `addSubview` inside the same window, so
//  the page never leaves the window and playback continues.
//

import AppKit
import SwiftUI
import WebKit

/// WKWebView normally offers key equivalents to the page first, so a page
/// that calls `preventDefault()` on keydown can swallow ⌘L, ⌘⇧R, etc.
/// App-level shortcuts must win (brief §8), so the main menu gets the
/// first look; only unclaimed key equivalents reach the page.
final class TvaliWebView: WKWebView {
    /// Called when the page takes keyboard focus (e.g. the user clicks into it).
    var onBecomeFirstResponder: (() -> Void)?

    /// In the live window the page must not scroll under the cut-out:
    /// scroll gestures go to the Reader instead.
    var isInLiveWindow = false

    override func becomeFirstResponder() -> Bool {
        let accepted = super.becomeFirstResponder()
        if accepted { onBecomeFirstResponder?() }
        return accepted
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.contains(.command),
           let menu = NSApp.mainMenu,
           menu.performKeyEquivalent(with: event) {
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    override func scrollWheel(with event: NSEvent) {
        if isInLiveWindow {
            nextResponder?.scrollWheel(with: event)
        } else {
            super.scrollWheel(with: event)
        }
    }
}

/// A flipped container (top-left origin) that clips its content.
class WebViewContainer: NSView {
    override var isFlipped: Bool { true }

    var onLayout: ((NSSize) -> Void)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        clipsToBounds = true
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func layout() {
        super.layout()
        onLayout?(bounds.size)
    }
}

// MARK: - Main host

/// The normal place of the web view: fills the main area.
struct WebView: NSViewRepresentable {
    let browser: BrowserModel

    func makeNSView(context: Context) -> WebViewContainer {
        let container = WebViewContainer(frame: .zero)
        browser.registerMainHost(container)
        container.onLayout = { [weak browser] size in
            browser?.mainHostDidLayout(size)
        }
        return container
    }

    func updateNSView(_ container: WebViewContainer, context: Context) {}
}

// MARK: - Live window

/// The Reader's player slot: shows the live page cropped to its video player.
struct LiveWindowSlot: NSViewRepresentable {
    let browser: BrowserModel

    func makeNSView(context: Context) -> WebViewContainer {
        let container = WebViewContainer(frame: .zero)
        container.wantsLayer = true
        container.layer?.backgroundColor = NSColor.black.cgColor
        container.onLayout = { [weak browser, weak container] _ in
            guard let browser, let container else { return }
            browser.liveWindowDidLayout(container)
        }
        return container
    }

    func updateNSView(_ container: WebViewContainer, context: Context) {}

    static func dismantleNSView(_ container: WebViewContainer, coordinator: ()) {
        container.onLayout = nil
        NotificationCenter.default.post(name: .tvaliLiveWindowDidClose, object: container)
    }
}

extension Notification.Name {
    /// Posted when the live window slot is removed, so the web view goes home.
    static let tvaliLiveWindowDidClose = Notification.Name("tvaliLiveWindowDidClose")
}
