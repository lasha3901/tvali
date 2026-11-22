//
//  PageModel.swift
//  Tvali
//
//  PageModel v0.1 — the structured, lossy view of a page produced by
//  extractor.js. Holds only text, URLs, numbers and enums.
//  Unknown or malformed blocks decode as Portals; decoding never traps.
//

import Foundation

// MARK: - References

/// Opaque handle to an element in the live page. Only valid for the
/// document it was produced in; the extractor reports stale refs.
nonisolated struct NodeRef: Decodable, Hashable, Sendable {
    let documentKey: String
    let nodeKey: String
}

// MARK: - Root

nonisolated struct PageModel: Decodable, Sendable {
    let schemaVersion: String
    let extractor: ExtractorInfo
    let revision: Int
    let documentKey: String
    let capturedAt: String
    let meta: PageMeta
    let classification: Classification
    var outline: [Section]
    var body: [Block]
    var resources: Resources
    let limits: Limits
    let stats: ExtractionStats?
    /// What caused this extraction: load, mutation, navigation, manual…
    let trigger: String?
    /// False when the extractor re-ran but the body was identical.
    let changed: Bool?
    /// Kind-specific content beyond the body (v0.2, optional): the page's video.
    var subject: Subject?
}

// MARK: - Subject (kind-specific content)

nonisolated struct Subject: Decodable, Sendable {
    var video: VideoSubject?

    private enum CodingKeys: String, CodingKey { case video }

    init(video: VideoSubject?) { self.video = video }

    /// Tolerant: a malformed video subject is dropped, never fatal.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        video = try? c.decodeIfPresent(VideoSubject.self, forKey: .video)
    }
}

nonisolated struct VideoSubject: Decodable, Sendable {
    let title: String
    let channel: String?
    let published: String?
    /// Seconds.
    let duration: Double?
    let description: String?
    var poster: String?
    /// Direct media URLs (mp4 / HLS) the Reader can play natively.
    var directSources: [VideoSource]
    /// The player the site publishes for embedding (https only).
    var embedUrl: String?
    let provider: String?
    let chapters: [VideoChapter]
    let transcript: [TranscriptLine]
    /// True when the video is the point of the page.
    let dominant: Bool
    /// The page's own <video> element, for play/pause/seek.
    let ref: NodeRef?
}

nonisolated struct VideoSource: Decodable, Sendable, Hashable {
    let url: String
    let type: String?
}

nonisolated struct VideoChapter: Decodable, Sendable, Hashable {
    /// Seconds from the start.
    let time: Double
    let title: String
}

nonisolated struct TranscriptLine: Decodable, Sendable {
    let time: Double?
    let text: String
}

nonisolated struct ExtractorInfo: Decodable, Sendable {
    let name: String
    let version: String
}

nonisolated struct PageMeta: Decodable, Sendable {
    let url: String
    let canonicalUrl: String?
    let title: String
    let description: String?
    let siteName: String?
    let lang: String?
    let dir: TextDirection
}

nonisolated enum TextDirection: String, Decodable, Sendable {
    case ltr, rtl

    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = TextDirection(rawValue: raw) ?? .ltr
    }
}

nonisolated struct Classification: Decodable, Sendable {
    let kind: PageKind
    let confidence: Double
    let signals: [String]
}

nonisolated enum PageKind: String, Decodable, Sendable {
    case document, listing, application, video, unknown

    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = PageKind(rawValue: raw) ?? .unknown
    }
}

nonisolated struct Section: Decodable, Sendable {
    var heading: [Inline]
    let level: Int
    let anchor: String?
    let ref: NodeRef
    var children: [Section]
}

nonisolated struct Resources: Decodable, Sendable {
    var links: [Link]
    var images: [ImageResource]
}

nonisolated struct Link: Decodable, Sendable {
    let text: String
    let url: String
    let ref: NodeRef
    let external: Bool
    let inMain: Bool
}

nonisolated struct ImageResource: Decodable, Sendable, Hashable {
    let src: String
    let alt: String?
    let width: Int?
    let height: Int?
    let ref: NodeRef
    let decorative: Bool
}

nonisolated struct Limits: Decodable, Sendable {
    let truncated: Bool
    let reasons: [String]
}

nonisolated struct ExtractionStats: Decodable, Sendable {
    let blocks: Int
    let textChars: Int
    let durationMs: Int
    let rootTag: String
    let rootReason: String?
    let paragraphs: Int
    let headings: Int
    let code: Int
    let tables: Int
    let lists: Int
    let portals: Int
    let callouts: Int
    let figures: Int
    /// Collapsed regions read without expanding them ("See more", closed `<details>`).
    let revealed: Int?
}

// MARK: - Blocks

nonisolated indirect enum Block: Sendable {
    case heading(HeadingBlock)
    case paragraph([Inline])
    case list(ListBlock)
    case code(CodeBlock)
    case quote([Block])
    case table(TableBlock)
    case figure(FigureBlock)
    case callout(CalloutBlock)
    case definition([DefinitionItem])
    case divider
    case portal(PortalBlock)

    /// Short type name, for debugging and stats.
    var typeName: String {
        switch self {
        case .heading: "heading"
        case .paragraph: "paragraph"
        case .list: "list"
        case .code: "code"
        case .quote: "quote"
        case .table: "table"
        case .figure: "figure"
        case .callout: "callout"
        case .definition: "definition"
        case .divider: "divider"
        case .portal: "portal"
        }
    }
}

nonisolated struct HeadingBlock: Decodable, Sendable {
    let level: Int
    var inlines: [Inline]
    let anchor: String?
    let ref: NodeRef
}

nonisolated struct ListBlock: Decodable, Sendable {
    let ordered: Bool
    let start: Int?
    var items: [[Block]]
}

nonisolated struct CodeBlock: Decodable, Sendable {
    let text: String
    let lang: String?
    let ref: NodeRef
    let truncated: Bool?
}

nonisolated struct TableBlock: Decodable, Sendable {
    let caption: String?
    var head: [[Cell]]
    var rows: [[Cell]]
    let ref: NodeRef
}

nonisolated struct Cell: Decodable, Sendable {
    var inlines: [Inline]
    let header: Bool
    let colspan: Int?
    let rowspan: Int?
}

nonisolated struct FigureBlock: Decodable, Sendable {
    let image: ImageResource
    var caption: [Inline]?
}

nonisolated struct CalloutBlock: Decodable, Sendable {
    let variant: CalloutVariant
    var blocks: [Block]
}

nonisolated enum CalloutVariant: String, Decodable, Sendable {
    case note, warning, tip, danger

    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = CalloutVariant(rawValue: raw) ?? .note
    }
}

nonisolated struct DefinitionItem: Decodable, Sendable {
    var term: [Inline]
    var details: [Block]
}

nonisolated struct PortalBlock: Decodable, Sendable {
    let reason: PortalReason
    let label: String
    let ref: NodeRef?

    init(reason: PortalReason, label: String, ref: NodeRef?) {
        self.reason = reason
        self.label = label
        self.ref = ref
    }
}

nonisolated enum PortalReason: String, Decodable, Sendable {
    case media, embed, interactive, form, unsupported
    case tooLarge = "too-large"

    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = PortalReason(rawValue: raw) ?? .unsupported
    }
}

// MARK: Block decoding (tolerant)

nonisolated extension Block: Decodable {
    private enum CodingKeys: String, CodingKey {
        case type
    }

    private struct ParagraphPayload: Decodable {
        let inlines: [Inline]
    }

    private struct QuotePayload: Decodable {
        let blocks: [Block]
    }

    private struct DefinitionPayload: Decodable {
        let items: [DefinitionItem]
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let type = (try? container.decode(String.self, forKey: .type)) ?? "unknown"
        do {
            switch type {
            case "heading": self = .heading(try HeadingBlock(from: decoder))
            case "paragraph": self = .paragraph(try ParagraphPayload(from: decoder).inlines)
            case "list": self = .list(try ListBlock(from: decoder))
            case "code": self = .code(try CodeBlock(from: decoder))
            case "quote": self = .quote(try QuotePayload(from: decoder).blocks)
            case "table": self = .table(try TableBlock(from: decoder))
            case "figure": self = .figure(try FigureBlock(from: decoder))
            case "callout": self = .callout(try CalloutBlock(from: decoder))
            case "definition": self = .definition(try DefinitionPayload(from: decoder).items)
            case "divider": self = .divider
            case "portal": self = .portal(try PortalBlock(from: decoder))
            default:
                self = .portal(PortalBlock(reason: .unsupported, label: "Unsupported block type “\(type)”", ref: nil))
            }
        } catch {
            // A malformed block must not take the whole model down.
            self = .portal(PortalBlock(reason: .unsupported, label: "Malformed “\(type)” block", ref: nil))
        }
    }
}

// MARK: - Inlines

nonisolated indirect enum Inline: Sendable {
    case text(String)
    case link(LinkInline)
    case emphasis([Inline])
    case strong([Inline])
    case codeSpan(String)
    case keyboard(String)
    case lineBreak

    /// Flattened text content, for outlines, labels and search.
    var plainText: String {
        switch self {
        case .text(let text), .codeSpan(let text), .keyboard(let text): text
        case .link(let link): link.text
        case .emphasis(let inlines), .strong(let inlines): inlines.plainText
        case .lineBreak: " "
        }
    }
}

nonisolated struct LinkInline: Decodable, Sendable {
    let text: String
    let url: String
    let ref: NodeRef
    let external: Bool
}

nonisolated extension [Inline] {
    var plainText: String {
        map(\.plainText).joined()
    }
}

nonisolated extension Inline: Decodable {
    private enum CodingKeys: String, CodingKey {
        case type, text, inlines
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let type = (try? container.decode(String.self, forKey: .type)) ?? "unknown"
        do {
            switch type {
            case "text": self = .text(try container.decode(String.self, forKey: .text))
            case "link": self = .link(try LinkInline(from: decoder))
            case "emphasis": self = .emphasis(try container.decode([Inline].self, forKey: .inlines))
            case "strong": self = .strong(try container.decode([Inline].self, forKey: .inlines))
            case "codeSpan": self = .codeSpan(try container.decode(String.self, forKey: .text))
            case "keyboard": self = .keyboard(try container.decode(String.self, forKey: .text))
            case "break": self = .lineBreak
            default:
                // Unknown inline: keep whatever text it carried.
                self = .text((try? container.decode(String.self, forKey: .text)) ?? "")
            }
        } catch {
            self = .text((try? container.decode(String.self, forKey: .text)) ?? "")
        }
    }
}
