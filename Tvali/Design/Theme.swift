//
//  Theme.swift
//  Tvali
//
//  Visual styles. Each theme is a complete set of colors plus a few
//  "character" switches (fonts, corners, markers) so the styles differ in
//  more than hue. Tokens read the current theme; SwiftUI's Observation picks
//  up a change and re-renders without rebuilding views.
//

import Observation
import SwiftUI

nonisolated struct Theme: Identifiable, Equatable, Sendable {

    enum ID: String, CaseIterable, Sendable {
        case modern, minimal, terminal, paper
    }

    let id: ID
    let name: String
    /// One line for menus / help.
    let summary: String
    let colorScheme: ColorScheme

    // Colors
    let background: Color
    let surface1: Color
    let surface2: Color
    let surface3: Color
    let textPrimary: Color
    let textSecondary: Color
    let textMuted: Color
    let accent: Color
    let danger: Color
    let warning: Color
    let tip: Color
    let border: Color
    let codeBackground: Color

    // Character
    /// Font design for prose in lenses (.default, .serif, .monospaced).
    let proseDesign: Font.Design
    /// Font design for chrome (address bar, labels).
    let chromeDesign: Font.Design
    let radiusSmall: CGFloat
    let radiusMedium: CGFloat
    /// Reader prose size and line spacing.
    let proseSize: CGFloat
    let lineSpacing: CGFloat
    /// h1…h6 sizes.
    let headingSizes: [CGFloat]
    /// "## " before headings.
    let headingMarkers: Bool
    let bulletMarker: String
    /// "[NOTE]" instead of "NOTE".
    let bracketLabels: Bool
    let linkUnderline: Bool
    /// Soft phosphor glow on Reader text.
    let glow: Bool
    /// Code highlighting colors in this style.
    let syntax: SyntaxPalette
}

// MARK: - The themes

nonisolated extension Theme {

    static let all: [Theme] = [.modern, .minimal, .terminal, .paper]

    static func with(_ id: ID) -> Theme {
        all.first { $0.id == id } ?? .modern
    }

    /// Dark, calm, one blue accent. The original look.
    static let modern = Theme(
        id: .modern,
        name: "Modern",
        summary: "Dark, calm, one blue accent",
        colorScheme: .dark,
        background: Color(hex: 0x0E1013),
        surface1: Color(hex: 0x15181C),
        surface2: Color(hex: 0x1C2026),
        surface3: Color(hex: 0x252A32),
        textPrimary: Color(hex: 0xE6E8EB),
        textSecondary: Color(hex: 0xA3A9B3),
        textMuted: Color(hex: 0x7A8290),
        accent: Color(hex: 0x7AA2F7),
        danger: Color(hex: 0xF7768E),
        warning: Color(hex: 0xE0AF68),
        tip: Color(hex: 0x9ECE6A),
        border: Color.white.opacity(0.08),
        codeBackground: Color(hex: 0x12151A),
        proseDesign: .default,
        chromeDesign: .monospaced,
        radiusSmall: 6,
        radiusMedium: 10,
        proseSize: 17,
        lineSpacing: 6,
        headingSizes: [30, 24, 20, 17.5, 16, 16],
        headingMarkers: false,
        bulletMarker: "•",
        bracketLabels: false,
        linkUnderline: false,
        glow: false,
        // Tokyo-Night-like: clear hues on a calm dark ground.
        syntax: SyntaxPalette(
            keyword: Color(hex: 0xBB9AF7), string: Color(hex: 0x9ECE6A), number: Color(hex: 0xFF9E64),
            comment: Color(hex: 0x8790A4), type: Color(hex: 0x7DCFFF), function: Color(hex: 0x82AAFF),
            attribute: Color(hex: 0xE0AF68), variable: Color(hex: 0x73DACA),
            inserted: Color(hex: 0x9ECE6A), deleted: Color(hex: 0xF7768E),
            keywordWeight: .regular, italicComments: true
        )
    )

    /// Almost monochrome: no color, few lines, a book-like serif.
    static let minimal = Theme(
        id: .minimal,
        name: "Minimal",
        summary: "Monochrome, quiet, serif text",
        colorScheme: .dark,
        background: Color(hex: 0x111111),
        surface1: Color(hex: 0x151515),
        surface2: Color(hex: 0x1B1B1B),
        surface3: Color(hex: 0x262626),
        textPrimary: Color(hex: 0xEDEDED),
        textSecondary: Color(hex: 0xB0B0B0),
        textMuted: Color(hex: 0x858585),
        accent: Color(hex: 0xF2F2F2),
        danger: Color(hex: 0xD98880),
        warning: Color(hex: 0xC8A86B),
        tip: Color(hex: 0x9DB89A),
        border: Color.white.opacity(0.06),
        codeBackground: Color(hex: 0x171717),
        proseDesign: .serif,
        chromeDesign: .monospaced,
        radiusSmall: 3,
        radiusMedium: 4,
        proseSize: 18,
        lineSpacing: 8,
        headingSizes: [32, 25, 20, 18, 17, 17],
        headingMarkers: false,
        bulletMarker: "–",
        bracketLabels: false,
        linkUnderline: true,
        glow: false,
        // Nearly monochrome: weight and a warm grey carry the structure.
        syntax: SyntaxPalette(
            keyword: Color(hex: 0xF2F2F2), string: Color(hex: 0xC9BF9F), number: Color(hex: 0xD9D9D9),
            comment: Color(hex: 0x8A8A8A), type: Color(hex: 0xE3E3E3), function: Color(hex: 0xD2D2D2),
            attribute: Color(hex: 0xB8B8B8), variable: Color(hex: 0xC9BF9F),
            inserted: Color(hex: 0xA9C4A4), deleted: Color(hex: 0xD99A93),
            keywordWeight: .semibold, italicComments: true
        )
    )

    /// Old phosphor terminal: green on black, everything monospaced,
    /// square corners, markdown-style markers, a soft glow.
    static let terminal = Theme(
        id: .terminal,
        name: "Terminal",
        summary: "Green phosphor, monospaced, square",
        colorScheme: .dark,
        background: Color(hex: 0x050805),
        surface1: Color(hex: 0x0A110B),
        surface2: Color(hex: 0x0F1A11),
        surface3: Color(hex: 0x163019),
        textPrimary: Color(hex: 0xB8F5C4),
        textSecondary: Color(hex: 0x7FD592),
        textMuted: Color(hex: 0x4E9A5E),
        accent: Color(hex: 0xE4FFE9),
        danger: Color(hex: 0xFF6B5E),
        warning: Color(hex: 0xFFC145),
        tip: Color(hex: 0x6CFFB0),
        border: Color(hex: 0x33FF66).opacity(0.22),
        codeBackground: Color(hex: 0x081009),
        proseDesign: .monospaced,
        chromeDesign: .monospaced,
        radiusSmall: 0,
        radiusMedium: 0,
        proseSize: 15,
        lineSpacing: 5,
        headingSizes: [20, 18, 16, 15, 15, 15],
        headingMarkers: true,
        bulletMarker: "*",
        bracketLabels: true,
        linkUnderline: true,
        glow: true,
        // Bright ANSI colors, bold keywords, upright comments — like a real terminal.
        syntax: SyntaxPalette(
            keyword: Color(hex: 0xFF79F0), string: Color(hex: 0xFFF35C), number: Color(hex: 0x5CF2FF),
            comment: Color(hex: 0x4E9A5E), type: Color(hex: 0x7CFFB2), function: Color(hex: 0x8AB4FF),
            attribute: Color(hex: 0xFFA64D), variable: Color(hex: 0x5CF2FF),
            inserted: Color(hex: 0x5CFF7A), deleted: Color(hex: 0xFF6B5E),
            keywordWeight: .bold, italicComments: false
        )
    )

    /// Light, warm paper with a rust accent and serif text.
    static let paper = Theme(
        id: .paper,
        name: "Paper",
        summary: "Light, warm paper, serif text",
        colorScheme: .light,
        background: Color(hex: 0xF7F4EC),
        surface1: Color(hex: 0xEFEBE0),
        surface2: Color(hex: 0xE7E2D4),
        surface3: Color(hex: 0xDCD5C3),
        textPrimary: Color(hex: 0x2B2722),
        textSecondary: Color(hex: 0x534C43),
        textMuted: Color(hex: 0x6F675B),
        accent: Color(hex: 0x9C3D1E),
        danger: Color(hex: 0xB3261E),
        warning: Color(hex: 0x9A6700),
        tip: Color(hex: 0x3B7A3B),
        border: Color.black.opacity(0.10),
        codeBackground: Color(hex: 0xEFEADD),
        proseDesign: .serif,
        chromeDesign: .monospaced,
        radiusSmall: 4,
        radiusMedium: 6,
        proseSize: 18,
        lineSpacing: 7,
        headingSizes: [31, 24, 20, 18, 17, 17],
        headingMarkers: false,
        bulletMarker: "•",
        bracketLabels: false,
        linkUnderline: false,
        glow: false,
        // Soft, ink-like hues; dark enough for AA on the paper ground.
        syntax: SyntaxPalette(
            keyword: Color(hex: 0x8E4585), string: Color(hex: 0x46703A), number: Color(hex: 0x9E4C1A),
            comment: Color(hex: 0x6F675B), type: Color(hex: 0x2A6584), function: Color(hex: 0x3D5A99),
            attribute: Color(hex: 0x8A5C00), variable: Color(hex: 0x9E4C1A),
            inserted: Color(hex: 0x336B33), deleted: Color(hex: 0xB3261E),
            keywordWeight: .regular, italicComments: true
        )
    )
}

// MARK: - Store

/// The current styles, persisted in UserDefaults. Two slots: the app chrome
/// and the Reader. By default the Reader follows the app style.
/// Read from any isolation (Tokens are nonisolated); written only from the main thread.
@Observable
nonisolated final class ThemeStore: @unchecked Sendable {

    static let shared = ThemeStore(defaults: .standard)

    private enum Key {
        static let chrome = "style.chrome"
        static let reader = "style.reader"
        static let linked = "style.readerFollowsApp"
        static let legacy = "theme"
    }

    @ObservationIgnored private let defaults: UserDefaults

    private(set) var chromeTheme: Theme
    private(set) var readerTheme: Theme
    /// When true, choosing an app style also sets the Reader style.
    private(set) var readerFollowsApp: Bool

    init(defaults: UserDefaults) {
        self.defaults = defaults
        func stored(_ key: String) -> Theme.ID? {
            defaults.string(forKey: key).flatMap(Theme.ID.init(rawValue:))
        }
        // Migrate the single-style setting from before the split.
        let chrome = stored(Key.chrome) ?? stored(Key.legacy) ?? .modern
        let follows = defaults.object(forKey: Key.linked) as? Bool ?? true
        chromeTheme = Theme.with(chrome)
        readerFollowsApp = follows
        readerTheme = Theme.with(follows ? chrome : (stored(Key.reader) ?? chrome))
    }

    /// Kept for code that only needs "the" style: the chrome style.
    var theme: Theme { chromeTheme }

    // MARK: Changes

    func selectChrome(_ id: Theme.ID) {
        if id != chromeTheme.id {
            chromeTheme = Theme.with(id)
            defaults.set(id.rawValue, forKey: Key.chrome)
        }
        if readerFollowsApp { setReader(id) }
    }

    /// Picking a Reader style explicitly unlinks it, unless it matches the app style.
    func selectReader(_ id: Theme.ID) {
        setReader(id)
        setFollows(id == chromeTheme.id && readerFollowsApp)
    }

    func setReaderFollowsApp(_ follows: Bool) {
        setFollows(follows)
        if follows { setReader(chromeTheme.id) }
    }

    /// ⌃⌘T: next app style.
    func selectNext() {
        let ids = Theme.ID.allCases
        let index = ids.firstIndex(of: chromeTheme.id) ?? 0
        selectChrome(ids[(index + 1) % ids.count])
    }

    /// Kept for callers from before the split: sets the app style.
    func select(_ id: Theme.ID) { selectChrome(id) }

    private func setReader(_ id: Theme.ID) {
        guard id != readerTheme.id else { return }
        readerTheme = Theme.with(id)
        defaults.set(id.rawValue, forKey: Key.reader)
    }

    private func setFollows(_ follows: Bool) {
        guard follows != readerFollowsApp else { return }
        readerFollowsApp = follows
        defaults.set(follows, forKey: Key.linked)
    }
}
