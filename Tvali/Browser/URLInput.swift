//
//  URLInput.swift
//  Tvali
//
//  Turns whatever the user typed into the address field into a URL.
//

import Foundation

nonisolated enum URLInput {

    /// Schemes we are willing to load directly in the web view.
    static let loadableSchemes: Set<String> = ["http", "https", "about", "file"]

    /// Resolves user input into a URL. Returns `nil` only for empty input.
    ///
    /// Rules, in order:
    /// 1. Input with a loadable scheme (`https://…`) is used as-is.
    /// 2. Something that looks like a host (`example.com`, `localhost:3000`,
    ///    `127.0.0.1/path`) gets a scheme: `http` for localhost / IPs, `https` otherwise.
    /// 3. Anything else becomes a web search.
    static func resolve(_ raw: String) -> URL? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }

        if let url = URL(string: text),
           let scheme = url.scheme?.lowercased(),
           loadableSchemes.contains(scheme),
           url.host() != nil || scheme == "about" || scheme == "file" {
            return url
        }

        if looksLikeHost(text) {
            let scheme = isLocalHost(text) ? "http" : "https"
            if let url = URL(string: "\(scheme)://\(text)"), url.host() != nil {
                return url
            }
        }

        return searchURL(for: text)
    }

    // MARK: - Helpers

    /// A host-like string has no whitespace and either contains a dot in its
    /// first path segment, is `localhost`, or is an IPv4 address.
    static func looksLikeHost(_ text: String) -> Bool {
        guard text.rangeOfCharacter(from: .whitespacesAndNewlines) == nil else { return false }
        let authority = text.split(separator: "/", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? text
        let hostOnly = authority.split(separator: ":", maxSplits: 1).first.map(String.init) ?? authority
        guard !hostOnly.isEmpty else { return false }
        if hostOnly.lowercased() == "localhost" { return true }
        if isIPv4(hostOnly) { return true }
        // Needs a dot, and the part after the last dot must look like a TLD (letters only, 2+).
        guard let lastDot = hostOnly.lastIndex(of: "."), lastDot != hostOnly.startIndex else { return false }
        let tld = hostOnly[hostOnly.index(after: lastDot)...]
        return tld.count >= 2 && tld.allSatisfy { $0.isLetter }
    }

    static func isLocalHost(_ text: String) -> Bool {
        let authority = text.split(separator: "/", maxSplits: 1).first.map(String.init) ?? text
        let hostOnly = authority.split(separator: ":", maxSplits: 1).first.map(String.init) ?? authority
        return hostOnly.lowercased() == "localhost" || isIPv4(hostOnly)
    }

    static func isIPv4(_ text: String) -> Bool {
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 4 else { return false }
        return parts.allSatisfy { part in
            guard let value = Int(part) else { return false }
            return (0...255).contains(value)
        }
    }

    static func searchURL(for query: String) -> URL? {
        var components = URLComponents(string: "https://duckduckgo.com/")
        components?.queryItems = [URLQueryItem(name: "q", value: query)]
        return components?.url
    }
}
