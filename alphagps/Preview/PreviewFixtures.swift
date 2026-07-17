//
//  PreviewFixtures.swift
//  alphagps
//
//  Created by Rui Ma on 16/07/2026.
//

extension DeviceRow {
    static let previewConnectedDevice = DeviceRow(
        id: "preview-connected-camera",
        name: "Sony ILCE-7M4",
        transferState: .providingLocation,
        isSaved: true,
        isRemoteFeatureActive: true
    )

    static let previewNearbyDevice = DeviceRow(
        id: "preview-nearby-camera",
        name: "Sony ZV-E10",
        transferState: .tapToConnect,
        isSaved: false,
        isRemoteFeatureActive: false
    )
}

extension SettingsState {
    static let preview = SettingsState(
        isAppEnabled: true,
        isAutoScanEnabled: true,
        logLevel: "INFO",
        availableLogLevels: ["VERBOSE", "DEBUG", "INFO", "WARN", "ERROR"]
    )
}
