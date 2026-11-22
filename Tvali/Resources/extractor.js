/*
 * Tvali page extractor — v0.1.0
 *
 * Builds a PageModel (see docs / CLAUDE.md §6) from the live DOM.
 *
 * Layout of this file:
 *   1. createExtractor(win)  — the extraction core. Uses only standard DOM
 *      APIs on the window it is given; no WebKit globals. This part will
 *      later move into the WCE `page-model` package unchanged.
 *   2. WebKit glue            — installs the extractor, debounced re-runs,
 *      editable-focus reporting and the small `__tvali` API Swift calls.
 *
 * Rules the core follows:
 *   - Never mutates the page: no attributes, no inline styles, no classes.
 *   - Element references are private (`nodeKey -> WeakRef<Element>`).
 *   - Output contains only text, URLs, numbers and enums.
 *   - Partial results are always marked (`limits.truncated`), never silent.
 */
(function () {
  'use strict';

  var SCHEMA_VERSION = '0.1.0';
  var EXTRACTOR = { name: 'tvali-extractor', version: '0.1.0' };

  var LIMITS = {
    maxBlocks: 5000,
    maxTextChars: 2000000,
    maxCodeChars: 200000,
    maxTableRows: 500,
    maxOutsideLinks: 1000,
    timeBudgetMs: 1000
  };

  var DEBOUNCE_MS = 400;
  var MAX_DEBOUNCE_MS = 4000;

  // ===========================================================================
  // 1. Core
  // ===========================================================================

  function createExtractor(win) {
    var doc = win.document;

    var state = {
      documentKey: randomKey(),
      documentURL: stripHash(win.location.href),
      revision: 0,
      rootElement: null,
      headingKeys: [],
      lastSignature: null
    };

    // Private element references. Keys are stable per document for the same element.
    var keyByElement = new WeakMap();
    var elementByKey = new Map();
    var nextKey = 1;

    function refFor(el) {
      var key = keyByElement.get(el);
      if (!key) {
        key = 'n' + (nextKey++);
        keyByElement.set(el, key);
        elementByKey.set(key, new WeakRef(el));
      }
      return { documentKey: state.documentKey, nodeKey: key };
    }

    /** Resolves a ref to a live element, or returns a failure reason. */
    function resolveRef(documentKey, nodeKey) {
      if (documentKey !== state.documentKey) return { error: 'stale-document' };
      var weak = elementByKey.get(nodeKey);
      var el = weak ? weak.deref() : null;
      if (!el || !el.isConnected) return { error: 'stale-node' };
      return { element: el };
    }

    function newDocument(url) {
      state.documentKey = randomKey();
      state.documentURL = url;
      state.revision = 0;
      state.headingKeys = [];
      state.lastSignature = null;
      keyByElement = new WeakMap();
      elementByKey = new Map();
      nextKey = 1;
    }

    // ---------------------------------------------------------------------------
    // Generic helpers
    // ---------------------------------------------------------------------------

    function randomKey() {
      if (win.crypto && win.crypto.randomUUID) return win.crypto.randomUUID();
      return Math.random().toString(36).slice(2) + Date.now().toString(36);
    }

    function stripHash(href) {
      var i = href.indexOf('#');
      return i === -1 ? href : href.slice(0, i);
    }

    function now() {
      return win.performance ? win.performance.now() : Date.now();
    }

    function tag(el) {
      return el.localName || '';
    }

    function attr(el, name) {
      return el.getAttribute ? el.getAttribute(name) : null;
    }

    function classAndId(el) {
      var cls = typeof el.className === 'string' ? el.className : (attr(el, 'class') || '');
      return (cls + ' ' + (el.id || '')).toLowerCase();
    }

    var HIDDEN_CLASS = /(^|[\s_-])(sr-only|visually-?hidden|screen-reader-(only|text)|offscreen|a11y-hidden)([\s_-]|$)/;
    /** Page chrome that lives inside the content area (wiki edit links, skip links). */
    var CHROME_CLASS = /(^|\s)(mw-editsection|mw-jump-link|edit-section|edit-page-link|skip-link|skip-to-content)(\s|$)/;
    /** Custom-element names that are page chrome rather than content. */
    var NOISE_TAG = /(placement|-ad$|-ads$|-ad-|advert|sponsor|survey|feedback|cookie|banner|newsletter|promo)/;
    /** Ad slots, matched as whole class tokens only. */
    var AD_CLASS = /(^|\s)(ad|ads|advert|advertisement|adsbygoogle|ad-slot|ad-unit|ad-container|ad-wrapper|ad-banner|pong|pong-box|sponsored|sponsor|promo-box|carbon-ads|carbonads|ethical-ad|ethicalads)(\s|$)/;
    var NEGATIVE_HINT = /(^|[\s_-])(sidebar|side-?nav|navbar|nav|footer|comments?|ad|ads|advert|promo|share|social|related|breadcrumbs?|toc|menu|widget|cookie|banner|skip|popup|modal|newsletter|subscribe)([\s_-]|$)/;
    var POSITIVE_HINT = /(^|[\s_-])(content|article|docs?|documentation|markdown|markdown-body|post|entry|main|prose|body-content|page-content|wiki|mw-parser-output)([\s_-]|$)/;

    var SKIP_TAGS = {
      script: 1, style: 1, noscript: 1, template: 1, link: 1, meta: 1, head: 1,
      nav: 1, title: 1, base: 1, param: 1, source: 1, track: 1, map: 1, area: 1,
      dialog: 1, menu: 1
    };

    var INLINE_TAGS = {
      a: 1, abbr: 1, b: 1, bdi: 1, bdo: 1, cite: 1, code: 1, data: 1, del: 1, dfn: 1,
      em: 1, i: 1, ins: 1, kbd: 1, label: 1, mark: 1, q: 1, ruby: 1, rp: 1, rt: 1,
      s: 1, samp: 1, small: 1, span: 1, strong: 1, sub: 1, sup: 1, time: 1, tt: 1,
      u: 1, 'var': 1, wbr: 1, font: 1, big: 1, strike: 1, nobr: 1, acronym: 1
    };

    function isVisible(el) {
      // Note: `contentVisibilityAuto` is deliberately off — offscreen content
      // under `content-visibility: auto` is still real content.
      if (el.checkVisibility) {
        try {
          if (el.checkVisibility({ visibilityProperty: true })) return true;
        } catch (e) { /* fall through */ }
      }
      // `display: contents` elements have no box, so checkVisibility() reports
      // them hidden although their children render normally (MDN's <main>).
      var cs = win.getComputedStyle(el);
      if (cs.display === 'contents') return cs.visibility !== 'hidden';
      return cs.display !== 'none' && cs.visibility !== 'hidden' && (!el.checkVisibility);
    }

    // "See more" content that is already in the DOM, only collapsed: the body of
    // a closed <details>, `hidden="until-found"` sections, and regions that a
    // collapsed expander ("Show more", "მეტი") points at with aria-controls.
    // The extractor reads it without clicking anything (D3a).
    var EXPANDER_LABEL = /^\W*(show|see|read|view)?\s*(more|all|full|the rest)\b|^\W*expand\b|^\W*(…|\.\.\.)\s*more|მეტ|სრულად|ვრცლად|გაშალ|ещё|еще|подробнее|показать/i;
    var revealRoots = null;

    /** Regions behind collapsed expanders, found once per extraction. */
    function findExpanderTargets() {
      var roots = new Set();
      var controls = doc.querySelectorAll('[aria-expanded="false"][aria-controls]');
      for (var i = 0; i < controls.length && i < 500; i++) {
        var c = controls[i];
        var label = collapseSpace(attr(c, 'aria-label') || c.textContent || '').trim();
        if (!label || label.length > 40 || !EXPANDER_LABEL.test(label)) continue;
        var ids = (attr(c, 'aria-controls') || '').split(/\s+/);
        for (var j = 0; j < ids.length; j++) {
          var target = ids[j] ? doc.getElementById(ids[j]) : null;
          if (target && !target.contains(c)) roots.add(target);
        }
      }
      return roots;
    }

    function isRevealRoot(el) {
      if (attr(el, 'hidden') === 'until-found') return true;
      if (tag(el) === 'details' && !el.open) return true;
      return !!(revealRoots && revealRoots.has(el));
    }

    /**
     * True when `el` is hidden only because a collapsed reveal root above it
     * hides it: every element up to that root has a normal computed style.
     * The summary of a closed <details> is visible anyway, so it never gets here.
     */
    function isCollapsedContent(el) {
      var n = el;
      for (var guard = 0; n && n.nodeType === 1 && guard < 60; guard++) {
        if (isRevealRoot(n)) return true;
        var cs = win.getComputedStyle(n);
        if (cs.display === 'none' || cs.visibility === 'hidden') return false;
        n = n.parentElement;
      }
      return false;
    }

    /** Elements that should never contribute content. */
    function isExcluded(el) {
      var t = tag(el);
      if (SKIP_TAGS[t]) return true;
      if (el.inert) return true;
      if (el.hidden && !isRevealRoot(el)) return true;
      if (attr(el, 'aria-hidden') === 'true') return true;
      var role = (attr(el, 'role') || '').toLowerCase();
      if (role === 'navigation' || role === 'banner' || role === 'contentinfo' ||
          role === 'search' || role === 'menu' || role === 'menubar' || role === 'toolbar' ||
          role === 'dialog' || role === 'alertdialog' || role === 'tooltip') return true;
      if ((t === 'header' || t === 'footer') && !el.closest('article, section, main, aside, blockquote, [role="main"], li, figure, details')) return true;
      var hint = classAndId(el);
      if (HIDDEN_CLASS.test(hint)) return true;
      if (AD_CLASS.test(hint) && t !== 'body' && t !== 'main' && t !== 'article') return true;
      if (CHROME_CLASS.test(hint)) return true;
      // An <aside> that calls itself a sidebar / TOC is navigation, not a callout.
      if (t === 'aside' && NEGATIVE_HINT.test(hint)) return true;
      // Custom elements that are ad placements, surveys or feedback widgets.
      if (t.indexOf('-') !== -1 && NOISE_TAG.test(t)) return true;
      // Language label next to a highlighted <pre> (VitePress `span.lang`, Docusaurus badges).
      if (t === 'span' && /(^|\s)(lang|language-label|code-lang)(\s|$)/.test(hint) && el.parentElement && el.parentElement.querySelector(':scope > pre')) return true;
      if (!isVisible(el) && !isCollapsedContent(el)) return true;
      return false;
    }

    function collapseSpace(s) {
      return s.replace(/[\s ]+/g, ' ');
    }

    function absoluteURL(href) {
      try {
        return new win.URL(href, doc.baseURI).href;
      } catch (e) {
        return null;
      }
    }

    var LINK_SCHEMES = { 'http:': 1, 'https:': 1, 'mailto:': 1 };

    /** Returns a safe absolute URL for a link, or null if its scheme is not allowed. */
    function safeLinkURL(href) {
      if (!href) return null;
      var abs = absoluteURL(href);
      if (!abs) return null;
      var scheme = abs.slice(0, abs.indexOf(':') + 1).toLowerCase();
      return LINK_SCHEMES[scheme] ? abs : null;
    }

    function safeImageURL(src) {
      if (!src) return null;
      var abs = absoluteURL(src);
      if (!abs) return null;
      var lower = abs.toLowerCase();
      if (lower.indexOf('http:') === 0 || lower.indexOf('https:') === 0) return abs;
      if (lower.indexOf('data:image/') === 0 && abs.length < 200000) return abs;
      return null;
    }

    function isExternal(url) {
      try {
        return new win.URL(url).origin !== win.location.origin;
      } catch (e) {
        return true;
      }
    }

    // ---------------------------------------------------------------------------
    // Main content detection
    // ---------------------------------------------------------------------------

    function visibleAll(selector, scope) {
      var list = (scope || doc).querySelectorAll(selector);
      var out = [];
      for (var i = 0; i < list.length; i++) {
        if (!isExcluded(list[i])) out.push(list[i]);
      }
      return out;
    }

    /** Text length without script/style/template payloads (GitHub embeds large JSON blobs in <main>). */
    function textLength(el) {
      var total = (el.textContent || '').replace(/\s+/g, ' ').length;
      var hidden = el.querySelectorAll ? el.querySelectorAll('script, style, template, noscript, textarea') : [];
      for (var i = 0; i < hidden.length; i++) {
        total -= (hidden[i].textContent || '').replace(/\s+/g, ' ').length;
      }
      return Math.max(0, total);
    }

    function linkDensity(el) {
      var total = textLength(el);
      if (total === 0) return 0;
      var links = el.querySelectorAll('a[href]');
      var linkText = 0;
      for (var i = 0; i < links.length; i++) linkText += textLength(links[i]);
      return Math.min(1, linkText / total);
    }

    function findRoot() {
      var body = doc.body;
      if (!body) return { element: doc.documentElement, reason: 'no-body' };

      var root = null;
      var reason = '';
      var mains = visibleAll('main, [role="main"]');
      if (mains.length === 1) { root = mains[0]; reason = 'single-main'; }

      if (!root) {
        var articles = visibleAll('article');
        if (articles.length === 1) { root = articles[0]; reason = 'single-article'; }
        else reason = 'mains:' + mains.length + ',articles:' + articles.length;
      }

      if (!root) {
        root = scoreCandidates();
        reason += root ? ',scored' : ',body';
        if (!root) root = body;
      }

      // If the landmark wraps a single article that holds most of the text, use the article.
      // A content-hinted article (README `markdown-body`, `entry-content`) wins at a lower share.
      var inner = visibleAll('article', root);
      if (inner.length === 1 && inner[0] !== root) {
        var rootText = textLength(root);
        var share = rootText > 0 ? textLength(inner[0]) / rootText : 0;
        if (share >= 0.6 || (share >= 0.3 && POSITIVE_HINT.test(classAndId(inner[0])))) {
          root = inner[0];
          reason += '>article';
        }
      }
      return { element: root, reason: reason };
    }

    /** Readability-style scoring: paragraphs vote for their containers. */
    function scoreCandidates() {
      var scores = new Map();
      var voters = doc.querySelectorAll('p, pre, li, blockquote, h2, h3, dd, td');
      var budget = now() + 150;
      for (var i = 0; i < voters.length; i++) {
        if (now() > budget) break;
        var v = voters[i];
        var len = textLength(v);
        if (len < 25) continue;
        var score = 1 + Math.min(len / 100, 3);
        var parent = v.parentElement;
        if (parent) scores.set(parent, (scores.get(parent) || 0) + score);
        var grand = parent && parent.parentElement;
        if (grand) scores.set(grand, (scores.get(grand) || 0) + score / 2);
      }
      var best = null;
      var bestScore = 0;
      scores.forEach(function (score, el) {
        if (isExcluded(el)) return;
        var hint = classAndId(el);
        var adjusted = score * (1 - linkDensity(el));
        if (POSITIVE_HINT.test(hint)) adjusted += 10;
        if (NEGATIVE_HINT.test(hint)) adjusted -= 15;
        if (adjusted > bestScore) {
          bestScore = adjusted;
          best = el;
        }
      });
      return best;
    }

    // ---------------------------------------------------------------------------
    // Extraction context and limits
    // ---------------------------------------------------------------------------

    function BudgetExceeded(reason) {
      this.reason = reason;
    }

    function Context(start) {
      this.start = start;
      this.blocks = 0;
      this.textChars = 0;
      this.visited = 0;
      this.reasons = [];
      this.truncated = false;
      this.links = [];
      this.images = [];
      this.headings = [];
      this.stats = { paragraphs: 0, headings: 0, code: 0, tables: 0, lists: 0, portals: 0, callouts: 0, figures: 0, revealed: 0 };
    }

    Context.prototype.tick = function () {
      this.visited++;
      if ((this.visited & 31) === 0 && now() - this.start > LIMITS.timeBudgetMs) {
        throw new BudgetExceeded('time-budget');
      }
    };

    Context.prototype.addBlock = function (out, block) {
      if (this.blocks >= LIMITS.maxBlocks) throw new BudgetExceeded('max-blocks');
      this.blocks++;
      out.push(block);
    };

    Context.prototype.addText = function (n) {
      this.textChars += n;
      if (this.textChars > LIMITS.maxTextChars) throw new BudgetExceeded('max-text');
    };

    // ---------------------------------------------------------------------------
    // Inline content
    // ---------------------------------------------------------------------------

    var ANCHOR_LINK_CLASS = /(^|[\s_-])(anchor|headerlink|hash-link|permalink|heading-link|anchor-link|header-anchor)([\s_-]|$)/;
    var ANCHOR_LINK_TEXT = /^[\s#¶§🔗]*$|^permalink/i;
    /** "[edit]" widgets and similar chrome inside headings. */
    var HEADING_NOISE_CLASS = /(^|[\s_-])(mw-editsection|edit-section|editsection|section-edit|heading-actions|headline-actions)([\s_-]|$)/;

    /** A "¶" / "#" permalink next to a heading: dropped entirely. */
    function isHeadingAnchor(a) {
      if (attr(a, 'aria-hidden') === 'true') return true;
      var text = (a.textContent || '').trim();
      if (ANCHOR_LINK_TEXT.test(text)) return true;
      if (ANCHOR_LINK_CLASS.test(classAndId(a)) && text.length <= 2) return true;
      return false;
    }

    /** A heading whose text is itself a link to the same page (DocC, MDN): unwrapped to plain text. */
    function isSelfLink(a) {
      if (ANCHOR_LINK_CLASS.test(classAndId(a))) return true;
      var href = attr(a, 'href') || '';
      if (href.charAt(0) === '#') return true;
      var abs = absoluteURL(href);
      return !!abs && abs.indexOf('#') !== -1 && stripHash(abs) === stripHash(win.location.href);
    }

    /**
     * Collects inline nodes of `el` into `buf`. Block-level children are
     * flattened: a Break is inserted between them (used for table cells and
     * headings; normal containers never call this with block children).
     */
    function collectInlines(el, buf, ctx, opts) {
      opts = opts || {};
      var nodes = childNodesOf(el);
      for (var i = 0; i < nodes.length; i++) {
        var node = nodes[i];
        if (node.nodeType === 3) {
          var text = collapseSpace(node.nodeValue || '');
          if (text) buf.push({ type: 'text', text: text });
          continue;
        }
        if (node.nodeType !== 1) continue;
        ctx.tick();
        var child = node;
        var t = tag(child);
        if (t === 'br') { buf.push({ type: 'break' }); continue; }
        if (isExcluded(child)) continue;
        if (opts.heading && t === 'button') continue;
        if (opts.heading && HEADING_NOISE_CLASS.test(classAndId(child))) continue;
        if (opts.heading && t === 'a') {
          if (isHeadingAnchor(child)) continue;
          if (isSelfLink(child)) { collectInlines(child, buf, ctx, opts); continue; }
        }

        if (t === 'a') {
          var url = safeLinkURL(attr(child, 'href'));
          var inner = [];
          collectInlines(child, inner, ctx, opts);
          var linkText = inlineText(inner).trim();
          if (url && linkText) {
            var ref = refFor(child);
            buf.push({ type: 'link', text: linkText, url: url, ref: ref, external: isExternal(url) });
            ctx.links.push({ text: linkText, url: url, ref: ref, external: isExternal(url), inMain: true });
          } else {
            pushAll(buf, inner);
          }
          continue;
        }
        if (t === 'em' || t === 'i' || t === 'cite' || t === 'dfn' || t === 'q') {
          wrapInlines(child, 'emphasis', buf, ctx, opts);
          continue;
        }
        if (t === 'strong' || t === 'b') {
          wrapInlines(child, 'strong', buf, ctx, opts);
          continue;
        }
        if (t === 'code' || t === 'samp' || t === 'var' || t === 'tt') {
          var codeText = collapseSpace(child.textContent || '');
          if (codeText) buf.push({ type: 'codeSpan', text: codeText });
          continue;
        }
        if (t === 'kbd') {
          var kbdText = collapseSpace(child.textContent || '').trim();
          if (kbdText) buf.push({ type: 'keyboard', text: kbdText });
          continue;
        }
        if (t === 'img') {
          var image = imageFrom(child, ctx);
          if (image && !image.decorative && image.alt) buf.push({ type: 'text', text: image.alt });
          continue;
        }
        if (t === 'svg' || t === 'math' || t === 'picture' && !child.querySelector('img')) {
          var label = attr(child, 'aria-label') || (child.querySelector && child.querySelector('title') ? child.querySelector('title').textContent : '');
          if (label) buf.push({ type: 'text', text: collapseSpace(label) });
          continue;
        }
        if (t === 'input' || t === 'textarea' || t === 'select' || t === 'button' || t === 'iframe' || t === 'video' || t === 'audio' || t === 'canvas' || t === 'object' || t === 'embed') {
          // Interactive content inside inline flow: keep the label text only.
          if (t === 'button') {
            var btn = collapseSpace(child.textContent || '').trim();
            if (btn && !opts.heading) buf.push({ type: 'text', text: btn });
          }
          continue;
        }
        if (INLINE_TAGS[t] || t === 'slot') {
          collectInlines(child, buf, ctx, opts);
          continue;
        }
        // Block-level element inside inline context (table cell, heading, li): flatten with breaks.
        if (buf.length && buf[buf.length - 1].type !== 'break') buf.push({ type: 'break' });
        collectInlines(child, buf, ctx, opts);
        if (buf.length && buf[buf.length - 1].type !== 'break') buf.push({ type: 'break' });
      }
    }

    function wrapInlines(el, type, buf, ctx, opts) {
      var inner = [];
      collectInlines(el, inner, ctx, opts);
      inner = normalizeInlines(inner, true);
      if (inner.length) buf.push({ type: type, inlines: inner });
    }

    function pushAll(target, items) {
      for (var i = 0; i < items.length; i++) target.push(items[i]);
    }

    function inlineText(inlines) {
      var s = '';
      for (var i = 0; i < inlines.length; i++) {
        var n = inlines[i];
        if (n.type === 'text' || n.type === 'link' || n.type === 'codeSpan' || n.type === 'keyboard') s += n.text;
        else if (n.type === 'break') s += ' ';
        else if (n.inlines) s += inlineText(n.inlines);
      }
      return s;
    }

    /** Merges adjacent text, trims edges, removes empties and edge breaks. */
    function normalizeInlines(buf, keepEdgeSpace) {
      var out = [];
      for (var i = 0; i < buf.length; i++) {
        var n = buf[i];
        if (n.type === 'text') {
          if (out.length && out[out.length - 1].type === 'text') {
            out[out.length - 1] = { type: 'text', text: collapseSpace(out[out.length - 1].text + n.text) };
          } else {
            out.push({ type: 'text', text: n.text });
          }
        } else {
          out.push(n);
        }
      }
      if (!keepEdgeSpace) {
        while (out.length && out[0].type === 'break') out.shift();
        while (out.length && out[out.length - 1].type === 'break') out.pop();
        if (out.length && out[0].type === 'text') out[0] = { type: 'text', text: out[0].text.replace(/^\s+/, '') };
        if (out.length && out[out.length - 1].type === 'text') {
          out[out.length - 1] = { type: 'text', text: out[out.length - 1].text.replace(/\s+$/, '') };
        }
      }
      return out.filter(function (n) { return n.type !== 'text' || n.text.length > 0; });
    }

    // ---------------------------------------------------------------------------
    // Block content
    // ---------------------------------------------------------------------------

    /** Children including open shadow roots and assigned slot nodes. */
    function childNodesOf(el) {
      if (el.shadowRoot && el.shadowRoot.childNodes.length) {
        return Array.prototype.slice.call(el.shadowRoot.childNodes);
      }
      if (tag(el) === 'slot' && el.assignedNodes) {
        var assigned = el.assignedNodes({ flatten: true });
        if (assigned.length) return assigned;
      }
      return Array.prototype.slice.call(el.childNodes);
    }

    function flushInlines(buf, out, ctx) {
      var inl = normalizeInlines(buf, false);
      buf.length = 0;
      if (!inl.length) return;
      var text = inlineText(inl);
      if (!text.trim()) return;
      ctx.addText(text.length);
      ctx.stats.paragraphs++;
      ctx.addBlock(out, { type: 'paragraph', inlines: inl });
    }

    /** Walks the children of a container and appends blocks to `out`. */
    function walkChildren(el, out, ctx) {
      var buf = [];
      var nodes = childNodesOf(el);
      for (var i = 0; i < nodes.length; i++) {
        var node = nodes[i];
        if (node.nodeType === 3) {
          var text = collapseSpace(node.nodeValue || '');
          if (text) buf.push({ type: 'text', text: text });
          continue;
        }
        if (node.nodeType !== 1) continue;
        handleElement(node, out, buf, ctx);
      }
      flushInlines(buf, out, ctx);
    }

    /** Whole class tokens that mark an admonition (`user-info`, `notes-list` do not count). */
    var CALLOUT_TOKEN = /^(admonition|callout|notecard|custom-block|alert|note|warning|caution|danger|tip|hint|important|attention|seealso|theme-admonition|(admonition|alert|callout|custom-block|notecard)-[\w-]+)$/;
    var CALLOUT_CLASS = {
      test: function (hint) {
        var tokens = hint.split(/\s+/);
        for (var i = 0; i < tokens.length; i++) if (CALLOUT_TOKEN.test(tokens[i])) return true;
        return false;
      }
    };
    var CALLOUT_VARIANT = [
      [/(^|[\s_-])(danger|error|critical)([\s_-]|$)/, 'danger'],
      [/(^|[\s_-])(warning|caution|attention|important|deprecated|alert-warning)([\s_-]|$)/, 'warning'],
      [/(^|[\s_-])(tip|hint|success|experimental|seealso)([\s_-]|$)/, 'tip']
    ];

    function calloutVariant(hint) {
      for (var i = 0; i < CALLOUT_VARIANT.length; i++) {
        if (CALLOUT_VARIANT[i][0].test(hint)) return CALLOUT_VARIANT[i][1];
      }
      return 'note';
    }

    function handleElement(el, out, buf, ctx) {
      ctx.tick();
      if (isExcluded(el)) return;
      var t = tag(el);
      if (t !== 'details' && isRevealRoot(el)) ctx.stats.revealed++;
      var role = (attr(el, 'role') || '').toLowerCase();

      if (t === 'br') { buf.push({ type: 'break' }); return; }

      if (INLINE_TAGS[t] || t === 'img' && isInlineImage(el) || t === 'slot') {
        collectInlines(wrapSingle(el), buf, ctx);
        return;
      }

      // Everything below is block-level: flush pending inline text first.
      flushInlines(buf, out, ctx);

      if (/^h[1-6]$/.test(t) || (role === 'heading' && attr(el, 'aria-level'))) {
        var level = /^h[1-6]$/.test(t) ? parseInt(t.charAt(1), 10) : (parseInt(attr(el, 'aria-level'), 10) || 2);
        headingBlock(el, out, ctx, Math.min(6, Math.max(1, level)));
        return;
      }
      if (t === 'p') {
        var pBuf = [];
        collectInlines(el, pBuf, ctx);
        flushInlines(pBuf, out, ctx);
        return;
      }
      if (t === 'ul' || t === 'ol' || role === 'list') { listBlock(el, out, ctx); return; }
      if (t === 'pre') { codeBlock(el, out, ctx); return; }
      if (t === 'blockquote') {
        var qBlocks = [];
        walkChildren(el, qBlocks, ctx);
        if (qBlocks.length) ctx.addBlock(out, { type: 'quote', blocks: qBlocks });
        return;
      }
      if (t === 'table') { tableBlock(el, out, ctx); return; }
      if (t === 'figure') { figureBlock(el, out, ctx); return; }
      if (t === 'img' || t === 'picture') {
        var img = t === 'img' ? el : el.querySelector('img');
        if (img) {
          var image = imageFrom(img, ctx);
          if (image && !image.decorative) {
            ctx.stats.figures++;
            ctx.addBlock(out, { type: 'figure', image: image, caption: null });
          }
        }
        return;
      }
      if (t === 'dl') { definitionBlock(el, out, ctx); return; }
      if (t === 'hr') { ctx.addBlock(out, { type: 'divider' }); return; }
      if (t === 'iframe' && isAdFrame(el)) return;
      if (t === 'iframe' || t === 'video' || t === 'audio' || t === 'canvas' || t === 'object' || t === 'embed') {
        portalBlock(el, out, ctx, t === 'iframe' || t === 'object' || t === 'embed' ? 'embed' : 'media', mediaLabel(el, t));
        return;
      }
      if (t === 'svg') {
        var rect = el.getBoundingClientRect();
        if (rect.width >= 100 && rect.height >= 100) {
          portalBlock(el, out, ctx, 'media', 'SVG graphic' + labelSuffix(attr(el, 'aria-label')));
        }
        return;
      }
      if (t === 'math') { portalBlock(el, out, ctx, 'unsupported', 'Math'); return; }
      if (t === 'form' || role === 'form') {
        portalBlock(el, out, ctx, 'form', 'Form' + labelSuffix(formLabel(el)));
        return;
      }
      if (t === 'input' || t === 'textarea' || t === 'select') {
        var inputType = (attr(el, 'type') || 'text').toLowerCase();
        // Hidden inputs and loose radio/checkbox controls (CSS-only tabs, toggles) are not content.
        if (t === 'input' && (inputType === 'hidden' || inputType === 'radio' || inputType === 'checkbox')) return;
        portalBlock(el, out, ctx, 'form', (t === 'select' ? 'Selector' : 'Input field') + labelSuffix(formLabel(el)));
        return;
      }
      if (t === 'button') {
        // Standalone buttons (copy, toggle, "edit on GitHub") are noise in a reader; skipped.
        return;
      }
      if (role === 'tablist') {
        var tabs = el.querySelectorAll('[role="tab"]');
        var names = [];
        for (var i = 0; i < tabs.length; i++) {
          var name = collapseSpace(tabs[i].textContent || '').trim();
          if (name) names.push(attr(tabs[i], 'aria-selected') === 'true' ? name + ' (shown)' : name);
        }
        portalBlock(el, out, ctx, 'interactive', 'Tabs: ' + (names.join(' · ') || 'unnamed'));
        return;
      }
      // CSS-only tabs (VitePress code groups): radio inputs + labels in one container.
      var radioTabs = radioTabLabels(el);
      if (radioTabs) {
        portalBlock(el, out, ctx, 'interactive', 'Tabs: ' + radioTabs.join(' · '));
        return;
      }
      if (role === 'tabpanel' && attr(el, 'aria-hidden') === 'true') return;
      if (t === 'aside' || role === 'note' || ((t === 'div' || t === 'section') && CALLOUT_CLASS.test(classAndId(el)))) {
        var cBlocks = [];
        walkChildren(el, cBlocks, ctx);
        var labelWord = dropRedundantCalloutLabel(cBlocks);
        if (!cBlocks.length) return;
        // A bare <aside> holding one short line (post metadata like "edited …") is not a callout.
        if (t === 'aside' && role !== 'note' && !CALLOUT_CLASS.test(classAndId(el)) && isShortMetadata(cBlocks)) {
          for (var b = 0; b < cBlocks.length; b++) { ctx.blocks--; ctx.addBlock(out, cBlocks[b]); }
          return;
        }
        ctx.stats.callouts++;
        var variant = labelWord ? calloutVariant(labelWord) : calloutVariant(classAndId(el));
        ctx.addBlock(out, { type: 'callout', variant: variant, blocks: cBlocks });
        return;
      }
      if (t === 'details') {
        var summary = el.querySelector(':scope > summary');
        if (summary) {
          var sBuf = [];
          collectInlines(summary, sBuf, ctx);
          var sInl = normalizeInlines(sBuf, false);
          if (sInl.length) {
            ctx.stats.paragraphs++;
            ctx.addBlock(out, { type: 'paragraph', inlines: [{ type: 'strong', inlines: sInl }] });
          }
        }
        // A closed <details> is read like an open one: its body is in the DOM (D3a).
        if (!el.open) ctx.stats.revealed++;
        var dNodes = childNodesOf(el);
        var dBuf = [];
        for (var j = 0; j < dNodes.length; j++) {
          var dn = dNodes[j];
          if (dn === summary) continue;
          if (dn.nodeType === 3) {
            var dt = collapseSpace(dn.nodeValue || '');
            if (dt) dBuf.push({ type: 'text', text: dt });
          } else if (dn.nodeType === 1) {
            handleElement(dn, out, dBuf, ctx);
          }
        }
        flushInlines(dBuf, out, ctx);
        return;
      }

      // Custom elements: open shadow roots are walked; empty ones become portals.
      var before = out.length;
      walkChildren(el, out, ctx);
      if (t.indexOf('-') !== -1 && out.length === before) {
        var r = el.getBoundingClientRect();
        if (r.width >= 120 && r.height >= 60) {
          portalBlock(el, out, ctx, 'unsupported', 'Custom element <' + t + '>');
        }
      }
    }

    var CALLOUT_LABEL_TEXT = /^(note|notes|warning|tip|tips|hint|danger|important|caution|attention|info|information)[:.!]?$/i;

    /**
     * DocC/Sphinx/VitePress render the admonition type as a first line ("Note");
     * the lens shows it already. Returns the label word (lowercased) when one was removed.
     */
    function dropRedundantCalloutLabel(blocks) {
      if (blocks.length < 2) return null;
      var first = blocks[0];
      if (first.type !== 'paragraph' && first.type !== 'heading') return null;
      var text = inlineText(first.inlines).trim();
      if (!CALLOUT_LABEL_TEXT.test(text)) return null;
      blocks.shift();
      return text.replace(/[:.!]$/, '').toLowerCase();
    }

    /** True for a list whose every item is a single link and nothing else (breadcrumbs, tag lists). */
    function isLinkOnlyList(block) {
      if (block.type !== 'list' || !block.items.length) return false;
      for (var i = 0; i < block.items.length; i++) {
        var item = block.items[i];
        if (item.length !== 1 || item[0].type !== 'paragraph') return false;
        var inl = item[0].inlines;
        if (inl.length !== 1 || inl[0].type !== 'link') return false;
      }
      return true;
    }

    function isShortMetadata(blocks) {
      if (blocks.length > 2) return false;
      var chars = 0;
      for (var i = 0; i < blocks.length; i++) {
        if (blocks[i].type !== 'paragraph') return false;
        chars += inlineText(blocks[i].inlines).length;
      }
      return chars <= 120;
    }

    function isSingleLinkParagraph(block) {
      return block.type === 'paragraph' && block.inlines.length === 1 && block.inlines[0].type === 'link';
    }

    /** Labels of a radio-button tab strip, or null if `el` is not one. */
    function radioTabLabels(el) {
      var radios = 0;
      var labels = [];
      var children = el.children;
      if (!children || children.length < 4) return null;
      for (var i = 0; i < children.length; i++) {
        var c = children[i];
        var ct = tag(c);
        if (ct === 'input' && (attr(c, 'type') || '').toLowerCase() === 'radio') { radios++; continue; }
        if (ct === 'label') {
          var text = collapseSpace(c.textContent || '').trim();
          var input = c.htmlFor ? doc.getElementById(c.htmlFor) : c.querySelector('input');
          labels.push(input && input.checked ? text + ' (shown)' : text);
          continue;
        }
        return null;
      }
      return radios >= 2 && labels.length >= 2 ? labels : null;
    }

    function wrapSingle(el) {
      // Lets collectInlines treat a single element as the sole child.
      return { childNodes: [el], shadowRoot: null, localName: 'span' };
    }

    function isInlineImage(img) {
      var parent = img.parentElement;
      if (!parent) return false;
      var pt = tag(parent);
      return pt === 'p' || pt === 'a' || pt === 'span' || pt === 'li' || pt === 'td' || pt === 'th' || /^h[1-6]$/.test(pt);
    }

    function labelSuffix(text) {
      var t = collapseSpace(text || '').trim();
      if (!t) return '';
      if (t.length > 80) t = t.slice(0, 77) + '…';
      return ': ' + t;
    }

    /** Ad frames are dropped like ad slots (F4): by their own label or a known ad host. */
    var AD_FRAME_LABEL = /(^|[^a-z])(ads?|advert|advertisement|sponsored)([^a-z]|$)/i;
    var AD_FRAME_HOST = /(^|\.)(doubleclick\.net|googlesyndication\.com|googleadservices\.com|adnxs\.com|amazon-adsystem\.com|taboola\.com|outbrain\.com|dianomi\.com|criteo\.com|adsrvr\.org|moatads\.com|pubmatic\.com|rubiconproject\.com|teads\.tv)$/i;
    function isAdFrame(el) {
      var label = [attr(el, 'title'), attr(el, 'aria-label'), attr(el, 'name'), el.id].join(' ');
      if (AD_FRAME_LABEL.test(label) || /(^|[_-])(google_ads|ad_?frame|ad_?iframe)/i.test(label)) return true;
      var src = attr(el, 'src');
      if (!src) return false;
      try { return AD_FRAME_HOST.test(new win.URL(src, doc.baseURI).hostname); } catch (e) { return false; }
    }

    function mediaLabel(el, t) {
      var label = attr(el, 'title') || attr(el, 'aria-label');
      if (!label && t === 'iframe') {
        var src = attr(el, 'src');
        try { label = src ? new win.URL(src, doc.baseURI).host : ''; } catch (e) { label = ''; }
      }
      var kind = { iframe: 'Embedded frame', video: 'Video', audio: 'Audio', canvas: 'Canvas', object: 'Embedded object', embed: 'Embedded content' }[t] || 'Media';
      return kind + labelSuffix(label);
    }

    function formLabel(el) {
      var label = attr(el, 'aria-label') || attr(el, 'placeholder') || attr(el, 'name') || '';
      if (!label) {
        var legend = el.querySelector && el.querySelector('legend');
        if (legend) label = legend.textContent;
      }
      if (!label && el.id) {
        var lab = doc.querySelector('label[for="' + el.id.replace(/"/g, '\\"') + '"]');
        if (lab) label = lab.textContent;
      }
      if (!label && el.labels && el.labels.length) label = el.labels[0].textContent;
      return label;
    }

    function portalBlock(el, out, ctx, reason, label) {
      ctx.stats.portals++;
      ctx.addBlock(out, { type: 'portal', reason: reason, label: label, ref: refFor(el) });
    }

    // Headings -----------------------------------------------------------------

    function headingBlock(el, out, ctx, level) {
      var buf = [];
      collectInlines(el, buf, ctx, { heading: true });
      var inl = normalizeInlines(buf, false);
      var text = inlineText(inl).trim();
      if (!text) return;
      ctx.addText(text.length);
      var anchor = el.id || null;
      if (!anchor) {
        var a = el.querySelector('a[id], a[name]');
        if (a) anchor = a.id || attr(a, 'name');
      }
      if (!anchor) {
        var section = el.closest('section[id], div[id]');
        if (section && section.firstElementChild === el) anchor = section.id;
      }
      var ref = refFor(el);
      ctx.stats.headings++;
      ctx.headings.push({ level: level, inlines: inl, anchor: anchor, ref: ref });
      ctx.addBlock(out, { type: 'heading', level: level, inlines: inl, anchor: anchor, ref: ref });
    }

    // Lists --------------------------------------------------------------------

    function listBlock(el, out, ctx) {
      var ordered = tag(el) === 'ol';
      var start = ordered && attr(el, 'start') ? parseInt(attr(el, 'start'), 10) : null;
      var items = [];
      var nodes = childNodesOf(el);
      for (var i = 0; i < nodes.length; i++) {
        var li = nodes[i];
        if (li.nodeType !== 1) continue;
        if (isExcluded(li)) continue;
        var lt = tag(li);
        if (lt !== 'li' && attr(li, 'role') !== 'listitem') {
          // Non-li children (wrappers, nested lists): walk into them as an item.
          var wrapped = [];
          handleElement(li, wrapped, [], ctx);
          if (wrapped.length) items.push(wrapped);
          continue;
        }
        var blocks = [];
        walkChildren(li, blocks, ctx);
        if (blocks.length) items.push(blocks);
      }
      if (!items.length) return;
      ctx.stats.lists++;
      ctx.addBlock(out, { type: 'list', ordered: ordered, start: isNaN(start) ? null : start, items: items });
    }

    // Code ---------------------------------------------------------------------

    var GUTTER_CLASS = /(^|[\s_-])(linenos?|line-numbers?|line-numbers-rows|lineno|gutter|hljs-ln-numbers|hljs-ln-n|ln-numbers|line-number|copy|clipboard|copy-button|code-copy|btn)([\s_-]|$)/;
    /** Matched against single class tokens: language-swift, lang-js, highlight-source-swift, highlight-python, brush:js. */
    var LANG_CLASS = /^(?:language|lang|highlight-source|highlight|sourceCode|brush)[-_:]([a-z][\w#+.-]*)$/i;
    var LANG_IGNORE = { text: 1, plain: 1, plaintext: 1, none: 1, 'default': 1, nohighlight: 1, 'no-highlight': 1, hljs: 1, highlight: 1, line: 1, lines: 1, numbers: 1, console: 1, txt: 1 };

    function codeText(pre) {
      var parts = [];
      var chars = 0;
      var truncated = false;
      function walk(node) {
        if (truncated) return;
        if (node.nodeType === 3) {
          var s = node.nodeValue || '';
          if (chars + s.length > LIMITS.maxCodeChars) {
            s = s.slice(0, LIMITS.maxCodeChars - chars);
            truncated = true;
          }
          chars += s.length;
          parts.push(s);
          return;
        }
        if (node.nodeType !== 1) return;
        var t = tag(node);
        if (t === 'br') { parts.push('\n'); return; }
        if (t === 'script' || t === 'style' || t === 'button' || t === 'svg') return;
        if (attr(node, 'aria-hidden') === 'true') return;
        if (GUTTER_CLASS.test(classAndId(node))) return;
        var children = node.shadowRoot ? node.shadowRoot.childNodes : node.childNodes;
        for (var i = 0; i < children.length; i++) walk(children[i]);
        if (t === 'div' && node.nextSibling && !/\n$/.test(parts[parts.length - 1] || '')) parts.push('\n');
      }
      walk(pre);
      var text = parts.join('').replace(/\n$/, '');
      return { text: text, truncated: truncated };
    }

    function codeLanguage(pre) {
      var candidates = [pre];
      var code = pre.querySelector(':scope > code, :scope > span > code');
      if (code) candidates.unshift(code);
      var ancestor = pre.parentElement;
      for (var i = 0; i < 3 && ancestor; i++) {
        candidates.push(ancestor);
        ancestor = ancestor.parentElement;
      }
      for (var j = 0; j < candidates.length; j++) {
        var el = candidates[j];
        var dataLang = attr(el, 'data-lang') || attr(el, 'data-language') || attr(el, 'data-syntax') || attr(el, 'lang-name');
        if (dataLang && !LANG_IGNORE[dataLang.toLowerCase()]) return dataLang.toLowerCase();
        var cls = typeof el.className === 'string' ? el.className : '';
        var tokens = cls.split(/\s+/);
        for (var k = 0; k < tokens.length; k++) {
          var m = LANG_CLASS.exec(tokens[k]);
          if (m && !LANG_IGNORE[m[1].toLowerCase()]) return m[1].toLowerCase();
        }
      }
      return null;
    }

    function codeBlock(pre, out, ctx) {
      var result = codeText(pre);
      if (!result.text.trim()) return;
      ctx.addText(result.text.length);
      ctx.stats.code++;
      if (result.truncated) addReason(ctx, 'code-block-truncated');
      ctx.addBlock(out, { type: 'code', text: result.text, lang: codeLanguage(pre), ref: refFor(pre), truncated: result.truncated });
    }

    function addReason(ctx, reason) {
      if (ctx.reasons.indexOf(reason) === -1) ctx.reasons.push(reason);
    }

    // Tables -------------------------------------------------------------------

    function tableBlock(table, out, ctx) {
      var hint = classAndId(table);
      // Code in cells (Pygments line-number tables) is never a data table.
      // Nested tables are allowed: their content is flattened into the cell text.
      if (table.querySelector('pre') || /highlight/.test(hint)) {
        flattenTable(table, out, ctx);
        return;
      }
      var role = (attr(table, 'role') || '').toLowerCase();
      var semantic = !!(table.tHead || table.caption || table.querySelector('th') || role === 'table' || role === 'grid');
      if (!semantic || role === 'presentation' || role === 'none') {
        flattenTable(table, out, ctx);
        return;
      }
      var rows = [];
      for (var r = 0; r < table.rows.length; r++) {
        if (!isExcluded(table.rows[r])) rows.push(table.rows[r]);
      }
      if (!rows.length) return;

      var colCount = -1;
      for (var i = 0; i < rows.length; i++) {
        var count = 0;
        for (var c = 0; c < rows[i].cells.length; c++) count += Math.max(1, rows[i].cells[c].colSpan || 1);
        if (colCount === -1) colCount = count;
        else if (count !== colCount && !hasRowSpanAbove(rows, i)) {
          flattenTable(table, out, ctx);
          return;
        }
      }

      var head = [];
      var body = [];
      var truncatedRows = false;
      for (var k = 0; k < rows.length; k++) {
        if (k >= LIMITS.maxTableRows) { truncatedRows = true; break; }
        var row = rows[k];
        var cells = [];
        for (var m = 0; m < row.cells.length; m++) {
          var cell = row.cells[m];
          var buf = [];
          collectInlines(cell, buf, ctx);
          var inl = normalizeInlines(buf, false);
          ctx.addText(inlineText(inl).length);
          var cellOut = { inlines: inl, header: tag(cell) === 'th' };
          if (cell.colSpan > 1) cellOut.colspan = cell.colSpan;
          if (cell.rowSpan > 1) cellOut.rowspan = cell.rowSpan;
          cells.push(cellOut);
        }
        var inHead = (row.parentElement && tag(row.parentElement) === 'thead') ||
          (k === 0 && !head.length && !body.length && cells.length && cells.every(function (x) { return x.header; }));
        (inHead ? head : body).push(cells);
      }
      if (truncatedRows) addReason(ctx, 'table-rows-truncated');
      var caption = table.caption ? collapseSpace(table.caption.textContent || '').trim() : null;
      ctx.stats.tables++;
      ctx.addBlock(out, { type: 'table', caption: caption || null, head: head, rows: body, ref: refFor(table) });
    }

    function hasRowSpanAbove(rows, index) {
      for (var i = Math.max(0, index - 5); i < index; i++) {
        for (var c = 0; c < rows[i].cells.length; c++) {
          if ((rows[i].cells[c].rowSpan || 1) > 1) return true;
        }
      }
      return false;
    }

    function flattenTable(table, out, ctx) {
      var rows = table.rows;
      for (var r = 0; r < rows.length; r++) {
        if (isExcluded(rows[r])) continue;
        for (var c = 0; c < rows[r].cells.length; c++) {
          var cell = rows[r].cells[c];
          if (isExcluded(cell)) continue;
          if (GUTTER_CLASS.test(classAndId(cell))) continue;
          walkChildren(cell, out, ctx);
        }
      }
    }

    // Figures and images -------------------------------------------------------

    function figureBlock(fig, out, ctx) {
      var img = fig.querySelector('img');
      var captionEl = fig.querySelector(':scope > figcaption') || fig.querySelector('figcaption');
      var caption = null;
      if (captionEl) {
        var cBuf = [];
        collectInlines(captionEl, cBuf, ctx);
        caption = normalizeInlines(cBuf, false);
        if (!caption.length) caption = null;
      }
      if (img) {
        var image = imageFrom(img, ctx);
        if (image && !image.decorative) {
          ctx.stats.figures++;
          ctx.addBlock(out, { type: 'figure', image: image, caption: caption });
          return;
        }
      }
      // A figure without a usable image: code figure, table figure, etc.
      var nodes = childNodesOf(fig);
      var buf = [];
      for (var i = 0; i < nodes.length; i++) {
        var n = nodes[i];
        if (n === captionEl) continue;
        if (n.nodeType === 3) {
          var text = collapseSpace(n.nodeValue || '');
          if (text) buf.push({ type: 'text', text: text });
        } else if (n.nodeType === 1) {
          handleElement(n, out, buf, ctx);
        }
      }
      flushInlines(buf, out, ctx);
      if (caption) {
        ctx.stats.paragraphs++;
        ctx.addBlock(out, { type: 'paragraph', inlines: [{ type: 'emphasis', inlines: caption }] });
      }
    }

    function imageFrom(img, ctx) {
      var src = img.currentSrc || attr(img, 'src') || attr(img, 'data-src') || attr(img, 'data-lazy-src') || largestSrcset(attr(img, 'srcset') || attr(img, 'data-srcset'));
      var url = safeImageURL(src);
      if (!url) return null;
      var alt = img.hasAttribute('alt') ? attr(img, 'alt') : null;
      var role = (attr(img, 'role') || '').toLowerCase();
      var rect = img.getBoundingClientRect();
      var width = rect.width || img.naturalWidth || parseInt(attr(img, 'width'), 10) || null;
      var height = rect.height || img.naturalHeight || parseInt(attr(img, 'height'), 10) || null;
      var tiny = (width !== null && width < 24) || (height !== null && height < 24);
      var decorative = alt === '' || role === 'presentation' || role === 'none' || tiny;
      var image = {
        src: url,
        alt: alt || null,
        width: width ? Math.round(width) : null,
        height: height ? Math.round(height) : null,
        ref: refFor(img),
        decorative: decorative
      };
      ctx.images.push(image);
      return image;
    }

    function largestSrcset(srcset) {
      if (!srcset) return null;
      var best = null;
      var bestSize = -1;
      var parts = srcset.split(',');
      for (var i = 0; i < parts.length; i++) {
        var piece = parts[i].trim().split(/\s+/);
        if (!piece[0]) continue;
        var size = piece[1] ? parseFloat(piece[1]) : 1;
        if (size > bestSize) { bestSize = size; best = piece[0]; }
      }
      return best;
    }

    // Definition lists ---------------------------------------------------------

    function definitionBlock(dl, out, ctx) {
      var items = [];
      var current = null;
      function visit(container) {
        var nodes = childNodesOf(container);
        for (var i = 0; i < nodes.length; i++) {
          var n = nodes[i];
          if (n.nodeType !== 1 || isExcluded(n)) continue;
          var t = tag(n);
          if (t === 'dt') {
            var buf = [];
            collectInlines(n, buf, ctx);
            var term = normalizeInlines(buf, false);
            current = { term: term, details: [] };
            items.push(current);
            ctx.addText(inlineText(term).length);
          } else if (t === 'dd') {
            if (!current) { current = { term: [], details: [] }; items.push(current); }
            walkChildren(n, current.details, ctx);
          } else if (t === 'div') {
            visit(n);
          }
        }
      }
      visit(dl);
      items = items.filter(function (it) { return it.term.length || it.details.length; });
      if (!items.length) return;
      ctx.addBlock(out, { type: 'definition', items: items });
    }

    // ---------------------------------------------------------------------------
    // Outline (derived from headings, levels normalized)
    // ---------------------------------------------------------------------------

    function buildOutline(headings) {
      var root = { children: [], level: 0 };
      var stack = [root];
      for (var i = 0; i < headings.length; i++) {
        var h = headings[i];
        var parent = stack[stack.length - 1];
        while (stack.length > 1 && stack[stack.length - 1].level >= h.level) {
          stack.pop();
        }
        parent = stack[stack.length - 1];
        var level = Math.min(h.level, parent.level + 1);
        var section = { heading: h.inlines, level: level, anchor: h.anchor, ref: h.ref, children: [] };
        parent.children.push(section);
        stack.push(section);
      }
      return root.children;
    }


    // ---------------------------------------------------------------------------
    // Video subject (kinds-first: schema.org VideoObject, Open Graph, <video>)
    // ---------------------------------------------------------------------------

    /** Flattened JSON-LD nodes (handles @graph and arrays). */
    function jsonLdNodes() {
      var nodes = [];
      function walk(n, depth) {
        if (!n || depth > 5) return;
        if (Array.isArray(n)) { for (var i = 0; i < n.length; i++) walk(n[i], depth + 1); return; }
        if (typeof n !== 'object') return;
        if (n['@type']) nodes.push(n);
        if (n['@graph']) walk(n['@graph'], depth + 1);
        if (n.mainEntity) walk(n.mainEntity, depth + 1);
        if (n.video) walk(n.video, depth + 1);
      }
      var scripts = doc.querySelectorAll('script[type="application/ld+json"]');
      for (var i = 0; i < scripts.length && i < 12; i++) {
        try { walk(JSON.parse(scripts[i].textContent || ''), 0); } catch (e) { /* malformed JSON-LD */ }
      }
      return nodes;
    }

    function hasType(node, re) {
      var t = node['@type'];
      if (typeof t === 'string') return re.test(t);
      if (Array.isArray(t)) { for (var i = 0; i < t.length; i++) if (re.test(String(t[i]))) return true; }
      return false;
    }

    function metaProperty(name) {
      var el = doc.querySelector('meta[property="' + name + '"], meta[name="' + name + '"]');
      var c = el ? el.getAttribute('content') : null;
      return c ? c.trim() : null;
    }

    function firstString(v) {
      if (!v) return null;
      if (typeof v === 'string') return v;
      if (Array.isArray(v)) return firstString(v[0]);
      if (typeof v === 'object') return firstString(v.url || v.contentUrl || v.name || v['@id']);
      return null;
    }

    /** ISO 8601 duration ("PT1H2M3S") or plain seconds → seconds. */
    function parseDuration(v) {
      if (v === null || v === undefined) return null;
      if (typeof v === 'number') return isFinite(v) && v > 0 ? v : null;
      var s = String(v).trim();
      if (/^\d+(\.\d+)?$/.test(s)) return parseFloat(s);
      var m = /^P(?:(\d+)D)?T?(?:(\d+)H)?(?:(\d+)M)?(?:(\d+(?:\.\d+)?)S)?$/i.exec(s);
      if (!m) return null;
      var total = (parseInt(m[1] || 0, 10) * 86400) + (parseInt(m[2] || 0, 10) * 3600) + (parseInt(m[3] || 0, 10) * 60) + parseFloat(m[4] || 0);
      return total > 0 ? total : null;
    }

    /** "1:02:03" / "02:03" / "2:03" → seconds. */
    function parseClock(s) {
      var parts = s.split(':');
      if (parts.length < 2 || parts.length > 3) return null;
      var total = 0;
      for (var i = 0; i < parts.length; i++) {
        if (!/^\d{1,2}$/.test(parts[i])) return null;
        total = total * 60 + parseInt(parts[i], 10);
      }
      return total;
    }

    // "0:00 - Introduction", "1:02:03 Title", "[03:15] Intro". The timestamp must be
    // followed by a space or a separator ("10:34Big Buck…" is a thumbnail badge, not a chapter).
    var CHAPTER_LINE = /^\s*[\[(]?((?:\d{1,2}:)?\d{1,2}:\d{2})[\])]?(?:\s+[-–—:|•·]?\s*|\s*[-–—|•·]\s*)(\S.{0,99})$/;

    /** "/watch?v=ID" and "/path" identity of a URL, ignoring time parameters. */
    function videoIdentity(href) {
      try {
        var u = new win.URL(href, doc.baseURI);
        var v = u.searchParams.get('v') || '';
        return u.host + u.pathname + (v ? '?v=' + v : '');
      } catch (e) { return href; }
    }

    var TIMESTAMP_START = /^\s*[\[(]?((?:\d{1,2}:)?\d{1,2}:\d{2})[\])]?/;
    var CHAPTER_EXCLUDE = '[class*="player" i], [class*="control" i], [class*="time-display" i], [class*="duration" i], [class*="badge" i], [class*="overlay" i], [id*="transcript" i], [class*="transcript" i], [aria-hidden="true"], video';
    var CHAPTER_CONTAINER = 'section, article, aside, [id*="description" i], [class*="description" i]';

    /** True if `el` or one of its next `levels` ancestors (below <body>) matches. */
    function nearAncestorMatches(el, selector, levels) {
      var cur = el;
      for (var i = 0; cur && i <= levels; i++) {
        if (cur === doc.body || cur === doc.documentElement) return false;
        if (cur.matches && cur.matches(selector)) return true;
        cur = cur.parentElement;
      }
      return false;
    }

    /** Text that continues the same visual line after `node` (following text nodes, up to a newline). */
    function lineAfter(node, limit) {
      var out = '';
      var walker = doc.createTreeWalker(doc.body, 4 /* SHOW_TEXT */);
      walker.currentNode = node;
      var steps = 0;
      var next;
      while ((next = walker.nextNode()) && steps++ < 8 && out.length < limit) {
        var t = next.nodeValue || '';
        if (TIMESTAMP_START.test(t)) break;      // the next chapter starts
        var nl = t.indexOf('\n');
        if (nl !== -1) { out += t.slice(0, nl); break; }
        out += t;
      }
      return out;
    }

    /**
     * Chapter lines ("0:00 - Introduction") in the page text. Works on text
     * nodes, so a timestamp link followed by its title in another element
     * (YouTube descriptions, WWDC lists) still reads as one line. Lines are
     * grouped by their list/section container; the largest group wins, so a
     * chapter list beats scattered timestamps. Timestamps inside links to
     * another video (recommendation thumbnails) are ignored.
     */
    var chapterDebug = null;
    function debugChapters(duration) {
      chapterDebug = [];
      var result = domChapters(duration);
      var out = { result: result.length, log: chapterDebug.filter(function (l) { return l.indexOf('group') === 0; }).slice(0, 30) };
      chapterDebug = null;
      return out;
    }

    function domChapters(duration) {
      if (!doc.body) return [];
      var here = videoIdentity(win.location.href);
      var groups = new Map();
      var walker = doc.createTreeWalker(doc.body, 4 /* SHOW_TEXT */);
      var budget = now() + 150;
      var node;
      var visited = 0;
      while ((node = walker.nextNode())) {
        if ((++visited & 255) === 0 && now() > budget) break;
        var value = node.nodeValue || '';
        if (value.indexOf(':') === -1) continue;
        var parent = node.parentElement;
        if (!parent || /^(script|style|noscript|template)$/.test(tag(parent))) continue;
        var link = parent.closest('a[href]');
        if (link && videoIdentity(link.getAttribute('href')) !== here) continue;
        // Player chrome ("0:02 / 10:34"), duration badges and transcripts are not chapter lists.
        if (nearAncestorMatches(parent, CHAPTER_EXCLUDE, 6)) continue;

        var segments = value.split('\n');
        for (var k = 0; k < segments.length; k++) {
          var m = TIMESTAMP_START.exec(segments[k]);
          if (!m) continue;
          if (chapterDebug) chapterDebug.push('seen ' + JSON.stringify(segments[k].slice(0, 30)));
          var rest = segments[k].slice(m[0].length);
          var wholeNode = segments.length === 1 && !rest.trim();
          if (k === segments.length - 1) rest += lineAfter(node, 120);
          // A timestamp glued to the next word ("10:34Big Buck…") is a badge, not a chapter.
          if (!wholeNode && !/^(\s+|\s*[-–—:|•·\])])/.test(rest)) continue;
          // "(0:00) Intro": the closing bracket may sit in the following text node.
          var title = collapseSpace(rest.replace(/^\s*[\])]?\s*[-–—:|•·]?\s*/, '')).trim();
          if (chapterDebug) chapterDebug.push('  rest ' + JSON.stringify(rest.slice(0, 40)) + ' title ' + JSON.stringify(title.slice(0, 30)));
          if (title.length > 100) title = title.slice(0, 100);
          var time = parseClock(m[1]);
          if (time === null || !title || /\d{1,2}:\d{2}/.test(title)) continue;
          if (!/[^\s\d\W]/.test(title) && !/\p{L}/u.test(title)) continue; // needs a letter
          if (duration && time > duration + 1) continue;
          // Group by the list the line sits in; an item never groups with itself.
          var container = parent.closest('ul, ol, dl, table') || parent.closest(CHAPTER_CONTAINER) ||
            parent.closest('p, div') || parent;
          if (!groups.has(container)) groups.set(container, []);
          groups.get(container).push({ time: time, title: title });
        }
      }

      // Each container is a candidate list; the best *valid* one wins (starts near 0:00,
      // at least two entries). Containers that call themselves "chapter…" are preferred.
      var best = [];
      var bestScore = -1;
      groups.forEach(function (list, container) {
        var seen = {};
        var unique = [];
        for (var i = 0; i < list.length; i++) {
          var key = list[i].time + '|' + list[i].title.toLowerCase();
          if (seen[key]) continue;
          seen[key] = true;
          unique.push(list[i]);
        }
        unique.sort(function (a, b) { return a.time - b.time; });
        var byTime = [];
        for (var n = 0; n < unique.length; n++) {
          var last = byTime[byTime.length - 1];
          if (last && last.time === unique[n].time) {
            if (unique[n].title.length > last.title.length) byTime[byTime.length - 1] = unique[n];
          } else {
            byTime.push(unique[n]);
          }
        }
        if (chapterDebug) chapterDebug.push('group <' + (container && container.localName) + '.' + (container && String(container.className).slice(0, 30)) + '> ' + byTime.length + ' first ' + (byTime[0] && byTime[0].time));
        if (byTime.length < 2 || byTime[0].time > 15) return;
        var hint = container && nearAncestorMatches(container, '[class*="chapter" i], [id*="chapter" i]', 2) ? 1000 : 0;
        var score = byTime.length + hint;
        if (score > bestScore) { bestScore = score; best = byTime; }
      });
      return best;
    }

    function ldChapters(vo) {
      var parts = vo && vo.hasPart;
      if (!parts) return [];
      if (!Array.isArray(parts)) parts = [parts];
      var out = [];
      for (var i = 0; i < parts.length; i++) {
        var p = parts[i];
        if (!p || typeof p !== 'object') continue;
        var t = typeof p.startOffset === 'number' ? p.startOffset : parseFloat(p.startOffset);
        if (isNaN(t) || !p.name) continue;
        out.push({ time: t, title: collapseSpace(String(p.name)).trim() });
      }
      out.sort(function (a, b) { return a.time - b.time; });
      return out;
    }

    /** Transcript text already in the DOM (no clicking). */
    function domTranscript() {
      var containers = doc.querySelectorAll('[id*="transcript" i], [class*="transcript" i], [data-testid*="transcript" i]');
      var best = null;
      var bestLen = 0;
      for (var i = 0; i < containers.length; i++) {
        var len = textLength(containers[i]);
        if (len > bestLen && len >= 400) { best = containers[i]; bestLen = len; }
      }
      if (!best) return [];
      var lines = [];
      var chars = 0;
      var pendingTime = null;
      var items = best.querySelectorAll('p, li, span, [data-start], [data-time], [data-timestamp]');
      if (!items.length) items = [best];
      for (var j = 0; j < items.length && lines.length < 4000; j++) {
        var el = items[j];
        if (el.querySelector && el.querySelector('p, li, span') && items.length > 1) continue; // only leaves
        var text = collapseSpace(el.textContent || '').trim();
        if (!text) continue;
        var time = null;
        var onlyClock = /^((?:\d{1,2}:)?\d{1,2}:\d{2})$/.exec(text);
        if (onlyClock) { pendingTime = parseClock(onlyClock[1]); continue; }
        var attrTime = attr(el, 'data-start') || attr(el, 'data-time') || attr(el, 'data-timestamp');
        if (attrTime && !isNaN(parseFloat(attrTime))) {
          time = parseFloat(attrTime);
          if (time > 100000) time = time / 1000; // milliseconds
        } else {
          var m = /^((?:\d{1,2}:)?\d{1,2}:\d{2})\s+(.*)$/.exec(text);
          if (m) { time = parseClock(m[1]); text = m[2]; }
        }
        if (time === null && pendingTime !== null) time = pendingTime;
        pendingTime = null;
        chars += text.length;
        if (chars > 200000) break;
        lines.push({ time: time, text: text });
      }
      return lines;
    }

    function safeHTTPS(url) {
      var abs = safeLinkURL(url);
      return abs && abs.indexOf('https:') === 0 ? abs : null;
    }

    function isDirectMedia(url, type) {
      if (!url) return false;
      var t = (type || '').toLowerCase();
      if (/^video\//.test(t) || /mpegurl/.test(t)) return true;
      return /\.(m3u8|mp4|m4v|mov|webm)(\?|#|$)/i.test(url);
    }

    /**
     * The page's main video, if it has one. Combines what the page publishes
     * (JSON-LD VideoObject, Open Graph video, Twitter player card) with the
     * dominant <video> element. Never fetches anything.
     */
    function extractVideo() {
      var nodes = jsonLdNodes();
      var vo = null;
      var videoObjects = 0;
      for (var i = 0; i < nodes.length; i++) {
        if (hasType(nodes[i], /VideoObject/)) { if (!vo) vo = nodes[i]; videoObjects++; }
      }
      var ogType = (metaProperty('og:type') || '').toLowerCase();
      var ogVideo = metaProperty('og:video:secure_url') || metaProperty('og:video:url') || metaProperty('og:video');

      // The largest visible <video>, and how many sizable players the page has.
      var videos = doc.querySelectorAll('video');
      var main = null;
      var mainArea = 0;
      var sizable = 0;
      var viewportArea = Math.max(1, win.innerWidth * win.innerHeight);
      for (var v = 0; v < videos.length; v++) {
        var r = videos[v].getBoundingClientRect();
        var area = r.width * r.height;
        if (r.width >= 200 && area >= viewportArea * 0.05) sizable++;
        if (area > mainArea && r.width >= 200) { main = videos[v]; mainArea = area; }
      }
      var large = mainArea >= viewportArea * 0.15;
      var nearTop = !!main && main.getBoundingClientRect().top + win.scrollY < win.innerHeight;
      // The video is the page's subject (F1), not one clip among others on a
      // homepage: the page says so (og:type video.*), or it publishes exactly
      // one video and shows one large player near the top.
      var subjectBy = null;
      if (/^video/.test(ogType)) subjectBy = 'og-type';
      else if (large && nearTop && sizable <= 1 && (videoObjects === 1 || ogVideo)) subjectBy = 'player';
      else if (!main && videoObjects === 1 && ogVideo) subjectBy = 'published';
      var dominant = !!subjectBy;

      // Sources the Reader may play natively.
      var sources = [];
      function addSource(url, type) {
        var safe = safeHTTPS(url);
        if (!safe || !isDirectMedia(safe, type)) return;
        for (var k = 0; k < sources.length; k++) if (sources[k].url === safe) return;
        sources.push({ url: safe, type: type || null });
      }
      if (vo) addSource(firstString(vo.contentUrl), vo.encodingFormat);
      addSource(metaProperty('og:video:secure_url') || metaProperty('og:video_secure_url') || metaProperty('og:video:url') || metaProperty('og:video'), metaProperty('og:video:type'));
      if (main) {
        if (main.currentSrc && !/^blob:/.test(main.currentSrc)) addSource(main.currentSrc, null);
        var srcEls = main.querySelectorAll('source');
        for (var s = 0; s < srcEls.length; s++) addSource(srcEls[s].src, attr(srcEls[s], 'type'));
      }

      // Embed the site itself publishes for third-party players.
      var embed = null;
      if (vo) embed = safeHTTPS(firstString(vo.embedUrl));
      if (!embed) {
        var ogVideoType = (metaProperty('og:video:type') || '').toLowerCase();
        if (ogVideo && (ogVideoType === 'text/html' || /\/embed\/|player\./.test(ogVideo))) embed = safeHTTPS(ogVideo);
      }
      if (!embed) embed = safeHTTPS(metaProperty('twitter:player'));

      var hasSignal = !!vo || dominant || large;
      if (!hasSignal || (!main && !embed && !sources.length)) return null;

      var knownDuration = parseDuration(vo && vo.duration) || parseDuration(metaProperty('og:video:duration')) ||
        (main && isFinite(main.duration) && main.duration > 0 ? main.duration : null);
      var chapters = ldChapters(vo);
      if (!chapters.length) chapters = domChapters(knownDuration);

      var poster = safeImageURL(firstString(vo && vo.thumbnailUrl) || metaProperty('og:image') || (main && main.poster) || '');
      var author = vo && (vo.author || vo.creator || vo.publisher);
      var channel = author ? collapseSpace(String(firstString(author.name ? author.name : author) || '')).trim() : null;
      if (!channel) {
        // Microdata (YouTube): <span itemprop="author"><link itemprop="name" content="…">.
        var authorName = doc.querySelector('[itemprop="author"] [itemprop="name"]');
        if (authorName) channel = collapseSpace(attr(authorName, 'content') || authorName.textContent || '').trim() || null;
      }
      var duration = parseDuration(vo && vo.duration) || parseDuration(metaProperty('og:video:duration')) ||
        (main && isFinite(main.duration) && main.duration > 0 ? main.duration : null);
      var description = (vo && vo.description) || metaProperty('og:description') || null;
      // og:description is often cut at ~160 characters; the page usually has the full text.
      var fuller = domDescription(description);
      if (fuller) description = fuller;

      var provider = null;
      try { provider = embed ? new win.URL(embed).host : win.location.host; } catch (e) { provider = null; }

      return {
        title: stripSiteSuffix(collapseSpace(String((vo && vo.name) || metaProperty('og:title') || doc.title || '')).trim()),
        channel: channel || null,
        published: (vo && (vo.uploadDate || vo.datePublished)) || metaProperty('og:video:release_date') || null,
        duration: duration ? Math.round(duration) : null,
        description: description ? String(description).slice(0, 20000) : null,
        poster: poster,
        directSources: sources,
        embedUrl: embed,
        provider: provider,
        chapters: chapters,
        transcript: domTranscript(),
        dominant: dominant,
        subjectBy: subjectBy,
        ref: main ? refFor(main) : null
      };
    }

    /** "Title - Videos - Apple Developer" → "Title - Videos" when the site name is known. */
    function stripSiteSuffix(title) {
      var site = metaProperty('og:site_name') || metaProperty('application-name');
      if (!site || title.length <= site.length + 3) return title;
      var re = new RegExp('\\s*[-–—|·:]\\s*' + site.replace(/[.*+?^${}()|[\]\\]/g, '\\$&') + '\\s*$', 'i');
      return title.replace(re, '');
    }

    /** The longest description-like block on the page, if it extends `short`. */
    function domDescription(short) {
      var candidates = doc.querySelectorAll('[itemprop="description"], #description, [id*="description" i], [class*="description" i]');
      var best = null;
      var bestLen = short ? short.replace(/[.…\s]+$/, '').length : 0;
      for (var i = 0; i < candidates.length && i < 40; i++) {
        var el = candidates[i];
        if (/^(meta|script|style)$/.test(tag(el))) continue;
        if (nearAncestorMatches(el, 'a[href], [class*="player" i]', 3)) continue;
        // textContent, not innerText: collapsed "…more" text is in the DOM but hidden.
        var text = (el.textContent || '').replace(/[ \t]+/g, ' ').replace(/\n[ \t]+/g, '\n').replace(/\n{3,}/g, '\n\n').trim();
        text = text.replace(/\s*(…\s*more|\.\.\.more|Show less|Show more)\s*$/i, '').trim();
        if (text.length > bestLen + 20 && text.length <= 20000) { best = text; bestLen = text.length; }
      }
      // Only accept it if it starts like the short version (same text, not some other block).
      if (best && short) {
        var head = short.slice(0, 40).replace(/\s+/g, ' ').toLowerCase();
        if (best.replace(/\s+/g, ' ').toLowerCase().indexOf(head.slice(0, 25)) === -1) return null;
      }
      return best;
    }

    /**
     * Where the page's player is, for the Reader's live window: the element's
     * rect in layout-viewport CSS pixels plus the visual viewport (offset and
     * scale reflect WebKit magnification). `center` scrolls it into view first.
     */
    function mediaRect(documentKey, nodeKey, center) {
      var resolved = resolveRef(documentKey, nodeKey);
      if (resolved.error) return { ok: false, reason: resolved.error };
      var el = resolved.element;
      if (center) {
        try { el.scrollIntoView({ block: 'center', inline: 'center', behavior: 'auto' }); } catch (e) { el.scrollIntoView(); }
      }
      var r = el.getBoundingClientRect();
      var vv = win.visualViewport;
      return {
        ok: r.width > 0 && r.height > 0,
        x: r.left, y: r.top, width: r.width, height: r.height,
        viewportLeft: vv ? vv.offsetLeft : 0,
        viewportTop: vv ? vv.offsetTop : 0,
        scale: vv ? vv.scale : 1,
        innerWidth: win.innerWidth, innerHeight: win.innerHeight
      };
    }

    /** Page-media control (play, pause, seek) — the lens drives the page's own <video>. */
    function mediaControl(documentKey, nodeKey, action, value) {
      var resolved = resolveRef(documentKey, nodeKey);
      if (resolved.error) return { ok: false, reason: resolved.error };
      var media = resolved.element;
      if (!media || typeof media.play !== 'function') return { ok: false, reason: 'not-media' };
      try {
        switch (action) {
          case 'play': media.play(); break;
          case 'pause': media.pause(); break;
          case 'toggle': if (media.paused) media.play(); else media.pause(); break;
          case 'seek': media.currentTime = Math.max(0, Number(value) || 0); break;
          case 'skip': media.currentTime = Math.max(0, media.currentTime + (Number(value) || 0)); break;
          case 'state': break;
          default: return { ok: false, reason: 'unknown-action' };
        }
      } catch (e) {
        return { ok: false, reason: String(e && e.message || e) };
      }
      return { ok: true, paused: media.paused, time: media.currentTime, duration: isFinite(media.duration) ? media.duration : null };
    }

    // ---------------------------------------------------------------------------
    // Classification
    // ---------------------------------------------------------------------------

    /**
     * Counts "teasers" (headings or paragraphs whose text is almost all one
     * link: search results, headlines) and "prose" (paragraphs of at least
     * 120 characters that are mostly not links), anywhere in the body.
     */
    function teaserStats(body) {
      var result = { teasers: 0, prose: 0 };
      function inlineLengths(inlines, acc) {
        for (var i = 0; i < inlines.length; i++) {
          var n = inlines[i];
          if (n.type === 'link') { acc.text += n.text.length; acc.link += n.text.length; acc.links++; }
          else if (n.type === 'text' || n.type === 'codeSpan' || n.type === 'keyboard') acc.text += n.text.length;
          else if (n.inlines) inlineLengths(n.inlines, acc);
        }
        return acc;
      }
      function visit(blocks, depth) {
        if (depth > 6) return;
        for (var i = 0; i < blocks.length; i++) {
          var b = blocks[i];
          if (b.type === 'heading' || b.type === 'paragraph') {
            var acc = inlineLengths(b.inlines, { text: 0, link: 0, links: 0 });
            if (acc.text >= 15 && acc.links === 1 && acc.link / acc.text >= 0.8) result.teasers++;
            else if (b.type === 'paragraph' && acc.text >= 120 && acc.link / acc.text < 0.3) result.prose++;
          } else if (b.type === 'list') {
            for (var j = 0; j < b.items.length; j++) visit(b.items[j], depth + 1);
          } else if (b.type === 'quote' || b.type === 'callout') {
            visit(b.blocks, depth + 1);
          }
        }
      }
      visit(body, 0);
      return result;
    }

    function classify(root, ctx, bodyTextChars, video, body) {
      var signals = [];
      var docScore = 0;
      var appScore = 0;

      if (doc.querySelector('main, article, [role="main"]')) { signals.push('landmark:main'); docScore += 1; }
      var jsonLd = jsonLdTypes();
      if (jsonLd.length) { signals.push('jsonld:' + jsonLd.join(',')); docScore += 1.5; }
      if (ctx.stats.headings >= 2) { signals.push('headings:' + ctx.stats.headings); docScore += 1; }
      if (ctx.stats.code > 0) { signals.push('code-blocks:' + ctx.stats.code); docScore += 0.5; }
      if (ctx.stats.paragraphs >= 3) { signals.push('paragraphs:' + ctx.stats.paragraphs); docScore += 0.5; }
      if (bodyTextChars > 1500) { signals.push('text:' + bodyTextChars); docScore += 1; }
      if (bodyTextChars > 5000) docScore += 0.5;
      if (POSITIVE_HINT.test(classAndId(root))) { signals.push('root-hint'); docScore += 0.5; }

      // Strong application signals: an explicit role, a big canvas or a big editor.
      var strongApp = false;
      var roleApp = doc.querySelector('[role="application"]');
      if (roleApp && (roleApp === doc.body || roleApp.getBoundingClientRect().height > win.innerHeight * 0.5)) {
        signals.push('role:application'); appScore += 2; strongApp = true;
      }
      var canvases = doc.querySelectorAll('canvas');
      var viewportArea = Math.max(1, win.innerWidth * win.innerHeight);
      for (var i = 0; i < canvases.length; i++) {
        var r = canvases[i].getBoundingClientRect();
        if (r.width * r.height >= viewportArea * 0.3) { signals.push('canvas:large'); appScore += 2; strongApp = true; break; }
      }
      var editable = doc.querySelectorAll('[contenteditable=""], [contenteditable="true"]');
      for (var j = 0; j < editable.length; j++) {
        var er = editable[j].getBoundingClientRect();
        if (er.width * er.height >= viewportArea * 0.2) { signals.push('contenteditable:large'); appScore += 1.5; strongApp = true; break; }
      }
      // Weak signals: many *visible* form controls, little text.
      var inputList = doc.querySelectorAll('input:not([type="hidden"]), textarea, select');
      var visibleInputs = 0;
      for (var n = 0; n < inputList.length && n < 200; n++) {
        if (isVisible(inputList[n])) visibleInputs++;
      }
      if (visibleInputs >= 8) { signals.push('inputs:' + visibleInputs); appScore += 1; }
      var sparse = bodyTextChars < 400;
      if (sparse) { signals.push('text:sparse'); appScore += 1.5; }

      var density = 0;
      if (ctx.links.length && bodyTextChars > 0) {
        var linkChars = 0;
        for (var k = 0; k < ctx.links.length; k++) linkChars += ctx.links[k].text.length;
        density = linkChars / bodyTextChars;
      }

      var kind = 'unknown';
      // A page whose point is its video (see extractVideo: og:type video.*, or one published, prominent player).
      if (video && video.dominant) {
        signals.push('video' + (video.embedUrl ? ':embed' : '') + (video.directSources.length ? ':direct' : '') + (video.chapters.length ? ':chapters' : '') + ':' + video.subjectBy);
        return { kind: 'video', confidence: 0.9, signals: signals };
      }
      if (video) signals.push('video:inline');

      // Results pages and homepages (F2): many headlines or paragraphs that are
      // just one link, and little prose. Pages with real code (2+ blocks, e.g.
      // DocC topic pages) stay documents; a results page may show one snippet.
      var teasers = teaserStats(body);
      var resultsPattern = teasers.teasers >= 6 && teasers.teasers >= teasers.prose && ctx.stats.code <= 1;
      if (resultsPattern) signals.push('teasers:' + teasers.teasers + '/' + teasers.prose);
      // A document needs some real text (F3): challenge and wall pages have headings but no content.
      var tooShort = bodyTextChars < 500;

      if (strongApp && appScore > docScore) kind = 'application';
      else if (sparse && visibleInputs >= 8 && docScore < 2) kind = 'application';
      else if (resultsPattern && bodyTextChars > 500) kind = 'listing';
      else if (docScore >= 2.5 && density < 0.5 && !tooShort) kind = 'document';
      else if (density >= 0.5 && bodyTextChars > 500) { kind = 'listing'; signals.push('link-density:' + density.toFixed(2)); }
      else if (docScore >= 2.5 && !tooShort) kind = 'document';

      var diff = Math.abs(appScore - docScore);
      var confidence = Math.max(0.3, Math.min(0.95, 0.4 + diff / 6));
      if (kind === 'unknown') confidence = 0.3;

      return { kind: kind, confidence: Math.round(confidence * 100) / 100, signals: signals };
    }

    function jsonLdTypes() {
      var types = [];
      var scripts = doc.querySelectorAll('script[type="application/ld+json"]');
      for (var i = 0; i < scripts.length && i < 10; i++) {
        try {
          var data = JSON.parse(scripts[i].textContent || '');
          collectTypes(data, types, 0);
        } catch (e) { /* ignore malformed JSON-LD */ }
      }
      return types.filter(function (t) { return /Article|BlogPosting|TechArticle|APIReference|HowTo|QAPage|Question|FAQPage/.test(t); });
    }

    function collectTypes(node, types, depth) {
      if (!node || depth > 4) return;
      if (Array.isArray(node)) { node.forEach(function (n) { collectTypes(n, types, depth + 1); }); return; }
      if (typeof node !== 'object') return;
      var t = node['@type'];
      if (typeof t === 'string') types.push(t);
      else if (Array.isArray(t)) t.forEach(function (x) { if (typeof x === 'string') types.push(x); });
      if (node['@graph']) collectTypes(node['@graph'], types, depth + 1);
      if (node.mainEntity) collectTypes(node.mainEntity, types, depth + 1);
    }

    // ---------------------------------------------------------------------------
    // Meta
    // ---------------------------------------------------------------------------

    function metaContent(selector) {
      var el = doc.querySelector(selector);
      var c = el ? el.getAttribute('content') : null;
      return c ? collapseSpace(c).trim() : null;
    }

    function buildMeta(root) {
      var canonical = doc.querySelector('link[rel="canonical"]');
      var canonicalURL = canonical ? safeLinkURL(canonical.getAttribute('href')) : null;
      var lang = doc.documentElement.lang || null;
      var langEl = root.closest ? root.closest('[lang]') : null;
      if (langEl && langEl.lang) lang = langEl.lang;
      var dir = 'ltr';
      if ((doc.documentElement.dir || '').toLowerCase() === 'rtl') dir = 'rtl';
      else {
        try { if (win.getComputedStyle(root).direction === 'rtl') dir = 'rtl'; } catch (e) { /* ignore */ }
      }
      return {
        url: win.location.href,
        canonicalUrl: canonicalURL,
        title: collapseSpace(doc.title || metaContent('meta[property="og:title"]') || '').trim(),
        description: metaContent('meta[name="description"]') || metaContent('meta[property="og:description"]'),
        siteName: metaContent('meta[property="og:site_name"]') || metaContent('meta[name="application-name"]'),
        lang: lang,
        dir: dir
      };
    }

    function outsideLinks(root, ctx) {
      var out = [];
      var anchors = doc.links;
      for (var i = 0; i < anchors.length && out.length < LIMITS.maxOutsideLinks; i++) {
        var a = anchors[i];
        if (root.contains(a)) continue;
        var url = safeLinkURL(a.getAttribute('href'));
        var text = collapseSpace(a.textContent || '').trim();
        if (!url || !text) continue;
        out.push({ text: text.length > 200 ? text.slice(0, 200) : text, url: url, ref: refFor(a), external: isExternal(url), inMain: false });
      }
      if (anchors.length - out.length > LIMITS.maxOutsideLinks) addReason(ctx, 'outside-links-truncated');
      return out;
    }

    // ---------------------------------------------------------------------------
    // Entry point
    // ---------------------------------------------------------------------------

    function extract() {
      var start = now();
      var currentURL = stripHash(win.location.href);
      if (currentURL !== state.documentURL) newDocument(currentURL);

      var ctx = new Context(start);
      try { revealRoots = findExpanderTargets(); } catch (e) { revealRoots = null; addReason(ctx, 'expanders-failed'); }
      var found = findRoot();
      var root = found.element;
      state.rootElement = root;
      var body = [];

      try {
        walkChildren(root, body, ctx);
      } catch (e) {
        if (e instanceof BudgetExceeded) {
          ctx.truncated = true;
          addReason(ctx, e.reason);
          body.push({ type: 'portal', reason: 'too-large', label: 'Page too large to extract fully (' + e.reason + ')', ref: refFor(root) });
        } else {
          throw e;
        }
      }

      // Breadcrumbs / tag strips: link-only lists and single-link paragraphs
      // before the first real content block.
      while (body.length && (isLinkOnlyList(body[0]) || isSingleLinkParagraph(body[0]))) body.shift();

      var links = ctx.links.slice();
      try {
        pushAll(links, outsideLinks(root, ctx));
      } catch (e) { addReason(ctx, 'outside-links-failed'); }

      var headingKeys = [];
      for (var i = 0; i < ctx.headings.length; i++) headingKeys.push(ctx.headings[i].ref.nodeKey);
      state.headingKeys = headingKeys;

      // Only a body change is a new revision; identical re-runs are reported as unchanged.
      var meta = buildMeta(root);
      var video = null;
      try { video = extractVideo(); } catch (e) { addReason(ctx, 'video-failed'); }
      var signature = meta.title + '\u0000' + JSON.stringify(body) + '\u0000' +
        (video ? JSON.stringify([video.title, video.chapters.length, video.transcript.length, video.embedUrl, video.directSources.length]) : '');
      var changed = signature !== state.lastSignature;
      if (changed) {
        state.lastSignature = signature;
        state.revision += 1;
      }

      var model = {
        schemaVersion: SCHEMA_VERSION,
        extractor: EXTRACTOR,
        revision: state.revision,
        changed: changed,
        documentKey: state.documentKey,
        capturedAt: new Date().toISOString(),
        meta: meta,
        classification: classify(root, ctx, ctx.textChars, video, body),
        subject: video ? { video: video } : null,
        outline: buildOutline(ctx.headings),
        body: body,
        resources: { links: links, images: ctx.images },
        limits: { truncated: ctx.truncated, reasons: ctx.reasons },
        stats: {
          blocks: ctx.blocks,
          textChars: ctx.textChars,
          durationMs: Math.round(now() - start),
          rootTag: tag(root) + (root.id ? '#' + root.id : '') + (typeof root.className === 'string' && root.className ? '.' + root.className.trim().split(/\s+/).slice(0, 2).join('.') : ''),
          rootReason: found.reason,
          paragraphs: ctx.stats.paragraphs,
          headings: ctx.stats.headings,
          code: ctx.stats.code,
          tables: ctx.stats.tables,
          lists: ctx.stats.lists,
          portals: ctx.stats.portals,
          callouts: ctx.stats.callouts,
          figures: ctx.stats.figures,
          revealed: ctx.stats.revealed
        }
      };
      return model;
    }

    // ---------------------------------------------------------------------------
    // Ref actions (used by lenses through the host)
    // ---------------------------------------------------------------------------

    function scrollToRef(documentKey, nodeKey, options) {
      var resolved = resolveRef(documentKey, nodeKey);
      if (resolved.error) return { ok: false, reason: resolved.error };
      var el = resolved.element;
      var smooth = !(options && options.instant) && !win.matchMedia('(prefers-reduced-motion: reduce)').matches;
      // One scroll to an absolute position. (scrollIntoView followed by a
      // second smooth scrollBy cancels the first one.) The 16px gap keeps the
      // target clear of the viewport edge; sticky headers add their height.
      var container = scrollContainer();
      var isDocument = container === doc.scrollingElement || container === doc.documentElement || container === doc.body;
      var containerTop = isDocument ? 0 : container.getBoundingClientRect().top;
      var offset = el.getBoundingClientRect().top - containerTop + container.scrollTop - 16 - stickyHeaderHeight();
      try {
        container.scrollTo({ top: Math.max(0, offset), behavior: smooth ? 'smooth' : 'auto' });
      } catch (e) {
        el.scrollIntoView();
      }
      return { ok: true };
    }

    /** Height of a fixed/sticky bar pinned to the top of the viewport (site headers). */
    function stickyHeaderHeight() {
      var probe = doc.elementFromPoint(Math.round(win.innerWidth / 2), 2);
      var guard = 0;
      while (probe && probe !== doc.body && probe !== doc.documentElement && guard++ < 8) {
        var position = win.getComputedStyle(probe).position;
        if (position === 'fixed' || position === 'sticky') {
          var rect = probe.getBoundingClientRect();
          return rect.top <= 1 && rect.height < win.innerHeight / 3 ? rect.height : 0;
        }
        probe = probe.parentElement;
      }
      return 0;
    }

    var FOCUSABLE = 'input:not([type="hidden"]), select, textarea, button, a[href], [tabindex]:not([tabindex="-1"]), [contenteditable=""], [contenteditable="true"], video[controls], audio[controls], iframe, summary';

    function revealRef(documentKey, nodeKey) {
      var scrolled = scrollToRef(documentKey, nodeKey, { instant: true });
      if (!scrolled.ok) return scrolled;
      var el = resolveRef(documentKey, nodeKey).element;
      var target = el.matches(FOCUSABLE) ? el : el.querySelector(FOCUSABLE);
      var focused = false;
      if (target) {
        try {
          target.focus({ preventScroll: true });
          focused = doc.activeElement === target || (target.shadowRoot && target.shadowRoot.activeElement != null);
        } catch (e) { /* not focusable after all */ }
      }
      return { ok: true, focused: focused };
    }

    /** nodeKey of the heading currently at (or just above) the top of the viewport. */
    function currentHeading(offset) {
      var limit = typeof offset === 'number' ? offset : 96;
      var best = null;
      for (var i = 0; i < state.headingKeys.length; i++) {
        var weak = elementByKey.get(state.headingKeys[i]);
        var el = weak ? weak.deref() : null;
        if (!el || !el.isConnected) continue;
        var top = el.getBoundingClientRect().top;
        if (top <= limit) best = state.headingKeys[i];
        else break;
      }
      return best ? { documentKey: state.documentKey, nodeKey: best } : null;
    }

    /**
     * The element that actually scrolls the document: normally
     * `document.scrollingElement`, but some sites scroll an inner container
     * that holds the main content.
     */
    function scrollContainer() {
      var main = doc.scrollingElement || doc.documentElement;
      if (main && main.scrollHeight > main.clientHeight + 4) return main;
      var el = state.rootElement;
      while (el && el !== doc.body && el !== doc.documentElement) {
        var style = win.getComputedStyle(el);
        if (/(auto|scroll|overlay)/.test(style.overflowY) && el.scrollHeight > el.clientHeight + 4) return el;
        el = el.parentElement;
      }
      return main;
    }

    /** Keyboard scrolling of the live page: line, half page, top, bottom. */
    function scrollPage(action) {
      var target = scrollContainer();
      if (!target) return { ok: false, reason: 'no-scroll-container' };
      var reduce = win.matchMedia && win.matchMedia('(prefers-reduced-motion: reduce)').matches;
      var viewport = target === doc.scrollingElement || target === doc.documentElement ? win.innerHeight : target.clientHeight;
      var half = Math.max(80, Math.round(viewport / 2));
      var line = 64;
      var smooth = !reduce && (action === 'halfDown' || action === 'halfUp' || action === 'top' || action === 'bottom');
      var behavior = smooth ? 'smooth' : 'auto';
      switch (action) {
        case 'down': target.scrollBy({ top: line, behavior: behavior }); break;
        case 'up': target.scrollBy({ top: -line, behavior: behavior }); break;
        case 'halfDown': target.scrollBy({ top: half, behavior: behavior }); break;
        case 'halfUp': target.scrollBy({ top: -half, behavior: behavior }); break;
        case 'top': target.scrollTo({ top: 0, behavior: behavior }); break;
        case 'bottom': target.scrollTo({ top: target.scrollHeight, behavior: behavior }); break;
        default: return { ok: false, reason: 'unknown-action' };
      }
      return { ok: true };
    }

    // ---------------------------------------------------------------------------
    // Editable focus detection
    // ---------------------------------------------------------------------------

    function isEditable(el) {
      if (!el || el.nodeType !== 1) return false;
      var t = tag(el);
      if (t === 'textarea' || t === 'select') return true;
      if (t === 'input') {
        var type = (attr(el, 'type') || 'text').toLowerCase();
        return !/^(button|submit|reset|checkbox|radio|file|image|range|color|hidden)$/.test(type);
      }
      return !!el.isContentEditable;
    }

    function activeEditable() {
      var el = doc.activeElement;
      var guard = 0;
      while (el && el.shadowRoot && el.shadowRoot.activeElement && guard++ < 10) el = el.shadowRoot.activeElement;
      return isEditable(el);
    }

    return {
      extract: extract,
      resolveRef: resolveRef,
      scrollToRef: scrollToRef,
      revealRef: revealRef,
      mediaControl: mediaControl,
      mediaRect: mediaRect,
      debugChapters: debugChapters,
      currentHeading: currentHeading,
      scrollPage: scrollPage,
      activeEditable: activeEditable,
      get documentKey() { return state.documentKey; },
      get rootElement() { return state.rootElement; },
      stripHash: stripHash
    };
  }

  // ===========================================================================
  // 2. WebKit glue
  // ===========================================================================

  if (typeof window === 'undefined' || !window.document) return;
  if (window.__tvali) return; // already installed in this world

  var handler = window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.tvali;
  var extractor = createExtractor(window);

  function post(message) {
    if (!handler) return;
    try {
      handler.postMessage(JSON.stringify(message));
    } catch (e) {
      // Nothing sensible to do if the bridge is gone.
    }
  }

  var lastRun = 0;
  var debounceMs = DEBOUNCE_MS;
  var timer = null;
  var lastEditable = null;

  function runExtraction(trigger) {
    timer = null;
    var startedAt = Date.now();
    try {
      var model = extractor.extract();
      model.trigger = trigger;
      // Unchanged re-runs are not worth a message, except when explicitly requested.
      if (model.changed || trigger === 'manual') {
        post({ type: 'pageModel', model: model });
        lastHeadingKey = undefined;
        setTimeout(reportCurrentHeading, 0);
      }
    } catch (e) {
      post({ type: 'error', message: String(e && e.message || e), stack: String(e && e.stack || '') });
    }
    // Back off when the page mutates continuously.
    if (startedAt - lastRun < 1000) debounceMs = Math.min(debounceMs * 2, MAX_DEBOUNCE_MS);
    else debounceMs = DEBOUNCE_MS;
    lastRun = startedAt;
  }

  function schedule(trigger) {
    if (timer) clearTimeout(timer);
    timer = setTimeout(function () { runExtraction(trigger); }, debounceMs);
  }

  function reportEditable() {
    var editable = extractor.activeEditable();
    if (editable !== lastEditable) {
      lastEditable = editable;
      post({ type: 'editableFocus', editable: editable });
    }
  }

  // Mutations: only those touching the extracted root matter (or a root that vanished).
  var observer = new MutationObserver(function (mutations) {
    var root = extractor.rootElement;
    if (root && root.isConnected) {
      var relevant = false;
      for (var i = 0; i < mutations.length; i++) {
        if (root.contains(mutations[i].target)) { relevant = true; break; }
      }
      if (!relevant && extractor.stripHash(window.location.href) === currentURL()) return;
    }
    schedule('mutation');
  });

  var observedURL = extractor.stripHash(window.location.href);
  function currentURL() { return observedURL; }

  function start() {
    if (document.body) {
      observer.observe(document.body, { childList: true, subtree: true, characterData: true });
    }
    runExtraction('load');
  }

  window.addEventListener('popstate', function () { observedURL = extractor.stripHash(window.location.href); schedule('navigation'); });
  window.addEventListener('hashchange', function () { schedule('hashchange'); });
  window.addEventListener('load', function () { schedule('window-load'); });
  window.addEventListener('pageshow', function (e) { if (e.persisted) schedule('pageshow'); });

  document.addEventListener('focusin', reportEditable, true);
  document.addEventListener('focusout', function () { setTimeout(reportEditable, 0); }, true);
  window.addEventListener('blur', function () { setTimeout(reportEditable, 0); });
  window.addEventListener('focus', function () { setTimeout(reportEditable, 0); });

  // Current section for the Outline lens: reported on scroll (throttled), only when it changes.
  var lastHeadingKey;
  var headingTimer = null;
  function reportCurrentHeading() {
    headingTimer = null;
    var ref = extractor.currentHeading();
    var key = ref ? ref.nodeKey : null;
    if (key === lastHeadingKey) return;
    lastHeadingKey = key;
    post({ type: 'currentHeading', documentKey: extractor.documentKey, nodeKey: key });
  }
  // Capture phase so inner scroll containers are seen too.
  document.addEventListener('scroll', function () {
    if (!headingTimer) headingTimer = setTimeout(reportCurrentHeading, 120);
  }, { capture: true, passive: true });

  // Small API for the host. Lives only in this isolated world.
  window.__tvali = {
    version: EXTRACTOR.version,
    extractNow: function () { if (timer) clearTimeout(timer); runExtraction('manual'); return true; },
    scrollToRef: function (documentKey, nodeKey) { return extractor.scrollToRef(documentKey, nodeKey); },
    revealRef: function (documentKey, nodeKey) { return extractor.revealRef(documentKey, nodeKey); },
    currentHeading: function (offset) { return extractor.currentHeading(offset); },
    scrollPage: function (action) { return extractor.scrollPage(action); },
    mediaControl: function (documentKey, nodeKey, action, value) { return extractor.mediaControl(documentKey, nodeKey, action, value); },
    mediaRect: function (documentKey, nodeKey, center) { return extractor.mediaRect(documentKey, nodeKey, center); },
    isEditableFocused: function () { return extractor.activeEditable(); },
    documentKey: function () { return extractor.documentKey; },
    /** Exposed for development probes only. */
    _internal: extractor
  };

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', start);
  } else {
    start();
  }
  reportEditable();
})();
