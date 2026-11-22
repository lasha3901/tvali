//
//  KeyRouter.swift
//  Tvali
//
//  Single-letter "normal mode" keys (brief §8). Menu shortcuts (⌘…) are
//  handled by BrowserCommands; this router only sees unmodified keys.
//
//  Rules:
//  - Keys typed into our own text fields (address bar) are never touched.
//  - In the native view, keys go to the page whenever focus is in an
//    editable web element (reported by the extractor world).
//  - Otherwise the key map below decides; unmapped keys pass through.
//

import AppKit

/// Everything a normal-mode key can do.
nonisolated enum KeyAction: Equatable, Sendable {
    case lineDown, lineUp
    case halfDown, halfUp
    case top, bottom
    case toggleReader
    case toggleOutline
    case collapse      // h (outline)
    case expand        // l (outline)
    case activate      // Return (outline)
    case escape        // Esc
    case switchFocus   // Tab (outline ↔ content)
    case chooseReason(Int) // 1–4 while the return-reason chip is visible
    case togglePlay        // Space on a video page in the Reader
}

/// The key map. Edit here to rebind: keys are `charactersIgnoringModifiers`
/// (case-sensitive, so "G" means Shift-g); two-letter entries are sequences.
nonisolated enum KeyMap {
    static let bindings: [String: KeyAction] = [
        "j": .lineDown,
        "k": .lineUp,
        "d": .halfDown,
        "u": .halfUp,
        "gg": .top,
        "G": .bottom,
        "r": .toggleReader,
        "o": .toggleOutline,
        "h": .collapse,
        "l": .expand,
        "1": .chooseReason(0),
        "2": .chooseReason(1),
        "3": .chooseReason(2),
        "4": .chooseReason(3),
    ]

    /// Non-character keys by key code.
    static let specialKeys: [UInt16: KeyAction] = [
        53: .escape,    // Esc
        36: .activate,  // Return
        76: .activate,  // keypad Enter
        48: .switchFocus, // Tab
        49: .togglePlay,  // Space
    ]

    /// Physical key positions (ANSI) → US letters, used when the active input
    /// source is not Latin (e.g. Georgian): "ჯ" on the J key still means j.
    static let usLetterByKeyCode: [UInt16: Character] = [
        0: "a", 11: "b", 8: "c", 2: "d", 14: "e", 3: "f", 5: "g", 4: "h", 34: "i",
        38: "j", 40: "k", 37: "l", 46: "m", 45: "n", 31: "o", 35: "p", 12: "q",
        15: "r", 1: "s", 17: "t", 32: "u", 9: "v", 13: "w", 7: "x", 16: "y", 6: "z",
    ]

    /// Maximum delay between the two keys of a sequence ("gg").
    static let sequenceTimeout: TimeInterval = 0.8

    static var sequencePrefixes: Set<String> {
        Set(bindings.keys.filter { $0.count > 1 }.map { String($0.prefix(1)) })
    }
}

/// Where keyboard input is going right now.
nonisolated enum KeyContext: Equatable, Sendable {
    /// A text field or editable page element owns the keys.
    case passthrough
    case native
    case reader
    case outline
}

@MainActor
final class KeyRouter {

    private weak var browser: BrowserModel?
    private var monitor: Any?
    private var pending: String = ""
    private var pendingSince = Date.distantPast

    init(browser: BrowserModel) {
        self.browser = browser
    }

    func install() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            // Local monitors run on the main thread. Only a Bool crosses the isolation boundary.
            nonisolated(unsafe) let event = event
            let consumed = MainActor.assumeIsolated {
                self?.handle(event) ?? false
            }
            return consumed ? nil : event
        }
    }

    /// Returns true when the event was consumed.
    private func handle(_ event: NSEvent) -> Bool {
        guard let browser, let window = event.window, window === browser.webView.window else { return false }
        // Menu shortcuts and system combos are not ours.
        if !event.modifierFlags.intersection([.command, .control, .option, .function]).isEmpty {
            pending = ""
            return false
        }
        // Our own text fields (address bar) always get their keys. SwiftUI's
        // text field is not guaranteed to use an NSTextView field editor, so
        // check both the explicit flag and any text-input responder outside the page.
        if browser.isAddressFieldFocused || browser.isNoteFieldFocused || isNativeTextInput(window.firstResponder, webView: browser.webView) {
            pending = ""
            return false
        }

        let context = browser.keyContext(firstResponder: window.firstResponder)
        guard context != .passthrough else {
            pending = ""
            return false
        }

        guard let action = action(for: event) else {
            // A sequence prefix ("g" of "gg") is swallowed so the page doesn't see half a command.
            if !pending.isEmpty { return true }
            // Reader showing the page's own player: other keys are the player's shortcuts
            // (f = full screen, m = mute, c = captions…), so they go to the page.
            if context == .reader { browser.routeKeyToLivePlayer() }
            return false
        }
        // Toggles should not machine-gun on key repeat.
        if event.isARepeat, action == .toggleReader || action == .toggleOutline || action == .activate {
            return true
        }
        return browser.perform(action, in: context)
    }

    private func isNativeTextInput(_ responder: NSResponder?, webView: NSView) -> Bool {
        guard let view = responder as? NSView, !view.isDescendant(of: webView) else { return false }
        if let textView = view as? NSTextView { return textView.isEditable }
        if let textField = view as? NSTextField { return textField.isEditable }
        return false
    }

    /// Resolves the event to an action, handling two-key sequences.
    private func action(for event: NSEvent) -> KeyAction? {
        if let special = KeyMap.specialKeys[event.keyCode] {
            pending = ""
            return special
        }
        guard var characters = event.charactersIgnoringModifiers, characters.count == 1 else {
            pending = ""
            return nil
        }
        // Non-Latin layout: fall back to the letter printed on the key in the US layout.
        if let scalar = characters.unicodeScalars.first, !scalar.isASCII,
           let letter = KeyMap.usLetterByKeyCode[event.keyCode] {
            let shifted = event.modifierFlags.contains(.shift)
            characters = shifted ? letter.uppercased() : String(letter)
        }
        let now = Date()
        if !pending.isEmpty, now.timeIntervalSince(pendingSince) <= KeyMap.sequenceTimeout {
            let sequence = pending + characters
            pending = ""
            if let action = KeyMap.bindings[sequence] { return action }
        }
        pending = ""
        if KeyMap.sequencePrefixes.contains(characters), KeyMap.bindings[characters] == nil {
            pending = characters
            pendingSince = now
            return nil
        }
        return KeyMap.bindings[characters]
    }
}
