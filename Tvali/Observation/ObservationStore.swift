//
//  ObservationStore.swift
//  Tvali
//
//  Local-only observation log: JSON Lines in Application Support. No network.
//
//  The file is append-only: every change to a visit appends the full,
//  updated record; when loading, the last line for each id wins. That keeps
//  writes cheap and a crash can at worst lose the latest change.
//

import Foundation
import OSLog

private let log = Logger(subsystem: "dev.tvali", category: "observation")

@MainActor
@Observable
final class ObservationStore {

    /// Visits, oldest first.
    private(set) var entries: [ObservationEntry] = []
    private(set) var lastError: String?

    let fileURL: URL

    init(fileURL: URL? = nil) {
        self.fileURL = fileURL ?? Self.defaultFileURL()
        load()
    }

    static func defaultFileURL() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("Tvali", isDirectory: true)
            .appendingPathComponent("observations.jsonl")
    }

    // MARK: Reading

    func entry(_ id: UUID) -> ObservationEntry? {
        entries.last { $0.id == id }
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL) else { return }
        let decoder = Self.decoder
        var byID: [UUID: ObservationEntry] = [:]
        var order: [UUID] = []
        var skipped = 0
        for line in data.split(separator: UInt8(ascii: "\n")) where !line.isEmpty {
            guard let entry = try? decoder.decode(ObservationEntry.self, from: Data(line)) else {
                skipped += 1
                continue
            }
            if byID[entry.id] == nil { order.append(entry.id) }
            byID[entry.id] = entry
        }
        entries = order.compactMap { byID[$0] }
        if skipped > 0 {
            log.error("observation log: skipped \(skipped) unreadable lines")
        }
    }

    // MARK: Writing

    /// Inserts or updates a visit and appends it to the log.
    func save(_ entry: ObservationEntry) {
        if let index = entries.firstIndex(where: { $0.id == entry.id }) {
            guard entries[index] != entry else { return }
            entries[index] = entry
        } else {
            entries.append(entry)
        }
        append(entry)
    }

    /// Applies a change to an existing visit.
    func update(_ id: UUID, _ change: (inout ObservationEntry) -> Void) {
        guard var entry = entry(id) else { return }
        change(&entry)
        save(entry)
    }

    private func append(_ entry: ObservationEntry) {
        do {
            var line = try Self.encoder.encode(entry)
            #if DEBUG
            log.notice("observation: \(String(decoding: line, as: UTF8.self), privacy: .public)")
            #endif
            line.append(UInt8(ascii: "\n"))
            let directory = fileURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: fileURL.path()) {
                let handle = try FileHandle(forWritingTo: fileURL)
                defer { try? handle.close() }
                try handle.seekToEnd()
                try handle.write(contentsOf: line)
            } else {
                try line.write(to: fileURL, options: .atomic)
            }
            lastError = nil
        } catch {
            lastError = error.localizedDescription
            log.error("observation log write failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    // MARK: Export

    func exportCSV(to url: URL) throws {
        try ObservationCSV.data(entries).write(to: url, options: .atomic)
    }

    // MARK: Coding

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return encoder
    }()

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()
}
