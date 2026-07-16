extension DeviceRow {
    static let previewConnectedDevice = DeviceRow(
        id: "preview-connected-camera",
        name: "Sony ILCE-7M4",
        isConnected: true,
        isSaved: true,
        isTransmissionActive: true,
        isRemoteFeatureActive: true
    )

    static let previewNearbyDevice = DeviceRow(
        id: "preview-nearby-camera",
        name: "Sony ZV-E10",
        isConnected: false,
        isSaved: false,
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
