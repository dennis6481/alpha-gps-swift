import Combine
import sharedKit

struct DeviceRow: Identifiable, Hashable {
    let id: String
    let name: String
    let isConnected: Bool
    let isSaved: Bool
    let isTransmissionActive: Bool
    let isRemoteFeatureActive: Bool

    init(
        id: String,
        name: String,
        isConnected: Bool,
        isSaved: Bool,
        isTransmissionActive: Bool,
        isRemoteFeatureActive: Bool
    ) {
        self.id = id
        self.name = name
        self.isConnected = isConnected
        self.isSaved = isSaved
        self.isTransmissionActive = isTransmissionActive
        self.isRemoteFeatureActive = isRemoteFeatureActive
    }

    init(snapshot: IosSwiftDeviceSnapshot) {
        self.init(
            id: snapshot.identifier,
            name: snapshot.name,
            isConnected: snapshot.isConnected,
            isSaved: snapshot.isSaved,
            isTransmissionActive: snapshot.isTransmissionActive,
            isRemoteFeatureActive: snapshot.isRemoteFeatureActive
        )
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

    init(snapshot: IosSwiftSettingsSnapshot) {
        self.init(
            isAppEnabled: snapshot.isAppEnabled,
            isAutoScanEnabled: snapshot.isAutoScanEnabled,
            logLevel: snapshot.logLevel,
            availableLogLevels: snapshot.availableLogLevels as? [String] ?? []
        )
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

    private var devicesToken: IosObservationToken?
    private var pairingToken: IosObservationToken?
    private var logsToken: IosObservationToken?
    private var isDevicesScreenVisible = false
    private var isForeground = true

    init() {
        let snapshot = IosSwiftUiBridge.shared.settingsSnapshot()
        settings = SettingsState(snapshot: snapshot)
        showWelcome = snapshot.showWelcomeOnLaunch
        startObservers()
    }

    deinit {
        devicesToken?.cancel()
        pairingToken?.cancel()
        logsToken?.cancel()
    }

    func completeWelcome() {
        IosSwiftUiBridge.shared.completeWelcome()
        showWelcome = false
        setDevicesScreenVisible(true)
    }

    func setDevicesScreenVisible(_ visible: Bool) {
        isDevicesScreenVisible = visible
        syncScanning()
    }

    func setForeground(_ foreground: Bool) {
        isForeground = foreground
        if foreground && !IosSwiftUiBridge.shared.hasPreciseAccuracyAuthorization() {
            showPreciseLocationAlert = true
        }
        syncScanning()
    }

    func dismissPreciseLocationAlert() {
        showPreciseLocationAlert = false
    }

    func dismissPairingFailure() {
        pairingFailedDeviceName = nil
        IosSwiftUiBridge.shared.clearPairingFailure()
    }

    func setAppEnabled(_ enabled: Bool) {
        settings.isAppEnabled = enabled
        IosSwiftUiBridge.shared.setAppEnabled(enabled: enabled)
        syncScanning()
    }

    func setAutoScanEnabled(_ enabled: Bool) {
        settings.isAutoScanEnabled = enabled
        IosSwiftUiBridge.shared.setAutoScanEnabled(enabled: enabled)
        syncScanning()
    }

    func setLogLevel(_ level: String) {
        settings.logLevel = level
        IosSwiftUiBridge.shared.setLogLevel(level: level)
    }

    func confirmConnect(_ device: DeviceRow) {
        IosSwiftUiBridge.shared.connect(identifier: device.id) { _ in }
    }

    func forget(_ device: DeviceRow) {
        IosSwiftUiBridge.shared.forgetDevice(identifier: device.id) {}
    }

    func triggerAction(for device: DeviceRow) {
        guard device.isConnected else { return }
        _ = IosSwiftUiBridge.shared.triggerShutterSequence(identifier: device.id)
    }

    func clearLogs() {
        IosSwiftUiBridge.shared.clearLogs()
    }

    private func startObservers() {
        devicesToken = IosSwiftUiBridge.shared.observeDevices { [weak self] devices in
            guard let self else { return }
            self.devices = (devices as? [IosSwiftDeviceSnapshot] ?? []).map(DeviceRow.init)
        }

        pairingToken = IosSwiftUiBridge.shared.observePairingFailedDevice { [weak self] deviceName in
            self?.pairingFailedDeviceName = deviceName
        }

        logsToken = IosSwiftUiBridge.shared.observeLogs { [weak self] lines in
            self?.logs = lines as? [String] ?? []
        }
    }

    private func syncScanning() {
        IosSwiftUiBridge.shared.updateScanning(
            isDevicesScreenVisible: isDevicesScreenVisible,
            isForeground: isForeground
        )
    }
}
