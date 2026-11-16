# Test pages

Smoke-test set for the Lens spike. Status columns are filled in as milestones land.

| # | URL | Type | Expected classification | M1 loads | M2 extracts | M3 Reader | Notes |
|---|---|---|---|---|---|---|---|
| 1 | https://developer.mozilla.org/en-US/docs/Web/API/Fetch_API | docs | document | ✓ | | | typed as bare domain path, loaded via https |
| 2 | https://developer.mozilla.org/en-US/docs/Web/JavaScript/Reference/Global_Objects/Array/map | docs | document | | | | |
| 3 | https://docs.swift.org/swift-book/documentation/the-swift-programming-language/closures/ | docs | document | | | | |
| 4 | https://developer.apple.com/documentation/swiftui/view | docs (JS-heavy) | document | | | | stress test |
| 5 | https://react.dev/learn/thinking-in-react | docs | document | | | | |
| 6 | https://docs.python.org/3/library/pathlib.html | docs | document | | | | |
| 7 | https://doc.rust-lang.org/book/ch04-01-what-is-ownership.html | docs | document | | | | |
| 8 | https://vitepress.dev/guide/getting-started | docs | document | | | | "tabs" widgets (npm / yarn / pnpm) |
| 9 | https://github.com/apple/swift-argument-parser | README | document | | | | |
| 10 | https://en.wikipedia.org/wiki/WebKit | wiki | document | | | | |
| 11 | https://ka.wikipedia.org/wiki/თბილისი | wiki (Georgian) | document | | | | verify Georgian rendering |
| 12 | https://stackoverflow.com/questions/111102/how-do-javascript-closures-work | Q&A | document / listing | | | | |
| 13 | https://www.google.com/maps | negative control | application | | | | must stay native, no Reader offer |

## Extra M1 checks

- Bare domain: `example.com` → https://example.com
- `localhost:3000` → http://localhost:3000 (connection refused → native error card)
- Search fallback: `swift closures` → DuckDuckGo results
- External scheme: a `mailto:` link → confirmation alert, nothing opens without "Open"
- Download: a direct `.zip` link → refused with status chip, page stays
