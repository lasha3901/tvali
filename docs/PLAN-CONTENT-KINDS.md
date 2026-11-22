# Plan: content kinds beyond documents

Status: **phase 1 (video) implemented 2026-11-21**; the other kinds are still planning. Decisions: see §9.

## 1. Why

The spike handles *documents* (docs, wikis, READMEs, Q&A) well. Two kinds of popular pages are still poor:

- **Video pages.** On YouTube, Vimeo, news clips and course sites the Reader shows a single "Video" portal, and the point of the page is lost.
- **Feeds.** On Facebook, X, Reddit and LinkedIn a static snapshot misses content that only loads while scrolling. "See more" truncation can't be expanded from the Reader.

The same is true, in smaller ways, for shops, recipes, news, search results and galleries.

## 2. Principle: kinds first, sites last

We organise around **content kinds**, not around sites. A kind is a shape of content with its own lens layout. Sites are recognised by the standard, machine-readable signals they already publish, in this order:

1. **Structured data:** schema.org JSON-LD and microdata types such as `VideoObject`, `Recipe`, `Product`, `NewsArticle`, `SocialMediaPosting` and `DiscussionForumPosting`.
2. **Open Graph:** `og:type` values such as `video.*`, `music.*`, `article` and `product`, plus `og:video:*`.
3. **ARIA patterns:** `role="feed"` with `role="article"` items, and `role="comment"`.
4. **DOM shape:** a dominant `<video>` or `<audio>` element, repeated card structures, price patterns.
5. **Site adapters**, last and optional (§6): small, declarative hint files for sites where 1–4 fail, for example obfuscated feed markup.

This keeps the extractor general, so a new site of a known kind usually works without code. It also keeps WCE's future `page-model` package site-neutral.

## 3. Kinds

| Kind | Typical sites | Lens layout (Reader) | Main signals |
|---|---|---|---|
| `document` (exists) | docs, wiki, README, blogs | reading column | main/article, headings, JSON-LD Article |
| `video` | YouTube, Vimeo, TED, Coursera, news clips, Twitch VOD | player area + title/channel/date + chapters + description + transcript (if in DOM) | VideoObject, og:video, dominant `<video>` |
| `audio` | podcasts, SoundCloud, Spotify episode pages | compact player + episode notes + chapters | AudioObject/PodcastEpisode, og:audio, `<audio>` |
| `feed` | Facebook, X, LinkedIn, Instagram web, Mastodon, Threads | card list: author, time, text, media, link; "load more" | role=feed/article, SocialMediaPosting |
| `discussion` | Reddit, Hacker News, Discourse, GitHub issues, forums | original post + **nested comment tree** with collapse (Outline-like) | DiscussionForumPosting, Comment, role=comment, nesting |
| `product` | Amazon, eBay, shops, myhome.ge, ss.ge | title, price, gallery, specs table, description | Product/Offer JSON-LD, price patterns |
| `recipe` | recipe sites | ingredients checklist + numbered steps + times | Recipe JSON-LD (very common) |
| `news` | BBC, Reuters, interpressnews.ge, civil.ge, netgazeti.ge | document layout + byline/date/section, no related-links noise | NewsArticle |
| `search` | Google, DuckDuckGo, Bing results | result list: title, URL, snippet | SearchResultsPage, repeated result blocks |
| `gallery` | Pinterest, Flickr, Unsplash, image-heavy posts | image grid, captions | ImageGallery, many large `<img>` |
| `application` (exists) | Maps, Gmail, Figma, Docs editors | stays native, no lens | role=application, canvas, editors |

`listing` and `unknown` stay as fallbacks.

## 4. Video in detail

**What the Reader should show:** a player area, then title, channel, date and duration, then **chapters** as clickable timestamps, the description with links, and the **transcript** when the page has it in the DOM. The Outline lists the chapters.

**Player: three ways to show the video**

| Option | How | Works for | Cost / risk |
|---|---|---|---|
| A. Portal only | as today: "Show in page" | everything | the Reader isn't useful for video |
| B. **Isolated provider player** | a separate, ephemeral `WKWebView` (no cookies) loads the provider's official embed URL, taken from JSON-LD `embedUrl`, `og:video` or the page's iframe | YouTube (nocookie), Vimeo, most hosts with embeds | breaks today's rule "lenses never render page HTML". It's the provider's player, not page HTML, but still a rule change. Needs an allowlist of hosts. No login, so private or members-only videos won't play |
| C. Native `AVPlayer` | plays direct `.mp4`/`.m3u8` URLs from `<video src>` | simple sites, self-hosted video | most big sites use blob/MSE streams with no usable URL, and DRM won't play |

Recommendation: use **C when a direct URL exists, else B, else A**. That needs **D1**.

**Controlling the page's own video:** chapters and play/pause could drive the live page's `<video>` through the `HTMLMediaElement` API in the extractor world. That's a new privilege: today lenses may only navigate, scroll and Reveal & Focus. It needs **D2**.

**Style:** video pages get a **layout** (theater: wide player, dark surround) rather than a site theme. The visual style (Modern, Terminal, …) stays the user's choice, so kind gives layout and style gives look. Terminal could show chapters as `[03:15] Intro` lines.

**Model sketch (PageModel v0.2):**

```
subject?: {
  video?: { title, channel?, published?, duration?, poster?: Image,
            directSources: [ {url, type} ], embedUrl?, provider?,
            chapters: [ {time, title} ], transcript?: [ {time, text} ], ref }
}
```

`body` keeps the description as normal blocks. Unknown `subject` kinds are ignored by old lenses.

## 5. Feeds and "See more" (Facebook and friends)

**Problems seen on Facebook today:**

1. Content loads only as the *live page* scrolls. The Reader is a snapshot, so the page underneath never scrolls and nothing new loads.
2. "See more" truncation: sometimes the full text is already in the DOM and clipped by CSS. Sometimes it needs a click that fetches more.
3. Markup is obfuscated: random class names, deep nesting. The ARIA roles (`feed`, `article`) are the most stable hook.

**Plan:**

- **Feed lens:** cards built from `role=article` items. Each card shows author, time, text, media thumbnails and permalink. A **"Load more"** action, or reaching the end of the Reader, scrolls the *live* page to its end. That is allowed today because it's only scrolling. Re-extraction then appends new cards, and the Reader keeps your position, with a small "12 new" chip.
- **"See more":**
  - (a) When the text is already in the DOM and only clipped, read it, since extraction ignores visual clamping.
  - (b) When it needs a click, the options are a narrowly allowed **expand click** on an element whose accessible name is "See more" in a known localisation (**D3**), or the current safe path: Reveal & Focus on that post.
- **Reactions and comment counts** are metadata, shown small and never interactive.
- **Login walls:** the extractor sees what you see. The PageModel stays local, but feeds contain other people's content. We never store it beyond the visit, and the observation log stores only the URL.

## 6. Site adapters (optional, last)

The brief listed "site-specific features" as out of scope. Adapters are a controlled exception (**D4**):

- one small declarative JS object per domain, kept separate from the core extractor, of the form `{ match, hints: { feedItem: "...", postText: "...", seeMore: "..." } }`;
- they only point the generic extractor at the right nodes; they never add behaviour;
- they're versioned, may break silently when the site changes, and the Page Model panel shows "adapter: facebook v1" so breakage is visible.

## 7. Phases

| Phase | Work | Output |
|---|---|---|
| **0. Research** | capture PageModels on the ~30 pages in `TEST-PAGES.md` §"Popular sites", the same way as M2/M3: classification, root, what's missing, what breaks | a findings table per site, with a kind assignment |
| **1. Kinds v0.2 + video** | classification by structured data / OG / ARIA; `subject.video`; video layout; player per D1; chapters in the Outline | YouTube, Vimeo, a news clip, a course page |
| **2. Feed + discussion** | feed cards, load-more, "see more" per D3; nested comment trees (Reddit, HN, Discourse, GitHub issues) | Facebook, X, Reddit, HN |
| **3. Cheap structured wins** | recipe, product, news, search from JSON-LD | recipe and shop pages, Georgian news |
| **4. Adapters** | only where phases 1–3 measurably fail | per-site hint files |

Each phase ends the same way as the milestones did: build, test pages, decisions logged, observation data checked.

## 8. Decisions for Lasha

| # | Question | Recommendation |
|---|---|---|
| **D1** | May the Reader embed the provider's player in an isolated, cookie-less web view (allowlisted hosts)? | yes, with an allowlist |
| **D2** | May lenses control the page's own media (play/pause/seek for chapters)? | yes, limited to `HTMLMediaElement` play/pause/currentTime |
| **D3** | May the lens click "See more" for you, or keep Reveal & Focus only? | read clipped text first; allow the expand click only for known labels |
| **D4** | Are per-site adapters OK as a last resort? | yes, declarative only |
| **D5** | Should the tracking sheet get new page types (ვიდეო, სოციალური / ფიდი, დისკუსია, პროდუქტი, სიახლე…)? Today the CSV matches the sheet's 7 values | yes, decide the exact Georgian labels |
| **D6** | Which kinds matter most to you day to day? | video, then feeds |
| **D7** | Should Georgian sites get explicit coverage (news, classifieds, gov)? | yes, 4–5 sites in phase 0 |

## 9. Decisions taken (2026-11-21)

| # | Lasha's answer | What we do |
|---|---|---|
| D1 | Use the site's own embed when the site allows it; otherwise build our own shell, whichever works best | Three tiers: **native AVPlayer** for direct streams (mp4/HLS) → **provider embed** (only the URL the site publishes in `og:video` / `embedUrl` / `twitter:player`) in an isolated, cookie-less web view inside our own wrapper page → **our own control shell** that drives the page's `<video>` |
| D2 | Yes, simple controls: play, pause and similar | `mediaControl` in the extractor world supports play, pause, toggle, seek and skip on the page's own media element, and nothing else. The page video is paused when the Reader opens, so two players never sound at once |
| D3 | Unsure. Clicking doesn't reload content, and link clicks are allowed anyway. Later (2026-11-22): go ahead with D3 | **(a) done:** collapsed content that is already in the DOM is read without any click — closed `<details>`, `hidden="until-found"`, and regions a collapsed expander with a known label ("Show more", "Read more", "მეტი", "ვრცლად", …) points at via `aria-controls`. **(b) the expand click** is deferred to phase 2 (feeds), the only place it matters; it contradicts the brief's "no synthetic clicks" rule. Lasha: postponed to the future (2026-11-22) |
| D4 | Asked for an explanation | Explained in the reply; awaiting a decision |
| D5 | Keep the sheet small, but add video. Search results are a list and already work | One new page type: **ვიდეო**. No separate `search` kind; it stays `listing` |
| D6 | Start with video | Phase 1 done (below) |

### Phase 1 result: video

| Page | Kind | Player | Chapters | Transcript |
|---|---|---|---|---|
| WWDC24 "What's new in SwiftUI" | video | native HLS (`og:video` .m3u8) | 27 | yes (timed) |
| TED talk | video | native HLS (`contentUrl`) | — | not in DOM |
| YouTube (Big Buck Bunny) | video | embed | none (correct) | not in DOM |
| YouTube (freeCodeCamp Python course) | video | embed | 35 (from description) | not in DOM |
| Vimeo | video | embed | none (correct) | — |
| Rust book (control) | document | — | — | — |

Findings from the work:

- **YouTube embeds:** without a referrer they fail with "Error 153", and with youtube.com as the wrapper origin they fail with "Error 152-4". With the app's own origin (`https://<bundle id>`, as YouTube asks native apps to send) the player loads.
- **Chapter detection:** it works on text nodes, so a timestamp link and its title in another element read as one line. It groups lines by list container and picks the best valid group, one that starts at or before 0:15. It ignores links to other videos (recommendation thumbnails), player chrome and transcripts.

### Phase 1b: live window (2026-11-21)

Lasha saw two players: the page's own player and the Reader's embed or native player, so playback restarted on every switch. The Reader now shows the **page's own player** in a window cut out of the live page, with no second player. The earlier tiers remain as fallbacks. Details are in DECISIONS.md.

### Phase 0 result (2026-11-22)

The 30 popular sites were run logged out through `SmokePages`. Video pages are right (5/5). The main problems are an over-eager video kind on homepages, search and results pages offered the Reader, no discussion kind yet, and challenge pages classified as documents. Details and the proposed fixes F1–F4 are in `PHASE0-FINDINGS.md`.
