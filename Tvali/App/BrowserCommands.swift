//
//  BrowserCommands.swift
//  Tvali
//
//  Menu bar commands. App-level shortcuts always win over the page.
//

import SwiftUI

struct BrowserCommands: Commands {
    let browser: BrowserModel

    var body: some Commands {
        // Single window: no "New Window".
        CommandGroup(replacing: .newItem) {}

        CommandMenu("Navigate") {
            Button("Open Location…") {
                browser.requestAddressFocus()
            }
            .keyboardShortcut("l", modifiers: .command)

            Divider()

            Button("Reload Page") {
                browser.reload()
            }
            .keyboardShortcut("r", modifiers: .command)

            Button("Stop") {
                browser.stop()
            }
            .keyboardShortcut(".", modifiers: .command)

            Divider()

            Button("Back") {
                browser.goBack()
            }
            .keyboardShortcut("[", modifiers: .command)

            Button("Forward") {
                browser.goForward()
            }
            .keyboardShortcut("]", modifiers: .command)
        }
    }
}
