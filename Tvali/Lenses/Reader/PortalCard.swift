//
//  PortalCard.swift
//  Tvali
//
//  Visible stand-in for content the lens cannot represent safely.
//  One action: Reveal & Focus the element in the live page.
//

import SwiftUI

struct PortalCard: View {
    @Environment(BrowserModel.self) private var browser
    let portal: PortalBlock

    var body: some View {
        HStack(alignment: .center, spacing: ReaderTokens.Spacing.m) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(tint)
                .frame(width: 20)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(portal.label)
                    .font(ReaderTokens.Typography.prose(ReaderTokens.Reader.smallSize, weight: .medium))
                    .foregroundStyle(ReaderTokens.Colors.textPrimary)
                    .lineLimit(3)
                Text(reasonText)
                    .font(ReaderTokens.Typography.chromeSmall)
                    .foregroundStyle(ReaderTokens.Colors.textMuted)
            }

            Spacer(minLength: ReaderTokens.Spacing.s)

            if let ref = portal.ref {
                Button {
                    browser.revealFromReader(ref)
                } label: {
                    HStack(spacing: ReaderTokens.Spacing.xs) {
                        Text("Show in page")
                        Image(systemName: "arrow.up.right")
                    }
                }
                .buttonStyle(LensButtonStyle())
                .accessibilityLabel("Show \(portal.label) in the page")
            }
        }
        .padding(ReaderTokens.Spacing.m)
        .background(
            RoundedRectangle(cornerRadius: ReaderTokens.Radius.medium)
                .fill(ReaderTokens.Colors.surface2)
        )
        .overlay(
            RoundedRectangle(cornerRadius: ReaderTokens.Radius.medium)
                .strokeBorder(ReaderTokens.Colors.border, lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
    }

    private var symbol: String {
        switch portal.reason {
        case .media: "play.rectangle"
        case .embed: "rectangle.on.rectangle"
        case .interactive: "hand.tap"
        case .form: "rectangle.and.pencil.and.ellipsis"
        case .unsupported: "questionmark.square.dashed"
        case .tooLarge: "exclamationmark.triangle"
        }
    }

    private var tint: Color {
        switch portal.reason {
        case .tooLarge: ReaderTokens.Colors.danger
        default: ReaderTokens.Colors.textSecondary
        }
    }

    private var reasonText: String {
        switch portal.reason {
        case .media: "Media stays in the live page"
        case .embed: "Embedded content stays in the live page"
        case .interactive: "Interactive widget — use it in the live page"
        case .form: "Form — fill it in the live page"
        case .unsupported: "Not representable in Reader"
        case .tooLarge: "Extraction stopped here"
        }
    }
}

/// Text button inside the Reader: same shape as the chrome button, Reader colors.
struct LensButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(ReaderTokens.Typography.chrome)
            .foregroundStyle(ReaderTokens.Colors.textPrimary)
            .padding(.horizontal, ReaderTokens.Spacing.m)
            .padding(.vertical, ReaderTokens.Spacing.s)
            .background(
                RoundedRectangle(cornerRadius: ReaderTokens.Radius.small)
                    .fill(configuration.isPressed ? ReaderTokens.Colors.surface3 : ReaderTokens.Colors.surface1)
            )
            .overlay(
                RoundedRectangle(cornerRadius: ReaderTokens.Radius.small)
                    .strokeBorder(ReaderTokens.Colors.border, lineWidth: 1)
            )
    }
}
