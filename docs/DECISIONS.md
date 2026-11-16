# Decisions

One line each: decision — reason — date.

## M1 — Shell

- Project/module is named `Tvali` (Georgian for "eye"), not `TerminalBrowser`; source folders follow the brief's layout under `Tvali/` (`App/`, `Browser/`, `Design/`, …) — the Xcode project already existed with this name — 2026-11-15
- Deployment target lowered from the template's 27.0 to **macOS 15.0** — brief §3 — 2026-11-15
- **Swift 6 language mode** with the template's default `MainActor` isolation and approachable concurrency — it did not fight; keeps the single-window app simple — 2026-11-15
- WKWebView state is observed with classic `addObserver` / `observeValue` KVO instead of the closure-based `observe(_:)` — the closure API is `@Sendable` and cannot capture the MainActor model in Swift 6 — 2026-11-15
- No Combine; UI state via `@Observable` `BrowserModel` holding the one `WKWebView` — brief §Code style; the web view is created once and never recreated — 2026-11-15
- Address input: loadable scheme → as-is; host-like text → `https://` (`localhost` / IPv4 → `http://`); anything else → DuckDuckGo search — tiny rule set, no accounts; lives in `URLInput.swift` and is trivial to change — 2026-11-15
- Single `Window` scene (no `WindowGroup`, "New Window" removed), hidden title bar, custom SwiftUI chrome bar with space reserved for traffic lights — matches the minimal dark direction and keeps keyboard focus handling in one place — 2026-11-15
- App Sandbox stays on; outgoing network connections enabled via build setting (`ENABLE_OUTGOING_NETWORK_CONNECTIONS = YES`) — required for a browser, nothing else needed yet — 2026-11-15
- Navigation policy: `http/https/about/blob/data` load; any other scheme is cancelled and handed to the system only after an `NSAlert` confirmation; responses WebKit cannot display (downloads) are refused with a status chip — brief §11.7 — 2026-11-15
- `target="_blank"` / popup navigations load in the single web view — one page at a time (brief §4.1) — 2026-11-15
- Failed loads show a native error card (URL, message, "Try again") instead of WebKit's blank page; cancelled loads and "frame load interrupted" (code 102, the normal side effect of a refused download) are not treated as errors — 2026-11-15
- Web Inspector is enabled in DEBUG builds only — needed to develop the extractor in M2 — 2026-11-15
