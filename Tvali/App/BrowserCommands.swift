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

        CommandGroup(replacing: .importExport) {
            Button("Export Observations as CSV…") {
                browser.exportObservations()
            }
            .keyboardShortcut("e", modifiers: [.command, .option])
        }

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

        CommandMenu("Lens") {
            Button("Toggle Reader") {
                browser.toggleReader()
            }
            .keyboardShortcut("r", modifiers: [.command, .shift])

            Button("Toggle Outline") {
                browser.toggleOutline()
            }
            .keyboardShortcut("o", modifiers: [.command, .shift])

            Button("Mark Lens Failed on This Page") {
                browser.markLensFailed()
            }
            .keyboardShortcut("l", modifiers: [.command, .shift])

            Divider()

            Button("Toggle Page Model Panel") {
                browser.toggleDebugPanel()
            }
            .keyboardShortcut("d", modifiers: [.command, .shift])

            Button("Re-extract Page") {
                browser.requestExtraction()
            }
            .keyboardShortcut("e", modifiers: [.command, .shift])

            #if DEBUG
            Divider()
            Button("Run Probe Script") {
                browser.runProbeScript()
            }
            .keyboardShortcut("p", modifiers: [.command, .shift])

            Button("Snapshot Live Window") {
                browser.snapshotLiveWindow()
            }
            .keyboardShortcut("w", modifiers: [.command, .shift, .option])

            Button("Log Lens State") {
                browser.logLensState()
            }
            .keyboardShortcut("s", modifiers: [.command, .shift, .option])

            Button("Copy Page Model JSON") {
                browser.copyPageModelJSON()
            }
            .keyboardShortcut("c", modifiers: [.command, .shift, .option])
            #endif
        }
    }
}
