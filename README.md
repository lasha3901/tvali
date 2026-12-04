<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/brand/Tvali-Logo.svg">
    <img src="docs/brand/Tvali-Logo-Dark-Ink.svg" alt="Tvali" width="160">
  </picture>
</p>

# Tvali - a lens browser for developers

**Experimental project.** Tvali is a working prototype for exploring a different approach to web browsing. It is not yet a production-ready browser.

Tvali is an experimental, open-source, keyboard-first macOS companion browser designed for developers.

The name Tvali (თვალი) means "eye" in Georgian, reflecting the project's central idea: seeing the same web page through different lenses.

The project explores a simple question:

> Can a structured, consistent, keyboard-driven view of documentation pages make everyday development work more efficient?

Every web page remains fully interactive in a standard `WKWebView`. Alongside it, Tvali builds a **PageModel**, a structured representation of the page that can be explored through different lenses:

- **Reader** - a native, centered reading experience with code blocks, tables, callouts and images.
- **Outline** - a hierarchical view of page headings that follows your reading position.
- **Portals** - direct access to elements that cannot be safely displayed within a lens.

A lens never replaces the original page. The live page is always one keystroke away.

**Website:** [tvali.lashasoft.com](https://tvali.lashasoft.com)

## Requirements

- macOS 15 or later
- Xcode 26 or later, Swift 6

There are no third-party dependencies.

## Build and run

1. Open `Tvali.xcodeproj` in Xcode.
2. Select the **Tvali** scheme and **My Mac**.
3. Press ⌘R.

Run the unit tests with ⌘U.

A network smoke run over the test pages is off by default. Set `localSmokeSet` in `TvaliTests/SmokePages.swift` to `"spike"` (the documentation pages) or `"popular"` (the phase 0 sites), or pass `TEST_RUNNER_TVALI_SMOKE=spike` to `xcodebuild test`. It prints one `SMOKE|` line per page. Results are in [`docs/TEST-PAGES.md`](docs/TEST-PAGES.md) and [`docs/PHASE0-FINDINGS.md`](docs/PHASE0-FINDINGS.md).

## Using it

- Press **⌘L**, type or paste a URL or a bare domain, and press Return. Anything that does not look like an address becomes a DuckDuckGo search.
- Every website initially opens in the **live page** view. On documentation pages a small **Reader ⌘⇧R** hint appears in the bottom-right corner.
- Press **r** or **⌘⇧R** to switch between Reader and the live page. **Esc** also leaves the Reader.
- Press **o** or **⌘⇧O** to open the Outline. Use **j/k** to move, **h/l** to fold, and **Return** to jump.

### Keyboard

| Key | Live page | Reader | Outline (focused) |
|---|---|---|---|
| `j` / `k` | scroll a line | scroll a line | next / previous section |
| `d` / `u` | half page | half page | ±8 sections |
| `gg` / `G` | top / bottom | top / bottom | first / last section |
| `r` | open Reader | back to live page | toggle Reader |
| `o` | toggle Outline | toggle Outline | close Outline |
| `h` / `l` | - | - | collapse / expand |
| `Return` | - | - | jump to section |
| `Tab` | focus Outline if open | focus Outline if open | back to content |
| `Esc` | - | back to live page | back to content |
| `1`–`4` | answer the "why back?" chip | | |

Menu shortcuts:

| Shortcut | Action |
|---|---|
| ⌘L | address field |
| ⌘R | reload |
| ⌘[ / ⌘] | back / forward |
| ⌘⇧R | Reader |
| ⌘⇧O | Outline |
| ⌘⇧L | mark "lens failed" |
| ⌥⌘E | export CSV |

Menu shortcuts always win. Single-letter keys go to the page whenever a text field, textarea or contenteditable element on the page has focus. The keys are matched by physical position, so they also work with a Georgian keyboard layout. Change the key map in `Tvali/App/KeyRouter.swift`.

## Styles

Pick a visual style in **View › Style**, press **⌃⌘1–4**, cycle with **⌃⌘T**, or use the palette button in the toolbar:

| Style | Character |
|---|---|
| **Modern** | dark, calm, one blue accent (default) |
| **Minimal** | monochrome, serif text, underlined links, very few lines |
| **Terminal** | green phosphor on black, everything monospaced, square corners, `##` headings, `[NOTE]` labels, soft glow |
| **Paper** | light, warm paper, serif text, rust accent |

The **App** style and the **Reader** style can differ. For example, the Terminal chrome can sit next to a Paper Reader for long reading. Choose a Reader style in **View › Style › Reader** or press **⌃⌥⌘1–4**. **Reader Follows App Style** links them again, and it is the default.

Both choices are remembered. Code is monospaced in every style, and all styles meet WCAG AA contrast.

Reader code blocks are **syntax-highlighted** in the Reader style's own palette. Terminal uses bright ANSI colors, Paper uses soft ink tones, and Minimal is almost monochrome. Highlighting covers about 15 languages. A language is only used when the page declares it. Otherwise the code stays plain.

## Video pages

On video-focused websites such as YouTube, Vimeo, TED, WWDC and online course platforms, Reader provides:

- The original website's video player, preserving its playback state, controls, quality settings and subtitles. Playback continues uninterrupted when switching between Reader and the live page.
- Alternative playback options when the original player is unavailable: native playback of direct streams, an embedded player or Tvali's own playback controls.
- Video metadata, including title, channel, publication date and duration.
- Chapters integrated into the Outline for quick navigation.
- Video descriptions and transcripts, when available.

Press `Space` to toggle playback.

## Observation log

Tvali includes a local observation log to help evaluate the usefulness of its lenses during everyday browsing.

Observation data is stored locally on your Mac. Tvali does not transmit this log or collect remote telemetry. Normal website and resource requests remain part of the browsing experience.

- **Location:** `~/Library/Containers/dev.tvali.Tvali/Data/Library/Application Support/Tvali/observations.jsonl`. The format is JSON Lines, append-only, and the last line per visit wins.
- **Per visit:** date, URL, page type (guessed), whether a lens was opened, whether you returned to the page and why, whether the lens failed, and a note.
- **Why back?** When you leave the Reader yourself, a small chip asks why. Press **1–4** or click an option. You can ignore it and it disappears on its own.
- **Lens failed:** **⌘⇧L** marks the lens as failed on the current page. It opens a small panel for an optional note and lets you correct the page type.
- **Export:** **File › Export Observations as CSV…** (⌥⌘E) writes a UTF-8 CSV whose columns match the tracking sheet. The header labels in the file are in Georgian; in order, the columns are:

  | # | Column |
  |---|---|
  | 1 | date |
  | 2 | URL |
  | 3 | page type |
  | 4 | opened in Tvali (lens) |
  | 5 | returned to the live page |
  | 6 | reason for returning |
  | 7 | lens failed |
  | 8 | note |

## How it works

```
Live page (WKWebView)  ── extractor.js in an isolated WKContentWorld
                          └─ posts PageModel JSON (handler exists only in that world)
PageModel (Swift, validated + sanitized)
   ├── Reader lens
   └── Outline lens
```

- **Extractor:** `Tvali/Resources/extractor.js` is one plain JavaScript file. It has an environment-agnostic core and a thin WebKit glue layer. It never modifies the page DOM.
- **Model:** the PageModel holds only text, URLs, numbers and enums, and lenses never render page HTML. Allowed link schemes are `http`, `https` and `mailto`.
- **Images:** Reader images load through an ephemeral `URLSession` with no cookies and no referrer.
- **Interaction:** forms, media and widgets stay in the live page. Their Portal cards use **Reveal & Focus**: switch to the page, scroll to the element and focus it.

The reasoning behind non-obvious choices is in [`docs/DECISIONS.md`](docs/DECISIONS.md). The smoke-test pages and their status are in [`docs/TEST-PAGES.md`](docs/TEST-PAGES.md).

### Debug tools (Debug builds only)

All of these live in the **Lens** menu:

| Shortcut | Tool |
|---|---|
| ⌘⇧D | Page Model panel |
| ⌘⇧E | re-extract |
| ⌘⇧P | run the clipboard's JavaScript in the extractor world |
| ⌥⌘⇧S | log lens and focus state |
| ⌥⌘⇧C | copy the PageModel JSON |

## Brand

The mark is two brackets around an eye: `<•>`. Vector files live in [`docs/brand/`](docs/brand/):

| File | Use |
|---|---|
| `Tvali-Mark.svg` | symbol only |
| `Tvali-Logo.svg` | symbol and wordmark, light ink for dark backgrounds |
| `Tvali-Logo-Dark-Ink.svg` | the same in dark ink, for light backgrounds |
| `Tvali-App-Icon.svg` | app icon artwork |

The app draws the logo natively from the same path data (`Tvali/Design/TvaliLogo.swift`), in the active style's colors.

## Contributing

Feedback, bug reports, ideas and contributions are welcome.

Tvali is still an experimental project. Its architecture and features may evolve as the concept is explored further.

If you encounter a problem or have an idea for improving the browsing experience, please open a [GitHub issue](https://github.com/lasha3901/tvali/issues).

For significant changes, consider opening an issue before submitting a pull request so the proposed approach can be discussed.

## License

Apache-2.0. See [`LICENSE`](LICENSE).
