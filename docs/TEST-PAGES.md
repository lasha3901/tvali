# Test pages

Smoke-test set for the Lens spike. Status columns are filled in as milestones land.
"M2 extracts" = classification, root, outline and block counts looked right in the Page Model panel / log.

| # | URL | Type | Expected classification | M1 loads | M2 extracts | M3 Reader | Notes |
|---|---|---|---|---|---|---|---|
| 1 | https://developer.mozilla.org/en-US/docs/Web/API/Fetch_API | docs | document | ✓ | ✓ 0.95, 11 headings, 3 tables, callout | ✓ clean; ad slot removed | `<main>` is `display: contents` (see DECISIONS) |
| 2 | https://developer.mozilla.org/en-US/docs/Web/JavaScript/Reference/Global_Objects/Array/map | docs | document | ✓ | ✓ 0.95, 19 headings, 17 code blocks | ✓ | |
| 3 | https://docs.swift.org/swift-book/documentation/the-swift-programming-language/closures/ | docs | document | ✓ | ✓ 0.95, 13 headings, 31 code (swift) | ✓ breadcrumb removed, code `swift` | SPA: first model is empty, second (mutation) is full. |
| 4 | https://developer.apple.com/documentation/swiftui/view | docs (JS-heavy) | document | ✓ | ✓ 0.95, 16 headings, 292 blocks | ~ readable, topic lists are many short paragraphs | topic lists come out as many small paragraphs |
| 5 | https://react.dev/learn/thinking-in-react | docs | document | ✓ | ✓ 0.95, 9 headings, 9 code, 4 portals | ✓ mockup images load via ephemeral session | root = main > article |
| 6 | https://docs.python.org/3/library/pathlib.html | docs | document | ✓ | ✓ 0.95, 22 headings, 83 code, 2 tables | ✓ admonitions as callouts | root is `div[role=main]` |
| 7 | https://doc.rust-lang.org/book/ch04-01-what-is-ownership.html | docs | document | ✓ | ✓ 0.95, 12 headings, 15 code | ✓ "The Stack and the Heap" note | |
| 8 | https://vitepress.dev/guide/getting-started | docs | document | ✓ | ✓ 0.95, 10 headings, code langs sh/js/json | ✓ tabs shown as portals | 4 × `Tabs: npm (shown) · pnpm · yarn · bun` portals |
| 9 | https://github.com/apple/swift-argument-parser | README | document | ✓ | ✓ 0.95, 13 headings, 2 tables | ✓ README only | root = `article.markdown-body` (script payloads excluded from scoring) |
| 10 | https://en.wikipedia.org/wiki/WebKit | wiki | document | ✓ | ✓ 0.95, 17 headings, JSON-LD Article | ✓ infobox table readable | |
| 11 | https://ka.wikipedia.org/wiki/თბილისი | wiki (Georgian) | document | ✓ | ✓ 0.95, 39 headings, 29 figures, lang=ka | ✓ Georgian renders correctly | Georgian headings extracted cleanly; `[რედაქტირება]` stripped |
| 12 | https://stackoverflow.com/questions/111102/how-do-javascript-closures-work | Q&A | document / listing | ✓ | ✓ 0.95, 51 headings, 62 code, 748 blocks | ~ readable; vote counts / pager remain as text | Cloudflare challenge first; root `#mainbar` |
| 13 | https://www.google.com/maps | negative control | application | ✓ | ✓ application 0.95 (role, canvas) | — stays native, Reader not offered | stays native |

## Extra M1 checks

- Bare domain: `example.com` → https://example.com (unit-tested)
- `localhost:3000` → http://localhost:3000 (unit-tested)
- Search fallback: `swift closures` → DuckDuckGo results (unit-tested)
- External scheme: a `mailto:` link → confirmation alert, nothing opens without "Open" (not yet exercised)
- Download: a direct `.zip` link → refused with status chip, page stays (not yet exercised)

## M4 / M5 checks (run 2026-11-18)

- Rust book: `jjj` → 192 px, `d` → half page, `G` → bottom, `gg` → top (mdBook-style scroll container handled)
- Rust book: `o`, `jjj`, Return → page jumps to section n3; Reader opens at n3; `d`×6 → Reader at n15; Esc → page follows to n15
- Wikipedia: focus the search input → `j j k` go to the input (context = passthrough), no scroll; after blur `j j` scrolls again
- MDN: Reader → Esc → chip → `2` logs "დიზაინი"; ⌘⇧L + note logs `lensFailed` and the note
- Google Maps: panning and ⌘R stay one visit, page type "სხვა"; react.dev SPA link → new visit

## Known gaps after M3

- Stack Overflow: vote counts, "Share", pager and per-answer metadata appear as short paragraphs.
- Apple docs (DocC topic groups) render as long runs of short paragraphs rather than a structured list.
- Wikipedia infobox image cells are mostly empty (images inside layout cells are dropped).
- Live "Reader ↔ native" switching was exercised via keyboard automation; visual check was done on previews, not the live window.
