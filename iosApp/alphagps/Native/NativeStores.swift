import Combine
import Foundation

struct CameraRecord: Codable, Identifiable, Hashable {
    let id: String
    var name: String
    var isDeviceEnabled: Bool
    var isRemoteControlEnabled: Bool
}

@MainActor
final class NativeAppStorage {
    static let shared = NativeAppStorage()

    private let defaults = UserDefaults.standard
    private let recordsKey = "native.camera.records"
    private let showWelcomeKey = "native.showWelcomeOnLaunch"
    private let appEnabledKey = "native.appEnabled"
    private let autoScanKey = "native.autoScanEnabled"
    private let logLevelKey = "native.logLevel"
    private let resetKey = "native.v1.resetCompleted"

    private init() {
        if !defaults.bool(forKey: resetKey) {
            resetLegacyState()
            defaults.set(true, forKey: resetKey)
        }
    }

    var showWelcomeOnLaunch: Bool {
        get { defaults.object(forKey: showWelcomeKey) as? Bool ?? true }
        set { defaults.set(newValue, forKey: showWelcomeKey) }
    }

    var isAppEnabled: Bool {
        get { defaults.object(forKey: appEnabledKey) as? Bool ?? true }
        set { defaults.set(newValue, forKey: appEnabledKey) }
    }

    var isAutoScanEnabled: Bool {
        get { defaults.object(forKey: autoScanKey) as? Bool ?? true }
        set { defaults.set(newValue, forKey: autoScanKey) }
    }

    var logLevel: String {
        get { defaults.string(forKey: logLevelKey) ?? "INFO" }
        set { defaults.set(newValue, forKey: logLevelKey) }
    }

    var records: [CameraRecord] {
        get {
            guard let data = defaults.data(forKey: recordsKey) else { return [] }
            return (try? JSONDecoder().decode([CameraRecord].self, from: data)) ?? []
        }
        set {
            let data = try? JSONEncoder().encode(newValue)
            defaults.set(data, forKey: recordsKey)
        }
    }

    func record(for identifier: String) -> CameraRecord? {
        records.first { $0.id.caseInsensitiveCompare(identifier) == .orderedSame }
    }

    func upsertRecord(identifier: String, name: String?) -> CameraRecord {
        let normalized = identifier.uppercased()
        var all = records
        if let index = all.firstIndex(where: { $0.id == normalized }) {
            if let name, !name.isEmpty {
                all[index].name = name
            }
            records = all
            return all[index]
        }

        let record = CameraRecord(
            id: normalized,
            name: name?.isEmpty == false ? name! : "Unknown device",
            isDeviceEnabled: true,
            isRemoteControlEnabled: false
        )
        all.append(record)
        records = all
        return record
    }

    func setDeviceEnabled(identifier: String, enabled: Bool) {
        var record = upsertRecord(identifier: identifier, name: nil)
        record.isDeviceEnabled = enabled
        replace(record)
    }

    func setRemoteControlEnabled(identifier: String, enabled: Bool) {
        var record = upsertRecord(identifier: identifier, name: nil)
        record.isRemoteControlEnabled = enabled
        replace(record)
    }

    func deleteRecord(identifier: String) {
        records = records.filter { $0.id.caseInsensitiveCompare(identifier) != .orderedSame }
    }

    private func replace(_ record: CameraRecord) {
        var all = records
        if let index = all.firstIndex(where: { $0.id == record.id }) {
            all[index] = record
        } else {
            all.append(record)
        }
        records = all
    }

    private func resetLegacyState() {
        let legacyKeys = defaults.dictionaryRepresentation().keys.filter {
            $0.localizedCaseInsensitiveContains("kotlin") ||
            $0.localizedCaseInsensitiveContains("room") ||
            $0.localizedCaseInsensitiveContains("autoreconnect") ||
            $0.localizedCaseInsensitiveContains("autoReconnect")
        }
        legacyKeys.forEach { defaults.removeObject(forKey: $0) }
        defaults.removeObject(forKey: recordsKey)
    }
}

@MainActor
final class NativeLogStore: ObservableObject {
    static let shared = NativeLogStore()

    @Published private(set) var lines: [String] = []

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
        let formatter = ISO8601DateFormatter()
        let line = "\(level) \(formatter.string(from: Date())) \(message)"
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
