//
//  TvaliLogo.swift
//  Tvali
//
//  The Tvali mark (two brackets around an eye) and wordmark, drawn natively
//  from the original SVG path data in docs/brand/, so they stay crisp and take
//  the active style's colors.
//

import SwiftUI

// MARK: - Brand geometry (from docs/brand/Tvali-Logo.svg)

nonisolated enum TvaliBrand {
    /// Left bracket; the right one is its mirror image around x = 248.
    static let bracket = "M2 143.5 182 1.5Q186-1 186 3V56L71 148l115 92v53q0 4-4 1.5L2 152.5Q-2 148 2 143.5Z"
    static let mirror = CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: 496, ty: 0)
    static let eyeCenter = CGPoint(x: 248, y: 148)
    static let eyeRadius: CGFloat = 47

    static let wordmark = [
        "M73 351h95v19h-37v87h-21v-87H73Z",
        "M166 381h22l23 54 23-54h22l-35 76h-20Z",
        "M268 390q15-11 36-11 35 0 35 32v46h-19v-9q-9 11-28 11-13 0-21-6.5T263 435q0-12 9-18t27-6h20v-1q0-14-17-14-15 0-26 8Zm51 34h-19q-17 0-17 10 0 10 14 10 15 0 22-12Z",
        "M358 348h21v109h-21Z",
        "M400 381h21v76h-21Z",
    ]
    static let wordmarkDot = CGRect(x: 410.5 - 13, y: 358 - 12, width: 26, height: 24)

    /// Coordinate boxes of the two SVG files.
    static let markBox = CGRect(x: -12, y: -12, width: 520, height: 320)
    static let logoBox = CGRect(x: -18, y: -16, width: 532, height: 491)

    /// The eye's mint, slightly deeper on light styles so it keeps its contrast.
    static func eyeColor(for scheme: ColorScheme) -> Color {
        scheme == .light ? Color(hex: 0x1FA36F) : Color(hex: 0x75E9B6)
    }
}

// MARK: - View

struct TvaliLogo: View {
    enum Variant {
        /// Symbol only.
        case mark
        /// Symbol with the "Tvali" wordmark underneath.
        case full
    }

    var variant: Variant = .full
    /// Brackets and wordmark; defaults to the style's primary text color.
    var ink: Color = Tokens.Colors.textPrimary
    var eye: Color = TvaliBrand.eyeColor(for: Tokens.theme.colorScheme)

    private var box: CGRect { variant == .mark ? TvaliBrand.markBox : TvaliBrand.logoBox }

    var body: some View {
        ZStack {
            BrandShape(box: box) { path in
                path.addPath(SVGPath.parse(TvaliBrand.bracket))
                path.addPath(SVGPath.parse(TvaliBrand.bracket), transform: TvaliBrand.mirror)
            }
            .fill(ink)

            BrandShape(box: box) { path in
                let c = TvaliBrand.eyeCenter, r = TvaliBrand.eyeRadius
                path.addEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
            }
            .fill(eye)

            if variant == .full {
                BrandShape(box: box) { path in
                    for d in TvaliBrand.wordmark { path.addPath(SVGPath.parse(d)) }
                    path.addEllipse(in: TvaliBrand.wordmarkDot)
                }
                .fill(ink, style: FillStyle(eoFill: true))
            }
        }
        .aspectRatio(box.width / box.height, contentMode: .fit)
        .accessibilityElement()
        .accessibilityLabel("Tvali")
        .accessibilityAddTraits(.isImage)
    }
}

/// A shape drawn in SVG coordinates (`box`), scaled to fit its frame.
private nonisolated struct BrandShape: Shape {
    let box: CGRect
    let build: @Sendable (inout Path) -> Void

    func path(in rect: CGRect) -> Path {
        var raw = Path()
        build(&raw)
        let scale = min(rect.width / box.width, rect.height / box.height)
        let dx = rect.minX + (rect.width - box.width * scale) / 2 - box.minX * scale
        let dy = rect.minY + (rect.height - box.height * scale) / 2 - box.minY * scale
        return raw.applying(CGAffineTransform(a: scale, b: 0, c: 0, d: scale, tx: dx, ty: dy))
    }
}

// MARK: - Minimal SVG path parser

/// Parses the subset of SVG path data the brand uses: M L H V Q T Z, absolute
/// and relative, with implicit repeated coordinates.
nonisolated enum SVGPath {

    static func parse(_ data: String) -> Path {
        var path = Path()
        let tokens = tokenize(data)
        var index = 0
        var command: Character = "M"
        var current = CGPoint.zero
        var start = CGPoint.zero
        var lastControl: CGPoint?

        func number() -> CGFloat? {
            guard index < tokens.count, case .number(let value) = tokens[index] else { return nil }
            index += 1
            return value
        }
        func point(relative: Bool) -> CGPoint? {
            guard let x = number(), let y = number() else { return nil }
            return relative ? CGPoint(x: current.x + x, y: current.y + y) : CGPoint(x: x, y: y)
        }

        while index < tokens.count {
            if case .command(let c) = tokens[index] {
                command = c
                index += 1
                if c == "Z" || c == "z" {
                    path.closeSubpath()
                    current = start
                    lastControl = nil
                    continue
                }
            }
            let relative = command.isLowercase
            switch command.uppercased() {
            case "M":
                guard let p = point(relative: relative) else { return path }
                path.move(to: p)
                current = p
                start = p
                lastControl = nil
                command = relative ? "l" : "L"   // following pairs are line-tos
            case "L":
                guard let p = point(relative: relative) else { return path }
                path.addLine(to: p)
                current = p
                lastControl = nil
            case "H":
                guard let x = number() else { return path }
                current = CGPoint(x: relative ? current.x + x : x, y: current.y)
                path.addLine(to: current)
                lastControl = nil
            case "V":
                guard let y = number() else { return path }
                current = CGPoint(x: current.x, y: relative ? current.y + y : y)
                path.addLine(to: current)
                lastControl = nil
            case "Q":
                guard let control = point(relative: relative), let end = point(relative: relative) else { return path }
                path.addQuadCurve(to: end, control: control)
                lastControl = control
                current = end
            case "T":
                // Smooth quad: the control point is the previous control reflected through the current point.
                let control = lastControl.map { CGPoint(x: 2 * current.x - $0.x, y: 2 * current.y - $0.y) } ?? current
                guard let end = point(relative: relative) else { return path }
                path.addQuadCurve(to: end, control: control)
                lastControl = control
                current = end
            default:
                return path // unsupported command: stop rather than draw garbage
            }
        }
        return path
    }

    private enum Token: Equatable {
        case command(Character)
        case number(CGFloat)
    }

    private static func tokenize(_ data: String) -> [Token] {
        var tokens: [Token] = []
        var buffer = ""
        func flush() {
            if let value = Double(buffer) { tokens.append(.number(CGFloat(value))) }
            buffer = ""
        }
        for ch in data {
            if ch.isLetter && ch != "e" && ch != "E" {
                flush()
                tokens.append(.command(ch))
            } else if ch == "-" || ch == "+" {
                // A sign starts a new number unless it follows an exponent.
                if let last = buffer.last, last == "e" || last == "E" {
                    buffer.append(ch)
                } else {
                    flush()
                    buffer.append(ch)
                }
            } else if ch == "." {
                if buffer.contains(".") { flush() }   // "1.5.5" = 1.5, .5
                buffer.append(ch)
            } else if ch.isNumber || ch == "e" || ch == "E" {
                buffer.append(ch)
            } else {
                flush() // separators: space, comma
            }
        }
        flush()
        return tokens
    }
}

#if DEBUG
#Preview("Tvali logo") {
    HStack(spacing: 40) {
        TvaliLogo(variant: .full).frame(width: 180)
        TvaliLogo(variant: .mark).frame(width: 160)
        TvaliLogo(variant: .full, ink: Color(hex: 0x171C20), eye: TvaliBrand.eyeColor(for: .light))
            .frame(width: 180)
            .padding()
            .background(Color(hex: 0xF7F4EC))
    }
    .padding(40)
    .background(Color(hex: 0x0E1013))
}
#endif
