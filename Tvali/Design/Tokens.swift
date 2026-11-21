//
//  Tokens.swift
//  Tvali
//
//  Design tokens: the single place where colors, spacing, radii and
//  typography are defined. Values come from the active Theme.
//

import SwiftUI

/// Which style a piece of UI follows: the app chrome or the Reader lens.
nonisolated protocol ThemeSlot {
    static var theme: Theme { get }
}

/// Window chrome, Outline, panels, chips.
nonisolated enum ChromeSlot: ThemeSlot {
    static var theme: Theme { ThemeStore.shared.chromeTheme }
}

/// The Reader's reading column.
nonisolated enum ReaderSlot: ThemeSlot {
    static var theme: Theme { ThemeStore.shared.readerTheme }
}

/// Tokens for the app chrome.
typealias Tokens = StyleTokens<ChromeSlot>
/// Tokens for Reader content (may differ from the chrome style).
typealias ReaderTokens = StyleTokens<ReaderSlot>

/// Design tokens, parameterised by style slot. Usable from any isolation.
nonisolated enum StyleTokens<Slot: ThemeSlot> {

    /// The active theme for this slot (see Theme.swift). Reading it inside a
    /// view's body subscribes that view to style changes.
    static var theme: Theme { Slot.theme }

    // MARK: Colors

    enum Colors {
        /// Window / page background.
        static var background: Color { theme.background }
        /// Chrome bar, panels.
        static var surface1: Color { theme.surface1 }
        /// Inputs, cards.
        static var surface2: Color { theme.surface2 }
        /// Hover / selected states.
        static var surface3: Color { theme.surface3 }

        static var textPrimary: Color { theme.textPrimary }
        static var textSecondary: Color { theme.textSecondary }
        static var textMuted: Color { theme.textMuted }

        /// One accent for links, focus and progress.
        static var accent: Color { theme.accent }
        static var danger: Color { theme.danger }
        static var warning: Color { theme.warning }
        static var tip: Color { theme.tip }

        /// Hairline separators and input borders.
        static var border: Color { theme.border }
        static var focusRing: Color { theme.accent.opacity(0.85) }
        static var codeBackground: Color { theme.codeBackground }
    }

    // MARK: Spacing (points)

    enum Spacing {
        static var xs: CGFloat { 4 }
        static var s: CGFloat { 8 }
        static var m: CGFloat { 12 }
        static var l: CGFloat { 16 }
        static var xl: CGFloat { 24 }
        static var xxl: CGFloat { 32 }
    }

    // MARK: Radius

    enum Radius {
        static var small: CGFloat { theme.radiusSmall }
        static var medium: CGFloat { theme.radiusMedium }
    }

    // MARK: Typography

    enum Typography {
        /// Monospace is used for chrome (address field, status) and code.
        static func mono(_ size: CGFloat = 12, weight: Font.Weight = .regular) -> Font {
            .system(size: size, weight: weight, design: theme.chromeDesign)
        }

        static var chrome: Font { mono(12) }
        static var chromeSmall: Font { mono(11) }

        /// Prose font for lenses; the design (sans, serif, mono) comes from the theme.
        static func prose(_ size: CGFloat = 17, weight: Font.Weight = .regular) -> Font {
            .system(size: size, weight: weight, design: theme.proseDesign)
        }

        /// Code is always monospaced, whatever the theme.
        static func code(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
            .system(size: size, weight: weight, design: .monospaced)
        }
    }

    // MARK: Reader

    enum Reader {
        /// Reading column width (~70 characters at the prose size).
        static var columnWidth: CGFloat { 720 }
        static var proseSize: CGFloat { theme.proseSize }
        static var proseLineSpacing: CGFloat { theme.lineSpacing }
        static var codeSize: CGFloat { 13.5 }
        static var smallSize: CGFloat { theme.proseSize - 3 }

        static func headingSize(level: Int) -> CGFloat {
            let sizes = theme.headingSizes
            return sizes[min(max(level, 1), sizes.count) - 1]
        }

        static func headingTopPadding(level: Int) -> CGFloat {
            switch level {
            case 1: Spacing.xl
            case 2: Spacing.xl
            case 3: Spacing.l
            default: Spacing.m
            }
        }
    }

    // MARK: Layout

    enum Layout {
        /// Height of the top chrome bar.
        static var chromeBarHeight: CGFloat { 44 }
        /// Space reserved on the leading edge for the window's traffic lights
        /// (the title bar is hidden, so they overlay our chrome).
        static var trafficLightInset: CGFloat { 72 }
    }
}

nonisolated extension Color {
    /// Builds an opaque sRGB color from a 0xRRGGBB literal.
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: 1
        )
    }
}
