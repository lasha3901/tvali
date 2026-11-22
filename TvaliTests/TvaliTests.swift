//
//  TvaliTests.swift
//  TvaliTests
//
//  PageModel decoding, sanitizing and URL input tests.
//

import Foundation
import SwiftUI
import Testing
import WebKit
@testable import Tvali

@Suite("PageModel decoding")
struct PageModelDecodingTests {

    private func minimalModelJSON(body: String, links: String = "[]", images: String = "[]") -> Data {
        let json = """
        {
          "schemaVersion": "0.1.0",
          "extractor": { "name": "test", "version": "0" },
          "revision": 1,
          "documentKey": "doc",
          "capturedAt": "2026-11-15T00:00:00Z",
          "meta": { "url": "https://example.com/", "title": "Example", "dir": "ltr" },
          "classification": { "kind": "document", "confidence": 0.9, "signals": [] },
          "outline": [],
          "body": \(body),
          "resources": { "links": \(links), "images": \(images) },
          "limits": { "truncated": false, "reasons": [] }
        }
        """
        return Data(json.utf8)
    }

    @Test("Known block types decode to their cases")
    func decodesKnownBlocks() throws {
        let body = """
        [
          { "type": "heading", "level": 2, "inlines": [{ "type": "text", "text": "Title" }], "anchor": "t", "ref": { "documentKey": "doc", "nodeKey": "n1" } },
          { "type": "paragraph", "inlines": [{ "type": "text", "text": "Hello " }, { "type": "strong", "inlines": [{ "type": "text", "text": "world" }] }] },
          { "type": "code", "text": "let x = 1", "lang": "swift", "ref": { "documentKey": "doc", "nodeKey": "n2" } },
          { "type": "divider" },
          { "type": "portal", "reason": "media", "label": "Video", "ref": { "documentKey": "doc", "nodeKey": "n3" } }
        ]
        """
        let (model, notes) = try PageModelDecoder.decode(minimalModelJSON(body: body))
        #expect(notes.isEmpty)
        #expect(model.body.count == 5)
        guard case .heading(let heading) = model.body[0] else { Issue.record("expected heading"); return }
        #expect(heading.level == 2)
        #expect(heading.inlines.plainText == "Title")
        guard case .paragraph(let inlines) = model.body[1] else { Issue.record("expected paragraph"); return }
        #expect(inlines.plainText == "Hello world")
        guard case .code(let code) = model.body[2] else { Issue.record("expected code"); return }
        #expect(code.lang == "swift")
        guard case .divider = model.body[3] else { Issue.record("expected divider"); return }
        guard case .portal(let portal) = model.body[4] else { Issue.record("expected portal"); return }
        #expect(portal.reason == .media)
    }

    @Test("Unknown and malformed blocks become portals instead of failing")
    func unknownBlocksBecomePortals() throws {
        let body = """
        [
          { "type": "hologram", "beams": 3 },
          { "type": "heading", "level": "two" },
          { "type": "portal", "reason": "quantum", "label": "?", "ref": null }
        ]
        """
        let (model, _) = try PageModelDecoder.decode(minimalModelJSON(body: body))
        #expect(model.body.count == 3)
        for block in model.body {
            guard case .portal(let portal) = block else { Issue.record("expected portal, got \(block.typeName)"); return }
            #expect(portal.reason == .unsupported)
        }
    }

    @Test("Unknown enum values fall back safely")
    func unknownEnumsFallBack() throws {
        let json = """
        {
          "schemaVersion": "0.1.0",
          "extractor": { "name": "test", "version": "0" },
          "revision": 1, "documentKey": "doc", "capturedAt": "x",
          "meta": { "url": "https://example.com/", "title": "", "dir": "sideways" },
          "classification": { "kind": "poem", "confidence": 0.5, "signals": [] },
          "outline": [],
          "body": [ { "type": "callout", "variant": "sparkle", "blocks": [] } ],
          "resources": { "links": [], "images": [] },
          "limits": { "truncated": false, "reasons": [] }
        }
        """
        let (model, _) = try PageModelDecoder.decode(Data(json.utf8))
        #expect(model.meta.dir == .ltr)
        #expect(model.classification.kind == .unknown)
        guard case .callout(let callout) = model.body[0] else { Issue.record("expected callout"); return }
        #expect(callout.variant == .note)
    }

    @Test("Sanitizer turns javascript: links into text and drops bad images")
    func sanitizerFiltersURLs() throws {
        let body = """
        [
          { "type": "paragraph", "inlines": [
            { "type": "link", "text": "safe", "url": "https://example.com/a", "ref": { "documentKey": "doc", "nodeKey": "n1" }, "external": false },
            { "type": "link", "text": "evil", "url": "javascript:alert(1)", "ref": { "documentKey": "doc", "nodeKey": "n2" }, "external": false }
          ] },
          { "type": "figure", "image": { "src": "file:///etc/passwd", "ref": { "documentKey": "doc", "nodeKey": "n3" }, "decorative": false }, "caption": null }
        ]
        """
        let links = """
        [ { "text": "x", "url": "ftp://example.com/x", "ref": { "documentKey": "doc", "nodeKey": "n4" }, "external": true, "inMain": true } ]
        """
        let (model, notes) = try PageModelDecoder.decode(minimalModelJSON(body: body, links: links))
        #expect(notes.count == 3)
        guard case .paragraph(let inlines) = model.body[0] else { Issue.record("expected paragraph"); return }
        guard case .link = inlines[0] else { Issue.record("safe link should stay a link"); return }
        guard case .text(let text) = inlines[1] else { Issue.record("javascript: link should become text"); return }
        #expect(text == "evil")
        guard case .portal = model.body[1] else { Issue.record("figure with bad URL should become a portal"); return }
        #expect(model.resources.links.isEmpty)
    }

    @Test("Schema and size limits are enforced")
    func limitsEnforced() {
        let wrongSchema = minimalModelJSON(body: "[]").replacing(Data("0.1.0".utf8), with: Data("9.0.0".utf8))
        #expect(throws: PageModelError.self) {
            try PageModelDecoder.decode(wrongSchema)
        }
        let huge = Data(count: PageModelDecoder.maxMessageBytes + 1)
        #expect(throws: PageModelError.self) {
            try PageModelDecoder.decode(huge)
        }
    }
}

@Suite("Reader")
@MainActor
struct ReaderTests {

    @Test("Internal anchors resolve to heading refs, including nested ones")
    func anchorLookup() throws {
        let json = """
        {
          "schemaVersion": "0.1.0", "extractor": { "name": "t", "version": "0" },
          "revision": 1, "documentKey": "d", "capturedAt": "x",
          "meta": { "url": "https://e.com/p", "title": "P", "dir": "ltr" },
          "classification": { "kind": "document", "confidence": 0.9, "signals": [] },
          "outline": [],
          "body": [
            { "type": "heading", "level": 2, "inlines": [{ "type": "text", "text": "A" }], "anchor": "a", "ref": { "documentKey": "d", "nodeKey": "n1" } },
            { "type": "callout", "variant": "note", "blocks": [
              { "type": "heading", "level": 3, "inlines": [{ "type": "text", "text": "B" }], "anchor": "b c", "ref": { "documentKey": "d", "nodeKey": "n2" } }
            ] }
          ],
          "resources": { "links": [], "images": [] },
          "limits": { "truncated": false, "reasons": [] }
        }
        """
        let (model, _) = try PageModelDecoder.decode(Data(json.utf8))
        #expect(ReaderAnchors.ref(forAnchor: "a", in: model)?.nodeKey == "n1")
        #expect(ReaderAnchors.ref(forAnchor: "b c", in: model)?.nodeKey == "n2")
        #expect(ReaderAnchors.ref(forAnchor: "missing", in: model) == nil)
    }

    @Test("Inline renderer keeps link URLs and plain text, never markup")
    func inlineRendering() {
        let link = LinkInline(text: "docs", url: "https://e.com/docs", ref: NodeRef(documentKey: "d", nodeKey: "n"), external: false)
        let string = InlineRenderer.attributedString([.text("See <b>"), .link(link), .codeSpan("x()")])
        #expect(String(string.characters) == "See <b>docsx()")
        #expect(string.runs.contains { $0.link?.absoluteString == "https://e.com/docs" })
    }
}

@Suite("Outline")
struct OutlineTests {

    /// A (B (C), D), E
    private var sections: [Tvali.Section] {
        func s(_ key: String, _ level: Int, _ children: [Tvali.Section] = []) -> Tvali.Section {
            Tvali.Section(heading: [.text(key)], level: level, anchor: nil, ref: NodeRef(documentKey: "d", nodeKey: key), children: children)
        }
        return [s("A", 1, [s("B", 2, [s("C", 3)]), s("D", 2)]), s("E", 1)]
    }

    @Test("Rows flatten the tree and hide collapsed children")
    func rowsAndCollapse() {
        var state = OutlineState()
        #expect(state.rows(for: sections).map(\.title) == ["A", "B", "C", "D", "E"])
        #expect(state.rows(for: sections).map(\.depth) == [0, 1, 2, 1, 0])
        state.toggle("B")
        #expect(state.rows(for: sections).map(\.title) == ["A", "B", "D", "E"])
    }

    @Test("j/k move within visible rows and clamp at the ends")
    func moveSelection() {
        var state = OutlineState()
        state.move(1, in: sections, current: NodeRef(documentKey: "d", nodeKey: "C"))
        #expect(state.selection == "D")
        state.move(-10, in: sections, current: nil)
        #expect(state.selection == "A")
        state.move(10, in: sections, current: nil)
        #expect(state.selection == "E")
    }

    @Test("h collapses, then goes to the parent; l expands, then goes to the first child")
    func collapseExpand() {
        var state = OutlineState()
        state.select("B")
        state.collapseOrParent(in: sections)
        #expect(state.collapsed.contains("B"))
        state.collapseOrParent(in: sections)
        #expect(state.selection == "A")
        state.select("B")
        state.expandOrChild(in: sections)
        #expect(!state.collapsed.contains("B"))
        state.expandOrChild(in: sections)
        #expect(state.selection == "C")
    }

    @Test("Revealing the current section expands its ancestors; a new document resets state")
    func revealAndReset() {
        var state = OutlineState()
        state.sync(documentKey: "d")
        state.toggle("A")
        state.toggle("B")
        state.reveal(NodeRef(documentKey: "d", nodeKey: "C"), in: sections)
        #expect(state.selection == "C")
        #expect(state.collapsed.isEmpty)
        state.toggle("A")
        state.sync(documentKey: "d")
        #expect(state.collapsed == ["A"])
        state.sync(documentKey: "other")
        #expect(state.collapsed.isEmpty && state.selection == nil)
    }
}

@Suite("Observation log")
@MainActor
struct ObservationTests {

    @Test("CSV has the sheet's header, TRUE/FALSE booleans, Georgian values and RFC 4180 quoting")
    func csvFormat() {
        let date = ISO8601DateFormatter().date(from: "2026-11-18T12:00:00Z")!
        let entry = ObservationEntry(
            date: date, url: "https://e.com/a,b", pageType: .docs,
            openedLens: true, returnedToNative: true, returnReason: .contentMissing,
            lensFailed: false, note: "said \"hi\"\nthen left"
        )
        let csv = ObservationCSV.csv([entry], timeZone: TimeZone(identifier: "UTC")!)
        let lines = csv.components(separatedBy: "\r\n")
        #expect(lines[0] == "თარიღი,URL,გვერდის ტიპი,გახსნა TB-ში,დაბრუნდა native-ზე,დაბრუნების მიზეზი,lens ჩავარდა,შენიშვნა")
        #expect(lines[1] == "2026-11-18,\"https://e.com/a,b\",docs / რეფერენსი,TRUE,TRUE,კონტენტი აკლდა,FALSE,\"said \"\"hi\"\"\nthen left\"")
        #expect(ObservationCSV.data([entry]).starts(with: [0xEF, 0xBB, 0xBF]))
    }

    @Test("Page type guesses from URL and classification")
    func pageTypeGuess() {
        let doc = Classification(kind: .document, confidence: 0.9, signals: [])
        func guess(_ url: String, _ c: Classification? = nil) -> PageType {
            PageTypeGuesser.guess(url: URL(string: url), classification: c)
        }
        #expect(guess("https://en.wikipedia.org/wiki/WebKit", doc) == .wiki)
        #expect(guess("https://ka.wikipedia.org/wiki/თბილისი", doc) == .wiki)
        #expect(guess("https://stackoverflow.com/questions/111102/x", doc) == .qa)
        #expect(guess("https://github.com/apple/swift-argument-parser", doc) == .readme)
        #expect(guess("https://github.com/apple/swift/releases", doc) == .spec)
        #expect(guess("https://docs.python.org/3/library/pathlib.html", doc) == .docs)
        #expect(guess("https://www.google.com/maps", Classification(kind: .application, confidence: 0.9, signals: [])) == .other)
    }

    @Test("Store appends updates and the last line per visit wins after reload")
    func storeUpsertAndReload() throws {
        let file = FileManager.default.temporaryDirectory
            .appendingPathComponent("tvali-test-\(UUID().uuidString)")
            .appendingPathComponent("observations.jsonl")
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }

        let store = ObservationStore(fileURL: file)
        let entry = ObservationEntry(url: "https://e.com", pageType: .docs)
        store.save(entry)
        store.update(entry.id) { $0.openedLens = true; $0.note = "ok" }
        store.save(ObservationEntry(url: "https://f.com", pageType: .wiki))

        let lines = try String(contentsOf: file, encoding: .utf8).split(separator: "\n")
        #expect(lines.count == 3)

        let reloaded = ObservationStore(fileURL: file)
        #expect(reloaded.entries.count == 2)
        #expect(reloaded.entries[0].openedLens)
        #expect(reloaded.entries[0].note == "ok")
        #expect(reloaded.entries[1].url == "https://f.com")
    }
}

@Suite("Styles")
struct ThemeTests {

    /// WCAG relative luminance from linear sRGB components.
    private func luminance(_ color: Color) -> Double {
        let resolved = color.resolve(in: EnvironmentValues())
        return 0.2126 * Double(resolved.linearRed) + 0.7152 * Double(resolved.linearGreen) + 0.0722 * Double(resolved.linearBlue)
    }

    private func contrast(_ a: Color, _ b: Color) -> Double {
        let (l1, l2) = (luminance(a), luminance(b))
        return (max(l1, l2) + 0.05) / (min(l1, l2) + 0.05)
    }

    @Test("Every style is reachable by id and has six heading sizes", arguments: Theme.ID.allCases)
    func catalogue(id: Theme.ID) {
        let theme = Theme.with(id)
        #expect(theme.id == id)
        #expect(theme.headingSizes.count == 6)
    }

    @Test("Text colors meet WCAG AA (4.5:1) on background and panels", arguments: Theme.all)
    func contrastAA(theme: Theme) {
        for text in [theme.textPrimary, theme.textSecondary, theme.textMuted, theme.accent] {
            #expect(contrast(text, theme.background) >= 4.5, "\(theme.name) on background")
            #expect(contrast(text, theme.surface1) >= 4.5, "\(theme.name) on surface1")
        }
    }
}

@Suite("Style slots")
struct ThemeStoreTests {

    private func freshDefaults() -> UserDefaults {
        let name = "tvali-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test("Reader follows the app style by default")
    func followsByDefault() {
        let store = ThemeStore(defaults: freshDefaults())
        #expect(store.readerFollowsApp)
        store.selectChrome(.terminal)
        #expect(store.chromeTheme.id == .terminal)
        #expect(store.readerTheme.id == .terminal)
    }

    @Test("Choosing a Reader style unlinks it; re-linking copies the app style")
    func unlinkAndRelink() {
        let store = ThemeStore(defaults: freshDefaults())
        store.selectChrome(.terminal)
        store.selectReader(.paper)
        #expect(!store.readerFollowsApp)
        store.selectChrome(.minimal)
        #expect(store.readerTheme.id == .paper)
        store.setReaderFollowsApp(true)
        #expect(store.readerTheme.id == .minimal)
    }

    @Test("Both slots persist, and the old single-style key migrates")
    func persistenceAndMigration() {
        let defaults = freshDefaults()
        let first = ThemeStore(defaults: defaults)
        first.selectChrome(.terminal)
        first.selectReader(.paper)
        let second = ThemeStore(defaults: defaults)
        #expect(second.chromeTheme.id == .terminal)
        #expect(second.readerTheme.id == .paper)
        #expect(!second.readerFollowsApp)

        let legacy = freshDefaults()
        legacy.set("minimal", forKey: "theme")
        let migrated = ThemeStore(defaults: legacy)
        #expect(migrated.chromeTheme.id == .minimal)
        #expect(migrated.readerTheme.id == .minimal)
    }
}

@Suite("Syntax highlighting")
struct SyntaxHighlighterTests {

    private func kinds(_ code: String, _ lang: String) -> [(String, SyntaxKind)] {
        SyntaxHighlighter.tokens(code, spec: SyntaxHighlighter.spec(for: lang)!)
            .filter { !$0.0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    private func kind(of text: String, in tokens: [(String, SyntaxKind)]) -> SyntaxKind? {
        tokens.first { $0.0.contains(text) }?.1
    }

    @Test("Swift: keywords, strings, numbers, comments, types, calls, attributes")
    func swift() {
        let t = kinds("@main let names = [\"Chris\", \"Alex\"] // note\nfunc f(_ x: Int) -> Bool { return x > 1 }\nlet y = value!.count", "swift")
        #expect(kind(of: "@main", in: t) == .attribute)
        #expect(kind(of: "let", in: t) == .keyword)
        #expect(kind(of: "\"Chris\"", in: t) == .string)
        #expect(kind(of: "// note", in: t) == .comment)
        #expect(kind(of: "Int", in: t) == .type)
        #expect(kind(of: "1", in: t) == .number)
        #expect(kind(of: "value", in: t) == .plain)   // force unwrap is not a macro call
    }

    @Test("Shell prompts and variables, Python prompts, JSON keys, Rust macros, diff lines")
    func otherLanguages() {
        let sh = kinds("$ export PATH=$HOME/bin # add\n$ npm add -D vitepress", "sh")
        #expect(sh.first?.1 == .prompt)
        #expect(kind(of: "$HOME", in: sh) == .variable)
        #expect(kind(of: "# add", in: sh) == .comment)

        let py = kinds(">>> p = Path('.')\n>>> p.exists()", "python3")
        #expect(py.first?.1 == .prompt)
        #expect(kind(of: "'.'", in: py) == .string)
        #expect(kind(of: "Path", in: py) == .function)

        let json = kinds("{ \"name\": \"tvali\", \"ok\": true, \"n\": 3 }", "json")
        #expect(kind(of: "\"name\"", in: json) == .attribute)
        #expect(kind(of: "\"tvali\"", in: json) == .string)
        #expect(kind(of: "true", in: json) == .keyword)

        let rust = kinds("fn main() { println!(\"{}\", s); let r: &'a str; }", "rust")
        #expect(kind(of: "println", in: rust) == .function)
        #expect(kind(of: "fn", in: rust) == .keyword)

        let diff = kinds("@@ -1 +1 @@\n-old\n+new", "diff")
        #expect(kind(of: "-old", in: diff) == .deleted)
        #expect(kind(of: "+new", in: diff) == .inserted)
    }

    @Test("Unknown or missing languages stay plain — no guessing")
    func noGuessing() {
        #expect(SyntaxHighlighter.spec(for: nil) == nil)
        #expect(SyntaxHighlighter.spec(for: "brainfuck") == nil)
    }

    @Test("Syntax colors meet AA on each style's code background", arguments: Theme.all)
    func syntaxContrast(theme: Theme) {
        func luminance(_ color: Color) -> Double {
            let r = color.resolve(in: EnvironmentValues())
            return 0.2126 * Double(r.linearRed) + 0.7152 * Double(r.linearGreen) + 0.0722 * Double(r.linearBlue)
        }
        let bg = luminance(theme.codeBackground)
        let p = theme.syntax
        for (name, color) in [("keyword", p.keyword), ("string", p.string), ("number", p.number), ("comment", p.comment),
                              ("type", p.type), ("function", p.function), ("attribute", p.attribute),
                              ("variable", p.variable), ("inserted", p.inserted), ("deleted", p.deleted)] {
            let l = luminance(color)
            let ratio = (max(l, bg) + 0.05) / (min(l, bg) + 0.05)
            #expect(ratio >= 4.5, "\(theme.name) \(name): \(ratio)")
        }
    }
}

@Suite("Video pages")
struct VideoTests {

    private func model(video: String) -> String {
        """
        {
          "schemaVersion": "0.1.0", "extractor": { "name": "t", "version": "0" },
          "revision": 1, "documentKey": "d", "capturedAt": "x",
          "meta": { "url": "https://www.youtube.com/watch?v=abc", "title": "T", "dir": "ltr" },
          "classification": { "kind": "video", "confidence": 0.9, "signals": [] },
          "outline": [], "body": [],
          "resources": { "links": [], "images": [] },
          "limits": { "truncated": false, "reasons": [] },
          "subject": { "video": \(video) }
        }
        """
    }

    @Test("A video subject decodes and the sanitizer drops non-https URLs")
    func decodeAndSanitize() throws {
        let json = model(video: """
        { "title": "Talk", "channel": "Chan", "duration": 75, "poster": "javascript:alert(1)",
          "directSources": [ { "url": "https://cdn.example/v.m3u8", "type": null }, { "url": "http://cdn.example/v.mp4", "type": "video/mp4" } ],
          "embedUrl": "http://player.example/embed/1",
          "chapters": [ { "time": 0, "title": "Intro" }, { "time": 64, "title": "Part 2" } ],
          "transcript": [ { "time": 7, "text": "Hi" } ], "dominant": true,
          "ref": { "documentKey": "d", "nodeKey": "n9" } }
        """)
        let (page, notes) = try PageModelDecoder.decode(Data(json.utf8))
        #expect(page.classification.kind == .video)
        let video = try #require(page.subject?.video)
        #expect(video.chapters.count == 2)
        #expect(video.directSources.map(\.url) == ["https://cdn.example/v.m3u8"])
        #expect(video.embedUrl == nil)
        #expect(video.poster == nil)
        #expect(notes.count == 2)
    }

    @Test("A malformed video subject is dropped, the page still decodes")
    func malformedSubject() throws {
        let (page, _) = try PageModelDecoder.decode(Data(model(video: "{ \"title\": 3 }").utf8))
        #expect(page.subject?.video == nil)
    }

    @Test("Embed start times for YouTube and Vimeo; app origin is sent to YouTube")
    func embedStart() {
        let yt = EmbedStartTime.url(URL(string: "https://www.youtube.com/embed/abc")!, start: 64, autoplay: true)
        let items = URLComponents(url: yt, resolvingAgainstBaseURL: false)?.queryItems ?? []
        #expect(items.contains(URLQueryItem(name: "start", value: "64")))
        #expect(items.contains(URLQueryItem(name: "autoplay", value: "1")))
        #expect(items.first { $0.name == "origin" }?.value?.hasPrefix("https://") == true)
        let vimeo = EmbedStartTime.url(URL(string: "https://player.vimeo.com/video/1?h=x")!, start: 90, autoplay: true)
        #expect(vimeo.fragment == "t=90s")
        #expect(!EmbedStartTime.supports(URL(string: "https://embed.ted.com/talks/x")!))
    }

    @Test("Time labels")
    func timeLabels() {
        #expect(VideoTime.string(0) == "0:00")
        #expect(VideoTime.string(75) == "1:15")
        #expect(VideoTime.string(3725) == "1:02:05")
    }

    @Test("Video pages get the ვიდეო page type")
    func pageType() {
        let c = Classification(kind: .video, confidence: 0.9, signals: [])
        #expect(PageTypeGuesser.guess(url: URL(string: "https://vimeo.com/76979871"), classification: c) == .video)
        #expect(PageType.video.rawValue == "ვიდეო")
    }
}

@Suite("URL input")
struct URLInputTests {

    @Test("Bare domains get https, localhost gets http")
    func hosts() {
        #expect(URLInput.resolve("example.com")?.absoluteString == "https://example.com")
        #expect(URLInput.resolve("docs.python.org/3/library/pathlib.html")?.absoluteString == "https://docs.python.org/3/library/pathlib.html")
        #expect(URLInput.resolve("localhost:3000")?.absoluteString == "http://localhost:3000")
        #expect(URLInput.resolve("127.0.0.1/health")?.absoluteString == "http://127.0.0.1/health")
    }

    @Test("Full URLs pass through, other text becomes a search")
    func passthroughAndSearch() {
        #expect(URLInput.resolve("https://react.dev/learn")?.absoluteString == "https://react.dev/learn")
        let search = URLInput.resolve("swift closures")
        #expect(search?.host() == "duckduckgo.com")
        #expect(URLInput.resolve("   ") == nil)
    }
}

extension Theme: @retroactive CustomTestStringConvertible {
    public var testDescription: String { name }
}

// MARK: - Extractor in a real web view

/// Runs the bundled extractor.js on fixture HTML in an isolated content world.
@MainActor
private enum ExtractorHarness {
    static func extract(_ html: String) async throws -> [String: Any] {
        let world = WKContentWorld.world(name: "TvaliTestExtractor")
        let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 1000, height: 800))
        webView.loadHTMLString(html, baseURL: URL(string: "https://example.com/doc"))
        for _ in 0..<100 {
            let ready = try? await webView.callAsyncJavaScript(
                "return document.readyState === 'complete' && location.href.startsWith('https://example.com');",
                contentWorld: world)
            if ready as? Bool == true { break }
            try await Task.sleep(for: .milliseconds(50))
        }
        let url = try #require(Bundle.main.url(forResource: "extractor", withExtension: "js"))
        let source = try String(contentsOf: url, encoding: .utf8)
        _ = try await webView.evaluateJavaScript(source + "\n;true", in: nil, contentWorld: world)
        let json = try await webView.callAsyncJavaScript(
            "return JSON.stringify(window.__tvali._internal.extract());", contentWorld: world)
        let data = try #require((json as? String)?.data(using: .utf8))
        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    /// All text in the body, flattened, for "is this text present" checks.
    static func bodyText(_ model: [String: Any]) throws -> String {
        let data = try JSONSerialization.data(withJSONObject: model["body"] ?? [])
        return String(decoding: data, as: UTF8.self)
    }
}

@Suite("See more (D3a)")
@MainActor
struct SeeMoreTests {
    private func page(_ main: String) -> String {
        "<!doctype html><html><body><main><h1>Title</h1><p>Intro paragraph with enough words to be content.</p>\(main)</main></body></html>"
    }

    @Test("A closed <details> is read, not turned into a portal")
    func closedDetails() async throws {
        let model = try await ExtractorHarness.extract(page(
            "<details><summary>Advanced options</summary><p>Hidden body text of the details.</p></details>"))
        let text = try ExtractorHarness.bodyText(model)
        #expect(text.contains("Advanced options"))
        #expect(text.contains("Hidden body text of the details."))
        #expect(!text.contains("Collapsed section"))
        let stats = try #require(model["stats"] as? [String: Any])
        #expect(stats["revealed"] as? Int == 1)
    }

    @Test("hidden=until-found and regions behind a 'Show more' expander are read")
    func expanderTargets() async throws {
        let model = try await ExtractorHarness.extract(page("""
            <div hidden="until-found"><p>Findable hidden text.</p></div>
            <button aria-expanded="false" aria-controls="rest">Show more</button>
            <div id="rest" style="display:none"><p>The rest of the post.</p></div>
            <button aria-expanded="false" aria-controls="ka">მეტის ნახვა</button>
            <div id="ka" hidden><p>ქართული გაგრძელება.</p></div>
            """))
        let text = try ExtractorHarness.bodyText(model)
        #expect(text.contains("Findable hidden text."))
        #expect(text.contains("The rest of the post."))
        #expect(text.contains("ქართული გაგრძელება."))
    }

    @Test("Ordinary hidden content stays out: menus, plain display:none, hidden icons inside revealed text")
    func ordinaryHiddenStaysOut() async throws {
        let model = try await ExtractorHarness.extract(page("""
            <button aria-expanded="false" aria-controls="menu">Settings</button>
            <div id="menu" hidden><p>Menu item text.</p></div>
            <div style="display:none"><p>Plain hidden text.</p></div>
            <details><summary>More</summary><p>Shown text.<span style="display:none">Icon label.</span></p></details>
            """))
        let text = try ExtractorHarness.bodyText(model)
        #expect(!text.contains("Menu item text."))
        #expect(!text.contains("Plain hidden text."))
        #expect(text.contains("Shown text."))
        #expect(!text.contains("Icon label."))
    }
}

@Suite("Classification fixes (F1–F4)")
@MainActor
struct ClassificationFixTests {
    private func kind(_ model: [String: Any]) -> String? {
        (model["classification"] as? [String: Any])?["kind"] as? String
    }

    private static let prose = String(repeating: "This sentence is ordinary prose about the topic of the page. ", count: 12)

    @Test("F1: a homepage with several clips is not a video page; og:type video.* still is")
    func videoNeedsToBeTheSubject() async throws {
        let clips = (1...3).map { _ in "<video width=\"640\" height=\"360\" src=\"https://example.com/a.mp4\"></video>" }.joined()
        let teasers = (1...8).map { "<h3><a href=\"/story/\($0)\">Headline number \($0) about something</a></h3>" }.joined()
        let homepage = try await ExtractorHarness.extract(
            "<html><body><main>\(clips)\(teasers)</main></body></html>")
        #expect(kind(homepage) != "video")

        let watch = try await ExtractorHarness.extract("""
            <html><head><meta property="og:type" content="video.other"></head>
            <body><main><video width="900" height="500" src="https://example.com/a.mp4"></video><h1>Talk</h1><p>\(Self.prose)</p></main></body></html>
            """)
        #expect(kind(watch) == "video")
    }

    @Test("F2: a results page is a listing; a document with code is not")
    func resultsAreListings() async throws {
        let results = (1...10).map {
            "<div><h3><a href=\"https://site\($0).example/page\">Result title number \($0)</a></h3><p>Short snippet for result \($0).</p></div>"
        }.joined()
        let page = try await ExtractorHarness.extract(
            "<html><body><main><h1>Results</h1>\(results)<p>\(Self.prose)</p></main></body></html>")
        #expect(kind(page) == "listing")

        let code = "<pre><code>let x = 1</code></pre><pre><code>let y = 2</code></pre>"
        let doc = try await ExtractorHarness.extract(
            "<html><body><main><h1>API</h1><h2>Topics</h2>\(results)\(code)<p>\(Self.prose)</p></main></body></html>")
        #expect(kind(doc) == "document")
    }

    @Test("F3: a challenge page with headings but no text is not a document")
    func challengePage() async throws {
        let page = try await ExtractorHarness.extract("""
            <html><body><main class="content"><h1>Just a moment...</h1><h2>Checking your browser</h2><p>This takes a few seconds.</p></main></body></html>
            """)
        #expect(kind(page) != "document")
    }

    @Test("F4: ad iframes are dropped, other embeds stay as portals")
    func adFrames() async throws {
        let model = try await ExtractorHarness.extract("""
            <html><body><main><h1>Post</h1><p>\(Self.prose)</p>
            <iframe title="3rd party ad content" src="https://example.com/x" width="300" height="250"></iframe>
            <iframe src="https://securepubads.g.doubleclick.net/x" width="300" height="250"></iframe>
            <iframe title="Sandbox Preview" src="https://codesandbox.io/embed/x" width="600" height="400"></iframe>
            </main></body></html>
            """)
        let text = try ExtractorHarness.bodyText(model)
        #expect(!text.contains("ad content"))
        #expect(!text.contains("doubleclick"))
        #expect(text.contains("Sandbox Preview"))
    }
}
