//
//  SmokePages.swift
//  TvaliTests
//
//  Network smoke run over the test pages in docs/TEST-PAGES.md. Off by
//  default. Set `localSmokeSet` below to run it from Xcode, or from the command line:
//
//    TEST_RUNNER_TVALI_SMOKE=spike   xcodebuild test -scheme Tvali -only-testing:TvaliTests/SmokePages
//    TEST_RUNNER_TVALI_SMOKE=popular xcodebuild test -scheme Tvali -only-testing:TvaliTests/SmokePages
//
//  Prints one `SMOKE|` line per page and writes each PageModel as JSON to
//  the test host's temporary directory (`smoke-<n>.json`).
//

import Foundation
import Testing
import WebKit
@testable import Tvali

/// Set to "spike", "popular" or "all" locally to run from Xcode; keep `nil` in commits.
private let localSmokeSet: String? = nil
private let smokeSet = ProcessInfo.processInfo.environment["TVALI_SMOKE"] ?? localSmokeSet

@Suite("Smoke pages (network)", .enabled(if: smokeSet != nil), .serialized)
@MainActor
struct SmokePages {
    static let spike: [String] = [
        "https://developer.mozilla.org/en-US/docs/Web/API/Fetch_API",
        "https://developer.mozilla.org/en-US/docs/Web/JavaScript/Reference/Global_Objects/Array/map",
        "https://docs.swift.org/swift-book/documentation/the-swift-programming-language/closures/",
        "https://developer.apple.com/documentation/swiftui/view",
        "https://react.dev/learn/thinking-in-react",
        "https://docs.python.org/3/library/pathlib.html",
        "https://doc.rust-lang.org/book/ch04-01-what-is-ownership.html",
        "https://vitepress.dev/guide/getting-started",
        "https://github.com/apple/swift-argument-parser",
        "https://en.wikipedia.org/wiki/WebKit",
        "https://ka.wikipedia.org/wiki/თბილისი",
        "https://stackoverflow.com/questions/111102/how-do-javascript-closures-work",
        "https://www.google.com/maps",
    ]

    static let popular: [String] = [
        "https://www.youtube.com/watch?v=rfscVS0vtbw",
        "https://vimeo.com/76979871",
        "https://www.ted.com/talks/sir_ken_robinson_do_schools_kill_creativity",
        "https://www.bbc.com/news/videos",
        "https://developer.apple.com/videos/play/wwdc2024/10144/",
        "https://podcasts.apple.com/us/podcast/the-swift-by-sundell-podcast/id1225663440",
        "https://www.facebook.com/",
        "https://x.com/apple",
        "https://www.linkedin.com/feed/",
        "https://mastodon.social/explore",
        "https://www.reddit.com/r/swift/",
        "https://news.ycombinator.com/item?id=1",
        "https://forums.swift.org/latest",
        "https://github.com/swiftlang/swift/issues/1",
        "https://www.bbc.com/news",
        "https://www.reuters.com/",
        "https://www.interpressnews.ge/ka/",
        "https://civil.ge/ka/",
        "https://netgazeti.ge/",
        "https://medium.com/@kentcdodds/inside-the-developers-mind-6a6db1f3ff2",
        "https://substack.com/",
        "https://www.amazon.com/dp/B0D1XD1ZV3",
        "https://www.ebay.com/",
        "https://www.myhome.ge/",
        "https://ss.ge/ka",
        "https://www.allrecipes.com/recipe/10813/best-chocolate-chip-cookies/",
        "https://www.google.com/search?q=swift+closures",
        "https://duckduckgo.com/?q=swift+closures",
        "https://unsplash.com/",
        "https://www.pinterest.com/",
    ]

    @Test("Extract every page in the set")
    func run() async throws {
        let urls = switch smokeSet {
        case "popular": Self.popular
        case "all": Self.spike + Self.popular
        default: Self.spike
        }
        let loader = SmokeLoader()
        for (index, string) in urls.enumerated() {
            guard let url = URL(string: string) else { continue }
            let line: String
            do {
                let json = try await loader.extract(url)
                let file = FileManager.default.temporaryDirectory.appending(path: "smoke-\(index + 1).json")
                try? json.write(to: file)
                let (model, notes) = try PageModelDecoder.decode(json)
                line = Self.summary(index + 1, url, model, notes)
            } catch {
                line = "SMOKE|\(index + 1)|\(string)|ERROR \(error)"
            }
            print(line)
        }
        print("SMOKE-DIR|\(FileManager.default.temporaryDirectory.path)")
    }

    static func summary(_ n: Int, _ url: URL, _ model: PageModel, _ notes: [String]) -> String {
        var counts: [String: Int] = [:]
        var portals: [String] = []
        func visit(_ blocks: [Block]) {
            for block in blocks {
                counts[block.typeName, default: 0] += 1
                switch block {
                case .portal(let p): portals.append("\(p.reason.rawValue):\(p.label.prefix(40))")
                case .quote(let inner): visit(inner)
                case .callout(let c): visit(c.blocks)
                case .list(let l): l.items.forEach(visit)
                default: break
                }
            }
        }
        visit(model.body)
        let c = model.classification
        let stats = model.stats
        let typeCounts = counts.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: " ")
        let offersReader = (c.kind == .document || c.kind == .video) && c.confidence >= 0.5
        return [
            "SMOKE", "\(n)", url.absoluteString,
            "\(c.kind.rawValue) \(String(format: "%.2f", c.confidence))",
            offersReader ? "reader" : "native",
            "title=\(model.meta.title.prefix(50))",
            "lang=\(model.meta.lang ?? "-")",
            "root=\(stats?.rootTag ?? "-")",
            "chars=\(stats?.textChars ?? 0) ms=\(stats?.durationMs ?? 0) revealed=\(stats?.revealed ?? 0)",
            "outline=\(model.outline.count) video=\(model.subject?.video != nil)",
            typeCounts,
            "truncated=\(model.limits.truncated) \(model.limits.reasons.joined(separator: ","))",
            "signals=\(c.signals.prefix(6).joined(separator: ","))",
            "portals=\(portals.prefix(6).joined(separator: "; "))",
            notes.isEmpty ? "" : "notes=\(notes.count)",
        ].joined(separator: "|")
    }
}

/// Loads a URL in a window-backed WKWebView, waits for the page to settle,
/// then runs the bundled extractor in an isolated world.
@MainActor
private final class SmokeLoader: NSObject {
    private let world = WKContentWorld.world(name: "TvaliSmoke")
    private let webView: WKWebView
    private let window: NSWindow

    override init() {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 1280, height: 900), configuration: configuration)
        webView.customUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15"
        // A real window, so layout, visibility and timers behave as in the app.
        window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 1280, height: 900),
                          styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = webView
        window.orderFront(nil)
        super.init()
    }

    func extract(_ url: URL) async throws -> Data {
        webView.load(URLRequest(url: url))
        // Wait for the load to finish (up to 25 s), then let SPAs render.
        for _ in 0..<100 {
            try await Task.sleep(for: .milliseconds(250))
            let ready = try? await webView.callAsyncJavaScript(
                "return document.readyState === 'complete';", contentWorld: world)
            if ready as? Bool == true, !webView.isLoading { break }
        }
        try await Task.sleep(for: .seconds(3))
        let source = try String(contentsOf: try #require(Bundle.main.url(forResource: "extractor", withExtension: "js")), encoding: .utf8)
        _ = try await webView.evaluateJavaScript(source + "\n;true", in: nil, contentWorld: world)
        let json = try await webView.callAsyncJavaScript(
            "return JSON.stringify(window.__tvali._internal.extract());", contentWorld: world)
        // Context for reading the summary: where the page ended up, and what was collapsed.
        let probe = try? await webView.callAsyncJavaScript("""
            var closed = Array.from(document.querySelectorAll('details:not([open]) > summary'))
              .slice(0, 4).map(s => s.textContent.trim().replace(/\\s+/g, ' ').slice(0, 40));
            return 'href=' + location.href + ' | doctitle=' + document.title.slice(0, 60) + ' | closed=' + closed.join(' / ');
            """, contentWorld: world)
        print("SMOKE-X|\(url.absoluteString)|\(probe as? String ?? "-")")
        return try #require((json as? String)?.data(using: .utf8))
    }
}
