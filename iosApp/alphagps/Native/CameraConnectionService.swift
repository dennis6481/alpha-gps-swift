import Combine
import CoreBluetooth
import CoreLocation
import Foundation

enum CameraSessionPhase: String {
    case disconnected
    case connecting
    case connected
    case discoveringServices
    case readingConfig
    case enablingGps
    case lockingGps
    case syncingTime
    case transmitting
    case error
}

private enum GattOperationKind {
    case discoverServices
    case read(CBUUID)
    case write(CBUUID)
    case subscribe(CBUUID)
}

private enum GattOperationResult {
    case success(Data?)
    case failure
    case timeout
    case notInitiated
}

private final class PendingGattOperation {
    let kind: GattOperationKind
    let continuation: CheckedContinuation<GattOperationResult, Never>
    var timeoutTask: Task<Void, Never>?

    init(kind: GattOperationKind, continuation: CheckedContinuation<GattOperationResult, Never>) {
        self.kind = kind
        self.continuation = continuation
    }
}

private final class CameraSession {
    let identifier: String
    let peripheral: CBPeripheral
    var phase: CameraSessionPhase = .connected
    var characteristics: [CBUUID: CBCharacteristic] = [:]
    var notifiableCharacteristics: [CBCharacteristic] = []
    var pendingOperation: PendingGattOperation?
    var operationChain: Task<Void, Never>?
    var locationConfig = LocationDataConfig(shouldSendTimeZoneAndDst: false)
    var remoteFeatureActive = false
    var discoveredServiceCount = 0
    var pairingGateCharacteristic: CBCharacteristic?
    var pairingRetryCount = 0
    var hasRetriedConfigRead = false
    var remoteProbeTask: Task<Void, Never>?
    var shutterSequenceTask: Task<Void, Never>?

    init(identifier: String, peripheral: CBPeripheral) {
        self.identifier = identifier.uppercased()
        self.peripheral = peripheral
    }
}

struct DeviceDetailState {
    var isDeviceEnabled: Bool
    var isRemoteControlEnabled: Bool

    init(isDeviceEnabled: Bool = true, isRemoteControlEnabled: Bool = false) {
        self.isDeviceEnabled = isDeviceEnabled
        self.isRemoteControlEnabled = isRemoteControlEnabled
    }
}

@MainActor
final class CameraConnectionService: NSObject, ObservableObject {
    static let shared = CameraConnectionService()

    @Published private(set) var devices: [DeviceRow] = []
    @Published private(set) var logs: [String] = []
    @Published var settings: SettingsState
    @Published var showWelcome: Bool
    @Published var pairingFailedDeviceName: String?
    @Published var showPreciseLocationAlert = false

    private let storage = NativeAppStorage.shared
    private let logStore = NativeLogStore.shared
    private let locationManager = CLLocationManager()
    private var logCancellable: AnyCancellable?
    private var central: CBCentralManager?
    private var discovered: [String: CBPeripheral] = [:]
    private var sessions: [String: CameraSession] = [:]
    private var isDevicesScreenVisible = false
    private var isForeground = true
    private var latestLocation: CLLocation?
    private var hasSessionLocation = false
    private var locationTimer: Timer?

    private let serviceUUIDs = [
        CBUUID(string: SonyBluetoothConstants.locationServiceUUID),
        CBUUID(string: SonyBluetoothConstants.controlServiceUUID),
        CBUUID(string: SonyBluetoothConstants.remoteServiceUUID)
    ]

    private let knownCharacteristicUUIDs = [
        CBUUID(string: SonyBluetoothConstants.locationWriteUUID),
        CBUUID(string: SonyBluetoothConstants.configReadUUID),
        CBUUID(string: SonyBluetoothConstants.gpsUnlockUUID),
        CBUUID(string: SonyBluetoothConstants.gpsLockUUID),
        CBUUID(string: SonyBluetoothConstants.locationEnabledUUID),
        CBUUID(string: SonyBluetoothConstants.timeSyncUUID),
        CBUUID(string: SonyBluetoothConstants.remoteCommandUUID),
        CBUUID(string: SonyBluetoothConstants.remoteStatusUUID)
    ]

    private override init() {
        let initialSettings = SettingsState(
            isAppEnabled: storage.isAppEnabled,
            isAutoScanEnabled: storage.isAutoScanEnabled,
            logLevel: storage.logLevel,
            availableLogLevels: ["VERBOSE", "DEBUG", "INFO", "WARN", "ERROR"]
        )
        settings = initialSettings
        showWelcome = storage.showWelcomeOnLaunch
        super.init()
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyBest
        locationManager.allowsBackgroundLocationUpdates = true
        locationManager.pausesLocationUpdatesAutomatically = false
        logs = logStore.lines
        logCancellable = logStore.$lines.sink { [weak self] lines in
            Task { @MainActor in
                self?.logs = lines
            }
        }
    }

    func ensureInitialized() {
        guard central == nil else { return }
        central = CBCentralManager(
            delegate: self,
            queue: .main,
            options: [CBCentralManagerOptionRestoreIdentifierKey: "com.saschl.cameragps.central.native"]
        )
        logStore.info("Native Bluetooth service initialized")
        refreshDevices()
    }

    func completeWelcome() {
        storage.showWelcomeOnLaunch = false
        showWelcome = false
        setDevicesScreenVisible(true)
    }

    func setDevicesScreenVisible(_ visible: Bool) {
        isDevicesScreenVisible = visible
        syncScanning()
    }

    func setForeground(_ foreground: Bool) {
        isForeground = foreground
        if foreground && !hasPreciseAccuracyAuthorization() {
            showPreciseLocationAlert = true
        }
        syncScanning()
    }

    func dismissPreciseLocationAlert() {
        showPreciseLocationAlert = false
    }

    func dismissPairingFailure() {
        pairingFailedDeviceName = nil
    }

    func setAppEnabled(_ enabled: Bool) {
        storage.isAppEnabled = enabled
        settings.isAppEnabled = enabled
        if enabled {
            syncScanning()
            reconnectToSavedDevices()
        } else {
            forceShutdownAllConnections()
        }
    }

    func setAutoScanEnabled(_ enabled: Bool) {
        storage.isAutoScanEnabled = enabled
        settings.isAutoScanEnabled = enabled
        syncScanning()
    }

    func setLogLevel(_ level: String) {
        storage.logLevel = level
        settings.logLevel = level
        logStore.info("Log level set to \(level)")
    }

    func connect(_ device: DeviceRow) {
        ensureInitialized()
        let identifier = device.id.uppercased()
        guard storage.record(for: identifier)?.isDeviceEnabled ?? true else { return }
        guard let peripheral = discovered[identifier] else {
            logStore.warning("Cannot connect to \(device.name): peripheral is not discovered")
            return
        }
        _ = storage.upsertRecord(identifier: identifier, name: peripheral.name ?? device.name)
        if peripheral.state == .connected {
            attachConnectedPeripheral(peripheral)
            beginHandshake(for: identifier)
            return
        }
        session(for: peripheral).phase = .connecting
        central?.connect(peripheral, options: nil)
        refreshDevices()
    }

    func forget(_ device: DeviceRow) {
        let identifier = device.id.uppercased()
        disconnect(identifier: identifier)
        discovered.removeValue(forKey: identifier)
        sessions.removeValue(forKey: identifier)
        storage.deleteRecord(identifier: identifier)
        logStore.info("Forgot device \(device.name)")
        refreshDevices()
        updateLocationTracking()
    }

    func triggerAction(for device: DeviceRow) {
        triggerShutterSequence(identifier: device.id)
    }

    func clearLogs() {
        logStore.clear()
    }

    func loadDeviceDetail(identifier: String, deviceName: String?) -> DeviceDetailState {
        let record = storage.upsertRecord(identifier: identifier, name: deviceName)
        return DeviceDetailState(
            isDeviceEnabled: record.isDeviceEnabled,
            isRemoteControlEnabled: record.isRemoteControlEnabled
        )
    }

    func setDeviceEnabled(identifier: String, deviceName: String?, enabled: Bool) -> DeviceDetailState {
        _ = storage.upsertRecord(identifier: identifier, name: deviceName)
        storage.setDeviceEnabled(identifier: identifier, enabled: enabled)
        if !enabled {
            setRemoteStatusMonitoring(identifier: identifier, enabled: false)
            disconnect(identifier: identifier)
        } else if settings.isAppEnabled {
            reconnectToSavedDevices()
        }
        refreshDevices()
        return loadDeviceDetail(identifier: identifier, deviceName: deviceName)
    }

    func setRemoteControlEnabled(identifier: String, deviceName: String?, enabled: Bool) -> DeviceDetailState {
        _ = storage.upsertRecord(identifier: identifier, name: deviceName)
        storage.setRemoteControlEnabled(identifier: identifier, enabled: enabled)
        setRemoteStatusMonitoring(identifier: identifier, enabled: enabled)
        refreshDevices()
        return loadDeviceDetail(identifier: identifier, deviceName: deviceName)
    }

    private func hasPreciseAccuracyAuthorization() -> Bool {
        locationManager.accuracyAuthorization == .fullAccuracy
    }

    private func syncScanning() {
        ensureInitialized()
        let shouldScan = isDevicesScreenVisible && isForeground && settings.isAppEnabled && settings.isAutoScanEnabled
        guard central?.state == .poweredOn else { return }
        if shouldScan {
            central?.scanForPeripherals(withServices: nil, options: nil)
            logStore.debug("Bluetooth scan started")
        } else {
            central?.stopScan()
        }
    }

    private func reconnectToSavedDevices() {
        guard settings.isAppEnabled, central?.state == .poweredOn else { return }
        let identifiers = storage.records.compactMap { UUID(uuidString: $0.id) }
        guard !identifiers.isEmpty else { return }
        central?.retrievePeripherals(withIdentifiers: identifiers).forEach { peripheral in
            let id = peripheral.identifier.uuidString.uppercased()
            guard storage.record(for: id)?.isDeviceEnabled ?? true else { return }
            discovered[id] = peripheral
            if peripheral.state == .connected {
                attachConnectedPeripheral(peripheral)
                beginHandshake(for: id)
            } else if sessions[id]?.phase != .connecting {
                session(for: peripheral).phase = .connecting
                central?.connect(peripheral, options: nil)
            }
        }
        refreshDevices()
    }

    private func disconnect(identifier: String) {
        let id = identifier.uppercased()
        sessions[id]?.remoteProbeTask?.cancel()
        sessions[id]?.shutterSequenceTask?.cancel()
        sessions[id]?.operationChain?.cancel()
        if let peripheral = sessions[id]?.peripheral ?? discovered[id], central?.state == .poweredOn {
            central?.cancelPeripheralConnection(peripheral)
        }
        sessions.removeValue(forKey: id)
        refreshDevices()
        updateLocationTracking()
    }

    private func forceShutdownAllConnections() {
        central?.stopScan()
        sessions.values.forEach { session in
            session.remoteProbeTask?.cancel()
            session.shutterSequenceTask?.cancel()
            session.operationChain?.cancel()
            central?.cancelPeripheralConnection(session.peripheral)
        }
        sessions.removeAll()
        stopLocationUpdates()
        refreshDevices()
    }

    private func session(for peripheral: CBPeripheral) -> CameraSession {
        let id = peripheral.identifier.uuidString.uppercased()
        if let existing = sessions[id] { return existing }
        peripheral.delegate = self
        let session = CameraSession(identifier: id, peripheral: peripheral)
        sessions[id] = session
        return session
    }

    private func attachConnectedPeripheral(_ peripheral: CBPeripheral) {
        let id = peripheral.identifier.uuidString.uppercased()
        discovered[id] = peripheral
        let session = session(for: peripheral)
        session.phase = .connected
        peripheral.delegate = self
        logStore.info("Connected to \(peripheral.name ?? id)")
        refreshDevices()
    }

    private func beginHandshake(for identifier: String) {
        guard let session = sessions[identifier.uppercased()] else { return }
        session.remoteProbeTask?.cancel()
        session.remoteFeatureActive = false
        session.locationConfig = LocationDataConfig(shouldSendTimeZoneAndDst: false)
        enqueue(identifier: session.identifier) { [weak self] in
            guard let self else { return }
            session.phase = .discoveringServices
            refreshDevices()
            let discovery = await performOperation(.discoverServices, session: session, timeout: 30)
            guard case .success = discovery else {
                failSession(session, reason: "Service discovery failed")
                return
            }
            await runHandshake(session)
        }
    }

    private func runHandshake(_ session: CameraSession) async {
        let id = session.identifier
        if hasCharacteristic(SonyBluetoothConstants.configReadUUID, in: session) {
            session.phase = .readingConfig
            refreshDevices()
            let result = await performOperation(.read(CBUUID(string: SonyBluetoothConstants.configReadUUID)), session: session, timeout: 15)
            switch result {
            case .success(let value):
                session.locationConfig = LocationDataConfig(shouldSendTimeZoneAndDst: RemoteControlParser.hasTimeZoneDstFlag(value ?? Data()))
            case .failure where !session.hasRetriedConfigRead:
                session.hasRetriedConfigRead = true
                let retry = await performOperation(.read(CBUUID(string: SonyBluetoothConstants.configReadUUID)), session: session, timeout: 15)
                guard case .success(let value) = retry else {
                    failSession(session, reason: "Config read failed")
                    return
                }
                session.locationConfig = LocationDataConfig(shouldSendTimeZoneAndDst: RemoteControlParser.hasTimeZoneDstFlag(value ?? Data()))
            default:
                failSession(session, reason: "Config read failed")
                return
            }
        }

        if hasCharacteristic(SonyBluetoothConstants.gpsUnlockUUID, in: session) {
            session.phase = .enablingGps
            refreshDevices()
            let result = await write(SonyBluetoothConstants.gpsUnlockUUID, value: SonyBluetoothConstants.gpsEnableCommand, session: session)
            guard case .success = result else {
                failSession(session, reason: "GPS unlock failed")
                return
            }
        }

        if hasCharacteristic(SonyBluetoothConstants.gpsLockUUID, in: session) {
            session.phase = .lockingGps
            refreshDevices()
            let result = await write(SonyBluetoothConstants.gpsLockUUID, value: SonyBluetoothConstants.gpsEnableCommand, session: session)
            guard case .success = result else {
                failSession(session, reason: "GPS lock failed")
                return
            }
        }

        if hasCharacteristic(SonyBluetoothConstants.timeSyncUUID, in: session) {
            session.phase = .syncingTime
            refreshDevices()
            _ = await write(SonyBluetoothConstants.timeSyncUUID, value: LocationPacketBuilder.buildTimeSyncPacket(), session: session)
        }

        guard storage.record(for: id)?.isDeviceEnabled ?? true else {
            disconnect(identifier: id)
            return
        }
        session.phase = .transmitting
        logStore.info("Ready for location transfer: \(session.peripheral.name ?? id)")
        pairingFailedDeviceName = nil
        refreshDevices()
        onDeviceReady(session)
        if storage.record(for: id)?.isRemoteControlEnabled == true {
            setRemoteStatusMonitoring(identifier: id, enabled: true)
        }
    }

    private func write(_ uuidString: String, value: Data, session: CameraSession) async -> GattOperationResult {
        await performOperation(.write(CBUUID(string: uuidString)), session: session, value: value, timeout: 15)
    }

    private func enqueue(identifier: String, operation: @escaping @MainActor () async -> Void) {
        guard let session = sessions[identifier.uppercased()] else { return }
        let previous = session.operationChain
        session.operationChain = Task { @MainActor in
            await previous?.value
            guard !Task.isCancelled else { return }
            await operation()
        }
    }

    private func performOperation(
        _ kind: GattOperationKind,
        session: CameraSession,
        value: Data? = nil,
        timeout: TimeInterval
    ) async -> GattOperationResult {
        guard session.peripheral.state == .connected else { return .notInitiated }
        if session.pendingOperation != nil {
            return .notInitiated
        }

        return await withCheckedContinuation { continuation in
            let pending = PendingGattOperation(kind: kind, continuation: continuation)
            session.pendingOperation = pending
            pending.timeoutTask = Task { @MainActor in
                try? await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
                guard session.pendingOperation === pending else { return }
                session.pendingOperation = nil
                pending.continuation.resume(returning: .timeout)
            }

            let initiated: Bool
            switch kind {
            case .discoverServices:
                session.characteristics.removeAll()
                session.notifiableCharacteristics.removeAll()
                session.discoveredServiceCount = 0
                session.pairingGateCharacteristic = nil
                session.peripheral.discoverServices(serviceUUIDs)
                initiated = true
            case .read(let uuid):
                guard let characteristic = session.characteristics[uuid] else {
                    initiated = false
                    break
                }
                session.peripheral.readValue(for: characteristic)
                initiated = true
            case .write(let uuid):
                guard let characteristic = session.characteristics[uuid], let value else {
                    initiated = false
                    break
                }
                session.peripheral.writeValue(value, for: characteristic, type: .withResponse)
                initiated = true
            case .subscribe(let uuid):
                guard let characteristic = session.characteristics[uuid] else {
                    initiated = false
                    break
                }
                if characteristic.isNotifying {
                    completePending(for: session, result: .success(nil))
                    initiated = true
                } else {
                    session.peripheral.setNotifyValue(true, for: characteristic)
                    initiated = true
                }
            }

            if !initiated {
                session.pendingOperation = nil
                pending.timeoutTask?.cancel()
                pending.continuation.resume(returning: .notInitiated)
            }
        }
    }

    private func completePending(for session: CameraSession, result: GattOperationResult) {
        guard let pending = session.pendingOperation else { return }
        pending.timeoutTask?.cancel()
        session.pendingOperation = nil
        pending.continuation.resume(returning: result)
    }

    private func failSession(_ session: CameraSession, reason: String) {
        session.phase = .error
        logStore.error("\(reason): \(session.peripheral.name ?? session.identifier)")
        central?.cancelPeripheralConnection(session.peripheral)
        refreshDevices()
        updateLocationTracking()
    }

    private func hasCharacteristic(_ uuidString: String, in session: CameraSession) -> Bool {
        session.characteristics[CBUUID(string: uuidString)] != nil
    }

    private func refreshDevices() {
        var ids = Array(Set(discovered.keys).union(storage.records.map(\.id)))
        ids.sort { lhs, rhs in
            let lhsSaved = storage.record(for: lhs) != nil
            let rhsSaved = storage.record(for: rhs) != nil
            if lhsSaved != rhsSaved { return lhsSaved && !rhsSaved }
            return displayName(for: lhs) < displayName(for: rhs)
        }

        devices = ids.map { id in
            let session = sessions[id]
            let record = storage.record(for: id)
            let ready = session?.phase == .transmitting
            return DeviceRow(
                id: id,
                name: displayName(for: id),
                isConnected: ready,
                isSaved: record != nil,
                isTransmissionActive: ready && locationTimer != nil,
                isRemoteFeatureActive: session?.remoteFeatureActive == true
            )
        }
    }

    private func displayName(for identifier: String) -> String {
        discovered[identifier]?.name ?? storage.record(for: identifier)?.name ?? "Unknown device"
    }

    private func readySessions() -> [CameraSession] {
        sessions.values.filter { $0.phase == .transmitting }
    }

    private func onDeviceReady(_ session: CameraSession) {
        startLocationUpdatesIfNeeded()
        sendImmediateIfCached(to: session)
    }

    private func updateLocationTracking() {
        if readySessions().isEmpty || !settings.isAppEnabled {
            stopLocationUpdates()
        } else {
            startLocationUpdatesIfNeeded()
        }
        refreshDevices()
    }

    private func startLocationUpdatesIfNeeded() {
        guard settings.isAppEnabled, !readySessions().isEmpty else { return }
        if locationManager.authorizationStatus == .notDetermined {
            locationManager.requestAlwaysAuthorization()
        }
        latestLocation = latestLocation?.timestamp.timeIntervalSinceNow.magnitude ?? .infinity <= SonyBluetoothConstants.maxImmediateFixAge ? latestLocation : nil
        locationManager.startUpdatingLocation()
        if locationTimer == nil {
            locationTimer = Timer.scheduledTimer(withTimeInterval: SonyBluetoothConstants.locationUpdateInterval, repeats: true) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.sendLocationToReadySessions()
                }
            }
            logStore.info("Starting location transmission")
        }
        refreshDevices()
    }

    private func stopLocationUpdates() {
        locationManager.stopUpdatingLocation()
        locationTimer?.invalidate()
        locationTimer = nil
        hasSessionLocation = false
        logStore.info("Stopped location transmission")
    }

    private func sendImmediateIfCached(to session: CameraSession) {
        guard let location = latestLocation else { return }
        let age = -location.timestamp.timeIntervalSinceNow
        guard hasSessionLocation || age <= SonyBluetoothConstants.maxImmediateFixAge else { return }
        sendLocation(location, to: session)
    }

    private func sendLocationToReadySessions() {
        guard let location = latestLocation else {
            logStore.warning("Periodic timer - no location available to send")
            return
        }
        readySessions().forEach { sendLocation(location, to: $0) }
    }

    private func sendLocation(_ location: CLLocation, to session: CameraSession) {
        let packet = LocationPacketBuilder.buildLocationDataPacket(
            config: session.locationConfig,
            latitude: location.coordinate.latitude,
            longitude: location.coordinate.longitude
        )
        enqueue(identifier: session.identifier) { [weak self] in
            guard let self else { return }
            _ = await write(SonyBluetoothConstants.locationWriteUUID, value: packet, session: session)
            logStore.debug("Location packet sent to \(session.peripheral.name ?? session.identifier)")
        }
    }

    private func shouldAcceptLocation(_ newLocation: CLLocation) -> Bool {
        guard newLocation.horizontalAccuracy >= 0 else { return true }
        guard let current = latestLocation, current.horizontalAccuracy >= 0 else { return true }
        let accuracyDifference = newLocation.horizontalAccuracy - current.horizontalAccuracy
        if accuracyDifference <= SonyBluetoothConstants.accuracyThresholdMeters { return true }
        return newLocation.timestamp.timeIntervalSince(current.timestamp) > SonyBluetoothConstants.maxImmediateFixAge
    }

    private func setRemoteStatusMonitoring(identifier: String, enabled: Bool) {
        let id = identifier.uppercased()
        guard let session = sessions[id] else { return }
        session.remoteProbeTask?.cancel()
        if enabled, session.phase == .transmitting, hasCharacteristic(SonyBluetoothConstants.remoteStatusUUID, in: session) {
            enqueue(identifier: id) { [weak self] in
                guard let self else { return }
                _ = await performOperation(.subscribe(CBUUID(string: SonyBluetoothConstants.remoteStatusUUID)), session: session, timeout: 15)
            }
            guard hasCharacteristic(SonyBluetoothConstants.remoteCommandUUID, in: session) else { return }
            session.remoteProbeTask = Task { @MainActor in
                try? await Task.sleep(nanoseconds: 500_000_000)
                while !Task.isCancelled, session.phase == .transmitting, !session.remoteFeatureActive {
                    _ = await self.write(SonyBluetoothConstants.remoteCommandUUID, value: SonyBluetoothConstants.probeCommand, session: session)
                    try? await Task.sleep(nanoseconds: 3_000_000_000)
                }
            }
        }
    }

    private func triggerShutterSequence(identifier: String) {
        let id = identifier.uppercased()
        guard let session = sessions[id], session.phase == .transmitting, session.remoteFeatureActive else { return }
        guard session.shutterSequenceTask == nil else { return }
        session.shutterSequenceTask = Task { @MainActor in
            defer { session.shutterSequenceTask = nil }
            _ = await write(SonyBluetoothConstants.remoteCommandUUID, value: SonyBluetoothConstants.halfShutterDownCommand, session: session)
            try? await Task.sleep(nanoseconds: 300_000_000)
            _ = await write(SonyBluetoothConstants.remoteCommandUUID, value: SonyBluetoothConstants.fullShutterDownCommand, session: session)
            try? await Task.sleep(nanoseconds: 300_000_000)
            _ = await write(SonyBluetoothConstants.remoteCommandUUID, value: SonyBluetoothConstants.fullShutterUpCommand, session: session)
            _ = await write(SonyBluetoothConstants.remoteCommandUUID, value: SonyBluetoothConstants.halfShutterUpCommand, session: session)
        }
    }
}

extension CameraConnectionService: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            logStore.info("Bluetooth powered on")
            syncScanning()
            reconnectToSavedDevices()
        default:
            logStore.warning("Bluetooth state changed: \(central.state.rawValue)")
            refreshDevices()
        }
    }

    func centralManager(_ central: CBCentralManager, willRestoreState dict: [String: Any]) {
        guard settings.isAppEnabled else { return }
        let peripherals = dict[CBCentralManagerRestoredStatePeripheralsKey] as? [CBPeripheral] ?? []
        peripherals.forEach { peripheral in
            let id = peripheral.identifier.uuidString.uppercased()
            guard storage.record(for: id)?.isDeviceEnabled ?? true else {
                central.cancelPeripheralConnection(peripheral)
                return
            }
            discovered[id] = peripheral
            peripheral.delegate = self
            if peripheral.state == .connected {
                attachConnectedPeripheral(peripheral)
                beginHandshake(for: id)
            }
        }
        logStore.info("Restored \(peripherals.count) Bluetooth peripheral(s)")
        refreshDevices()
    }

    func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi RSSI: NSNumber
    ) {
        guard let manufacturerData = advertisementData[CBAdvertisementDataManufacturerDataKey] as? Data,
              manufacturerData.count >= 2 else { return }
        let companyId = UInt16(manufacturerData[0]) | (UInt16(manufacturerData[1]) << 8)
        guard companyId == 0x012D else { return }
        let id = peripheral.identifier.uuidString.uppercased()
        discovered[id] = peripheral
        refreshDevices()
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        let id = peripheral.identifier.uuidString.uppercased()
        _ = storage.upsertRecord(identifier: id, name: peripheral.name)
        attachConnectedPeripheral(peripheral)
        beginHandshake(for: id)
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        let id = peripheral.identifier.uuidString.uppercased()
        sessions[id]?.phase = .error
        logStore.error("Failed to connect to \(peripheral.name ?? id): \(error?.localizedDescription ?? "unknown error")")
        refreshDevices()
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        let id = peripheral.identifier.uuidString.uppercased()
        sessions[id]?.pendingOperation?.timeoutTask?.cancel()
        sessions[id]?.remoteProbeTask?.cancel()
        sessions[id]?.shutterSequenceTask?.cancel()
        sessions[id]?.operationChain?.cancel()
        sessions.removeValue(forKey: id)
        logStore.info("Disconnected from \(peripheral.name ?? id)")
        refreshDevices()
        updateLocationTracking()
    }
}

extension CameraConnectionService: CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        let id = peripheral.identifier.uuidString.uppercased()
        guard let session = sessions[id] else { return }
        guard error == nil, let services = peripheral.services, !services.isEmpty else {
            completePending(for: session, result: .failure)
            return
        }
        session.discoveredServiceCount = services.count
        services.forEach { peripheral.discoverCharacteristics(nil, for: $0) }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        let id = peripheral.identifier.uuidString.uppercased()
        guard let session = sessions[id] else { return }
        if error == nil {
            service.characteristics?.forEach { characteristic in
                if knownCharacteristicUUIDs.contains(characteristic.uuid) {
                    session.characteristics[characteristic.uuid] = characteristic
                }
                if characteristic.properties.contains(.notify) || characteristic.properties.contains(.indicate) {
                    session.notifiableCharacteristics.append(characteristic)
                }
            }
        }
        session.discoveredServiceCount -= 1
        guard session.discoveredServiceCount <= 0 else { return }
        if let gate = session.notifiableCharacteristics.first {
            session.pairingGateCharacteristic = gate
            peripheral.setNotifyValue(true, for: gate)
        } else {
            completePending(for: session, result: .success(nil))
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        let id = peripheral.identifier.uuidString.uppercased()
        guard let session = sessions[id] else { return }
        if session.pairingGateCharacteristic === characteristic {
            if let nsError = error as NSError?, nsError.code == 5 || nsError.code == 15 {
                session.pairingRetryCount += 1
                if session.pairingRetryCount > 3 {
                    pairingFailedDeviceName = peripheral.name ?? displayName(for: id)
                    completePending(for: session, result: .failure)
                    central?.cancelPeripheralConnection(peripheral)
                    return
                }
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 3_000_000_000)
                    peripheral.setNotifyValue(true, for: characteristic)
                }
                return
            }
            if error == nil, characteristic.isNotifying {
                peripheral.setNotifyValue(false, for: characteristic)
            }
            session.pairingGateCharacteristic = nil
            completePending(for: session, result: .success(nil))
            return
        }
        completePending(for: session, result: error == nil ? .success(nil) : .failure)
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        let id = peripheral.identifier.uuidString.uppercased()
        guard let session = sessions[id] else { return }
        let value = characteristic.value ?? Data()
        if characteristic.uuid == CBUUID(string: SonyBluetoothConstants.configReadUUID) {
            completePending(for: session, result: error == nil ? .success(value) : .failure)
            return
        }
        if characteristic.uuid == CBUUID(string: SonyBluetoothConstants.remoteStatusUUID) {
            let wasActive = session.remoteFeatureActive
            let active = RemoteControlParser.isRemoteFeatureActive(value)
            session.remoteFeatureActive = active
            if active {
                session.remoteProbeTask?.cancel()
                session.remoteProbeTask = nil
            } else if wasActive, storage.record(for: id)?.isRemoteControlEnabled == true {
                setRemoteStatusMonitoring(identifier: id, enabled: true)
            }
            if RemoteControlParser.shouldSendShutterUp(value), session.shutterSequenceTask == nil {
                enqueue(identifier: id) { [weak self] in
                    guard let self else { return }
                    _ = await write(SonyBluetoothConstants.remoteCommandUUID, value: SonyBluetoothConstants.fullShutterUpCommand, session: session)
                }
            }
            refreshDevices()
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        let id = peripheral.identifier.uuidString.uppercased()
        guard let session = sessions[id] else { return }
        completePending(for: session, result: error == nil ? .success(nil) : .failure)
    }
}

extension CameraConnectionService: CLLocationManagerDelegate {
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        if manager.authorizationStatus == .authorizedAlways || manager.authorizationStatus == .authorizedWhenInUse {
            startLocationUpdatesIfNeeded()
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last, shouldAcceptLocation(location) else { return }
        let hadLocation = latestLocation != nil
        latestLocation = location
        hasSessionLocation = true
        if !hadLocation {
            readySessions().forEach { sendLocation(location, to: $0) }
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        logStore.warning("Location update failed: \(error.localizedDescription)")
    }
}
