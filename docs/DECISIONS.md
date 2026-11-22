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

## M3 — Reader lens

- Reader is a SwiftUI overlay above the live `WKWebView` (ZStack), never a replacement; Esc / ⌘⇧R returns. New pages always open native; only Reader-initiated navigations (links, reload, back/forward from Reader) keep Reader, and only if the new page classifies as `document` (else native after a 2.5 s grace period) — brief §4, §7.1 — 2026-11-16
- "Reader available" = not `application` and at least one non-Portal block; the bottom-right hint only shows for `document` with confidence ≥ 0.5 — 2026-11-16
- Inline content → `AttributedString` built field by field (font, color, link URL). No HTML/Markdown parsing anywhere — §11.2 — 2026-11-16
- Lens images: one `URLSession(.ephemeral)` with cookies, credential storage and cache disabled, no Referer, 15 MB cap; failure renders a media Portal with "Show in page" — accepted decision #6 — 2026-11-16
- Tables use explicit per-column widths estimated from text length (72–320 pt) instead of SwiftUI `Grid`, which mis-measured wrapping cells and overlapped rows on Wikipedia infoboxes — 2026-11-16
- `TvaliWebView` overrides `performKeyEquivalent` so the main menu sees ⌘-shortcuts before the page (pages that `preventDefault` keydown could otherwise swallow ⌘L / ⌘⇧R) — §8 "app-level shortcuts win" — 2026-11-16
- Reader previews use real PageModels captured from the test pages (`ReaderFixtures.swift`, DEBUG only, first 90 blocks each) — the agent verifies layout via rendered previews since it cannot see the running window — 2026-11-16
- Extractor tuning from Reader review: ad placements / survey / feedback custom elements and sidebar `<aside>`s excluded; breadcrumb link lists and leading single-link paragraphs stripped; redundant "Note"/"Warning" first lines inside callouts dropped (and used to pick the variant); `[edit]` links excluded; callout detection matches whole class tokens only (`user-info` is not a callout); code language from single class tokens (`highlight-source-swift` → `swift`); text-length scoring ignores `<script>/<style>` payloads, which let GitHub's README `article` win — 2026-11-18
- Syntax highlighting skipped for the spike (optional in §7.1) — 2026-11-16

## M4 — Outline lens + keyboard map

- Normal-mode keys go through one `NSEvent` local key-down monitor (`KeyRouter`) instead of per-view SwiftUI key handlers — one place decides between address field, editable page element, native, Reader and Outline, regardless of which AppKit/WebKit view is first responder — 2026-11-18
- The key map is a single table (`KeyMap.bindings`, `KeyMap.specialKeys`) keyed by characters; two-letter entries are sequences (`gg`, 0.8 s window). The prefix key is swallowed so pages don't see half a command — brief §8 "easy to change" — 2026-11-18
- **Non-Latin layouts**: when the typed character is not ASCII (Georgian layout gives "ჯ" on the J key), the router falls back to the US letter at that physical key position. Found while testing: with a Georgian input source, `j/k` would otherwise never match — 2026-11-18
- Address-field typing is protected by an explicit focus flag mirrored from the SwiftUI `@FocusState`, not by sniffing `NSTextView` — SwiftUI's text field is not guaranteed to use a field editor — 2026-11-18
- Editable-focus detection stays in the extractor world (`focusin`/`focusout`); in native view, keys pass to the page while an input/textarea/contenteditable has focus. In Reader and Outline the page's focus doesn't matter, and entering them resigns the web view's first-responder status so typing can't leak into a hidden page field — 2026-11-18
- Native keyboard scrolling runs in the extractor world against the real scroll container (`document.scrollingElement`, or the nearest scrollable ancestor of the main root for sites that scroll an inner element). Line = 64 px (instant, repeats), half page / top / bottom smooth unless Reduce Motion — 2026-11-18
- `scrollToRef` now does one absolute `scrollTo` on the scroll container (minus 16 px and any fixed/sticky top bar). The M2 version chained a smooth `scrollIntoView` with a smooth `scrollBy` and the second cancelled the first, so heading jumps silently did nothing — 2026-11-18
- Outline state (`OutlineState`) is a pure value type: visible rows, collapse set, selection, j/k/h/l semantics (h collapses, then goes to parent; l expands, then goes to first child). Kept across revisions of the same document, reset on a new `documentKey` — 2026-11-18
- Current section: native view reports the heading at the top of the viewport from the extractor (scroll listener, 120 ms throttle, only on change); the Reader computes it from heading frames in its scroll view (last heading above a 120 pt reading line). Entering the Reader opens at the current section; leaving it scrolls the page to the Reader's section if it changed — 2026-11-18
- Outline focus model: `o`/⌘⇧O opens and focuses the panel, Return jumps and hands focus back to the content, Esc/Tab return focus without jumping, Tab from content focuses an open panel, clicking into the page unfocuses the panel. Focus is shown by an accent hairline and a focus ring on the selected row — 2026-11-18
- Reader keyboard scrolling uses `ScrollPosition` (offsets, edges) with offsets read from `onScrollGeometryChange`; heading jumps keep `ScrollViewReader`, because headings are nested inside block containers and are not direct children of a scroll target layout — 2026-11-18
- DEBUG aids: "Log Lens State" (⌥⌘⇧S) writes mode / focus / first responder / key context to the log; the visit helper pastes URLs instead of typing them (typing through System Events was mangled by the Georgian input source) — 2026-11-18

### Keyboard map (as implemented)

| Key | Native view | Reader | Outline (focused) |
|---|---|---|---|
| `j` / `k` | scroll line | scroll line | next / previous row |
| `d` / `u` | half page | half page | ±8 rows |
| `gg` / `G` | top / bottom | top / bottom | first / last row |
| `r` | open Reader | back to native | toggle Reader |
| `o` | toggle Outline | toggle Outline | close Outline |
| `h` / `l` | (page) | — | collapse / expand |
| `Return` | (page) | (page) | jump to section |
| `Tab` | focus Outline if open | focus Outline if open | back to content |
| `Esc` | (page) | back to native | back to content |
| `⌘L`, `⌘R`, `⌘[`, `⌘]`, `⌘⇧R`, `⌘⇧O` | always (menu) | always | always |

"(page)" = key passes through to the page. All single keys pass through while an editable page element or the address field has focus.

## M5 — Observation log + CSV export

- Log format: JSON Lines in the app container's Application Support, **append-only**; every change appends the full updated record and the last line per `id` wins on load. Cheap writes, no rewrite of the file, a crash loses at most the latest change; unreadable lines are skipped — 2026-11-18
- Decoding of log lines is tolerant (missing fields default) so later schema additions don't invalidate old logs — 2026-11-18
- A visit starts when the first PageModel of a new page arrives (http/https only). Same visit: revisions of the same document, a reload of the same host+path, in-page (SPA) URL changes that keep the path, and *any* in-page change on an `application` page (Google Maps rewrites the path on every pan — it produced three visits before this rule) — 2026-11-18
- `openedLens` = Reader **or** Outline opened during the visit (both are lenses) — 2026-11-18
- `returnedToNative` counts only user-initiated exits from the Reader (Esc, r, ⌘⇧R, chrome button). Automatic exits (navigation to an application page, failed load, new page) don't count. Reveal & Focus from a Portal counts as a return with reason "ფორმა / ინტერაქცია" (pre-filled, not prompted) — 2026-11-18
- Return-reason chip: bottom-centre, keys 1–4 or click, × to dismiss, disappears after 12 s; number keys only act while the chip is visible, otherwise they go to the page — §10 "non-blocking, ignorable" — 2026-11-18
- ⌘⇧L sets `lensFailed` immediately and opens a small non-modal panel (note + page-type picker; Return saves, Esc skips). Choosing a page type marks it as edited so later auto-guesses don't overwrite it — "pageType … editable later" — 2026-11-18
- Page type guess: URL rules first (wiki, Q&A sites, GitHub/GitLab repo roots → README, changelog/release/RFC/spec paths, blog hosts/paths, JSON-LD BlogPosting/NewsArticle), else `document` → "docs / რეფერენსი", else "სხვა" — 2026-11-18
- CSV: exact column order of the tracking sheet, values in Georgian, `TRUE`/`FALSE`, date as `YYYY-MM-DD` (local time), RFC 4180 quoting, CRLF line ends, UTF-8 **with BOM** so Excel/Numbers detect Georgian correctly (Google Sheets ignores the BOM) — 2026-11-18
- Export uses `NSSavePanel`; the sandbox setting `ENABLE_USER_SELECTED_FILES` was raised from `readonly` to `readwrite` for that — 2026-11-18

## Visual styles (after M5)

- **Brief change, by Lasha (2026-11-18):** the app gets selectable visual styles instead of "one dark theme". This consciously reopens §9 ("terminal spirit, not costume") and the out-of-scope "light theme": the Terminal style *is* the costume, by choice, and Paper is light. Logged so the change is visible, not silent — 2026-11-18
- Four styles, each with its own character rather than just a palette: **Modern** (original), **Minimal** (monochrome, serif prose, underlined links, few lines), **Terminal** (green phosphor, everything monospaced, square corners, `##` heading markers, `[NOTE]` labels, `*` bullets, soft glow), **Paper** (light, warm, serif, rust accent) — 2026-11-18
- Implementation: `Theme` value type + `ThemeStore` (@Observable, persisted in UserDefaults). `Tokens` became computed and read the current theme; because Observation tracks reads during `body`, a style change re-renders in place — no view rebuild, so Reader scroll position, Outline state and the web view survive — 2026-11-18
- Code blocks and inline code stay monospaced in every style; chrome (address bar, labels) stays monospaced too. Only prose changes design — 2026-11-18
- Window color scheme follows the style (`preferredColorScheme`), so pages that honour `prefers-color-scheme` switch with Paper; the web view's under-page background follows as well — 2026-11-18
- Every style is unit-tested for WCAG AA (≥ 4.5:1) of primary / secondary / muted text and accent on background and panel surfaces — §9 accessibility — 2026-11-18
- Glow (Terminal) is a single text-colored shadow on the Reader column, not a CRT effect (no scanlines, no flicker) — 2026-11-18
- Table column widths now estimate glyph width from the style's font (mono ≈ 0.62 em, proportional ≈ 0.52 em); the fixed estimate broke words in monospaced cells — 2026-11-18
- The style active when a visit starts is stored in the JSONL log (`theme`), not in the CSV (the sheet's columns are fixed). It lets the evaluation check whether Reader use differs by style — 2026-11-18
- Georgian prose falls back to the system sans in the serif styles (macOS ships no Georgian serif); it stays legible, noted rather than fixed — 2026-11-18
- **Split styles (2026-11-20):** two slots, *App* (chrome bar, Outline, panels, chips) and *Reader* (the reading column). By default the Reader follows the App style; picking a Reader style explicitly unlinks it, "Reader Follows App Style" re-links. Lets a characterful chrome (e.g. Terminal) sit next to a long-reading-friendly Reader (e.g. Paper) — 2026-11-20
- Implementation: `StyleTokens<Slot>` is generic over a `ThemeSlot`; `Tokens` = chrome, `ReaderTokens` = Reader. Reader files use `ReaderTokens`, everything else `Tokens`, so no theme has to be threaded through views. Static stored constants became computed (generic types can't hold static stored properties) — 2026-11-20
- The Reader subtree sets its own `colorScheme` from the Reader style (scroll bars, progress views, selection); the window and the live web page follow the App style — 2026-11-20
- Portal buttons inside the Reader use a Reader-styled button (`LensButtonStyle`) so a dark chrome button never lands on a light Reader page — 2026-11-20
- Settings keys: `style.chrome`, `style.reader`, `style.readerFollowsApp`; the old single `theme` key migrates to both slots. The JSONL log records `theme` (App) and `readerTheme` per visit — 2026-11-20

## Syntax highlighting (2026-11-20)

- Built-in, no dependency (§7.1 allows "a tiny built-in highlighter"): one small lexer (`SyntaxHighlighter.swift`) configured per language family — Swift, JS/TS, Python (incl. `>>>` prompts), Rust (incl. `name!` macros), Go, C/C++/ObjC/C#/Java, Kotlin, Ruby, shell (prompts, `$VARS`), JSON (keys), YAML, TOML/INI, CSS, HTML/XML (tags/attributes), SQL, diff — 2026-11-20
- Token kinds: keyword, string, number, comment, type (capitalised identifiers), function (identifier before `(`), attribute (`@main`, `#[derive]`, JSON/YAML keys, markup attributes), variable, prompt, inserted/deleted — 2026-11-20
- **No guessing:** only the language the extractor found (from classes/data attributes) is used; unknown or missing → plain text. Blocks over 30 000 characters stay plain — 2026-11-20
- Each style has its own palette, part of `Theme`: Modern (Tokyo-Night-like), Minimal (near-monochrome, keywords carried by weight), Terminal (bright ANSI hues, bold keywords, upright comments), Paper (soft ink tones, dark enough for the light ground). The Reader style's palette is used, so it follows the Reader slot — 2026-11-20
- Every syntax color is unit-tested for WCAG AA (≥ 4.5:1) against its style's code background (Paper's diff green failed at 4.3 and was darkened) — 2026-11-20

## Video pages (phase 1 of PLAN-CONTENT-KINDS, 2026-11-21)

- **Brief change, by Lasha:** site-agnostic *content kinds* are added; `video` is the first one. Detected from standard signals: JSON-LD `VideoObject`, `og:type video.*`, and a dominant `<video>` covering at least 15% of the viewport. No site code — 2026-11-21
- PageModel gains an optional `subject.video`: title, channel, published, duration, description, poster, direct sources, embed URL, provider, chapters, transcript, dominant and ref. Old lenses ignore it, a malformed subject is dropped, and the sanitizer keeps only https URLs — 2026-11-21
- **Player tiers (D1):** (1) native AVPlayer for direct mp4/HLS; (2) the provider's embed in an isolated web view with a non-persistent data store, no extractor, no message handlers, and wrapper origin `https://<bundle id>`. Navigations out of the player open in the main browser; (3) our own control bar for the page's `<video>`, with "Watch in page" — 2026-11-21
- **Rule change (D2):** lenses may now play, pause and seek the page's own media element through `mediaControl`. This is the only new privilege; no clicks are simulated — 2026-11-21
- **Rule change (D1):** the embed is the provider's player, not page HTML. The URL must come from the site's own embed metadata, so the site has opted into being embedded — 2026-11-21
- Chapters come from JSON-LD `hasPart` Clips first, then from DOM timestamp lines (see the plan, §9). Transcripts are read only when already in the DOM; we never click to open them — 2026-11-21
- On video pages the rest of the page (comments, suggestions) is collapsed under "More from the page"; the Outline shows chapters, and Enter seeks. Space plays/pauses in the Reader — 2026-11-21
- Seeking in embeds reloads the player with a start time (YouTube `start=`, Vimeo `#t=`); other providers' embeds can't seek and the chapter rows are disabled — 2026-11-21
- New page type `ვიდეო` (D5); search results stay `listing` — 2026-11-21
- Playback identity is title + primary URL, so later page revisions (more sources, more transcript) don't restart the player — 2026-11-21
- **Live window (2026-11-21, Lasha's request):** the default player on video pages is now the page's **own** player. The single live `WKWebView` moves from the main area into the Reader's player slot with one `addSubview` inside the same window, so it never leaves the window and playback doesn't stop. WebKit magnification scales the page so the player fills the slot, and the slot clips everything else. No iframe, no embed, no second player. Verified: YouTube playback ran 17.4 s → 23.3 s → 30.1 s → 35 s across native → Reader → native without pausing; snapshots show only the video (YouTube, WWDC with its own subtitles, TED, Vimeo) — 2026-11-21
- Tier order is now: live window (page player visible) → native AVPlayer (direct stream) → isolated embed → our control bar. The page video is **not** paused on opening the Reader in live mode; it is the same player — 2026-11-21
- Mechanics: the extractor's `mediaRect` returns the player rect (CSS px) and the visual viewport; position = (rect − viewport offset) × scale, centred in the slot. The slot takes the player's aspect ratio (clamped 4:3…21:9) so wide containers (Vimeo) don't show page around them. Alignment is re-checked every 2 s; zoom is only re-applied when it changed — 2026-11-21
- In the live window, scroll gestures go to the Reader (`TvaliWebView.isInLiveWindow` forwards `scrollWheel`), so the page can't slide under the cut-out; clicks reach the original player's controls — 2026-11-21
- Robustness: players that replace their `<video>` after load (Vimeo) get a fresh ref on the next revision; if measuring fails, re-extract once and retry before falling back; a player that appears after the metadata (TED) upgrades the mode to live while the Reader is closed — 2026-11-21
- The main web view keeps its own size in the live window (no re-layout), and returns to the main area at magnification 1 whenever the Reader closes, the page navigates, or the slot disappears — 2026-11-21
- DEBUG: "Snapshot Live Window" (⌥⌘⇧W) puts a PNG of what the live window shows on the clipboard — the agent's way to verify the crop without seeing the screen — 2026-11-21
- **Full screen (2026-11-21):** `WKPreferences.isElementFullscreenEnabled` is off by default, so players' ⛶ buttons did nothing (native view and Reader). Enabled. WebKit takes the web view into its own full-screen window; the live window pauses its alignment, resets zoom to 1, and re-crops 350 ms after exit. Verified: YouTube `f` in native and in the Reader enters/exits full screen with playback continuing — 2026-11-21
- **Picture in Picture (2026-11-21):** macOS has no public switch (`allowsPictureInPictureMediaPlayback` is iOS-only) and WKWebView reported `webkitSupportsPresentationMode('picture-in-picture') == false`. We set WebKit's own preference (`_setAllowsPictureInPictureMediaPlayback:`, the one Safari uses) **only if WebKit responds to it**, so a future WebKit without it can't crash us. After that, support reports `true`. PiP still needs a real user action (page button, context menu); a programmatic request is refused ("not triggered by a user activation"), so Tvali has no PiP button of its own — 2026-11-21
- In the Reader with a live player, keys that aren't in Tvali's key map go to the page (the original player's shortcuts: f full screen, m mute, c captions…), unless a page field has focus — 2026-11-21

## Name and brand (2026-11-22)

- **Name: Tvali** (Georgian "eye"), alone, without a suffix. Lasha's decision on my recommendation; the tagline carries the description ("a lens browser") — 2026-11-22
- Logo by Lasha: two brackets around a mint eye. The SVGs are in `docs/brand/`; a dark-ink variant was derived (same shapes, `#171C20` ink, deeper mint `#1FA36F`) so the README logo works on GitHub's light theme — 2026-11-22
- The app icon is an Icon Composer `.icon` (Lasha's), replacing the empty asset-catalog AppIcon — 2026-11-22
- The start page draws the logo natively from the SVG path data with a tiny path parser (M/L/H/V/Q/T/Z), instead of bundling an image, so it is crisp at any size and takes the style's ink color — 2026-11-22
- Repo name `tvali` (was `terminal-browser`); bundle ID `dev.tvali.Tvali` (tests `dev.tvali.TvaliTests` / `dev.tvali.TvaliUITests`), was `lashagogsadze.Tvali`. Reverse-DNS on `tvali.dev`, which was unregistered when checked; the ID only has to be unique, so it stays valid even if the domain is never bought. The sandbox container changes with it, so the old observation log and style settings stay in `~/Library/Containers/lashagogsadze.Tvali` (copy manually if wanted). The isolated YouTube embed origin derives from the bundle ID and follows automatically — 2026-11-22
- Project domain: **tvali.dev** (Lasha's choice; Lasha registers it). The GitHub repo is `<Lasha's handle>/tvali`, created by Lasha — 2026-11-22
- **D3a "See more" without clicking:** collapsed content that is already in the DOM is extracted — closed `<details>` (no longer a "Collapsed section" portal), `hidden="until-found"`, and `aria-controls` targets of a collapsed expander (`aria-expanded="false"`) whose label matches a short list of "more" words in English, Georgian and Russian. Inside such a region only the collapse is ignored; elements hidden in their own right (icons, `aria-hidden`, sr-only) stay out. Other expanders (menus, "Settings") are not read. `stats.revealed` counts these regions in the Page Model panel. The expand click itself (D3b) waits for feeds — 2026-11-22
- Extractor integration tests: `SeeMoreTests` run the real `extractor.js` in a `WKWebView` on fixture HTML (isolated world, `https://example.com` base), so extraction heuristics can be tested without the network — 2026-11-22
- **Smoke harness:** `SmokePages` loads real pages in a window-backed `WKWebView` (non-persistent store, Safari user agent, 3 s settle) and runs the bundled extractor plus `PageModelDecoder`. It is off by default (network, slow) and enabled by `TVALI_SMOKE` or a local constant, because the Xcode tool used here cannot pass environment variables and `xcodebuild test` could not open a pseudo-terminal in this environment. The run is logged out, so feeds behind login walls are measured in the app, not here — 2026-11-22
- **Spike closed (2026-11-22):** final smoke run — 12/12 documentation pages offer the Reader, Google Maps stays native, no crashes. Phase 0 findings and the next classification fixes (F1–F4) are in `docs/PHASE0-FINDINGS.md` — 2026-11-22
- **Classification fixes F1–F4** from phase 0: video kind only when the video is the page's subject; a "results" pattern (single-link headings/paragraphs outnumbering prose, ≤ 1 code block) means listing; documents need ≥ 500 chars; ad iframes dropped by label or known ad host. The thresholds are guesses, checked on 43 real pages and kept small on purpose; details in `docs/PHASE0-FINDINGS.md` — 2026-11-22
