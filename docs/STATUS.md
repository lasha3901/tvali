# Status and handoff

Where the project stands, what is open, and how to pick it up in a new session. Read this after `CLAUDE.md`. It is kept up to date at the end of each work session.

_Last updated: 2026-11-29_

## In one paragraph

Tvali (Georgian "eye"; formerly "Terminal Browser") is an experimental macOS browser for developers. It keeps the live page and adds **lenses** over it:

- **Reader:** a native, calm reading column for documentation.
- **Outline:** a heading tree that stays in sync while you scroll.
- **Video pages:** the page's own player inside the Reader.
- **Portals:** anything a lens can't show is a card that jumps back to that spot on the page.

It is keyboard-first and private by design. **The Lens spike from `CLAUDE.md` is done (M1–M5).** We are now in the "content kinds" plan (`PLAN-CONTENT-KINDS.md`): phase 0 research and the classification fixes F1–F4 are done.

## Repo, identity, environment

| | |
|---|---|
| Repo | https://github.com/lasha3901/tvali (public, Apache-2.0, experimental) |
| Bundle ID | `dev.tvali.Tvali` (tests `dev.tvali.TvaliTests`, `dev.tvali.TvaliUITests`) |
| Domain | tvali.dev (Lasha's choice; Lasha registers it) |
| Git author email | `8994116+lasha3901@users.noreply.github.com` (set in the repo's git config; never use the personal email) |
| Platform | macOS 15+, Swift 6 (MainActor default isolation), SwiftUI + AppKit, WKWebView, one JS extractor |
| Brand | `docs/brand/`. Logo: brackets `< >` around a mint eye, ink `#F5F5F2`, mint `#75E9B6`. App icon is `Tvali/AppIcon.icon` |

## Done

- **M1–M5:**
  - shell, extractor + PageModel, Reader, Outline + keyboard map + Reveal & Focus;
  - observation log + CSV export, README.
- **Styles:**
  - four styles (Modern, Minimal, Terminal, Paper), chosen separately for the app chrome and the Reader;
  - syntax highlighting (vivid in Terminal, pastel in Paper).
- **Video pages:**
  - the `video` kind, chapters in the Outline, transcript;
  - a **live window** showing the page's own player inside the Reader, so playback never restarts;
  - full screen and PiP;
  - fallbacks: native AVPlayer, isolated embed, our own control bar.
- **D3a, "See more" without clicking:**
  - closed `<details>`, `hidden="until-found"`, and `aria-controls` targets of "Show more" / "მეტი" expanders are read;
  - **D3b (an expand click) is postponed by Lasha.**
- **Spike closed (2026-11-22):** 12/12 documentation test pages offer the Reader, Google Maps stays native, no crashes (`TEST-PAGES.md`).
- **Phase 0:** 30 popular sites (`PHASE0-FINDINGS.md`).
- **F1–F4 classification fixes:**
  - F1: video only when the video is the page's subject;
  - F2: results pages → listing;
  - F3: documents need ≥ 500 chars;
  - F4: ad iframes dropped.
- **Test-site list:** `TEST-SITES.md`, 18 categories, about 130 sites, with status.
- **Tests:** 49 unit/integration tests pass. `SmokePages` (network) is off by default.

## Open and next

1. **Lasha uses Tvali for real for a few days with the observation log**, including logged-in Facebook and LinkedIn. The next phase is chosen from that data.
2. **Phase 2:** feeds and discussions (Facebook, X, Mastodon, Reddit, HN, GitHub issues, Discourse). Needs a `feed`/`discussion` kind and nested comment trees. D3b (expand click) would be decided here.
3. **Phase 3:** recipe, product and news structure from JSON-LD.
4. **D4, per-site adapters:** not decided. The proposal is declarative hints only, as a last resort.
5. **Known gaps:**
   - Apple DocC topic lists render as many short paragraphs;
   - Stack Overflow vote counts and pager show as text;
   - Wikipedia infobox images are missing;
   - MyHome.ge is read as a document (its cards are not links);
   - Civil.ge homepage picks the wrong root;
   - Apple Podcasts renders empty.
6. **Optional P1:** `f` link hints in the Reader; the "live / frozen" indicator.
7. **Portfolio:** Lasha's portfolio entry (https://lg.lashasoft.com/work/tvali) still shows the old terminal concept. A prompt for redesigning it is in `docs/brand/PORTFOLIO-PROMPT.md`. Screenshots for it (Reader on MDN, Outline + page) were offered but not made yet.
8. **New sites in `TEST-SITES.md`** with an empty status have not been run yet. The URLs from memory are unverified.

## How to work here (Lasha's preferences)

- **Language:** talk to Lasha in Georgian. Code, comments, commits and docs are in English.
- **Commits:**
  - end every commit message with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`;
  - commit when a piece of work is done and verified.
- **Push to GitHub only when Lasha says so.** Ask first.
- **Decisions:** log non-obvious ones in `DECISIONS.md` (one line, with the date). Open questions for Lasha go in the plan's decisions table.
- **Build and test:** use the Xcode tools (`BuildProject`, `RunAllTests`, `RunSomeTests`); keep zero new warnings.
  - `xcodebuild test` fails here with "Pseudo Terminal Setup Error". Use the Xcode tools instead.
  - Writing into the app's sandbox container from the shell triggers a privacy prompt and hangs. Don't do it.
- **Smoke run:** set `localSmokeSet` in `TvaliTests/SmokePages.swift` to `"spike"`, `"popular"` or `"all"`, run `SmokePages`, read the `SMOKE|` lines from the test console log, then **set it back to `nil` before committing**. The run is logged out (non-persistent store).
- **Extractor tests:** `ExtractorHarness` in `TvaliTests.swift` runs the real `extractor.js` on fixture HTML in a WKWebView. Use it for any new heuristic.
- **Brief rules still apply:**
  - lenses never replace the page;
  - no synthetic clicks or typing;
  - PageModel holds only text, URLs, numbers and enums;
  - no telemetry.

## Key files

| Area | Files |
|---|---|
| App, window, keys | `Tvali/App/` (`BrowserWindow`, `ChromeBar`, `KeyRouter`, `BrowserCommands`, `ThemeCommands`) |
| Browser plumbing | `Tvali/Browser/BrowserModel.swift` (placement, video, observation), `ExtractorBridge.swift`, `WebView.swift` |
| Extractor | `Tvali/Resources/extractor.js` (core, then WebKit glue at the end) |
| Model | `Tvali/PageModel/PageModel.swift`, `PageModelDecoder.swift` (validation + sanitizer) |
| Lenses | `Tvali/Lenses/Reader/`, `Outline/`, `Video/` |
| Design | `Tvali/Design/Theme.swift` (styles), `Tokens.swift`, `TvaliLogo.swift` |
| Docs | `DECISIONS.md`, `PLAN-CONTENT-KINDS.md`, `PHASE0-FINDINGS.md`, `TEST-PAGES.md`, `TEST-SITES.md`, `brand/` |
