//
//  ObservationViews.swift
//  Tvali
//
//  The two small, non-blocking observation prompts:
//  - the "why back to the page?" chip after leaving a lens,
//  - the "lens failed" note panel (⌘⇧L).
//

import SwiftUI

/// One keystroke (1–4) or click; ignorable — it disappears on its own.
struct ReturnReasonChip: View {
    @Environment(BrowserModel.self) private var browser

    var body: some View {
        HStack(spacing: Tokens.Spacing.s) {
            Text("Back to the page —")
                .foregroundStyle(Tokens.Colors.textMuted)
            ForEach(Array(ReturnReason.allCases.enumerated()), id: \.offset) { index, reason in
                Button {
                    browser.chooseReturnReason(reason)
                } label: {
                    HStack(spacing: Tokens.Spacing.xs) {
                        Text("\(index + 1)")
                            .foregroundStyle(Tokens.Colors.accent)
                        Text(reason.chipLabel)
                            .foregroundStyle(Tokens.Colors.textSecondary)
                    }
                    .padding(.horizontal, Tokens.Spacing.s)
                    .padding(.vertical, 3)
                    .background(
                        RoundedRectangle(cornerRadius: min(4, Tokens.Radius.small))
                            .fill(Tokens.Colors.surface3)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(reason.rawValue)
                .accessibilityLabel("Reason \(index + 1): \(reason.chipLabel)")
            }
            Button {
                browser.dismissReturnPrompt()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Tokens.Colors.textMuted)
                    .frame(width: 18, height: 18)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss")
        }
        .font(Tokens.Typography.chromeSmall)
        .padding(.horizontal, Tokens.Spacing.m)
        .padding(.vertical, Tokens.Spacing.s)
        .background(
            RoundedRectangle(cornerRadius: Tokens.Radius.medium)
                .fill(Tokens.Colors.surface2)
                .shadow(color: .black.opacity(0.35), radius: 12, y: 4)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Tokens.Radius.medium)
                .strokeBorder(Tokens.Colors.border, lineWidth: 1)
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Why did you go back to the page?")
    }
}

/// Optional short note + page type for a page where the lens failed.
struct LensFailedPanel: View {
    @Environment(BrowserModel.self) private var browser
    let prompt: FailurePrompt

    @State private var note: String = ""
    @State private var pageType: PageType = .other
    @FocusState private var noteFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s) {
            HStack(spacing: Tokens.Spacing.s) {
                Image(systemName: "exclamationmark.triangle")
                    .foregroundStyle(Tokens.Colors.danger)
                Text("Lens failed on this page")
                    .font(Tokens.Typography.mono(12, weight: .semibold))
                    .foregroundStyle(Tokens.Colors.textPrimary)
                Spacer()
                Picker("Page type", selection: $pageType) {
                    ForEach(PageType.allCases, id: \.self) { type in
                        Text(type.rawValue).tag(type)
                    }
                }
                .labelsHidden()
                .fixedSize()
                .controlSize(.small)
                .accessibilityLabel("Page type")
            }

            TextField("What went wrong? (optional)", text: $note)
                .textFieldStyle(.plain)
                .font(Tokens.Typography.chrome)
                .foregroundStyle(Tokens.Colors.textPrimary)
                .padding(.horizontal, Tokens.Spacing.s)
                .frame(height: 28)
                .background(
                    RoundedRectangle(cornerRadius: Tokens.Radius.small)
                        .fill(Tokens.Colors.surface1)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: Tokens.Radius.small)
                        .strokeBorder(noteFocused ? Tokens.Colors.focusRing : Tokens.Colors.border, lineWidth: 1)
                )
                .focused($noteFocused)
                .onSubmit { browser.saveFailureNote(note, pageType: pageType) }
                .onExitCommand { browser.cancelFailureNote() }
                .accessibilityLabel("Note")

            HStack(spacing: Tokens.Spacing.s) {
                Text("↩ save   esc skip note")
                    .font(Tokens.Typography.mono(10.5))
                    .foregroundStyle(Tokens.Colors.textMuted)
                Spacer()
                Button("Skip") { browser.cancelFailureNote() }
                    .buttonStyle(ChromeButtonStyle())
                Button("Save") { browser.saveFailureNote(note, pageType: pageType) }
                    .buttonStyle(ChromeButtonStyle())
            }
        }
        .padding(Tokens.Spacing.m)
        .frame(width: 440)
        .background(
            RoundedRectangle(cornerRadius: Tokens.Radius.medium)
                .fill(Tokens.Colors.surface2)
                .shadow(color: .black.opacity(0.4), radius: 16, y: 6)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Tokens.Radius.medium)
                .strokeBorder(Tokens.Colors.border, lineWidth: 1)
        )
        .onAppear {
            note = prompt.note
            pageType = prompt.pageType
            noteFocused = true
        }
        .onChange(of: noteFocused, initial: true) { _, focused in
            browser.isNoteFieldFocused = focused
        }
        .onDisappear {
            browser.isNoteFieldFocused = false
        }
    }
}
