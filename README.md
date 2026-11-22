<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/brand/Tvali-Logo.svg">
    <img src="docs/brand/Tvali-Logo-Dark-Ink.svg" alt="Tvali" width="160">
  </picture>
</p>

# Tvali — a lens browser (spike)

> **Experimental.** This is a spike, not a product. Expect rough edges.

A small, keyboard-first macOS companion browser for developers. It answers one question:

> Does a structured, unified, keyboard-driven view of documentation pages add enough value that I reach for it in real work?

Every page loads in a normal `WKWebView`. Next to it the app builds a **PageModel**, a structured, text-only description of the page. Two **lenses** show that model:

- **Reader** is a native, centered reading column with code blocks, tables, callouts and images. Anything it cannot show safely appears as a **Portal** card that jumps to that spot in the live page.
- **Outline** is a heading tree in a side panel. It follows your reading position in both views.

A lens never replaces the page. The live page is always one keystroke away.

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
- Every page opens in the **native view**. On documentation pages a small **Reader ⌘⇧R** hint appears in the bottom-right corner.
- Press **r** or **⌘⇧R** to switch between Reader and the live page. **Esc** also leaves the Reader.
- Press **o** or **⌘⇧O** to open the Outline. Use **j/k** to move, **h/l** to fold, and **Return** to jump.

### Keyboard

| Key | Native view | Reader | Outline (focused) |
|---|---|---|---|
| `j` / `k` | scroll a line | scroll a line | next / previous section |
| `d` / `u` | half page | half page | ±8 sections |
| `gg` / `G` | top / bottom | top / bottom | first / last section |
| `r` | open Reader | back to page | toggle Reader |
| `o` | toggle Outline | toggle Outline | close Outline |
| `h` / `l` | — | — | collapse / expand |
| `Return` | — | — | jump to section |
| `Tab` | focus Outline if open | focus Outline if open | back to content |
| `Esc` | — | back to page | back to content |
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

Pages whose main content is a video (YouTube, Vimeo, TED, WWDC, course sites…) open in the Reader with:

- the **page's own player**, cut out of the live page. It is the same player, so playback doesn't stop when you switch between Reader and page, and its controls, quality and subtitles are the site's. When the page has no visible player, Tvali falls back to the native player for a direct stream, then to the site's embedded player, then to its own control bar;
- title, channel, date and duration;
- **chapters**, also listed in the Outline (press **Return** to jump);
- the full description and the transcript, when the page has one.

**Space** plays and pauses. The page's own video pauses when the Reader opens.

## Observation log

The app keeps a **local-only** log of page visits to support evaluating the spike. Nothing is sent anywhere.

- **Location:** `~/Library/Containers/dev.tvali.Tvali/Data/Library/Application Support/Tvali/observations.jsonl`. The format is JSON Lines, append-only, and the last line per visit wins.
- **Per visit:** date, URL, page type (guessed), whether a lens was opened, whether you returned to the page and why, whether the lens failed, and a note.
- **Why back?** When you leave the Reader yourself, a small chip asks why. Press **1–4** or click an option. You can ignore it and it disappears on its own.
- **Lens failed:** **⌘⇧L** marks the lens as failed on the current page. It opens a small panel for an optional note and lets you correct the page type.
- **Export:** **File › Export Observations as CSV…** (⌥⌘E) writes UTF-8 CSV whose columns match the tracking sheet:

  ```
  თარიღი, URL, გვერდის ტიპი, გახსნა TB-ში, დაბრუნდა native-ზე, დაბრუნების მიზეზი, lens ჩავარდა, შენიშვნა
  ```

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

## License

Apache-2.0. See [`LICENSE`](LICENSE).
