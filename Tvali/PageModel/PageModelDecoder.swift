//
//  PageModelDecoder.swift
//  Tvali
//
//  Decodes and validates PageModel JSON coming from the extractor world.
//  Defense in depth: the extractor already filters URLs, but the host
//  re-checks every URL before anything reaches a lens.
//

import Foundation

nonisolated enum PageModelError: LocalizedError {
    case messageTooLarge(Int)
    case unsupportedSchema(String)
    case invalidJSON(String)

    var errorDescription: String? {
        switch self {
        case .messageTooLarge(let bytes):
            "Extractor message too large (\(bytes) bytes)."
        case .unsupportedSchema(let version):
            "Unsupported PageModel schema “\(version)”."
        case .invalidJSON(let detail):
            "PageModel JSON could not be decoded: \(detail)"
        }
    }
}

nonisolated enum PageModelDecoder {

    /// Hard cap on a single message from the page. The extractor's own
    /// text limit is ~2 MB; JSON overhead roughly doubles it.
    static let maxMessageBytes = 8 * 1024 * 1024

    static let supportedSchemaPrefix = "0.1."

    /// Decodes, validates and sanitizes a PageModel. Returns the model and
    /// a list of human-readable notes about anything that was dropped.
    static func decode(_ data: Data) throws -> (model: PageModel, notes: [String]) {
        guard data.count <= maxMessageBytes else {
            throw PageModelError.messageTooLarge(data.count)
        }
        var model: PageModel
        do {
            model = try JSONDecoder().decode(PageModel.self, from: data)
        } catch {
            throw PageModelError.invalidJSON(String(describing: error))
        }
        guard model.schemaVersion.hasPrefix(supportedSchemaPrefix) else {
            throw PageModelError.unsupportedSchema(model.schemaVersion)
        }
        let notes = PageModelSanitizer.sanitize(&model)
        return (model, notes)
    }
}

// MARK: - Sanitizer

/// Removes anything that violates the security rules (§11): links with
/// disallowed schemes become plain text, images with disallowed URLs are dropped.
nonisolated enum PageModelSanitizer {

    static let allowedLinkSchemes: Set<String> = ["http", "https", "mailto"]

    static func sanitize(_ model: inout PageModel) -> [String] {
        var notes: [String] = []
        model.body = sanitize(blocks: model.body, notes: &notes)
        model.outline = sanitize(sections: model.outline, notes: &notes)
        model.resources.links = model.resources.links.filter { link in
            let ok = isAllowedLinkURL(link.url)
            if !ok { notes.append("Dropped resource link with disallowed URL: \(link.url.prefix(80))") }
            return ok
        }
        if var video = model.subject?.video {
            sanitize(video: &video, notes: &notes)
            model.subject?.video = video
        }
        model.resources.images = model.resources.images.filter { image in
            let ok = isAllowedImageURL(image.src)
            if !ok { notes.append("Dropped resource image with disallowed URL: \(image.src.prefix(80))") }
            return ok
        }
        return notes
    }

    /// Video URLs must be https; the poster follows the image rules.
    private static func sanitize(video: inout VideoSubject, notes: inout [String]) {
        func https(_ string: String?) -> Bool {
            guard let string, let url = URL(string: string) else { return false }
            return url.scheme?.lowercased() == "https" && url.host() != nil
        }
        if let embed = video.embedUrl, !https(embed) {
            notes.append("Dropped non-https embed URL: \(embed.prefix(80))")
            video.embedUrl = nil
        }
        video.directSources = video.directSources.filter { source in
            let ok = https(source.url)
            if !ok { notes.append("Dropped non-https video source: \(source.url.prefix(80))") }
            return ok
        }
        if let poster = video.poster, !isAllowedImageURL(poster) {
            video.poster = nil
        }
    }

    static func isAllowedLinkURL(_ string: String) -> Bool {
        guard let url = URL(string: string), let scheme = url.scheme?.lowercased() else { return false }
        return allowedLinkSchemes.contains(scheme)
    }

    static func isAllowedImageURL(_ string: String) -> Bool {
        guard let url = URL(string: string), let scheme = url.scheme?.lowercased() else { return false }
        if scheme == "http" || scheme == "https" { return true }
        if scheme == "data" { return string.lowercased().hasPrefix("data:image/") }
        return false
    }

    // MARK: Walk

    private static func sanitize(sections: [Section], notes: inout [String]) -> [Section] {
        sections.map { section in
            var copy = section
            copy.heading = sanitize(inlines: section.heading, notes: &notes)
            copy.children = sanitize(sections: section.children, notes: &notes)
            return copy
        }
    }

    private static func sanitize(blocks: [Block], notes: inout [String]) -> [Block] {
        blocks.compactMap { block in sanitize(block: block, notes: &notes) }
    }

    private static func sanitize(block: Block, notes: inout [String]) -> Block? {
        switch block {
        case .heading(var heading):
            heading.inlines = sanitize(inlines: heading.inlines, notes: &notes)
            return .heading(heading)
        case .paragraph(let inlines):
            return .paragraph(sanitize(inlines: inlines, notes: &notes))
        case .list(var list):
            list.items = list.items.map { sanitize(blocks: $0, notes: &notes) }
            return .list(list)
        case .code:
            return block
        case .quote(let blocks):
            return .quote(sanitize(blocks: blocks, notes: &notes))
        case .table(var table):
            table.head = table.head.map { row in row.map { sanitize(cell: $0, notes: &notes) } }
            table.rows = table.rows.map { row in row.map { sanitize(cell: $0, notes: &notes) } }
            return .table(table)
        case .figure(var figure):
            guard isAllowedImageURL(figure.image.src) else {
                notes.append("Dropped figure with disallowed image URL: \(figure.image.src.prefix(80))")
                return .portal(PortalBlock(reason: .media, label: "Image (blocked URL)", ref: figure.image.ref))
            }
            if let caption = figure.caption {
                figure.caption = sanitize(inlines: caption, notes: &notes)
            }
            return .figure(figure)
        case .callout(var callout):
            callout.blocks = sanitize(blocks: callout.blocks, notes: &notes)
            return .callout(callout)
        case .definition(let items):
            return .definition(items.map { item in
                var copy = item
                copy.term = sanitize(inlines: item.term, notes: &notes)
                copy.details = sanitize(blocks: item.details, notes: &notes)
                return copy
            })
        case .divider, .portal:
            return block
        }
    }

    private static func sanitize(cell: Cell, notes: inout [String]) -> Cell {
        var copy = cell
        copy.inlines = sanitize(inlines: cell.inlines, notes: &notes)
        return copy
    }

    private static func sanitize(inlines: [Inline], notes: inout [String]) -> [Inline] {
        inlines.map { inline in
            switch inline {
            case .link(let link):
                if isAllowedLinkURL(link.url) { return inline }
                notes.append("Link with disallowed URL turned into text: \(link.url.prefix(80))")
                return .text(link.text)
            case .emphasis(let inner):
                return .emphasis(sanitize(inlines: inner, notes: &notes))
            case .strong(let inner):
                return .strong(sanitize(inlines: inner, notes: &notes))
            case .text, .codeSpan, .keyboard, .lineBreak:
                return inline
            }
        }
    }
}
