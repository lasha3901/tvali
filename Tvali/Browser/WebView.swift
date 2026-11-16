//
//  WebView.swift
//  Tvali
//
//  Thin SwiftUI wrapper around the model's long-lived WKWebView.
//

import SwiftUI
import WebKit

struct WebView: NSViewRepresentable {
    let webView: WKWebView

    func makeNSView(context: Context) -> WKWebView {
        webView
    }

    func updateNSView(_ nsView: WKWebView, context: Context) {
        // State lives in BrowserModel; nothing to push here.
    }
}
