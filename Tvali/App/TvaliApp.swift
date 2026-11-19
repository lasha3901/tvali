//
//  TvaliApp.swift
//  Tvali
//
//  App entry point. One window, one page, dark theme.
//

import SwiftUI

@main
struct TvaliApp: App {
    @State private var browser = BrowserModel()
    private let themes = ThemeStore.shared

    var body: some Scene {
        Window("Tvali", id: "main") {
            BrowserWindow()
                .environment(browser)
                .preferredColorScheme(themes.theme.colorScheme)
                .frame(minWidth: 720, minHeight: 480)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1120, height: 780)
        .commands {
            BrowserCommands(browser: browser)
            ThemeCommands(themes: themes)
        }
    }
}
