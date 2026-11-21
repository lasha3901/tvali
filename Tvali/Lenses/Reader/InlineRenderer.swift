//
//  InlineRenderer.swift
//  Tvali
//
//  Turns [Inline] into an AttributedString for SwiftUI Text.
//  Only text, fonts, colors and link URLs — never HTML.
//

import SwiftUI

nonisolated struct InlineStyle: Sendable {
    var size: CGFloat = ReaderTokens.Reader.proseSize
    var weight: Font.Weight = .regular
    var italic = false
    var mono = false
    var color: Color = ReaderTokens.Colors.textPrimary

    // Computed, not stored: sizes and colors follow the active theme.
    static var prose: InlineStyle { InlineStyle() }
    static var small: InlineStyle { InlineStyle(size: ReaderTokens.Reader.smallSize, color: ReaderTokens.Colors.textSecondary) }
    static var caption: InlineStyle { InlineStyle(size: ReaderTokens.Reader.smallSize, italic: true, color: ReaderTokens.Colors.textMuted) }

    static func heading(level: Int) -> InlineStyle {
        InlineStyle(size: ReaderTokens.Reader.headingSize(level: level), weight: level <= 2 ? .semibold : .medium)
    }
}

nonisolated enum InlineRenderer {

    static func attributedString(_ inlines: [Inline], style: InlineStyle = .prose) -> AttributedString {
        var result = AttributedString()
        append(inlines, style: style, to: &result)
        return result
    }

    private static func append(_ inlines: [Inline], style: InlineStyle, to result: inout AttributedString) {
        for inline in inlines {
            switch inline {
            case .text(let text):
                result.append(run(text, style: style))
            case .lineBreak:
                result.append(run("\n", style: style))
            case .emphasis(let inner):
                var nested = style
                nested.italic = true
                append(inner, style: nested, to: &result)
            case .strong(let inner):
                var nested = style
                nested.weight = .semibold
                append(inner, style: nested, to: &result)
            case .codeSpan(let text):
                var nested = style
                nested.mono = true
                var piece = run(text, style: nested)
                piece.backgroundColor = ReaderTokens.Colors.codeBackground
                result.append(piece)
            case .keyboard(let text):
                var nested = style
                nested.mono = true
                var piece = run(text, style: nested)
                piece.backgroundColor = ReaderTokens.Colors.surface3
                result.append(piece)
            case .link(let link):
                var piece = run(link.text, style: style)
                piece.foregroundColor = ReaderTokens.Colors.accent
                if ReaderTokens.theme.linkUnderline {
                    piece.underlineStyle = .single
                }
                if let url = URL(string: link.url) {
                    piece.link = url
                }
                result.append(piece)
            }
        }
    }

    private static func run(_ text: String, style: InlineStyle) -> AttributedString {
        var piece = AttributedString(text)
        // Inline code shrinks a little next to proportional text, not next to mono text.
        let codeScale: CGFloat = ReaderTokens.theme.proseDesign == .monospaced ? 1 : 0.86
        var font: Font = style.mono
            ? ReaderTokens.Typography.code(style.size * codeScale, weight: style.weight)
            : ReaderTokens.Typography.prose(style.size, weight: style.weight)
        if style.italic { font = font.italic() }
        piece.font = font
        piece.foregroundColor = style.color
        return piece
    }
}
