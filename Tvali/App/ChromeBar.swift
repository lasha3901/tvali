//
//  ChromeBar.swift
//  Tvali
//
//  Top bar: back / forward / reload and the address field.
//

import SwiftUI

struct ChromeBar: View {
    @Environment(BrowserModel.self) private var browser
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var addressFocused: Bool
    @State private var text = ""

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: Tokens.Spacing.xs) {
                // Room for the traffic lights (title bar is hidden).
                Color.clear.frame(width: Tokens.Layout.trafficLightInset, height: 1)

                ChromeIconButton(systemImage: "chevron.left", label: "Back", enabled: browser.canGoBack) {
                    browser.goBack()
                }
                ChromeIconButton(systemImage: "chevron.right", label: "Forward", enabled: browser.canGoForward) {
                    browser.goForward()
                }
                ChromeIconButton(
                    systemImage: browser.isLoading ? "xmark" : "arrow.clockwise",
                    label: browser.isLoading ? "Stop" : "Reload",
                    enabled: browser.url != nil || browser.loadError != nil
                ) {
                    if browser.isLoading { browser.stop() } else { browser.reload() }
                }

                addressField
                    .padding(.leading, Tokens.Spacing.xs)

                ExtractionBadge()
                    .padding(.leading, Tokens.Spacing.xs)

                ThemeMenuButton()

                ChromeIconButton(
                    systemImage: "doc.plaintext",
                    label: browser.viewMode == .reader ? "Show live page (⌘⇧R)" : "Open Reader (⌘⇧R)",
                    enabled: browser.isReaderAvailable || browser.viewMode == .reader,
                    active: browser.viewMode == .reader
                ) {
                    browser.toggleReader()
                }
                .padding(.leading, Tokens.Spacing.xs)
            }
            .padding(.trailing, Tokens.Spacing.m)
            .frame(height: Tokens.Layout.chromeBarHeight)
            .background(Tokens.Colors.surface1)

            ProgressHairline(progress: browser.progress, visible: browser.isLoading, animated: !reduceMotion)

            Rectangle()
                .fill(Tokens.Colors.border)
                .frame(height: 1)
        }
        .defaultFocus($addressFocused, true)
        .onAppear { text = display(browser.url) }
        .onChange(of: browser.url) { _, newURL in
            if !addressFocused { text = display(newURL) }
        }
        .onChange(of: browser.addressFocusRequest) {
            addressFocused = true
        }
        .onChange(of: addressFocused, initial: true) { _, focused in
            browser.isAddressFieldFocused = focused
            if !focused { text = display(browser.url) }
        }
    }

    // MARK: Address field

    private var addressField: some View {
        HStack(spacing: Tokens.Spacing.s) {
            Image(systemName: securityIcon)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Tokens.Colors.textMuted)
                .accessibilityHidden(true)

            TextField("Type a URL or domain", text: $text)
                .textFieldStyle(.plain)
                .font(Tokens.Typography.chrome)
                .foregroundStyle(Tokens.Colors.textPrimary)
                .autocorrectionDisabled()
                .focused($addressFocused)
                .onSubmit {
                    browser.load(input: text)
                    addressFocused = false
                    browser.focusPage()
                }
                .onExitCommand {
                    text = display(browser.url)
                    addressFocused = false
                    browser.focusPage()
                }
                .accessibilityLabel("Address")
        }
        .padding(.horizontal, Tokens.Spacing.m)
        .frame(height: 30)
        .background(
            RoundedRectangle(cornerRadius: Tokens.Radius.small)
                .fill(Tokens.Colors.surface2)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Tokens.Radius.small)
                .strokeBorder(addressFocused ? Tokens.Colors.focusRing : Tokens.Colors.border, lineWidth: 1)
        )
    }

    private var securityIcon: String {
        switch browser.url?.scheme?.lowercased() {
        case "https": return "lock"
        case "http": return "lock.open"
        default: return "globe"
        }
    }

    private func display(_ url: URL?) -> String {
        url?.absoluteString ?? ""
    }
}

// MARK: - Extraction badge

/// Quiet summary of the current PageModel ("document 0.85 · r2").
/// Clicking it opens the Page Model panel.
private struct ExtractionBadge: View {
    @Environment(BrowserModel.self) private var browser

    var body: some View {
        if let model = browser.pageModel {
            Button {
                browser.toggleDebugPanel()
            } label: {
                HStack(spacing: Tokens.Spacing.xs) {
                    Text(model.classification.kind.rawValue)
                    Text(String(format: "%.2f", model.classification.confidence))
                        .foregroundStyle(Tokens.Colors.textMuted)
                    Text("r\(model.revision)")
                        .foregroundStyle(Tokens.Colors.textMuted)
                    if model.limits.truncated {
                        Image(systemName: "exclamationmark.triangle")
                            .foregroundStyle(Tokens.Colors.danger)
                    }
                }
                .font(Tokens.Typography.chromeSmall)
                .foregroundStyle(Tokens.Colors.textSecondary)
                .padding(.horizontal, Tokens.Spacing.s)
                .frame(height: 24)
                .background(
                    RoundedRectangle(cornerRadius: Tokens.Radius.small)
                        .fill(browser.isDebugPanelVisible ? Tokens.Colors.surface3 : Tokens.Colors.surface2)
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Page model: \(model.classification.kind.rawValue), confidence \(String(format: "%.2f", model.classification.confidence)), revision \(model.revision). Click to open the panel (⌘⇧D).")
            .accessibilityLabel("Page model \(model.classification.kind.rawValue), revision \(model.revision)")
        } else if let error = browser.extractionError {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 11))
                .foregroundStyle(Tokens.Colors.danger)
                .help(error)
                .accessibilityLabel("Extraction error: \(error)")
        }
    }
}

// MARK: - Components

/// Small icon-only button used in the chrome bar.
struct ChromeIconButton: View {
    let systemImage: String
    let label: String
    var enabled = true
    var active = false
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 12, weight: .medium))
                .frame(width: 28, height: 28)
                .background(
                    RoundedRectangle(cornerRadius: Tokens.Radius.small)
                        .fill(active ? Tokens.Colors.surface3 : (hovering && enabled ? Tokens.Colors.surface3 : .clear))
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(active ? Tokens.Colors.accent : (enabled ? Tokens.Colors.textSecondary : Tokens.Colors.textMuted.opacity(0.45)))
        .disabled(!enabled)
        .onHover { hovering = $0 }
        .help(label)
        .accessibilityLabel(label)
    }
}

/// Text button with the chrome look (used in native overlays like the error card).
struct ChromeButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Tokens.Typography.chrome)
            .foregroundStyle(Tokens.Colors.textPrimary)
            .padding(.horizontal, Tokens.Spacing.m)
            .padding(.vertical, Tokens.Spacing.s)
            .background(
                RoundedRectangle(cornerRadius: Tokens.Radius.small)
                    .fill(configuration.isPressed ? Tokens.Colors.surface3 : Tokens.Colors.surface2)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Tokens.Radius.small)
                    .strokeBorder(Tokens.Colors.border, lineWidth: 1)
            )
    }
}

/// Keyboard key rendered as a small cap, for hints.
struct KeyCap: View {
    let key: String

    init(_ key: String) { self.key = key }

    var body: some View {
        Text(key)
            .font(Tokens.Typography.chromeSmall)
            .foregroundStyle(Tokens.Colors.textSecondary)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(
                RoundedRectangle(cornerRadius: min(4, Tokens.Radius.small))
                    .fill(Tokens.Colors.surface2)
            )
            .overlay(
                RoundedRectangle(cornerRadius: min(4, Tokens.Radius.small))
                    .strokeBorder(Tokens.Colors.border, lineWidth: 1)
            )
    }
}

/// 2pt loading indicator under the chrome bar.
struct ProgressHairline: View {
    let progress: Double
    let visible: Bool
    var animated = true

    var body: some View {
        GeometryReader { geometry in
            Rectangle()
                .fill(Tokens.Colors.accent)
                .frame(width: geometry.size.width * max(0, min(1, progress)))
                .animation(animated ? .easeOut(duration: 0.2) : nil, value: progress)
        }
        .frame(height: 2)
        .opacity(visible ? 1 : 0)
        .animation(animated ? .easeOut(duration: 0.25) : nil, value: visible)
        .accessibilityHidden(true)
    }
}
