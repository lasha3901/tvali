# Test sites by category

A working list for testing Tvali by hand and with the smoke run. It covers the pages already tested and more to try, grouped by the kind of page.

**Status** (from the 2026-11-22 smoke run, after F1–F4):

- ✓ — works as expected
- ~ — acceptable for now (readable, but the right kind comes in a later phase)
- ✗ — known problem
- — — the logged-out smoke run could not measure it
- (empty) — not tested yet

**Expected** is the kind Tvali should give the page. The sheet type is the observation-log page type (`გვერდის ტიპი`) where one applies. "Any …" means any page of that kind on the site will do.

Run the automated part with `SmokePages` (see README). Pages behind a login (feeds, mail) have to be tested in the app itself.

---

## 1. Documentation and reference (`docs / რეფერენსი`)

| Status | Site | URL | Expected | What to check |
|---|---|---|---|---|
| ✓ | MDN, Fetch API | https://developer.mozilla.org/en-US/docs/Web/API/Fetch_API | document | tables, definition lists |
| ✓ | MDN, Array.map | https://developer.mozilla.org/en-US/docs/Web/JavaScript/Reference/Global_Objects/Array/map | document | code, "Baseline" `<details>` |
| ✓ | Swift book, Closures | https://docs.swift.org/swift-book/documentation/the-swift-programming-language/closures/ | document | SPA, Swift code, callouts |
| ✓ | Apple, SwiftUI View | https://developer.apple.com/documentation/swiftui/view | document | JS-heavy DocC; topic lists |
| ✓ | react.dev | https://react.dev/learn/thinking-in-react | document | sandboxes as portals, "Deep Dive" |
| ✓ | Python, pathlib | https://docs.python.org/3/library/pathlib.html | document | long page, admonitions |
| ✓ | Rust book | https://doc.rust-lang.org/book/ch04-01-what-is-ownership.html | document | scroll container, notes |
| ✓ | VitePress | https://vitepress.dev/guide/getting-started | document | npm/pnpm/yarn tabs |
| | Kotlin | https://kotlinlang.org/docs/coroutines-overview.html | document | |
| | Go, net/http | https://pkg.go.dev/net/http | document | very long API index |
| | Node.js, fs | https://nodejs.org/api/fs.html | document | stability callouts |
| | TypeScript handbook | https://www.typescriptlang.org/docs/handbook/2/narrowing.html | document | TS code |
| | Tailwind | https://tailwindcss.com/docs/flex-direction | document | class tables, previews |
| | Docker | https://docs.docker.com/get-started/ | document | |
| | Kubernetes | https://kubernetes.io/docs/concepts/overview/ | document | |
| | PostgreSQL, SELECT | https://www.postgresql.org/docs/current/sql-select.html | document | SQL synopsis blocks |
| | Django | https://docs.djangoproject.com/en/stable/topics/http/views/ | document | |
| | Vue | https://vuejs.org/guide/essentials/reactivity-fundamentals.html | document | Options/Composition API toggle |
| | Next.js | https://nextjs.org/docs | document | |
| | Svelte | https://svelte.dev/docs | document | |
| | man7, grep(1) | https://man7.org/linux/man-pages/man1/grep.1.html | document | man-page `<pre>` layout |
| | cppreference, vector | https://en.cppreference.com/w/cpp/container/vector | document | layout tables |
| | Apple HIG, Typography | https://developer.apple.com/design/human-interface-guidelines/typography | document | images, large tables |
| | docs.rs, serde | https://docs.rs/serde/latest/serde/ | document | rustdoc |

## 2. README and package pages (`README`)

| Status | Site | URL | Expected | What to check |
|---|---|---|---|---|
| ✓ | GitHub README | https://github.com/apple/swift-argument-parser | document | only the README |
| | GitLab README | https://gitlab.com/gitlab-org/gitlab | document | |
| | Codeberg | https://codeberg.org/forgejo/forgejo | document | |
| | npm | https://www.npmjs.com/package/react | document | |
| | PyPI | https://pypi.org/project/requests/ | document | |
| | crates.io | https://crates.io/crates/serde | document | SPA |
| | raw Markdown | https://raw.githubusercontent.com/apple/swift-argument-parser/main/README.md | document? | plain text, no HTML |

## 3. Wiki (`wiki`)

| Status | Site | URL | Expected | What to check |
|---|---|---|---|---|
| ✓ | Wikipedia, WebKit | https://en.wikipedia.org/wiki/WebKit | document | infobox |
| ✓ | ვიკიპედია, თბილისი | https://ka.wikipedia.org/wiki/თბილისი | document | Georgian, 29 figures |
| | ვიკიპედია, ქართული ენა | https://ka.wikipedia.org/wiki/ქართული_ენა | document | Georgian script tables |
| | Arch Wiki, systemd | https://wiki.archlinux.org/title/Systemd | document | code, notes |
| | Wiktionary, თვალი | https://en.wiktionary.org/wiki/თვალი | document | mixed scripts |
| | Fandom (any) | https://www.fandom.com/ | document | heavy ads |

## 4. Q&A and forums (`Q&A / ფორუმი`)

| Status | Site | URL | Expected | What to check |
|---|---|---|---|---|
| ✓ | Stack Overflow | https://stackoverflow.com/questions/111102/how-do-javascript-closures-work | document | Cloudflare first; votes and pager as text |
| ✓ | Swift Forums, latest | https://forums.swift.org/latest | listing | topic table |
| | Swift Forums (any topic) | https://forums.swift.org/ | discussion | posts, quotes |
| | Super User / Ask Ubuntu (any) | https://superuser.com/ | document | same engine as SO |
| | Rust users forum (any) | https://users.rust-lang.org/ | discussion | Discourse |
| | Apple Developer Forums (any) | https://developer.apple.com/forums/ | discussion | |
| | GitHub Discussions (any) | https://github.com/orgs/community/discussions | discussion | |

## 5. Discussions and comment trees (phase 2)

| Status | Site | URL | Expected | What to check |
|---|---|---|---|---|
| ~ | Reddit, r/swift | https://www.reddit.com/r/swift/ | listing | posts in `shreddit-*` elements |
| | Reddit thread (any) | https://www.reddit.com/r/swift/ | discussion | nested comments, collapse |
| ✗ | Hacker News, item 1 | https://news.ycombinator.com/item?id=1 | discussion | table layout |
| | Hacker News, big thread | https://news.ycombinator.com/item?id=8863 | discussion | deep nesting |
| ✗ | GitHub issue/PR | https://github.com/swiftlang/swift/issues/1 | discussion | timeline, menus as portals |
| | Lobsters | https://lobste.rs/ | listing | |

## 6. Blogs and articles (`ბლოგი / სტატია`)

| Status | Site | URL | Expected | What to check |
|---|---|---|---|---|
| — | Medium | https://medium.com/@kentcdodds/inside-the-developers-mind-6a6db1f3ff2 | document | wall in the smoke run; try in the app |
| ✓ | Substack home | https://substack.com/ | listing | |
| | Substack post (any) | https://substack.com/ | document | newsletter layout |
| | Paul Graham | https://paulgraham.com/greatwork.html | document | old table layout, no `<main>` |
| | Julia Evans | https://jvns.ca/ | listing / document | comics as images |
| | Martin Fowler | https://martinfowler.com/articles/microservices.html | document | sidebars, figures |
| | Swift.org blog | https://www.swift.org/blog/ | listing / document | |
| | dev.to (any article) | https://dev.to/ | document | reactions, comments |

## 7. Specs and changelogs (`spec / changelog`)

| Status | Site | URL | Expected | What to check |
|---|---|---|---|---|
| | HTML spec, multipage | https://html.spec.whatwg.org/multipage/ | document | |
| | HTML spec, single page | https://html.spec.whatwg.org/ | document | huge: should hit limits and report `truncated` |
| | ECMAScript spec | https://tc39.es/ecma262/ | document | huge, algorithm steps |
| | RFC 9110 (HTTP) | https://www.rfc-editor.org/rfc/rfc9110.html | document | |
| | Swift Evolution | https://github.com/swiftlang/swift-evolution | document | |
| | CHANGELOG on GitHub | https://github.com/apple/swift-argument-parser/blob/main/CHANGELOG.md | document | rendered Markdown file |
| | Keep a Changelog | https://keepachangelog.com/en/1.1.0/ | document | |

## 8. Video (`ვიდეო`)

| Status | Site | URL | Expected | What to check |
|---|---|---|---|---|
| ✓ | YouTube, with chapters | https://www.youtube.com/watch?v=rfscVS0vtbw | video | 35 chapters, live window |
| ✓ | YouTube, no chapters | https://www.youtube.com/watch?v=aqz-KE-bpKQ | video | |
| ✓ | Vimeo | https://vimeo.com/76979871 | video | player aspect |
| ✓ | TED | https://www.ted.com/talks/sir_ken_robinson_do_schools_kill_creativity | video | late player |
| ✓ | WWDC session | https://developer.apple.com/videos/play/wwdc2024/10144/ | video | HLS, chapters, transcript |
| ✓ | BBC videos | https://www.bbc.com/news/videos | listing | an index, not one video |
| | Dailymotion (any) | https://www.dailymotion.com/ | video | |
| | Twitch (live) | https://www.twitch.tv/ | video / application | live stream, chat |

## 9. Audio and podcasts

| Status | Site | URL | Expected | What to check |
|---|---|---|---|---|
| ✗ | Apple Podcasts | https://podcasts.apple.com/us/podcast/the-swift-by-sundell-podcast/id1225663440 | audio | empty: not rendered after 3 s |
| | Spotify episode (any) | https://open.spotify.com/ | audio / application | |
| | SoundCloud (any) | https://soundcloud.com/ | audio | |

## 10. Feeds and social (phase 2; test logged in, in the app)

| Status | Site | URL | Expected | What to check |
|---|---|---|---|---|
| — | Facebook | https://www.facebook.com/ | feed | "See more", infinite scroll |
| — | X | https://x.com/apple | feed | threads, login wall |
| — | LinkedIn | https://www.linkedin.com/feed/ | feed | "…see more" |
| ✗ | Mastodon | https://mastodon.social/explore | feed | read as a document today |
| | Bluesky | https://bsky.app/ | feed | |
| | Threads | https://www.threads.net/ | feed | |
| | Instagram | https://www.instagram.com/ | feed / gallery | |

## 11. News (`სხვა`)

| Status | Site | URL | Expected | What to check |
|---|---|---|---|---|
| ✓ | BBC News home | https://www.bbc.com/news | listing | |
| | BBC article (any) | https://www.bbc.com/news | document | NewsArticle |
| ✓ | Reuters home | https://www.reuters.com/ | listing | was "video" before F1 |
| | Reuters article (any) | https://www.reuters.com/ | document | cookie banner |
| | New York Times article (any) | https://www.nytimes.com/ | document | paywall |
| | Der Spiegel | https://www.spiegel.de/ | listing | EU cookie wall |

### Georgian news

| Status | Site | URL | Expected | What to check |
|---|---|---|---|---|
| ✓ | Interpressnews | https://www.interpressnews.ge/ka/ | listing | was "video" before F1 |
| ✗ | Civil.ge | https://civil.ge/ka/ | listing | root picks one teaser |
| ✓ | Netgazeti | https://netgazeti.ge/ | listing | |
| | Publika | https://publika.ge/ | listing | |
| | On.ge | https://on.ge/ | listing | |
| | 1TV | https://1tv.ge/ | listing | video-heavy |
| | Radio Tavisupleba | https://www.radiotavisupleba.ge/ | listing | |
| | Formula | https://formulanews.ge/ | listing | |
| | An article on any of these | — | document | Georgian prose in the Reader |

## 12. Shopping and classifieds (phase 3)

| Status | Site | URL | Expected | What to check |
|---|---|---|---|---|
| ~ | Amazon product | https://www.amazon.com/dp/B0D1XD1ZV3 | product | readable; review tabs |
| ✓ | eBay home | https://www.ebay.com/ | listing | sometimes refuses the client |
| | Apple Store product | https://www.apple.com/shop/buy-iphone | product / application | configurator |
| ✗ | MyHome.ge | https://www.myhome.ge/ | listing | cards are not links, read as a document |
| — | SS.ge | https://ss.ge/ka | listing | Cloudflare challenge |
| | MyMarket.ge | https://www.mymarket.ge/ | listing | |
| | MyAuto.ge | https://www.myauto.ge/ka/ | listing | |
| | Zoommer | https://zoommer.ge/ | listing | |
| | Veli.store | https://veli.store/ | listing | |

## 13. Recipes (phase 3)

| Status | Site | URL | Expected | What to check |
|---|---|---|---|---|
| ✓ | AllRecipes | https://www.allrecipes.com/recipe/10813/best-chocolate-chip-cookies/ | recipe | readable; ingredients from JSON-LD later |
| | BBC Good Food (any recipe) | https://www.bbcgoodfood.com/ | recipe | |
| | Serious Eats (any recipe) | https://www.seriouseats.com/ | recipe | |

## 14. Search results (`listing`, never Reader)

| Status | Site | URL | Expected | What to check |
|---|---|---|---|---|
| ✓ | Google | https://www.google.com/search?q=swift+closures | listing | fixed by F2 |
| ✓ | DuckDuckGo | https://duckduckgo.com/?q=swift+closures | listing | fixed by F2 |
| | Bing | https://www.bing.com/search?q=swift+closures | listing | |
| | GitHub code search | https://github.com/search?q=swift+argument+parser | listing | |

## 15. Galleries

| Status | Site | URL | Expected | What to check |
|---|---|---|---|---|
| ~ | Unsplash | https://unsplash.com/ | gallery | stays native (right for now) |
| ~ | Pinterest | https://www.pinterest.com/ | gallery | login wall |
| | Dribbble | https://dribbble.com/ | gallery | |

## 16. Georgian government and services

| Status | Site | URL | Expected | What to check |
|---|---|---|---|---|
| | Matsne, Constitution | https://matsne.gov.ge/ka/document/view/30346 | document | long legal text, articles as headings |
| | gov.ge | https://www.gov.ge/ | listing | |
| | National Bank | https://nbg.gov.ge/ | listing | rate tables |
| | Geostat | https://www.geostat.ge/ka | listing | data tables |
| | my.gov.ge | https://my.gov.ge/ | application | service portal, forms |

## 17. Applications: negative controls (must stay native, no Reader)

| Status | Site | URL | Expected | What to check |
|---|---|---|---|---|
| ✓ | Google Maps | https://www.google.com/maps | application | canvas |
| | Excalidraw | https://excalidraw.com/ | application | canvas |
| | Photopea | https://www.photopea.com/ | application | |
| | vscode.dev | https://vscode.dev/ | application | editor |
| | CodePen editor | https://codepen.io/pen/ | application | editors + iframe |
| | Figma (logged in) | https://www.figma.com/ | application | |
| | Google Docs (logged in) | https://docs.google.com/ | application | contenteditable |
| | Gmail (logged in) | https://mail.google.com/ | application | |
| | Spotify web player | https://open.spotify.com/ | application | |

## 18. Edge cases

| Status | Case | URL | Expected | What to check |
|---|---|---|---|---|
| | RTL (Arabic) | https://ar.wikipedia.org/wiki/القاهرة | document | `dir=rtl` |
| | CJK (Japanese) | https://ja.wikipedia.org/wiki/東京都 | document | line breaking |
| | Math | https://en.wikipedia.org/wiki/Euler%27s_identity | document | MathML → portals |
| | Huge table | https://en.wikipedia.org/wiki/List_of_countries_by_population_(United_Nations) | document | wide table, sorting |
| | Huge page | https://html.spec.whatwg.org/ | document | limits, `Portal(too-large)` |
| | Shadow DOM | https://lit.dev/docs/ | document | open shadow roots |
| | PDF | https://www.w3.org/WAI/ER/tests/xhtml/testfiles/resources/pdf/dummy.pdf | — | WebKit's PDF view; no crash |
| | Plain text | https://raw.githubusercontent.com/apple/swift-argument-parser/main/README.md | document? | no HTML structure |
| — | Cloudflare challenge | https://ss.ge/ka | unknown | no Reader on the challenge page (F3) |
| | Paywall | https://www.nytimes.com/ (any article) | document | only the visible part |
| | Cookie wall | https://www.spiegel.de/ | listing | banner not in the body |
| | SPA navigation | https://react.dev/learn | document | new `documentKey` per route |
| | Download link | any `.zip` link | — | refused, status chip |
| | `mailto:` link | any page with one | — | confirmation before opening |
| | Local dev server | http://localhost:3000 | — | http allowed for localhost |
