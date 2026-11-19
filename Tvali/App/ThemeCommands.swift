//
//  ThemeCommands.swift
//  Tvali
//
//  View › Style menu: pick a visual style (⌃⌘1…4) or cycle (⌃⌘T).
//

import SwiftUI

struct ThemeCommands: Commands {
    let themes: ThemeStore

    var body: some Commands {
        CommandGroup(after: .toolbar) {
            Menu("Style") {
                ForEach(Array(Theme.all.enumerated()), id: \.element.id) { index, theme in
                    Toggle(isOn: Binding(
                        get: { themes.theme.id == theme.id },
                        set: { if $0 { themes.select(theme.id) } }
                    )) {
                        Text("\(theme.name) — \(theme.summary)")
                    }
                    .keyboardShortcut(KeyEquivalent(Character(String(index + 1))), modifiers: [.control, .command])
                }
                Divider()
                Button("Next Style") {
                    themes.selectNext()
                }
                .keyboardShortcut("t", modifiers: [.control, .command])
            }
            Divider()
        }
    }
}

/// Palette button in the chrome bar: the same choices as the Style menu.
struct ThemeMenuButton: View {
    private let themes = ThemeStore.shared

    var body: some View {
        Menu {
            ForEach(Theme.all) { theme in
                Button {
                    themes.select(theme.id)
                } label: {
                    if themes.theme.id == theme.id {
                        Label(theme.name, systemImage: "checkmark")
                    } else {
                        Text(theme.name)
                    }
                }
            }
        } label: {
            Image(systemName: "paintpalette")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Tokens.Colors.textSecondary)
                .frame(width: 28, height: 28)
                .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Style: \(themes.theme.name) (⌃⌘T for next)")
        .accessibilityLabel("Style, currently \(themes.theme.name)")
    }
}
