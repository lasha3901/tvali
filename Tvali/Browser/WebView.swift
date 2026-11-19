//
//  WebView.swift
//  Tvali
//
//  Thin SwiftUI wrapper around the model's long-lived WKWebView, plus the
//  WKWebView subclass that keeps app-level shortcuts ahead of the page.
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
}

struct WebView: NSViewRepresentable {
    let webView: WKWebView

    func makeNSView(context: Context) -> WKWebView {
        webView
    }

    func updateNSView(_ nsView: WKWebView, context: Context) {
        // State lives in BrowserModel; nothing to push here.
    }
}
