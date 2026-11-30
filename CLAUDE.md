# Terminal Browser — Lens Spike Brief

> The app was renamed **Tvali** (2026-11-22). "Terminal Browser (TB)" below means Tvali; the brief text is kept as written.
>
> **New session? Read [`docs/STATUS.md`](docs/STATUS.md) next.** The spike in this brief is done. STATUS.md has the current state, open work, Lasha's working preferences and environment gotchas.

> Put this file in the root of the Xcode project. It is the single source of context for the AI agent working on this repo.
> Owner: Lasha Gogsadze. Talk to Lasha in **Georgian**; write code, comments, commit messages and docs in **English**.

---

## 1. Context (read once)

Two independent open-source projects are planned:

- **Terminal Browser (TB)** — this repo. A keyboard-first, *companion* browser for developers (not a daily-driver replacement). Modern, minimal, dark, text-focused UI. It is **not** a terminal emulator and not a TUI.
- **Web Command Engine (WCE)** — a separate, later TypeScript project: a typed command language (`tab list | where …`), palette, pipelines. **Not part of this task.** Do not build commands, a palette, or a parser.

This repo currently exists only to run a **Lens spike**: a small, working macOS app that answers one question:

> **Does a structured, unified, keyboard-driven view of documentation pages add enough value that Lasha reaches for it in real work?**

Everything below serves that question. Keep the spike small, but make what exists work well and look good.

## 2. How to work

- **You have autonomy.** Think about the architecture yourself, make reasonable decisions, and deliver a working first version. Do not ask permission for ordinary choices; record them in `docs/DECISIONS.md` (one line each: decision, reason, date).
- Ask Lasha only when a choice is irreversible, contradicts this brief, or needs his taste on something visible and important.
- **Build and run often.** The app must compile with zero warnings you introduced, and launch, at every milestone. Fix your own build errors.
- Prefer simple, readable Swift over clever abstractions. No third-party dependencies unless clearly justified (write the reason in DECISIONS.md).
- License: **Apache-2.0** (add `LICENSE` and SPDX headers are optional). README says the project is *experimental*.
- If something in this brief turns out to be wrong in practice (an API behaves differently), say so, choose the closest safe alternative, and log it.

## 3. Platform and stack

- macOS **15+**, SwiftUI app with AppKit where needed, **WKWebView** for pages.
- Swift 6 language mode if it does not fight you; otherwise Swift 5 mode, logged.
- The page extractor is **one plain JavaScript file** bundled as a resource (no TS/Node build step in the spike). It will later move into WCE as `packages/page-model`, so keep it self-contained and environment-agnostic (no WebKit-specific globals inside the extraction logic; the messaging glue is a thin separate part).

## 4. Scope

### In scope (P0)
1. Single window, **one page at a time** (a simple back/forward history is fine; no tab bar).
2. Address field: type a URL (or a bare domain) and go. `⌘L` focuses it.
3. **Native view**: the live WKWebView, always loaded, never discarded.
4. **Extractor**: runs in an isolated `WKContentWorld`, produces a **PageModel** (§6) on load and on meaningful DOM changes (debounced).
5. **Reader lens**: native SwiftUI rendering of the PageModel body (§7.1).
6. **Outline lens**: heading tree in a side panel, synced with the native view (§7.2).
7. **Portals**: anything the lens cannot represent safely shows as a visible card that jumps to that spot in the native view.
8. **Keyboard-first** navigation (§8).
9. **Observation log** (§10) so the spike can actually be evaluated.
10. One dark theme built from a small set of design tokens (§9).

### Explicitly out of scope
Tabs, bookmarks, history UI, downloads manager, extensions, WCE/command palette/command language, site-specific features (GitHub, YouTube, …), split views beyond native + outline panel, light theme, iPad, sync, AI features, telemetry of any kind.

## 5. Architecture

```
Live page (WKWebView, source of truth)
   │  extractor.js in an isolated WKContentWorld
   │  → posts PageModel JSON via a message handler registered ONLY in that world
   ▼
PageModel (Swift Codable, versioned, revision counter)
   ├── Reader lens  (full window, native view stays alive behind it)
   └── Outline lens (side panel next to native view, or next to Reader)
```

Key rules:
- **A lens never replaces the page.** The native view is always one keystroke away. If extraction fails or classification says "application", the app simply stays in native view and does not offer Reader.
- **Default on every new page: native view.** If the page is a good Reader candidate, show a subtle "Reader available" hint. No automatic switching.
- **Element references**: the extractor keeps a private `nodeKey → WeakRef<Element>` map. It must **not** add attributes to the DOM. A ref = `{documentKey, nodeKey}`; `documentKey` is a random nonce per page load (and per SPA URL change). Stale refs are reported, never silently ignored.
- **Lens → page interaction ladder** (most to least reliable):
  1. Links → navigate to the URL directly (no synthetic events).
  2. Headings/anchors → scroll native view to the ref (and switch to native if needed).
  3. Anything interactive (forms, buttons, media, embeds) → **Reveal & Focus**: switch to native, scroll to the element, focus it, show a small hint. The user acts there with real input.
  - The spike does **not** simulate clicks or typing on the page.

Suggested structure (adjust if you have a better idea, then log it):
```
TerminalBrowser/
  App/                 app entry, window, commands/menus
  Browser/             WebView wrapper, navigation, script/message plumbing
  PageModel/           Codable types, decoding, validation
  Lenses/Reader/       Reader views
  Lenses/Outline/      Outline views
  Design/              tokens, typography, reusable components
  Observation/         log store + CSV export
  Resources/extractor.js
docs/DECISIONS.md
docs/TEST-PAGES.md
```

## 6. PageModel v0.1 (compact)

JSON produced by the extractor, decoded into Swift. Unknown block types must decode as a Portal (`reason: "unsupported"`), never crash.

```
PageModel {
  schemaVersion: "0.1.0", extractor: {name, version}, revision, capturedAt
  meta: { url, canonicalUrl?, title, description?, siteName?, lang?, dir: "ltr"|"rtl" }
  classification: { kind: "document"|"listing"|"application"|"unknown", confidence: 0..1, signals: [String] }
  outline: [Section { heading: [Inline], level, anchor?, ref, children: [Section] }]
  body: [Block]
  resources: { links: [Link], images: [Image] }
  limits: { truncated: Bool, reasons: [String] }
}

Block =
  Heading {level 1-6, inlines, anchor?, ref} | Paragraph {inlines}
  | List {ordered, start?, items: [[Block]]} | Code {text, lang?, ref}
  | Quote {blocks} | Table {caption?, head: [[Cell]], rows: [[Cell]], ref}
  | Figure {image, caption?} | Callout {variant: note|warning|tip|danger, blocks}
  | Definition {items: [{term: [Inline], details: [Block]}]} | Divider
  | Portal {reason: media|embed|interactive|form|unsupported|too-large, label, ref}

Inline = Text{text} | Link{text, url, ref, external} | Emphasis{inlines} | Strong{inlines}
       | CodeSpan{text} | Keyboard{text} | Break
Cell = {inlines, header: Bool, colspan?, rowspan?}
Image = {src (absolute), alt?, width?, height?, ref, decorative: Bool}
Link  = {text, url, ref, external, inMain: Bool}
```

Outline is **derived** from body headings (normalize skipped levels so the tree never breaks).

## 7. Extraction and lenses

### 7.0 Extractor heuristics (keep simple; improve with real pages)
- **Main content**: single `<main>`/`role=main` → else single `<article>` → else a small Readability-style score (text length, link density, class/id hints like `content|article|docs|markdown` vs `sidebar|nav|footer|comment|ad`). Exclude header/nav/aside/footer landmarks, `aria-hidden`, `hidden`, `inert`, and invisible elements.
- **Classification signals**: document (main/article, JSON-LD Article/TechArticle, heading hierarchy, `<pre><code>`, high text density) vs application (`role=application`, many inputs/contenteditable, big canvas, little text). Thresholds are guesses; tune on test pages.
- **Code**: keep `<pre>` whitespace exactly; language from `language-x`/`lang-x`/`data-lang`/Prism/highlight.js classes only — never guess; drop highlight spans and line-number gutters.
- **Tables**: only data tables (`th`/`thead`/`caption`/`role=table`, stable column count, no nested tables). Layout tables are flattened into normal blocks.
- **Callouts**: `role=note`, `<aside>` inside main, common doc-generator classes (`admonition`, `callout`, `note`, `warning`, `tip`).
- **Images**: `currentSrc`/`srcset` largest/`data-src`; absolute URLs; tiny (<24px) or `alt=""`/`role=presentation` → decorative (kept in resources, not in body).
- **Shadow DOM**: read open shadow roots. Closed roots / cross-origin iframes / video / canvas → Portal.
- **Docs "tabs" widgets** (npm | yarn | pnpm): show the active panel; others become a Portal. Log what you see.
- **Live pages**: `MutationObserver` on main root, debounce ~400 ms, full re-extraction with `revision += 1`. SPA URL change → new `documentKey`.
- **Limits**: ~5,000 blocks, ~2 MB text, ~200 KB per code block, ~1 s hard time budget → partial result with `limits.truncated = true` and a final `Portal(too-large)`. Never truncate silently.

### 7.1 Reader lens
- Centered reading column (~68–76 characters), generous line height.
- Proportional font for prose, monospace for code/inline code/keyboard, metadata and chrome.
- Code blocks: horizontal scroll, copy action, language label if known. Syntax colors are optional (if added, use a tiny built-in highlighter or skip; no heavy dependency).
- Tables: readable, horizontally scrollable when wide.
- Images: loaded with an **ephemeral URLSession: no cookies, no referrer**. On failure → Portal ("Open in original").
- Links: internal anchors scroll within Reader; other links navigate the page (Reader stays open if the new page is a document, else returns to native).
- Show source title, site, URL host, and a quiet "live / frozen" indicator if the page keeps mutating.

### 7.2 Outline lens
- Side panel (toggle). Tree of sections; current section highlighted as the user scrolls (in native or Reader).
- `j/k` move, `Enter` jump, `h/l` collapse/expand.

## 8. Keyboard (initial map; make it easy to change)

| Key | Action |
|---|---|
| `⌘L` | focus address field |
| `⌘R` / `⌘[` / `⌘]` | reload / back / forward |
| `⌘⇧R` (or `r` in normal mode) | toggle Reader ↔ native |
| `⌘⇧O` (or `o`) | toggle Outline panel |
| `j` / `k`, `d` / `u`, `gg` / `G` | scroll / half page / top / bottom (in lens views; in native view only when focus is not in an editable element) |
| `Esc` | leave lens → native; blur address field |
| `f` (P1, only if time allows) | link hints in Reader |
| `⌘⇧L` | mark "lens failed on this page" (§10) |

Rules: app-level shortcuts win; when focus is in an editable web element (input, textarea, contenteditable), single-letter keys go to the page. Detect editable focus via the extractor world, not by guessing.

## 9. Design direction

Modern, minimal, **dark**, text-focused. Terminal *spirit* (keyboard, structure, rhythm, restraint), not terminal costume (no green-on-black, no fake CRT, no ASCII borders).

- Tokens in one place: background, 2–3 surface levels, text primary/secondary/muted, one accent, border hairline, focus ring, code background; spacing scale (4/8/12/16/24/32); radius small.
- Typography: system proportional font (or New York) for prose; SF Mono for code and chrome. **Georgian text must render correctly** (verify on a Georgian page).
- Subtle transitions only (respect Reduce Motion). Clear keyboard focus indicators.
- Accessibility: VoiceOver labels on custom views, Dynamic Type–friendly sizes where practical, contrast ≥ WCAG AA.

## 10. Observation log (needed to evaluate the spike)

Local only (Application Support, JSON Lines). No network, no telemetry.

Record per page visit: `date`, `url`, `pageType` (auto-guess from classification; editable later), `openedLens` (Bool), `returnedToNative` (Bool), `returnReason`, `lensFailed` (Bool), `note`.
- When the user leaves Reader for native, show a small, **non-blocking** chip with reasons: "content missing", "design", "form/interaction", "just prefer it" (one keystroke or click; ignorable).
- `⌘⇧L` marks lens failure (optional short note).
- **Export CSV** (menu item) with columns in this exact order, matching Lasha's tracking sheet:
  `თარიღი, URL, გვერდის ტიპი, გახსნა TB-ში, დაბრუნდა native-ზე, დაბრუნების მიზეზი, lens ჩავარდა, შენიშვნა`
  Page-type values: `docs / რეფერენსი`, `README`, `ბლოგი / სტატია`, `Q&A / ფორუმი`, `spec / changelog`, `wiki`, `სხვა`.
  Reason values: `კონტენტი აკლდა`, `დიზაინი`, `ფორმა / ინტერაქცია`, `უბრალოდ ასე მირჩევნია`.
  Booleans as `TRUE`/`FALSE`.

## 11. Security rules (non-negotiable)

1. The extractor runs only in its isolated content world; the message handler is registered only for that world. Validate every incoming message (schema, size).
2. PageModel holds **only text, URLs, numbers, enums**. Never render page content as HTML/attributed HTML in lenses.
3. Allowed URL schemes in PageModel: `http`, `https`, `mailto` (and small `data:image/*`). Drop `javascript:` and others (link becomes plain text).
4. Never read or store form field values.
5. Lens images: ephemeral session, no cookies, no referrer.
6. Lenses have no privileges of their own: they only navigate, scroll, or Reveal & Focus.
7. Standard WKWebView navigation/UI delegate handling: open external schemes only after confirmation; downloads may simply be refused in the spike.

## 12. Test pages

Create `docs/TEST-PAGES.md` and use at least these for smoke tests (add more freely):
- https://developer.mozilla.org/en-US/docs/Web/API/Fetch_API
- https://developer.mozilla.org/en-US/docs/Web/JavaScript/Reference/Global_Objects/Array/map
- https://docs.swift.org/swift-book/documentation/the-swift-programming-language/closures/
- https://developer.apple.com/documentation/swiftui/view (JS-heavy; good stress test)
- https://react.dev/learn/thinking-in-react
- https://docs.python.org/3/library/pathlib.html
- https://doc.rust-lang.org/book/ch04-01-what-is-ownership.html
- https://vitepress.dev/guide/getting-started (docs "tabs" widgets)
- https://github.com/apple/swift-argument-parser (README)
- https://en.wikipedia.org/wiki/WebKit and https://ka.wikipedia.org/wiki/თბილისი (Georgian)
- https://stackoverflow.com/questions/111102/how-do-javascript-closures-work
- Negative control (must classify as application, no Reader offer): https://www.google.com/maps

## 13. Milestones and definition of done

1. **M1 — Shell**: window, address field, WKWebView, back/forward/reload, dark tokens. Builds and runs.
2. **M2 — Extractor + PageModel**: extractor in isolated world, Codable model, a debug view (or log) showing the PageModel for the current page. Works on all test pages without crashing.
3. **M3 — Reader lens**: readable and good-looking on MDN, Swift book, Python docs, Rust book, Wikipedia (EN + KA). Portals visible where content is missing.
4. **M4 — Outline lens + keyboard map**: sync, navigation, Reveal & Focus.
5. **M5 — Observation log + CSV export**, README with how to build and use.

**Done** = M1–M5 complete; Reader is genuinely pleasant on ≥ 8 of the test documentation pages; the negative control stays native; no crashes; `docs/DECISIONS.md` explains the non-obvious choices; short Georgian summary to Lasha of what works, what doesn't, and what you'd do next.

## 14. Accepted decisions (do not reopen without a reason)

| # | Decision |
|---|---|
| 1 | Start with this Lens spike; WCE comes later |
| 2 | macOS 15+ |
| 3 | Apache-2.0 |
| 4 | Repo names: `tvali` (was `terminal-browser`; the app is now named **Tvali**, bundle ID `dev.tvali.Tvali`), `wce` |
| 5 | Public repo, marked experimental |
| 6 | Lens images via ephemeral session, no cookies/referrer; failure → Portal |
| 7 | WCE-in-JavaScriptCore is a later spike, not now |
| 8 | Live page + Lenses model (not "three rendering modes") |
| 9 | PageModel is lossy by design; forms/media/apps stay native via Portals |
| Open | Readability.js vs own extractor — your call for the spike; log the reason |
