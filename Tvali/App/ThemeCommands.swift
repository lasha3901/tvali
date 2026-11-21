//
//  ThemeCommands.swift
//  Tvali
//
//  View › Style menu. Two slots:
//  - App style (chrome, Outline, panels): ⌃⌘1…4, ⌃⌘T for next
//  - Reader style (the reading column):  ⌃⌥⌘1…4
//  "Reader Follows App Style" keeps both the same (the default).
//

import SwiftUI

struct ThemeCommands: Commands {
    let themes: ThemeStore

    var body: some Commands {
        CommandGroup(after: .toolbar) {
            Menu("Style") {
                SwiftUI.Section("App") {
                    ForEach(Array(Theme.all.enumerated()), id: \.element.id) { index, theme in
                        Toggle(isOn: Binding(
                            get: { themes.chromeTheme.id == theme.id },
                            set: { if $0 { themes.selectChrome(theme.id) } }
                        )) {
                            Text("\(theme.name) — \(theme.summary)")
                        }
                        .keyboardShortcut(KeyEquivalent(Character(String(index + 1))), modifiers: [.control, .command])
                    }
                    Button("Next App Style") {
                        themes.selectNext()
                    }
                    .keyboardShortcut("t", modifiers: [.control, .command])
                }

                SwiftUI.Section("Reader") {
                    Toggle("Reader Follows App Style", isOn: Binding(
                        get: { themes.readerFollowsApp },
                        set: { themes.setReaderFollowsApp($0) }
                    ))
                    ForEach(Array(Theme.all.enumerated()), id: \.element.id) { index, theme in
                        Toggle(isOn: Binding(
                            get: { themes.readerTheme.id == theme.id },
                            set: { if $0 { themes.selectReader(theme.id) } }
                        )) {
                            Text("Reader: \(theme.name)")
                        }
                        .keyboardShortcut(KeyEquivalent(Character(String(index + 1))), modifiers: [.control, .option, .command])
                    }
                }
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
            SwiftUI.Section("App") {
                ForEach(Theme.all) { theme in
                    Button {
                        themes.selectChrome(theme.id)
                    } label: {
                        checkLabel(theme.name, checked: themes.chromeTheme.id == theme.id)
                    }
                }
            }
            SwiftUI.Section("Reader") {
                Button {
                    themes.setReaderFollowsApp(!themes.readerFollowsApp)
                } label: {
                    checkLabel("Follows App Style", checked: themes.readerFollowsApp)
                }
                ForEach(Theme.all) { theme in
                    Button {
                        themes.selectReader(theme.id)
                    } label: {
                        checkLabel(theme.name, checked: themes.readerTheme.id == theme.id)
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
        .help(helpText)
        .accessibilityLabel(helpText)
    }

    private var helpText: String {
        themes.readerFollowsApp
            ? "Style: \(themes.chromeTheme.name)"
            : "Style: \(themes.chromeTheme.name), Reader: \(themes.readerTheme.name)"
    }

    @ViewBuilder
    private func checkLabel(_ title: String, checked: Bool) -> some View {
        if checked {
            Label(title, systemImage: "checkmark")
        } else {
            Text(title)
        }
    }
}
