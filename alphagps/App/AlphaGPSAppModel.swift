//
//  AlphaGPSAppModel.swift
//  alphagps
//
//  Created by Rui Ma on 16/07/2026.
//

import Combine
import Observation

enum DeviceTransferState: Hashable {
    case tapToConnect
    case waitingForCamera
    case connecting
    case discoveringServices
    case preparingLocationLink
    case cameraConnected
    case waitingForLocationPermission
    case waitingForLocationFix
    case sendingLocation
    case providingLocation
    case locationUnavailable(String)
    case connectionFailed

    var statusText: String {
        switch self {
        case .tapToConnect:
            return "Tap to connect"
        case .waitingForCamera:
            return "Waiting for camera"
        case .connecting:
            return "Connecting..."
        case .discoveringServices:
            return "Discovering services..."
        case .preparingLocationLink:
            return "Preparing location link..."
        case .cameraConnected:
            return "Camera connected"
        case .waitingForLocationPermission:
            return "Waiting for location permission"
        case .waitingForLocationFix:
            return "Waiting for location fix"
        case .sendingLocation:
            return "Sending location to camera"
        case .providingLocation:
            return "Providing location to camera"
        case .locationUnavailable(let reason):
            return reason
        case .connectionFailed:
            return "Connection failed"
        }
    }

    var isConnected: Bool {
        switch self {
        case .cameraConnected, .waitingForLocationPermission, .waitingForLocationFix, .sendingLocation, .providingLocation, .locationUnavailable:
            return true
        case .tapToConnect, .waitingForCamera, .connecting, .discoveringServices, .preparingLocationLink, .connectionFailed:
            return false
        }
    }

    var isConnectionInProgress: Bool {
        switch self {
        case .connecting, .discoveringServices, .preparingLocationLink:
            return true
        case .tapToConnect, .waitingForCamera, .cameraConnected, .waitingForLocationPermission, .waitingForLocationFix, .sendingLocation, .providingLocation, .locationUnavailable, .connectionFailed:
            return false
        }
    }

    var isTransmissionActive: Bool {
        self == .providingLocation
    }
}

struct DeviceRow: Identifiable, Hashable {
    let id: String
    let name: String
    let transferState: DeviceTransferState
    let isSaved: Bool
    let isRemoteFeatureActive: Bool

    var statusText: String { transferState.statusText }
    var isConnected: Bool { transferState.isConnected }
    var isConnectionInProgress: Bool { transferState.isConnectionInProgress }
    var isTransmissionActive: Bool { transferState.isTransmissionActive }

    init(
        id: String,
        name: String,
        transferState: DeviceTransferState,
        isSaved: Bool,
        isRemoteFeatureActive: Bool
    ) {
        self.id = id
        self.name = name
        self.transferState = transferState
        self.isSaved = isSaved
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
@Observable
final class AlphaGPSAppModel {
    var devices: [DeviceRow] = []
    var logs: [String] = []
    var settings: SettingsState
    var showWelcome: Bool
    var pairingFailedDeviceName: String?
    var showPreciseLocationAlert = false

    @ObservationIgnored private let service = CameraConnectionService.shared
    @ObservationIgnored private var cancellables: Set<AnyCancellable> = []

    init() {
        service.ensureInitialized()
        devices = service.devices
        logs = service.logs
        settings = service.settings
        showWelcome = service.showWelcome
        pairingFailedDeviceName = service.pairingFailedDeviceName
        showPreciseLocationAlert = service.showPreciseLocationAlert
        bindService()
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
        service.$devices
            .sink { [weak self] devices in
                self?.devices = devices
            }
            .store(in: &cancellables)

        service.$logs
            .sink { [weak self] logs in
                self?.logs = logs
            }
            .store(in: &cancellables)

        service.$settings
            .sink { [weak self] settings in
                self?.settings = settings
            }
            .store(in: &cancellables)

        service.$showWelcome
            .sink { [weak self] showWelcome in
                self?.showWelcome = showWelcome
            }
            .store(in: &cancellables)

        service.$pairingFailedDeviceName
            .sink { [weak self] deviceName in
                self?.pairingFailedDeviceName = deviceName
            }
            .store(in: &cancellables)

        service.$showPreciseLocationAlert
            .sink { [weak self] showAlert in
                self?.showPreciseLocationAlert = showAlert
            }
            .store(in: &cancellables)
    }
}
