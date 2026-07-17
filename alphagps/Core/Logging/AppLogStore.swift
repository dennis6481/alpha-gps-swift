//
//  AppLogStore.swift
//  alphagps
//
//  Created by Rui Ma on 16/07/2026.
//

import Combine
import Foundation

@MainActor
final class AppLogStore: ObservableObject {
    static let shared = AppLogStore()

    @Published private(set) var lines: [String] = []

    private static let timestampFormatter = ISO8601DateFormatter()

    private let maxLines = 500
    private let fileURL: URL

    private init() {
        let baseURL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let directory = baseURL.appendingPathComponent("AlphaGPS", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        fileURL = directory.appendingPathComponent("native-log.json")
        load()
    }

    func debug(_ message: String) {
        append(level: "DEBUG", message)
    }

    func info(_ message: String) {
        append(level: "INFO", message)
    }

    func warning(_ message: String) {
        append(level: "WARN", message)
    }

    func error(_ message: String) {
        append(level: "ERROR", message)
    }

    func clear() {
        lines = []
        persist()
    }

    private func append(level: String, _ message: String) {
        let line = "\(level) \(Self.timestampFormatter.string(from: Date())) \(message)"
        print("AlphaGPS \(line)")
        lines.append(line)
        if lines.count > maxLines {
            lines.removeFirst(lines.count - maxLines)
        }
        persist()
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL) else { return }
        lines = (try? JSONDecoder().decode([String].self, from: data)) ?? []
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(lines) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }
}
