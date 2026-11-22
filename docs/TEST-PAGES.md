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

## Final spike run (2026-11-22)

Automated with `SmokePages` (TvaliTests/SmokePages.swift): each page is loaded in a window-backed WKWebView with a non-persistent store, given 3 s to settle, then extracted and decoded through `PageModelDecoder`.

| # | Page | Kind | Reader offered | Blocks (main types) | Notes |
|---|---|---|---|---|---|
| 1 | MDN Fetch API | document 0.95 | yes | 11 H, 20 ¶, 3 tables, 4 dl | |
| 2 | MDN Array.map | document 0.95 | yes | 19 H, 17 code, 62 ¶ | "Baseline" `<details>` now read (D3a) |
| 3 | Swift book, Closures | document 0.95 | yes | 13 H, 31 code, 6 callouts | |
| 4 | Apple SwiftUI View | document 0.95 | yes | 16 H, 309 ¶ | topic lists still many short paragraphs |
| 5 | react.dev | document 0.95 | yes | 9 H, 9 code, 3 sandbox portals | "Deep Dive" `<details>` now read (D3a) |
| 6 | Python pathlib | document 0.95 | yes | 22 H, 78 dl, 10 callouts | |
| 7 | Rust book | document 0.95 | yes | 12 H, 15 code | |
| 8 | VitePress | document 0.95 | yes | 10 H, 8 code, 4 tab portals | |
| 9 | GitHub README | document 0.95 | yes | 7 H, 3 code, 1 table | one run caught GitHub's sign-up interstitial; a re-run was clean |
| 10 | Wikipedia WebKit | document 0.95 | yes | 17 H, 141 ¶ | |
| 11 | Wikipedia თბილისი | document 0.95 | yes | 39 H, 29 figures, 9 tables | `lang=ka` |
| 12 | Stack Overflow | document 0.95 | yes | 51 H, 62 code, 517 ¶ | |
| 13 | Google Maps | application 0.95 | **no** | 2 canvas portals | negative control stays native |

12 of 12 documentation pages offer the Reader, the negative control stays native, and nothing crashed. Extraction took 2–21 ms per page.

## Known gaps after M3

- Stack Overflow: vote counts, "Share", pager and per-answer metadata appear as short paragraphs.
- Apple docs (DocC topic groups) render as long runs of short paragraphs rather than a structured list.
- Wikipedia infobox image cells are mostly empty (images inside layout cells are dropped).
- Live "Reader ↔ native" switching was exercised via keyboard automation; visual check was done on previews, not the live window.

## Popular sites (see `PLAN-CONTENT-KINDS.md`)

Phase 0 results are in `PHASE0-FINDINGS.md`. The full categorized list of sites to test is in `TEST-SITES.md`. URLs are examples; any page of the same kind works.

| # | Kind | Site | Example URL | What to check |
|---|---|---|---|---|
| P1 | video | YouTube | https://www.youtube.com/watch?v=rfscVS0vtbw | ✓ phase 1: embed, 35 chapters, full description |
| P2 | video | Vimeo | https://vimeo.com/76979871 | ✓ phase 1: embed |
| P3 | video | TED | https://www.ted.com/talks/sir_ken_robinson_do_schools_kill_creativity | ✓ phase 1: native HLS; transcript not in DOM |
| P4 | video | news clip (BBC) | https://www.bbc.com/news/videos | video inside an article |
| P5 | video | course (Apple WWDC) | https://developer.apple.com/videos/play/wwdc2024/10144/ | ✓ phase 1: native HLS, 27 chapters, timed transcript |
| P6 | audio | podcast episode | https://podcasts.apple.com/ (any episode) | AudioObject, notes, chapters |
| P7 | feed | Facebook | https://www.facebook.com/ (logged in) | role=feed/article, infinite scroll, "See more" |
| P8 | feed | X / Twitter | https://x.com/ (any profile) | article items, threads, login wall |
| P9 | feed | LinkedIn | https://www.linkedin.com/feed/ | feed items, "…see more" |
| P10 | feed | Mastodon | https://mastodon.social/explore | role=feed, standard markup |
| P11 | discussion | Reddit | https://www.reddit.com/r/swift/ (any thread) | nested comments, collapse |
| P12 | discussion | Hacker News | https://news.ycombinator.com/item?id=1 | table-based nesting |
| P13 | discussion | Discourse | https://forums.swift.org/ (any topic) | DiscussionForumPosting |
| P14 | discussion | GitHub issue | https://github.com/apple/swift/issues (any) | timeline, code in comments |
| P15 | news | BBC | https://www.bbc.com/news | NewsArticle, live pages |
| P16 | news | Reuters | https://www.reuters.com/ (any article) | paywall/cookie banner |
| P17 | news (ka) | Interpressnews | https://www.interpressnews.ge/ka/ | Georgian, ads density |
| P18 | news (ka) | Civil.ge | https://civil.ge/ka/ | Georgian + English |
| P19 | news (ka) | Netgazeti | https://netgazeti.ge/ | Georgian |
| P20 | blog | Medium | https://medium.com/ (any article) | membership wall, claps |
| P21 | blog | Substack | https://substack.com/ (any post) | newsletter layout |
| P22 | product | Amazon | https://www.amazon.com/ (any product) | Product/Offer, price, specs, gallery |
| P23 | product | eBay | https://www.ebay.com/ (any item) | listing details |
| P24 | product (ka) | MyHome.ge | https://www.myhome.ge/ (any listing) | Georgian classifieds, specs |
| P25 | product (ka) | SS.ge | https://ss.ge/ (any listing) | Georgian classifieds |
| P26 | recipe | AllRecipes | https://www.allrecipes.com/ (any recipe) | Recipe JSON-LD: ingredients, steps |
| P27 | search | Google | https://www.google.com/search?q=swift+closures | result list |
| P28 | search | DuckDuckGo | https://duckduckgo.com/?q=swift+closures | result list (already seen as `listing`) |
| P29 | gallery | Unsplash | https://unsplash.com/ | image grid |
| P30 | gallery | Pinterest | https://www.pinterest.com/ | masonry grid, login wall |
| P31 | gov (ka) | My.gov.ge | https://my.gov.ge/ | forms → should stay native |
| P32 | application | Gmail / Google Docs | https://mail.google.com/ | must stay native (negative controls) |
