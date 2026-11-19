//
//  ThemePreviews.swift
//  Tvali
//
//  Chrome bar + Reader in each style (DEBUG only).
//

#if DEBUG
import SwiftUI

private struct ThemedPreview: View {
    let theme: Theme.ID
    @State private var browser: BrowserModel

    init(_ theme: Theme.ID) {
        self.theme = theme
        ThemeStore.shared.select(theme)
        _browser = State(initialValue: BrowserModel.preview(json: ReaderPreviewData.json))
    }

    var body: some View {
        VStack(spacing: 0) {
            ChromeBar()
            ReaderView()
        }
        .environment(browser)
        .preferredColorScheme(Tokens.theme.colorScheme)
        .frame(width: 960, height: 1500)
    }
}

#Preview("Style — Modern") { ThemedPreview(.modern) }
#Preview("Style — Minimal") { ThemedPreview(.minimal) }
#Preview("Style — Terminal") { ThemedPreview(.terminal) }
#Preview("Style — Paper") { ThemedPreview(.paper) }
#endif
