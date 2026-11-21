//
//  ThemePreviews.swift
//  Tvali
//
//  Chrome bar + Reader in each style, and mixed App/Reader styles (DEBUG only).
//

#if DEBUG
import SwiftUI

private struct ThemedPreview: View {
    @State private var browser: BrowserModel

    init(_ chrome: Theme.ID, reader: Theme.ID? = nil) {
        let store = ThemeStore.shared
        store.setReaderFollowsApp(true)
        store.selectChrome(chrome)
        if let reader { store.selectReader(reader) }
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
#Preview("Mixed — Terminal app, Paper reader") { ThemedPreview(.terminal, reader: .paper) }
#Preview("Mixed — Paper app, Minimal reader") { ThemedPreview(.paper, reader: .minimal) }
#endif
