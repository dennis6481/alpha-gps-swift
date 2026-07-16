//
//  AppStorage.swift
//  alphagps
//
//  Created by Rui Ma on 16/07/2026.
//

import Foundation

@MainActor
final class AppStorage {
    static let shared = AppStorage()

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

    @discardableResult
    func mergeLearnedServiceUUIDs(identifier: String, name: String?, serviceUUIDs: [String]) -> [String] {
        guard !serviceUUIDs.isEmpty else {
            return record(for: identifier)?.learnedServiceUUIDs ?? []
        }
        var record = upsertRecord(identifier: identifier, name: name)
        let existing = Set(record.learnedServiceUUIDs.map { $0.uppercased() })
        let merged = existing.union(serviceUUIDs.map { $0.uppercased() })
        record.learnedServiceUUIDs = merged.sorted()
        replace(record)
        return record.learnedServiceUUIDs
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
