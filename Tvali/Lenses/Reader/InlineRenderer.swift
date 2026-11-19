//
//  InlineRenderer.swift
//  Tvali
//
//  Turns [Inline] into an AttributedString for SwiftUI Text.
//  Only text, fonts, colors and link URLs — never HTML.
//

import SwiftUI

nonisolated struct InlineStyle: Sendable {
    var size: CGFloat = Tokens.Reader.proseSize
    var weight: Font.Weight = .regular
    var italic = false
    var mono = false
    var color: Color = Tokens.Colors.textPrimary

    static let prose = InlineStyle()
    static let small = InlineStyle(size: Tokens.Reader.smallSize, color: Tokens.Colors.textSecondary)
    static let caption = InlineStyle(size: Tokens.Reader.smallSize, italic: true, color: Tokens.Colors.textMuted)

    static func heading(level: Int) -> InlineStyle {
        InlineStyle(size: Tokens.Reader.headingSize(level: level), weight: level <= 2 ? .semibold : .medium)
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
                piece.backgroundColor = Tokens.Colors.codeBackground
                result.append(piece)
            case .keyboard(let text):
                var nested = style
                nested.mono = true
                var piece = run(text, style: nested)
                piece.backgroundColor = Tokens.Colors.surface3
                result.append(piece)
            case .link(let link):
                var piece = run(link.text, style: style)
                piece.foregroundColor = Tokens.Colors.accent
                if let url = URL(string: link.url) {
                    piece.link = url
                }
                result.append(piece)
            }
        }
    }

    private static func run(_ text: String, style: InlineStyle) -> AttributedString {
        var piece = AttributedString(text)
        var font: Font = style.mono
            ? .system(size: style.size * 0.86, weight: style.weight, design: .monospaced)
            : .system(size: style.size, weight: style.weight)
        if style.italic { font = font.italic() }
        piece.font = font
        piece.foregroundColor = style.color
        return piece
    }
}
