//
//  ReaderPreview.swift
//  Tvali
//
//  Sample PageModel for SwiftUI previews of the Reader lens (DEBUG only).
//

#if DEBUG
import SwiftUI

enum ReaderPreviewData {
    static let json = """
    {
      "schemaVersion": "0.1.0",
      "extractor": { "name": "preview", "version": "0" },
      "revision": 3, "documentKey": "preview", "capturedAt": "2026-11-16T00:00:00Z",
      "meta": { "url": "https://docs.example.org/guide/closures", "title": "Closures", "siteName": "Example Docs", "lang": "en", "dir": "ltr" },
      "classification": { "kind": "document", "confidence": 0.95, "signals": ["landmark:main"] },
      "outline": [],
      "body": [
        { "type": "heading", "level": 1, "inlines": [{ "type": "text", "text": "Closures" }], "anchor": "closures", "ref": { "documentKey": "preview", "nodeKey": "n1" } },
        { "type": "paragraph", "inlines": [
          { "type": "emphasis", "inlines": [{ "type": "text", "text": "Closures" }] },
          { "type": "text", "text": " are self-contained blocks of functionality that can be passed around and used in your code. Closures in Swift are similar to " },
          { "type": "link", "text": "blocks in C and Objective-C", "url": "https://docs.example.org/blocks", "ref": { "documentKey": "preview", "nodeKey": "n2" }, "external": false },
          { "type": "text", "text": " and to lambdas in other programming languages. ქართული ტექსტიც სწორად უნდა გამოჩნდეს: თბილისი, საქართველო." }
        ] },
        { "type": "callout", "variant": "note", "blocks": [
          { "type": "paragraph", "inlines": [{ "type": "text", "text": "Don’t worry if you aren’t familiar with the concept of capturing. It’s explained in detail below in " }, { "type": "link", "text": "Capturing Values", "url": "https://docs.example.org/guide/closures#capturing", "ref": { "documentKey": "preview", "nodeKey": "n3" }, "external": false }, { "type": "text", "text": "." }] }
        ] },
        { "type": "heading", "level": 2, "inlines": [{ "type": "text", "text": "Closure Expressions" }], "anchor": "closure-expressions", "ref": { "documentKey": "preview", "nodeKey": "n4" } },
        { "type": "paragraph", "inlines": [
          { "type": "text", "text": "The " }, { "type": "codeSpan", "text": "sorted(by:)" }, { "type": "text", "text": " method accepts a closure. Press " }, { "type": "keyboard", "text": "⌘R" }, { "type": "text", "text": " to run. Global functions and nested functions are " }, { "type": "strong", "inlines": [{ "type": "text", "text": "special cases" }] }, { "type": "text", "text": " of closures." }
        ] },
        { "type": "code", "lang": "swift", "text": "let names = [\\"Chris\\", \\"Alex\\", \\"Ewa\\", \\"Barry\\", \\"Daniella\\"]\\n\\nfunc backward(_ s1: String, _ s2: String) -> Bool {\\n    return s1 > s2\\n}\\nvar reversedNames = names.sorted(by: backward)\\n// reversedNames is equal to [\\"Ewa\\", \\"Daniella\\", \\"Chris\\", \\"Barry\\", \\"Alex\\"]", "ref": { "documentKey": "preview", "nodeKey": "n5" } },
        { "type": "list", "ordered": false, "items": [
          [ { "type": "paragraph", "inlines": [{ "type": "text", "text": "Global functions are closures that have a name and don’t capture any values." }] } ],
          [ { "type": "paragraph", "inlines": [{ "type": "text", "text": "Nested functions are closures that have a name and can capture values from their enclosing function." }] },
            { "type": "list", "ordered": true, "start": 1, "items": [ [ { "type": "paragraph", "inlines": [{ "type": "text", "text": "Nested item one" }] } ], [ { "type": "paragraph", "inlines": [{ "type": "text", "text": "Nested item two" }] } ] ] } ],
          [ { "type": "paragraph", "inlines": [{ "type": "text", "text": "Closure expressions are unnamed closures written in a lightweight syntax." }] } ]
        ] },
        { "type": "heading", "level": 3, "inlines": [{ "type": "text", "text": "Comparison" }], "anchor": null, "ref": { "documentKey": "preview", "nodeKey": "n6" } },
        { "type": "table", "caption": "Closure forms", "head": [ [ { "inlines": [{ "type": "text", "text": "Form" }], "header": true }, { "inlines": [{ "type": "text", "text": "Captures" }], "header": true }, { "inlines": [{ "type": "text", "text": "Notes" }], "header": true } ] ],
          "rows": [
            [ { "inlines": [{ "type": "codeSpan", "text": "func" }], "header": false }, { "inlines": [{ "type": "text", "text": "No" }], "header": false }, { "inlines": [{ "type": "text", "text": "Named, global scope. A longer note to check wrapping inside a cell works as expected." }], "header": false } ],
            [ { "inlines": [{ "type": "text", "text": "Nested" }], "header": false }, { "inlines": [{ "type": "text", "text": "Yes" }], "header": false }, { "inlines": [{ "type": "text", "text": "Captures enclosing values" }], "header": false } ],
            [ { "inlines": [{ "type": "text", "text": "Expression" }], "header": false }, { "inlines": [{ "type": "text", "text": "Yes" }], "header": false }, { "inlines": [{ "type": "text", "text": "Lightweight syntax" }], "header": false } ]
          ], "ref": { "documentKey": "preview", "nodeKey": "n7" } },
        { "type": "quote", "blocks": [ { "type": "paragraph", "inlines": [{ "type": "text", "text": "Programs must be written for people to read, and only incidentally for machines to execute." }] } ] },
        { "type": "definition", "items": [
          { "term": [{ "type": "text", "text": "Escaping closure" }], "details": [ { "type": "paragraph", "inlines": [{ "type": "text", "text": "A closure that outlives the function it was passed to." }] } ] },
          { "term": [{ "type": "text", "text": "Autoclosure" }], "details": [ { "type": "paragraph", "inlines": [{ "type": "text", "text": "Automatically created to wrap an expression passed as an argument." }] } ] }
        ] },
        { "type": "callout", "variant": "warning", "blocks": [ { "type": "paragraph", "inlines": [{ "type": "text", "text": "Escaping closures can create strong reference cycles." }] } ] },
        { "type": "portal", "reason": "media", "label": "Video: Understanding closures (12:34)", "ref": { "documentKey": "preview", "nodeKey": "n8" } },
        { "type": "portal", "reason": "interactive", "label": "Tabs: npm (shown) · pnpm · yarn", "ref": { "documentKey": "preview", "nodeKey": "n9" } },
        { "type": "divider" },
        { "type": "figure", "image": { "src": "https://upload.wikimedia.org/wikipedia/commons/thumb/9/9d/Swift_logo.svg/320px-Swift_logo.svg.png", "alt": "Swift logo", "width": 320, "height": 320, "ref": { "documentKey": "preview", "nodeKey": "n10" }, "decorative": false }, "caption": [{ "type": "text", "text": "Figure 1. The Swift logo, loaded through the ephemeral session." }] },
        { "type": "hologram" }
      ],
      "resources": { "links": [], "images": [] },
      "limits": { "truncated": true, "reasons": ["time-budget"] }
    }
    """
}

#Preview("Reader") {
    ReaderView()
        .environment(BrowserModel.preview(json: ReaderPreviewData.json))
        .preferredColorScheme(.dark)
        .frame(width: 960, height: 1500)
}

#Preview("Reader — Georgian") {
    ReaderView()
        .environment(BrowserModel.preview(json: ReaderPreviewData.json
            .replacingOccurrences(of: "\"title\": \"Closures\"", with: "\"title\": \"თბილისი\"")
            .replacingOccurrences(of: "\"lang\": \"en\"", with: "\"lang\": \"ka\"")))
        .preferredColorScheme(.dark)
        .frame(width: 960, height: 600)
}
#endif
