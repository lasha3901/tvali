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

## M2 — Extractor + PageModel

- **Own extractor, not Readability.js** — Readability returns HTML and would need a second parse into blocks; we need refs, portals, outline and classification anyway, and the result must be text-only (§11.2). One ~1,100-line file, no build step — 2026-11-15
- extractor.js is split into an environment-agnostic core (`createExtractor(win)`) and a thin WebKit glue at the bottom — the core moves to WCE `packages/page-model` later unchanged — 2026-11-15
- Visibility uses `checkVisibility()`, but `display: contents` elements count as visible (they have no box, so the API reports them hidden; MDN's `<main>` is one) and `content-visibility: auto` content is kept — 2026-11-15
- Main content: single `main`/`role=main` → single `article` → Readability-style vote by paragraphs; afterwards descend into a single inner `article` holding ≥ 60 % of the text (GitHub README) — 2026-11-15
- Heading self-links (DocC `a.header-anchor`, MDN `<a href="#id">`) are unwrapped to plain text; "¶"/"#" permalinks and `[edit]` widgets are dropped — 2026-11-15
- Standalone `<button>`s are skipped (copy / toggle noise); loose radio/checkbox inputs are skipped; a radio+label strip (VitePress code groups) becomes one `Tabs:` portal — 2026-11-15
- Classification needs a *strong* signal (`role=application`, large canvas, large contenteditable) for `application`; sparse text + many visible inputs is the only weak path. Prevents empty/404 pages from being called apps — 2026-11-15
- Unchanged re-extractions (same title + body JSON) are not posted and do not bump `revision`; mutation debounce backs off from 400 ms up to 4 s on noisy pages — 2026-11-15
- Swift `Block`/`Inline` are enums with tolerant custom decoding: unknown types → `Portal(unsupported)`, malformed known types → `Portal(unsupported)` too, unknown enum values → safe defaults. The host re-validates every URL (`PageModelSanitizer`) — 2026-11-15
- Message handler is registered with `add(_:contentWorld:name:)` for the `TvaliExtractor` world only; messages are strings capped at 8 MB — 2026-11-15
- Dev aid (DEBUG only): "Run Probe Script" (⌘⇧P) evaluates the clipboard's JavaScript inside the extractor world and logs the result — the agent cannot see the screen and System Events typing proved flaky, so this is how pages are inspected and navigated during development — 2026-11-15
- `stats` (root tag, root reason, durations, block counts) is an extra top-level field outside the v0.1 schema; it is optional on the Swift side — 2026-11-15
