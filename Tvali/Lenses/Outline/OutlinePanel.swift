//
//  OutlinePanel.swift
//  Tvali
//
//  The Outline lens: a heading tree next to the native view or the Reader.
//  The current section follows scrolling in either view; j/k/h/l/Return
//  drive it from the keyboard when the panel has focus (o / ⌘⇧O, Tab).
//

import SwiftUI

struct OutlinePanel: View {
    @Environment(BrowserModel.self) private var browser
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let width: CGFloat = 272

    var body: some View {
        let sections = browser.pageModel?.outline ?? []
        let rows = browser.outline.rows(for: sections)

        VStack(alignment: .leading, spacing: 0) {
            header(count: rows.count)
            Rectangle().fill(Tokens.Colors.border).frame(height: 1)

            if rows.isEmpty {
                emptyState
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 1) {
                            ForEach(rows, id: \.ref.nodeKey) { row in
                                OutlineRowView(
                                    row: row,
                                    isCurrent: row.ref == browser.currentSection,
                                    isSelected: browser.isOutlineFocused && row.ref.nodeKey == browser.outline.selection
                                )
                                .id(row.ref.nodeKey)
                            }
                        }
                        .padding(.vertical, Tokens.Spacing.s)
                        .padding(.horizontal, Tokens.Spacing.s)
                    }
                    .onChange(of: browser.outline.selection) { _, key in
                        guard browser.isOutlineFocused, let key else { return }
                        scroll(proxy, to: key)
                    }
                    .onChange(of: browser.currentSection) { _, ref in
                        // Follow reading position unless the user is steering the outline.
                        guard !browser.isOutlineFocused, let ref else { return }
                        scroll(proxy, to: ref.nodeKey)
                    }
                }
            }

            if browser.isOutlineFocused {
                keyHints
            }
        }
        .frame(width: Self.width)
        .background(Tokens.Colors.surface1)
        .overlay(alignment: .top) {
            // Focus indicator: accent hairline while the outline owns the keyboard.
            Rectangle()
                .fill(Tokens.Colors.accent)
                .frame(height: 2)
                .opacity(browser.isOutlineFocused ? 1 : 0)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Outline")
    }

    private func scroll(_ proxy: ScrollViewProxy, to key: String) {
        if reduceMotion {
            proxy.scrollTo(key, anchor: .center)
        } else {
            withAnimation(.easeOut(duration: 0.15)) {
                proxy.scrollTo(key, anchor: .center)
            }
        }
    }

    // MARK: Pieces

    private func header(count: Int) -> some View {
        HStack(spacing: Tokens.Spacing.s) {
            Text("Outline")
                .font(Tokens.Typography.mono(12, weight: .semibold))
                .foregroundStyle(Tokens.Colors.textPrimary)
            if count > 0 {
                Text("\(count)")
                    .font(Tokens.Typography.chromeSmall)
                    .foregroundStyle(Tokens.Colors.textMuted)
            }
            Spacer()
            ChromeIconButton(systemImage: "xmark", label: "Close outline (⌘⇧O)") {
                browser.toggleOutline()
            }
        }
        .padding(.horizontal, Tokens.Spacing.m)
        .frame(height: Tokens.Layout.chromeBarHeight)
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s) {
            Text(browser.pageModel == nil ? "No page model yet." : "This page has no headings.")
                .font(Tokens.Typography.chrome)
                .foregroundStyle(Tokens.Colors.textMuted)
        }
        .padding(Tokens.Spacing.m)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var keyHints: some View {
        HStack(spacing: Tokens.Spacing.s) {
            hint("j k", "move")
            hint("h l", "fold")
            hint("↩", "jump")
            hint("esc", "back")
        }
        .padding(.horizontal, Tokens.Spacing.m)
        .padding(.vertical, Tokens.Spacing.s)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Tokens.Colors.surface2)
        .accessibilityHidden(true)
    }

    private func hint(_ key: String, _ label: String) -> some View {
        HStack(spacing: 3) {
            Text(key).foregroundStyle(Tokens.Colors.textSecondary)
            Text(label).foregroundStyle(Tokens.Colors.textMuted)
        }
        .font(Tokens.Typography.mono(10.5))
    }
}

private struct OutlineRowView: View {
    @Environment(BrowserModel.self) private var browser
    let row: OutlineRow
    let isCurrent: Bool
    let isSelected: Bool

    @State private var hovering = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Tokens.Spacing.xs) {
            Group {
                if row.hasChildren {
                    Button {
                        browser.toggleOutlineRow(row.ref.nodeKey)
                    } label: {
                        Image(systemName: row.isCollapsed ? "chevron.right" : "chevron.down")
                            .font(.system(size: 8.5, weight: .semibold))
                            .foregroundStyle(Tokens.Colors.textMuted)
                            .frame(width: 12, height: 12)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(row.isCollapsed ? "Expand \(row.title)" : "Collapse \(row.title)")
                } else {
                    Color.clear.frame(width: 12, height: 12)
                }
            }

            Text(row.title)
                .font(Tokens.Typography.prose(13, weight: isCurrent ? .medium : .regular))
                .foregroundStyle(isCurrent ? Tokens.Colors.textPrimary : Tokens.Colors.textSecondary)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.leading, CGFloat(row.depth) * Tokens.Spacing.m + Tokens.Spacing.xs)
        .padding(.trailing, Tokens.Spacing.s)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: Tokens.Radius.small)
                .fill(background)
        )
        .overlay(alignment: .leading) {
            if isCurrent {
                RoundedRectangle(cornerRadius: 1)
                    .fill(Tokens.Colors.accent)
                    .frame(width: 2)
                    .padding(.vertical, 4)
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: Tokens.Radius.small)
                .strokeBorder(isSelected ? Tokens.Colors.focusRing : .clear, lineWidth: 1)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            browser.selectOutlineRow(row.ref)
        }
        .onHover { hovering = $0 }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(row.title), heading level \(row.level)")
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { browser.selectOutlineRow(row.ref) }
    }

    private var background: Color {
        if isSelected { return Tokens.Colors.surface3 }
        if hovering { return Tokens.Colors.surface2 }
        return .clear
    }
}
