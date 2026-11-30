# Prompt: rework the Tvali entry on Lasha's portfolio

Prepared 2026-11-22. Paste into a Claude session working on the portfolio site (https://lg.lashasoft.com). The site is a JS-rendered single page; the project data lives in its bundle under the `tvali` key.

---

# Task: rework the Tvali project entry on my portfolio

My portfolio (https://lg.lashasoft.com, bilingual en/ka, dark, Lexend + Noto Sans Georgian) has a project entry `tvali` (`/work/tvali`). It still presents Tvali as a **terminal browser**:
- initials `>_`
- `scene: "terminal"`, a line-art terminal window with a prompt and a cursor
- `terminal: true`
- copy: "Browsing the web as text, from the terminal", "command-driven navigation"

That was the original idea. The app became something different and better. Please re-design this entry's visual identity and copy so they match what Tvali actually is. Keep it consistent with the other project entries: the same line-art scene system (stroke SVG, `c0`/`c2` classes, the same viewBox and proportions as the other scenes), and the same accent/environment structure.

## What Tvali is now (facts, use these)

Tvali (Georgian "თვალი", "eye") is an experimental, open-source **macOS browser for developers** that **sees the structure of a web page**.

- **The live page always stays.** Over it, Tvali offers **lenses**, never replacing the page.
- **Reader lens:** documentation pages (MDN, Swift book, Python, Rust book, Wikipedia…) rendered as a calm, native reading column. Proportional text, monospace code with syntax colours, tables, images.
- **Outline lens:** a side panel with the page's heading tree. It stays in sync while you scroll; navigate it with j/k, Enter, h/l.
- **Portals:** anything a lens can't show safely (forms, embeds, media) appears as a visible card that jumps back to that exact spot on the live page.
- **Video pages:** the page's own player is shown inside the Reader. Playback never restarts when you switch, and you get chapters, transcript, full screen and Picture in Picture.
- **Keyboard-first:** ⌘L, r for Reader, o for Outline, j/k/d/u/gg/G, Esc back to the page.
- **Private by design:**
  - the page extractor runs in an isolated world;
  - lenses only hold text, URLs and numbers, never page HTML;
  - no telemetry; the observation log stays local.
- **Four visual styles:** Modern, Minimal, Terminal, Paper. The app and the Reader can use different ones.
- **Georgian text renders correctly**, and Georgian sites were part of testing.
- **Stack:** Swift 6, SwiftUI, AppKit, WKWebView, and one plain JavaScript extractor.
- **Status:** working spike; the source is public at https://github.com/lasha3901/tvali; no release yet.

**What it is NOT:** not a terminal, not a TUI, not a command language, not "text-only browsing". The terminal look is now just one optional style inside the app.

## The core idea to visualize (in this order)

1. **Seeing structure.** A lens over the live page: messy page → clear structure (headings, outline tree, reading column). The eye is the brand.
2. **Keyboard-first calm.** Restraint, rhythm, focus. Terminal *spirit*, not terminal *costume*.
3. **The page is never lost.** The lens sits over the page; it doesn't replace it (portals, one keystroke back).

## Brand assets

- **Logo:** two angle brackets `< >` (light ink `#F5F5F2`) around a solid mint eye/dot (`#75E9B6`). Brackets = code and structure; the dot = the eye.
  - The repo has the files `docs/brand/Tvali-Mark.svg`, `Tvali-Logo.svg` and `Tvali-Logo-Dark-Ink.svg` (ink `#171C20`, mint `#1FA36F`).
  - Use the mark as `/assets/projects/tvali/logo.svg`. Don't use `>_` as initials anymore; use the mark, or plain "TV" if initials are required.
- **Colours:** keep primary accent `#75E9B6` (it matches the logo). Suggest a secondary and an environment colour. The current environment `#07100C` is terminal-green-black; the app's default background is `#0E1013` (a neutral blue-grey).

## What I want from you

1. **Three scene concepts** for the line-art illustration, each in 1–2 sentences, with a recommendation. Directions to consider:
   - a browser page with a lens or eye over it, revealing headings and an outline tree;
   - the brackets-and-eye mark built from page structure;
   - a split: page on the left, structured Reader column and outline on the right.
   - No prompt, no cursor, no `>_`, no green-on-black.
2. **Implement the recommended one:**
   - a new `scene` (e.g. `"lens"`) and its SVG;
   - updated `accent`;
   - remove `terminal: true` and any terminal-specific styling it triggers;
   - logo path;
   - `tech: ["macOS", "Swift", "SwiftUI", "AppKit", "WKWebView", "JavaScript"]`;
   - `links: { github: "https://github.com/lasha3901/tvali" }`, so the existing `githubSlot` works.
3. **Update the copy in both languages.** Proposed text below; adjust it to the site's tone and lengths.
4. Keep the `media` wide frame (2 images). I'll add screenshots later: Reader on MDN, and Outline + native page.
5. Respect `prefers-reduced-motion` if the scene animates. Check contrast and the Georgian rendering.

### Proposed copy

**EN**
- summary: "A macOS browser that sees the structure of a web page."
- headline: "Keyboard-first lenses over the live web: Reader, Outline and video."
- overview:
  - "Tvali is an experimental open-source macOS browser for developers. It keeps the live page and adds lenses over it: Reader turns documentation into a calm native reading column, Outline shows the heading tree, and anything a lens can't show stays one keystroke away on the original page."
  - "It's a working spike; the source is on GitHub. Nothing has been released yet."
- ideas: "Reader lens for documentation", "Outline of the page's headings", "Keyboard-first navigation", "Video pages: chapters and an uninterrupted player"

**KA**
- summary: "macOS ბრაუზერი, რომელიც ვებგვერდის სტრუქტურას ხედავს."
- headline: "კლავიატურით სამართავი ლინზები ცოცხალ ვებზე: Reader, Outline და ვიდეო."
- overview:
  - "თვალი ექსპერიმენტული, ღია კოდის macOS ბრაუზერია დეველოპერებისთვის. ცოცხალი გვერდი ყოველთვის რჩება, მის თავზე კი ლინზები ჩნდება: Reader დოკუმენტაციას სუფთა, მშვიდ ტექსტად აჩვენებს, Outline სათაურების ხეს გიჩვენებს, და რისი ჩვენებაც ლინზას არ შეუძლია, ორიგინალ გვერდზე ერთი ღილაკით გადაგიყვანს."
  - "პროექტი მუშა სპაიკის ეტაპზეა, კოდი GitHub-ზეა. რელიზი ჯერ არ გამოსულა."
- ideas: "Reader: დოკუმენტაციის სუფთა კითხვა", "Outline: გვერდის სათაურების ხე", "კლავიატურით მართვა", "ვიდეო გვერდები: თავები და უწყვეტი პლეიერი"
