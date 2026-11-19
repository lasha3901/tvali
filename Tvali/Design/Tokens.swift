//
//  Tokens.swift
//  Tvali
//
//  Design tokens: the single place where colors, spacing, radii and
//  typography for the (dark-only) theme are defined.
//

import SwiftUI

/// Pure constants, usable from any isolation.
nonisolated enum Tokens {

    // MARK: Colors

    enum Colors {
        /// Window / page background.
        static let background = Color(hex: 0x0E1013)
        /// Chrome bar, panels.
        static let surface1 = Color(hex: 0x15181C)
        /// Inputs, cards.
        static let surface2 = Color(hex: 0x1C2026)
        /// Hover / selected states.
        static let surface3 = Color(hex: 0x252A32)

        static let textPrimary = Color(hex: 0xE6E8EB)
        static let textSecondary = Color(hex: 0xA3A9B3)
        static let textMuted = Color(hex: 0x7A8290)

        /// One accent for links, focus and progress.
        static let accent = Color(hex: 0x7AA2F7)
        static let danger = Color(hex: 0xF7768E)

        /// Hairline separators and input borders.
        static let border = Color.white.opacity(0.08)
        static let focusRing = accent.opacity(0.85)
        static let codeBackground = Color(hex: 0x12151A)
    }

    // MARK: Spacing (points)

    enum Spacing {
        static let xs: CGFloat = 4
        static let s: CGFloat = 8
        static let m: CGFloat = 12
        static let l: CGFloat = 16
        static let xl: CGFloat = 24
        static let xxl: CGFloat = 32
    }

    // MARK: Radius

    enum Radius {
        static let small: CGFloat = 6
        static let medium: CGFloat = 10
    }

    // MARK: Typography

    enum Typography {
        /// Monospace is used for chrome (address field, status) and code.
        static func mono(_ size: CGFloat = 12, weight: Font.Weight = .regular) -> Font {
            .system(size: size, weight: weight, design: .monospaced)
        }

        static let chrome = mono(12)
        static let chromeSmall = mono(11)

        /// Proportional font for prose in lenses.
        static func prose(_ size: CGFloat = 17, weight: Font.Weight = .regular) -> Font {
            .system(size: size, weight: weight)
        }
    }

    // MARK: Reader

    enum Reader {
        /// Reading column width (~70 characters at the prose size).
        static let columnWidth: CGFloat = 720
        static let proseSize: CGFloat = 17
        static let proseLineSpacing: CGFloat = 6
        static let codeSize: CGFloat = 13.5
        static let smallSize: CGFloat = 14

        static func headingSize(level: Int) -> CGFloat {
            switch level {
            case 1: 30
            case 2: 24
            case 3: 20
            case 4: 17.5
            default: 16
            }
        }

        static func headingTopPadding(level: Int) -> CGFloat {
            switch level {
            case 1: Tokens.Spacing.xl
            case 2: Tokens.Spacing.xl
            case 3: Tokens.Spacing.l
            default: Tokens.Spacing.m
            }
        }
    }

    // MARK: Layout

    enum Layout {
        /// Height of the top chrome bar.
        static let chromeBarHeight: CGFloat = 44
        /// Space reserved on the leading edge for the window's traffic lights
        /// (the title bar is hidden, so they overlay our chrome).
        static let trafficLightInset: CGFloat = 72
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
