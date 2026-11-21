//
//  Observation.swift
//  Tvali
//
//  One page visit in the observation log (brief §10), plus the value sets
//  that must match Lasha's tracking sheet exactly.
//

import Foundation

/// Page types as they appear in the tracking sheet.
nonisolated enum PageType: String, Codable, CaseIterable, Sendable {
    case docs = "docs / რეფერენსი"
    case readme = "README"
    case blog = "ბლოგი / სტატია"
    case qa = "Q&A / ფორუმი"
    case spec = "spec / changelog"
    case wiki = "wiki"
    case video = "ვიდეო"
    case other = "სხვა"
}

/// Why the user went back from a lens to the live page.
nonisolated enum ReturnReason: String, Codable, CaseIterable, Sendable {
    case contentMissing = "კონტენტი აკლდა"
    case design = "დიზაინი"
    case interaction = "ფორმა / ინტერაქცია"
    case preference = "უბრალოდ ასე მირჩევნია"

    /// Short English label for the chip (the CSV keeps the Georgian value).
    var chipLabel: String {
        switch self {
        case .contentMissing: "content missing"
        case .design: "design"
        case .interaction: "form / interaction"
        case .preference: "just prefer it"
        }
    }
}

nonisolated struct ObservationEntry: Codable, Equatable, Identifiable, Sendable {
    let id: UUID
    let date: Date
    var url: String
    var pageType: PageType
    var openedLens: Bool
    var returnedToNative: Bool
    var returnReason: ReturnReason?
    var lensFailed: Bool
    var note: String
    /// True once the user picked the page type; later guesses no longer overwrite it.
    var pageTypeEdited: Bool
    /// App and Reader styles when the visit started (JSONL only; the CSV keeps the sheet's columns).
    var theme: String?
    var readerTheme: String?

    init(
        id: UUID = UUID(),
        date: Date = Date(),
        url: String,
        pageType: PageType,
        openedLens: Bool = false,
        returnedToNative: Bool = false,
        returnReason: ReturnReason? = nil,
        lensFailed: Bool = false,
        note: String = "",
        pageTypeEdited: Bool = false,
        theme: String? = nil,
        readerTheme: String? = nil
    ) {
        self.id = id
        self.date = date
        self.url = url
        self.pageType = pageType
        self.openedLens = openedLens
        self.returnedToNative = returnedToNative
        self.returnReason = returnReason
        self.lensFailed = lensFailed
        self.note = note
        self.pageTypeEdited = pageTypeEdited
        self.theme = theme
        self.readerTheme = readerTheme
    }

    private enum CodingKeys: String, CodingKey {
        case id, date, url, pageType, openedLens, returnedToNative, returnReason, lensFailed, note, pageTypeEdited, theme, readerTheme
    }

    /// Tolerant decoding: fields added later default instead of failing old lines.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        date = try c.decode(Date.self, forKey: .date)
        url = try c.decode(String.self, forKey: .url)
        pageType = (try? c.decode(PageType.self, forKey: .pageType)) ?? .other
        openedLens = try c.decodeIfPresent(Bool.self, forKey: .openedLens) ?? false
        returnedToNative = try c.decodeIfPresent(Bool.self, forKey: .returnedToNative) ?? false
        returnReason = try? c.decodeIfPresent(ReturnReason.self, forKey: .returnReason)
        lensFailed = try c.decodeIfPresent(Bool.self, forKey: .lensFailed) ?? false
        note = try c.decodeIfPresent(String.self, forKey: .note) ?? ""
        pageTypeEdited = try c.decodeIfPresent(Bool.self, forKey: .pageTypeEdited) ?? false
        theme = try c.decodeIfPresent(String.self, forKey: .theme)
        readerTheme = try c.decodeIfPresent(String.self, forKey: .readerTheme)
    }
}

// MARK: - Page type guess

nonisolated enum PageTypeGuesser {

    /// Best guess from the URL and the extractor's classification. The value
    /// is only a starting point: it can be changed in the sheet afterwards.
    static func guess(url: URL?, classification: Classification?) -> PageType {
        let host = url?.host()?.lowercased() ?? ""
        let path = url?.path().lowercased() ?? ""
        let signals = classification?.signals.joined(separator: " ").lowercased() ?? ""

        if host.hasSuffix("wikipedia.org") || host.contains("wiki.") || path.contains("/wiki/") {
            return .wiki
        }
        if host == "stackoverflow.com" || host.hasSuffix(".stackexchange.com") || host == "superuser.com"
            || host == "serverfault.com" || host.contains("discourse") || host.contains("forum")
            || path.contains("/discussions/") || signals.contains("qapage") || signals.contains("question") {
            return .qa
        }
        if (host == "github.com" || host == "gitlab.com" || host == "codeberg.org"),
           isRepositoryRoot(path) || path.contains("readme") {
            return .readme
        }
        if path.contains("changelog") || path.contains("release-notes") || path.contains("/releases")
            || path.contains("/rfc") || host.contains("rfc-editor") || host == "tc39.es"
            || host.hasSuffix("spec.whatwg.org") || host == "www.w3.org" || path.contains("/spec") {
            return .spec
        }
        if host.contains("blog") || path.contains("/blog") || host == "medium.com" || host.hasSuffix(".medium.com")
            || host == "dev.to" || host.hasSuffix("substack.com") || signals.contains("blogposting")
            || signals.contains("newsarticle") {
            return .blog
        }
        if classification?.kind == .video {
            return .video
        }
        if classification?.kind == .document {
            return .docs
        }
        return .other
    }

    /// `/owner/repo` (optionally with a trailing slash).
    private static func isRepositoryRoot(_ path: String) -> Bool {
        let parts = path.split(separator: "/")
        return parts.count == 2
    }
}

// MARK: - CSV

nonisolated enum ObservationCSV {

    /// Column order must match the tracking sheet.
    static let header = [
        "თარიღი", "URL", "გვერდის ტიპი", "გახსნა TB-ში",
        "დაბრუნდა native-ზე", "დაბრუნების მიზეზი", "lens ჩავარდა", "შენიშვნა",
    ]

    static func csv(_ entries: [ObservationEntry], timeZone: TimeZone = .current) -> String {
        var formatter = Date.ISO8601FormatStyle(timeZone: timeZone)
        formatter = formatter.year().month().day().dateSeparator(.dash)
        var lines = [header.map(field).joined(separator: ",")]
        for entry in entries.sorted(by: { $0.date < $1.date }) {
            let row = [
                entry.date.formatted(formatter),
                entry.url,
                entry.pageType.rawValue,
                bool(entry.openedLens),
                bool(entry.returnedToNative),
                entry.returnReason?.rawValue ?? "",
                bool(entry.lensFailed),
                entry.note,
            ]
            lines.append(row.map(field).joined(separator: ","))
        }
        // CRLF per RFC 4180; spreadsheet apps accept it everywhere.
        return lines.joined(separator: "\r\n") + "\r\n"
    }

    /// UTF-8 with a BOM so Excel and Numbers detect the Georgian text correctly.
    static func data(_ entries: [ObservationEntry]) -> Data {
        var data = Data([0xEF, 0xBB, 0xBF])
        data.append(Data(csv(entries).utf8))
        return data
    }

    private static func bool(_ value: Bool) -> String { value ? "TRUE" : "FALSE" }

    /// Quotes a field when needed (comma, quote, newline, leading/trailing space).
    static func field(_ value: String) -> String {
        let needsQuotes = value.contains(",") || value.contains("\"") || value.contains("\n")
            || value.contains("\r") || value.hasPrefix(" ") || value.hasSuffix(" ")
        guard needsQuotes else { return value }
        return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}
