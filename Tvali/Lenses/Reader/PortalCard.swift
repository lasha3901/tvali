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
        HStack(alignment: .center, spacing: Tokens.Spacing.m) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(tint)
                .frame(width: 20)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(portal.label)
                    .font(Tokens.Typography.prose(Tokens.Reader.smallSize, weight: .medium))
                    .foregroundStyle(Tokens.Colors.textPrimary)
                    .lineLimit(3)
                Text(reasonText)
                    .font(Tokens.Typography.chromeSmall)
                    .foregroundStyle(Tokens.Colors.textMuted)
            }

            Spacer(minLength: Tokens.Spacing.s)

            if let ref = portal.ref {
                Button {
                    browser.revealFromReader(ref)
                } label: {
                    HStack(spacing: Tokens.Spacing.xs) {
                        Text("Show in page")
                        Image(systemName: "arrow.up.right")
                    }
                }
                .buttonStyle(ChromeButtonStyle())
                .accessibilityLabel("Show \(portal.label) in the page")
            }
        }
        .padding(Tokens.Spacing.m)
        .background(
            RoundedRectangle(cornerRadius: Tokens.Radius.medium)
                .fill(Tokens.Colors.surface2)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Tokens.Radius.medium)
                .strokeBorder(Tokens.Colors.border, lineWidth: 1)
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
        case .tooLarge: Tokens.Colors.danger
        default: Tokens.Colors.textSecondary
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
