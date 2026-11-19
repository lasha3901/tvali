//
//  BrowserWindow.swift
//  Tvali
//
//  Root view of the single window: chrome bar on top, live page below.
//

import SwiftUI
import WebKit

struct BrowserWindow: View {
    @Environment(BrowserModel.self) private var browser
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            ChromeBar()

            HStack(spacing: 0) {
                if browser.isOutlineVisible {
                    OutlinePanel()
                        .transition(reduceMotion ? .identity : .move(edge: .leading).combined(with: .opacity))
                    Rectangle().fill(Tokens.Colors.border).frame(width: 1)
                }

                ZStack {
                    WebView(webView: browser.webView)

                    if browser.url == nil && browser.loadError == nil {
                        StartView()
                    }

                    if let error = browser.loadError {
                        LoadErrorView(error: error)
                    }

                    if browser.viewMode == .reader {
                        ReaderView()
                            .transition(reduceMotion ? .identity : .opacity)
                    }
                }
                .overlay(alignment: .bottomLeading) {
                    if let message = browser.statusMessage {
                        StatusChip(text: message)
                            .padding(Tokens.Spacing.m)
                            .transition(.opacity)
                    }
                }
                .overlay(alignment: .bottom) {
                    VStack(spacing: Tokens.Spacing.s) {
                        if let prompt = browser.failurePrompt {
                            LensFailedPanel(prompt: prompt)
                                .id(prompt.visitID)
                                .transition(.opacity)
                        } else if browser.returnPrompt != nil {
                            ReturnReasonChip()
                                .transition(.opacity)
                        }
                    }
                    .padding(.bottom, Tokens.Spacing.l)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: browser.returnPrompt)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: browser.failurePrompt)
                }
                .overlay(alignment: .bottomTrailing) {
                    if browser.shouldHintReader {
                        ReaderHint()
                            .padding(Tokens.Spacing.m)
                            .transition(.opacity)
                    }
                }
                .animation(.easeOut(duration: 0.15), value: browser.statusMessage)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: browser.viewMode)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: browser.shouldHintReader)

                if browser.isDebugPanelVisible {
                    Rectangle().fill(Tokens.Colors.border).frame(width: 1)
                    PageModelDebugView()
                }
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: browser.isOutlineVisible)
        .onChange(of: Tokens.theme.id, initial: true) {
            browser.webView.underPageBackgroundColor = NSColor(Tokens.Colors.background)
        }
        .background(Tokens.Colors.background)
        .navigationTitle(browser.displayTitle.isEmpty ? "Tvali" : browser.displayTitle)
    }
}

// MARK: - Empty state

/// Shown before the first page is loaded.
private struct StartView: View {
    var body: some View {
        VStack(spacing: Tokens.Spacing.m) {
            Text("Tvali")
                .font(Tokens.Typography.mono(28, weight: .semibold))
                .foregroundStyle(Tokens.Colors.textSecondary)
            HStack(spacing: Tokens.Spacing.xs) {
                KeyCap("⌘L")
                Text("type a URL or domain, then")
                KeyCap("↩")
            }
            .font(Tokens.Typography.chrome)
            .foregroundStyle(Tokens.Colors.textMuted)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Tokens.Colors.background)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Load error

private struct LoadErrorView: View {
    @Environment(BrowserModel.self) private var browser
    let error: LoadError

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.m) {
            Text("Couldn't load the page")
                .font(Tokens.Typography.prose(20, weight: .semibold))
                .foregroundStyle(Tokens.Colors.textPrimary)

            if let url = error.url {
                Text(url.absoluteString)
                    .font(Tokens.Typography.chrome)
                    .foregroundStyle(Tokens.Colors.textMuted)
                    .lineLimit(2)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
            }

            Text(error.message)
                .font(Tokens.Typography.prose(14))
                .foregroundStyle(Tokens.Colors.textSecondary)

            Button("Try again") {
                browser.reload()
            }
            .buttonStyle(ChromeButtonStyle())
            .keyboardShortcut(.defaultAction)
        }
        .padding(Tokens.Spacing.xl)
        .frame(maxWidth: 520, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: Tokens.Radius.medium)
                .fill(Tokens.Colors.surface1)
                .overlay(
                    RoundedRectangle(cornerRadius: Tokens.Radius.medium)
                        .strokeBorder(Tokens.Colors.border, lineWidth: 1)
                )
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Tokens.Colors.background)
    }
}

// MARK: - Reader hint

/// Quiet, clickable "Reader available" chip shown in native view for documents.
private struct ReaderHint: View {
    @Environment(BrowserModel.self) private var browser

    var body: some View {
        Button {
            browser.enterReader()
        } label: {
            HStack(spacing: Tokens.Spacing.s) {
                Image(systemName: "doc.plaintext")
                Text("Reader")
                KeyCap("⌘⇧R")
            }
            .font(Tokens.Typography.chromeSmall)
            .foregroundStyle(Tokens.Colors.textSecondary)
            .padding(.horizontal, Tokens.Spacing.m)
            .padding(.vertical, Tokens.Spacing.s)
            .background(
                RoundedRectangle(cornerRadius: Tokens.Radius.small)
                    .fill(Tokens.Colors.surface2)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Tokens.Radius.small)
                    .strokeBorder(Tokens.Colors.border, lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Open this page in the Reader lens (⌘⇧R)")
        .accessibilityLabel("Reader available. Open Reader")
    }
}

// MARK: - Status chip

private struct StatusChip: View {
    let text: String

    var body: some View {
        Text(text)
            .font(Tokens.Typography.chromeSmall)
            .foregroundStyle(Tokens.Colors.textPrimary)
            .padding(.horizontal, Tokens.Spacing.m)
            .padding(.vertical, Tokens.Spacing.s)
            .background(
                RoundedRectangle(cornerRadius: Tokens.Radius.small)
                    .fill(Tokens.Colors.surface2)
                    .overlay(
                        RoundedRectangle(cornerRadius: Tokens.Radius.small)
                            .strokeBorder(Tokens.Colors.border, lineWidth: 1)
                    )
            )
            .accessibilityLabel("Status: \(text)")
    }
}
