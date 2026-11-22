# Phase 0 findings: popular sites (2026-11-22)

Run with `SmokePages` (`TVALI_SMOKE=popular`, see `TvaliTests/SmokePages.swift`). Each page loaded in a window-backed WKWebView with a **non-persistent store**, so the run is always **logged out** and has no cookies. That matters for feeds: Facebook, LinkedIn and X showed login walls, and a few sites blocked the run outright. Every page decoded without errors, and extraction took 0–9 ms.

"Should be" is the kind from `PLAN-CONTENT-KINDS.md` the page belongs to.

## Results

| # | Site | Got | Should be | Reader | Verdict | What happened |
|---|---|---|---|---|---|---|
| P1 | YouTube watch | video 0.90 | video | yes | ✓ | embed, chapters; body has noise portals (`ytd-thumbnail`, ghost comments) |
| P2 | Vimeo | video 0.90 | video | yes | ✓ | |
| P3 | TED talk | video 0.90 | video | yes | ✓ | ad iframes and a "Watch next" tab strip as portals |
| P4 | BBC News videos | listing 0.95 | listing | no | ✓ | an index page, not one video |
| P5 | WWDC session | video 0.90 | video | yes | ✓ | |
| P6 | Apple Podcasts show | unknown 0.30 | audio | no | ✗ | 43 chars, no title: the Svelte app had not rendered after 3 s, or renders outside `<main>` |
| P7 | Facebook | unknown 0.30 | feed | no | — | login wall (logged-out run) |
| P8 | X profile | unknown 0.30 | feed | no | — | login wall; 9 short paragraphs and a tab strip |
| P9 | LinkedIn feed | unknown 0.30 | feed | no | — | login page; form fields became portals, no values read |
| P10 | Mastodon explore | document 0.95 | feed | yes | ✗ | posts read as 28 paragraphs, no item structure; Reader offered for a feed |
| P11 | Reddit r/swift | listing 0.95 | listing / discussion | no | ~ | 27k chars but only 3 paragraphs: posts live in custom elements (`shreddit-post`) the walker does not turn into blocks |
| P12 | Hacker News item | unknown 0.30 | discussion | no | ✗ | root `tr#bigbox`, table-based layout; 286 chars |
| P13 | Swift Forums (latest) | listing 0.90 | listing | no | ✓ | topic table |
| P14 | GitHub issue | listing 0.95 | discussion | no | ✗ | link density 0.50 tipped it to listing; reviewers/assignees menus as form portals |
| P15 | BBC News home | listing 0.95 | listing | no | ✓ | |
| P16 | Reuters home | **video 0.90** | listing | yes | ✗ | a homepage with three inline videos was classified as a video page |
| P17 | Interpressnews home (ka) | **video 0.90** | listing | yes | ✗ | same: one `<video>` on a homepage made it a video page |
| P18 | Civil.ge home (ka) | unknown 0.30 | listing | no | ✗ | root picked `div.post-details` (986 chars), one teaser instead of the page |
| P19 | Netgazeti home (ka) | listing 0.95 | listing | no | ✓ | 47 headlines, 17 figures; Georgian fine |
| P20 | Medium article | unknown 0.30 | document | no | — | 26 chars: bot/JS wall in the test run |
| P21 | Substack home | listing 0.90 | listing | no | ✓ | |
| P22 | Amazon product | document 0.90 | product | yes | ~ | readable: 17 H, 2 spec tables, 10 figures; review tabs as a portal; product kind is phase 3 |
| P23 | eBay home | unknown 0.30 | listing | no | — | "Error Page": eBay refused the test client |
| P24 | MyHome.ge home (ka) | document 0.90 | listing | yes | ✗ | a listing homepage offered the Reader |
| P25 | SS.ge (ka) | document 0.57 | listing | yes | — | Cloudflare "Just a moment…" challenge; the challenge page itself was offered as a document |
| P26 | AllRecipes recipe | document 0.95 | recipe | yes | ✓ | readable; recipe structure (ingredients/steps from JSON-LD) is phase 3 |
| P27 | Google search | document 0.95 | listing | yes | ✗ | search results offered the Reader (D5: search stays `listing`) |
| P28 | DuckDuckGo search | document 0.95 | listing | yes | ✗ | same |
| P29 | Unsplash | unknown 0.30 | gallery | no | ~ | image grid, nothing to read; staying native is right |
| P30 | Pinterest | unknown 0.30 | gallery | no | ~ | empty body, login wall |

✓ right, ~ acceptable for now, ✗ wrong, — not measurable from a logged-out run.

## What this says

1. **Video pages are solid** (5/5), but the **video kind is too eager**: any page with a `<video>` can become "video" (Reuters, Interpressnews). A video page should need the video to be the page's subject: `og:type=video.*`, a top-level `VideoObject`, or one dominant player near the top.
2. **Search and link-heavy homepages are offered the Reader** (Google, DuckDuckGo, MyHome.ge, Mastodon). The `listing` signal only looks at link density across the root. Results pages have short headings that are each a link and few prose paragraphs; that pattern should count as `listing`.
3. **Discussions have no kind yet** (HN, GitHub issue, Reddit). They fall into unknown or listing. This is phase 2 work, together with feeds.
4. **Root selection fails on some homepages** (Civil.ge picked one teaser). Homepages are listings, so this matters less once (2) is fixed.
5. **Challenge and wall pages** (Cloudflare, Medium, eBay) should never be offered the Reader. A tiny `document` with "Just a moment…" got 0.57. A minimum amount of text for `document` would stop that.
6. **Georgian sites** extract cleanly: `lang=ka`, headings and figures came through on Netgazeti and Interpressnews.
7. **Noise portals**: YouTube custom elements and ad iframes show up as portals. Ad iframes could be dropped like ad slots already are.

## Suggested next steps (small, classification only)

| # | Fix | Pages it fixes |
|---|---|---|
| F1 | Video kind only when the video is the subject (og:type / top-level VideoObject / one dominant player) | Reuters, Interpressnews |
| F2 | Search/results pattern → `listing`: many short linked headings, little prose | Google, DuckDuckGo, MyHome.ge, Mastodon |
| F3 | `document` needs a minimum of real text (e.g. ≥ 1,000 chars or ≥ 5 paragraphs) | SS.ge challenge page |
| F4 | Drop ad iframes (`3rd party ad content`, known ad hosts) like ad slots | TED, Reuters, AllRecipes |

Feeds, discussions, recipes and products stay in phases 2 and 3. A logged-in pass over Facebook, LinkedIn and X has to be done in the app itself, since the smoke run has no cookies.

## After F1–F4 (2026-11-22)

All four fixes are in `extractor.js`, covered by `ClassificationFixTests` on fixture HTML, and checked with a second smoke run over all 43 pages.

| Fix | What changed | Result |
|---|---|---|
| F1 | `video` only when the video is the subject: `og:type video.*`, or one large player near the top plus exactly one published `VideoObject` or `og:video`. The signal records why (`:og-type`, `:player`, `:published`) | Reuters and Interpressnews → listing. YouTube, Vimeo, TED (og-type) and WWDC (player) stay video |
| F2 | Results pattern: at least 6 "teasers" (a heading or paragraph that is almost all one link), at least as many teasers as prose paragraphs, and ≤ 1 code block → `listing` | Google and DuckDuckGo → listing. Docs pages unchanged; DocC (3 code blocks) stays a document |
| F3 | `document` needs ≥ 500 characters of body text | SS.ge challenge page → unknown, no Reader |
| F4 | Ad iframes are dropped: by label (`ad`, `advert`, `sponsored`) or by known ad host | ad frames gone on TED, Reuters and AllRecipes; the react.dev sandboxes stay |

The 13 spike pages are unchanged: 12 documents with the Reader, and Maps native.

**Still wrong, left for later:**
- **MyHome.ge** stays a document. Its cards are not links, so neither link density nor teasers see a listing.
- **Mastodon** stays a document. Feeds are phase 2.
- **GitHub issue** stays a listing. Discussions are phase 2.
