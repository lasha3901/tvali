//
//  ReaderImageLoader.swift
//  Tvali
//
//  Loads lens images through an ephemeral session: no cookies, no
//  referrer, nothing shared with the live page. Failures become Portals.
//

import AppKit
import Foundation

enum ReaderImageError: LocalizedError {
    case badURL
    case tooLarge(Int)
    case notAnImage
    case httpStatus(Int)

    var errorDescription: String? {
        switch self {
        case .badURL: "The image URL is not allowed."
        case .tooLarge(let bytes): "The image is too large (\(bytes / 1024) KB)."
        case .notAnImage: "The data is not a decodable image."
        case .httpStatus(let code): "The server answered \(code)."
        }
    }
}

@MainActor
final class ReaderImageLoader {

    static let shared = ReaderImageLoader()

    nonisolated static let maxBytes = 15 * 1024 * 1024

    private let session: URLSession
    private var cache: [URL: NSImage] = [:]
    private var inFlight: [URL: Task<NSImage, Error>] = [:]

    private init() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        configuration.httpCookieStorage = nil
        configuration.urlCredentialStorage = nil
        configuration.timeoutIntervalForRequest = 20
        configuration.waitsForConnectivity = false
        session = URLSession(configuration: configuration)
    }

    func image(for url: URL) async throws -> NSImage {
        if let cached = cache[url] { return cached }
        if let task = inFlight[url] { return try await task.value }

        let session = self.session
        let task = Task<NSImage, Error> {
            try await Self.fetch(url, session: session)
        }
        inFlight[url] = task
        defer { inFlight[url] = nil }
        let image = try await task.value
        cache[url] = image
        return image
    }

    private nonisolated static func fetch(_ url: URL, session: URLSession) async throws -> NSImage {
        guard let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" || scheme == "data" else {
            throw ReaderImageError.badURL
        }
        var request = URLRequest(url: url)
        request.httpShouldHandleCookies = false
        request.cachePolicy = .reloadIgnoringLocalCacheData
        // No Referer: nothing in this request identifies the page being read.
        request.setValue(nil, forHTTPHeaderField: "Referer")

        let (data, response) = try await session.data(for: request)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw ReaderImageError.httpStatus(http.statusCode)
        }
        guard data.count <= maxBytes else { throw ReaderImageError.tooLarge(data.count) }
        guard let image = NSImage(data: data), image.size.width > 0, image.size.height > 0 else {
            throw ReaderImageError.notAnImage
        }
        return image
    }
}
