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
        statusText: "Providing location to camera",
        isConnected: true,
        isSaved: true,
        isConnectionInProgress: false,
        isTransmissionActive: true,
        isRemoteFeatureActive: true
    )

    static let previewNearbyDevice = DeviceRow(
        id: "preview-nearby-camera",
        name: "Sony ZV-E10",
        statusText: "Tap to connect",
        isConnected: false,
        isSaved: false,
        isConnectionInProgress: false,
        isTransmissionActive: false,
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
