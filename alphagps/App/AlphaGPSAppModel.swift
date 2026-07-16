//
//  AlphaGPSAppModel.swift
//  alphagps
//
//  Created by Rui Ma on 16/07/2026.
//

import Combine

struct DeviceRow: Identifiable, Hashable {
    let id: String
    let name: String
    let statusText: String
    let isConnected: Bool
    let isSaved: Bool
    let isConnectionInProgress: Bool
    let isTransmissionActive: Bool
    let isRemoteFeatureActive: Bool

    init(
        id: String,
        name: String,
        statusText: String,
        isConnected: Bool,
        isSaved: Bool,
        isConnectionInProgress: Bool,
        isTransmissionActive: Bool,
        isRemoteFeatureActive: Bool
    ) {
        self.id = id
        self.name = name
        self.statusText = statusText
        self.isConnected = isConnected
        self.isSaved = isSaved
        self.isConnectionInProgress = isConnectionInProgress
        self.isTransmissionActive = isTransmissionActive
        self.isRemoteFeatureActive = isRemoteFeatureActive
    }
}

struct SettingsState {
    var isAppEnabled: Bool
    var isAutoScanEnabled: Bool
    var logLevel: String
    var availableLogLevels: [String]

    init(
        isAppEnabled: Bool,
        isAutoScanEnabled: Bool,
        logLevel: String,
        availableLogLevels: [String]
    ) {
        self.isAppEnabled = isAppEnabled
        self.isAutoScanEnabled = isAutoScanEnabled
        self.logLevel = logLevel
        self.availableLogLevels = availableLogLevels
    }
}

@MainActor
final class AlphaGPSAppModel: ObservableObject {
    @Published var devices: [DeviceRow] = []
    @Published var logs: [String] = []
    @Published var settings: SettingsState
    @Published var showWelcome: Bool
    @Published var pairingFailedDeviceName: String?
    @Published var showPreciseLocationAlert = false

    private let service = CameraConnectionService.shared
    private let liveActivityManager = AlphaGPSLiveActivityManager.shared
    private var cancellables: Set<AnyCancellable> = []

    init() {
        service.ensureInitialized()
        devices = service.devices
        logs = service.logs
        settings = service.settings
        showWelcome = service.showWelcome
        pairingFailedDeviceName = service.pairingFailedDeviceName
        showPreciseLocationAlert = service.showPreciseLocationAlert
        bindService()
        syncLiveActivity()
    }

    func completeWelcome() {
        service.completeWelcome()
    }

    func setDevicesScreenVisible(_ visible: Bool) {
        service.setDevicesScreenVisible(visible)
    }

    func setForeground(_ foreground: Bool) {
        service.setForeground(foreground)
    }

    func dismissPreciseLocationAlert() {
        service.dismissPreciseLocationAlert()
    }

    func dismissPairingFailure() {
        service.dismissPairingFailure()
    }

    func setAppEnabled(_ enabled: Bool) {
        service.setAppEnabled(enabled)
    }

    func setAutoScanEnabled(_ enabled: Bool) {
        service.setAutoScanEnabled(enabled)
    }

    func setLogLevel(_ level: String) {
        service.setLogLevel(level)
    }

    func confirmConnect(_ device: DeviceRow) {
        service.connect(device)
    }

    func forget(_ device: DeviceRow) {
        service.forget(device)
    }

    func triggerAction(for device: DeviceRow) {
        service.triggerAction(for: device)
    }

    func clearLogs() {
        service.clearLogs()
    }

    private func bindService() {
        service.$devices.assign(to: &$devices)
        service.$logs.assign(to: &$logs)
        service.$settings.assign(to: &$settings)
        service.$showWelcome.assign(to: &$showWelcome)
        service.$pairingFailedDeviceName.assign(to: &$pairingFailedDeviceName)
        service.$showPreciseLocationAlert.assign(to: &$showPreciseLocationAlert)

        service.$devices
            .sink { [weak self] _ in
                self?.syncLiveActivity()
            }
            .store(in: &cancellables)

        service.$settings
            .sink { [weak self] _ in
                self?.syncLiveActivity()
            }
            .store(in: &cancellables)
    }

    private func syncLiveActivity() {
        liveActivityManager.sync(settings: service.settings, devices: service.devices)
    }
}
