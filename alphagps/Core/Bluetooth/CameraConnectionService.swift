//
//  CameraConnectionService.swift
//  alphagps
//
//  Created by Rui Ma on 16/07/2026.
//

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

private enum LocationTrackingState: Equatable {
    case stopped
    case requestingAuthorization
    case active
    case unavailable(String)
    case failed(String)
}

private enum GattOperationKind: CustomStringConvertible {
    case discoverServices
    case read(CBUUID)
    case write(CBUUID)
    case subscribe(CBUUID)

    var description: String {
        switch self {
        case .discoverServices:
            return "discoverServices"
        case .read(let uuid):
            return "read \(uuid.uuidString)"
        case .write(let uuid):
            return "write \(uuid.uuidString)"
        case .subscribe(let uuid):
            return "subscribe \(uuid.uuidString)"
        }
    }
}

private enum GattOperationResult: CustomStringConvertible {
    case success(Data?)
    case failure
    case timeout
    case notInitiated

    var description: String {
        switch self {
        case .success(let value):
            return "success" + (value.map { " bytes=\($0.count)" } ?? "")
        case .failure:
            return "failure"
        case .timeout:
            return "timeout"
        case .notInitiated:
            return "notInitiated"
        }
    }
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
    var isHandshakeInProgress = false
    var locationConfig = LocationDataConfig(shouldSendTimeZoneAndDst: false)
    var remoteFeatureActive = false
    var discoveredServiceCount = 0
    var pairingGateCharacteristic: CBCharacteristic?
    var pairingRetryCount = 0
    var hasRetriedConfigRead = false
    var remoteProbeTask: Task<Void, Never>?
    var shutterSequenceTask: Task<Void, Never>?
    var backgroundIdleDisconnectTask: Task<Void, Never>?
    var lastLocationSendAttemptAt: Date?
    var lastLocationWriteSuccessAt: Date?
    var lastLocationWriteFailureAt: Date?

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

    private let storage = AppStorage.shared
    private let logStore = AppLogStore.shared
    private var logCancellable: AnyCancellable?
    private var central: CBCentralManager?
    private var discovered: [String: CBPeripheral] = [:]
    private var sessions: [String: CameraSession] = [:]
    private var isDevicesScreenVisible = false
    private var isForeground = true
    private var latestLocation: CLLocation?
    private var hasSessionLocation = false
    private var locationTrackingState: LocationTrackingState = .stopped
    private var locationServiceSession: CLServiceSession?
    private var locationDiagnosticsTask: Task<Void, Never>?
    private var locationUpdatesTask: Task<Void, Never>?
    private var backgroundActivitySession: CLBackgroundActivitySession?
    private var latestLocationReceivedAt: Date?
    private var isFullAccuracyDenied = false
    private var nextAutoConnectAttemptAt: [String: Date] = [:]
    private let backgroundIdleDisconnectDelay: TimeInterval = 15
    private let handshakeFailureReconnectCooldown: TimeInterval = 45
    private let genericAccessServiceUUID = CBUUID(string: "1800")

    private let serviceUUIDs = [
        CBUUID(string: SonyBluetoothConstants.locationServiceUUID),
        CBUUID(string: SonyBluetoothConstants.controlServiceUUID),
        CBUUID(string: SonyBluetoothConstants.remoteServiceUUID)
    ]

    private var backgroundScanServiceUUIDs: [CBUUID] {
        let base = serviceUUIDs.map { $0.uuidString.uppercased() } + [genericAccessServiceUUID.uuidString.uppercased()]
        let learned = storage.records
            .filter { $0.isDeviceEnabled }
            .flatMap { $0.learnedServiceUUIDs.map { $0.uppercased() } }
            .filter { isSonyVendorServiceUUID($0) }
        return Array(Set(base + learned))
            .sorted()
            .map { CBUUID(string: $0) }
    }

    private func isSonyVendorServiceUUID(_ uuidString: String) -> Bool {
        let normalized = uuidString.uppercased()
        return normalized.hasPrefix("8000") && normalized.hasSuffix("-FFFF-FFFF-FFFFFFFFFFFF")
    }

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
        if foreground {
            cancelBackgroundIdleDisconnects()
            if isFullAccuracyDenied {
                showPreciseLocationAlert = true
            }
        } else {
            readySessions().forEach { scheduleBackgroundIdleDisconnect(for: $0, reason: "app backgrounded") }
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
        syncScanning()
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
        logStore.info("Connecting to \(peripheral.name ?? identifier)")
        connectPeripheral(peripheral)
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
        syncScanning()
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
        syncScanning()
        return loadDeviceDetail(identifier: identifier, deviceName: deviceName)
    }

    func setRemoteControlEnabled(identifier: String, deviceName: String?, enabled: Bool) -> DeviceDetailState {
        _ = storage.upsertRecord(identifier: identifier, name: deviceName)
        storage.setRemoteControlEnabled(identifier: identifier, enabled: enabled)
        setRemoteStatusMonitoring(identifier: identifier, enabled: enabled)
        refreshDevices()
        return loadDeviceDetail(identifier: identifier, deviceName: deviceName)
    }

    private func syncScanning() {
        ensureInitialized()
        guard settings.isAppEnabled, central?.state == .poweredOn else {
            central?.stopScan()
            return
        }

        if isForeground && isDevicesScreenVisible && settings.isAutoScanEnabled {
            central?.scanForPeripherals(withServices: nil, options: nil)
            logStore.debug("Bluetooth foreground scan started visible=\(isDevicesScreenVisible) autoScan=\(settings.isAutoScanEnabled)")
        } else if shouldScanForSavedDevicesInBackground {
            let scanServices = backgroundScanServiceUUIDs
            central?.scanForPeripherals(withServices: scanServices, options: nil)
            logStore.info("Bluetooth background saved-device scan started services=\(formatUUIDs(scanServices))")
        } else {
            central?.stopScan()
            logStore.debug("Bluetooth scan stopped visible=\(isDevicesScreenVisible) foreground=\(isForeground) appEnabled=\(settings.isAppEnabled) autoScan=\(settings.isAutoScanEnabled) savedEnabled=\(hasEnabledSavedDevices)")
        }
    }

    private var hasEnabledSavedDevices: Bool {
        storage.records.contains { $0.isDeviceEnabled }
    }

    private var shouldScanForSavedDevicesInBackground: Bool {
        !isForeground && hasEnabledSavedDevices && readySessions().isEmpty
    }

    private func connectPeripheral(_ peripheral: CBPeripheral, forcePlainConnection: Bool = false) {
        let id = peripheral.identifier.uuidString.uppercased()
        logStore.debug("CoreBluetooth connect requested \(peripheral.name ?? id) systemReconnect=false forcePlain=\(forcePlainConnection)")
        central?.connect(peripheral, options: nil)
    }

    private func beginAutomaticConnection(to peripheral: CBPeripheral, advertisementData: [String: Any], reason: String) {
        let id = peripheral.identifier.uuidString.uppercased()
        guard shouldAutoConnectDiscoveredPeripheral(peripheral, advertisementData: advertisementData) else { return }
        logStore.info("Auto-connecting saved camera \(peripheral.name ?? id) reason=\(reason) foreground=\(isForeground)")
        session(for: peripheral).phase = .connecting
        connectPeripheral(peripheral)
    }

    private func reconnectToSavedDevices() {
        guard settings.isAppEnabled, central?.state == .poweredOn else { return }
        let identifiers = storage.records.compactMap { UUID(uuidString: $0.id) }
        guard !identifiers.isEmpty else { return }
        logStore.info("Restoring saved devices count=\(identifiers.count)")
        central?.retrievePeripherals(withIdentifiers: identifiers).forEach { peripheral in
            let id = peripheral.identifier.uuidString.uppercased()
            guard storage.record(for: id)?.isDeviceEnabled ?? true else { return }
            discovered[id] = peripheral
            logStore.info("Restored peripheral \(peripheral.name ?? id) state=\(peripheral.state.rawValue)")
            if peripheral.state == .connected {
                attachConnectedPeripheral(peripheral)
                beginHandshake(for: id)
            } else {
                logStore.info("Saved device \(peripheral.name ?? id) restored for scanning; waiting for advertisement before connecting")
            }
        }
        refreshDevices()
    }

    private func disconnect(identifier: String) {
        let id = identifier.uppercased()
        sessions[id]?.remoteProbeTask?.cancel()
        sessions[id]?.shutterSequenceTask?.cancel()
        sessions[id]?.backgroundIdleDisconnectTask?.cancel()
        sessions[id]?.operationChain?.cancel()
        if let peripheral = sessions[id]?.peripheral ?? discovered[id], central?.state == .poweredOn {
            logStore.info("Disconnect requested for \(peripheral.name ?? id)")
            central?.cancelPeripheralConnection(peripheral)
        }
        sessions.removeValue(forKey: id)
        refreshDevices()
        updateLocationTracking()
        syncScanning()
    }

    private func forceShutdownAllConnections() {
        central?.stopScan()
        sessions.values.forEach { session in
            session.remoteProbeTask?.cancel()
            session.shutterSequenceTask?.cancel()
            session.backgroundIdleDisconnectTask?.cancel()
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
        guard !session.isHandshakeInProgress, session.phase != .transmitting else {
            logStore.debug("Handshake ignored for \(session.peripheral.name ?? session.identifier): phase=\(session.phase.rawValue) inProgress=\(session.isHandshakeInProgress)")
            return
        }
        session.isHandshakeInProgress = true
        logStore.info("Handshake starting for \(session.peripheral.name ?? session.identifier)")
        session.remoteProbeTask?.cancel()
        session.remoteFeatureActive = false
        session.locationConfig = LocationDataConfig(shouldSendTimeZoneAndDst: false)
        enqueue(identifier: session.identifier) { [weak self] in
            guard let self else { return }
            session.phase = .discoveringServices
            logStore.info("Handshake discover services for \(session.peripheral.name ?? session.identifier)")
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
            logStore.info("Handshake read config for \(session.peripheral.name ?? id)")
            refreshDevices()
            let result = await performOperation(.read(CBUUID(string: SonyBluetoothConstants.configReadUUID)), session: session, timeout: 15)
            switch result {
            case .success(let value):
                let hasTimeZone = RemoteControlParser.hasTimeZoneDstFlag(value ?? Data())
                session.locationConfig = LocationDataConfig(shouldSendTimeZoneAndDst: hasTimeZone)
                logStore.info("Config read complete timezoneDst=\(hasTimeZone) bytes=\((value ?? Data()).count)")
            case .failure where !session.hasRetriedConfigRead:
                session.hasRetriedConfigRead = true
                let retry = await performOperation(.read(CBUUID(string: SonyBluetoothConstants.configReadUUID)), session: session, timeout: 15)
                guard case .success(let value) = retry else {
                    failSession(session, reason: "Config read failed")
                    return
                }
                let hasTimeZone = RemoteControlParser.hasTimeZoneDstFlag(value ?? Data())
                session.locationConfig = LocationDataConfig(shouldSendTimeZoneAndDst: hasTimeZone)
                logStore.info("Config retry complete timezoneDst=\(hasTimeZone) bytes=\((value ?? Data()).count)")
            default:
                failSession(session, reason: "Config read failed")
                return
            }
        }

        if hasCharacteristic(SonyBluetoothConstants.gpsUnlockUUID, in: session) {
            session.phase = .enablingGps
            logStore.info("Handshake GPS unlock for \(session.peripheral.name ?? id)")
            refreshDevices()
            let result = await write(SonyBluetoothConstants.gpsUnlockUUID, value: SonyBluetoothConstants.gpsEnableCommand, session: session)
            guard case .success = result else {
                failSession(session, reason: "GPS unlock failed")
                return
            }
        }

        if hasCharacteristic(SonyBluetoothConstants.gpsLockUUID, in: session) {
            session.phase = .lockingGps
            logStore.info("Handshake GPS lock for \(session.peripheral.name ?? id)")
            refreshDevices()
            let result = await write(SonyBluetoothConstants.gpsLockUUID, value: SonyBluetoothConstants.gpsEnableCommand, session: session)
            guard case .success = result else {
                failSession(session, reason: "GPS lock failed")
                return
            }
        }

        if hasCharacteristic(SonyBluetoothConstants.timeSyncUUID, in: session) {
            session.phase = .syncingTime
            logStore.info("Handshake time sync for \(session.peripheral.name ?? id)")
            refreshDevices()
            let result = await write(SonyBluetoothConstants.timeSyncUUID, value: LocationPacketBuilder.buildTimeSyncPacket(), session: session)
            logStore.info("Handshake time sync result=\(result)")
        }

        guard storage.record(for: id)?.isDeviceEnabled ?? true else {
            session.isHandshakeInProgress = false
            disconnect(identifier: id)
            return
        }
        session.isHandshakeInProgress = false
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
            logStore.warning("GATT \(kind) not initiated for \(session.peripheral.name ?? session.identifier): operation already pending")
            return .notInitiated
        }

        logStore.debug("GATT \(kind) starting for \(session.peripheral.name ?? session.identifier)")
        return await withCheckedContinuation { continuation in
            let pending = PendingGattOperation(kind: kind, continuation: continuation)
            session.pendingOperation = pending
            pending.timeoutTask = Task { @MainActor in
                try? await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
                guard session.pendingOperation === pending else { return }
                session.pendingOperation = nil
                logStore.warning("GATT \(kind) timed out for \(session.peripheral.name ?? session.identifier)")
                pending.continuation.resume(returning: .timeout)
            }

            let initiated: Bool
            switch kind {
            case .discoverServices:
                session.characteristics.removeAll()
                session.notifiableCharacteristics.removeAll()
                session.discoveredServiceCount = 0
                session.pairingGateCharacteristic = nil
                session.peripheral.discoverServices(nil)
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
                logStore.warning("GATT \(kind) could not start for \(session.peripheral.name ?? session.identifier)")
                pending.continuation.resume(returning: .notInitiated)
            }
        }
    }

    private func completePending(for session: CameraSession, result: GattOperationResult) {
        guard let pending = session.pendingOperation else { return }
        pending.timeoutTask?.cancel()
        session.pendingOperation = nil
        logStore.debug("GATT \(pending.kind) completed for \(session.peripheral.name ?? session.identifier): \(result)")
        pending.continuation.resume(returning: result)
    }

    private func completePendingRead(for session: CameraSession, uuid: CBUUID, result: GattOperationResult) {
        guard case .read(let pendingUUID)? = session.pendingOperation?.kind, pendingUUID == uuid else {
            logStore.debug("Ignoring read callback for \(uuid.uuidString): no matching pending read")
            return
        }
        completePending(for: session, result: result)
    }

    private func completePendingWrite(for session: CameraSession, uuid: CBUUID, result: GattOperationResult) {
        guard case .write(let pendingUUID)? = session.pendingOperation?.kind, pendingUUID == uuid else {
            logStore.debug("Ignoring write callback for \(uuid.uuidString): no matching pending write")
            return
        }
        completePending(for: session, result: result)
    }

    private func completePendingSubscribe(for session: CameraSession, uuid: CBUUID, result: GattOperationResult) {
        guard case .subscribe(let pendingUUID)? = session.pendingOperation?.kind, pendingUUID == uuid else {
            logStore.debug("Ignoring subscribe callback for \(uuid.uuidString): no matching pending subscribe")
            return
        }
        completePending(for: session, result: result)
    }

    private func failSession(_ session: CameraSession, reason: String) {
        session.isHandshakeInProgress = false
        session.phase = .error
        session.backgroundIdleDisconnectTask?.cancel()
        nextAutoConnectAttemptAt[session.identifier] = Date().addingTimeInterval(handshakeFailureReconnectCooldown)
        logStore.warning("Auto reconnect paused for \(session.peripheral.name ?? session.identifier) cooldown=\(Int(handshakeFailureReconnectCooldown))s reason=\(reason)")
        logStore.error("\(reason): \(session.peripheral.name ?? session.identifier)")
        central?.cancelPeripheralConnection(session.peripheral)
        refreshDevices()
        updateLocationTracking()
    }

    private func hasCharacteristic(_ uuidString: String, in session: CameraSession) -> Bool {
        session.characteristics[CBUUID(string: uuidString)] != nil
    }

    private func isSonyAdvertisement(_ advertisementData: [String: Any]) -> Bool {
        if let manufacturerData = advertisementData[CBAdvertisementDataManufacturerDataKey] as? Data,
           manufacturerData.count >= 2 {
            let companyId = UInt16(manufacturerData[0]) | (UInt16(manufacturerData[1]) << 8)
            if companyId == 0x012D { return true }
        }

        let advertisedServices = advertisedServiceUUIDs(from: advertisementData)
        let scanServices = Set(backgroundScanServiceUUIDs.map { $0.uuidString.uppercased() })
        return advertisedServices.contains { scanServices.contains($0.uuidString.uppercased()) }
    }

    private func advertisedServiceUUIDs(from advertisementData: [String: Any]) -> [CBUUID] {
        let keys = [
            CBAdvertisementDataServiceUUIDsKey,
            CBAdvertisementDataOverflowServiceUUIDsKey,
            CBAdvertisementDataSolicitedServiceUUIDsKey
        ]
        return keys.flatMap { advertisementData[$0] as? [CBUUID] ?? [] }
    }

    private func hasSonyProtocolService(in advertisementData: [String: Any]) -> Bool {
        let advertised = Set(advertisedServiceUUIDs(from: advertisementData).map { $0.uuidString.uppercased() })
        let sonyServices = Set(serviceUUIDs.map { $0.uuidString.uppercased() })
        return !advertised.intersection(sonyServices).isEmpty
    }

    private func isGenericOnlyAdvertisement(_ advertisementData: [String: Any]) -> Bool {
        let advertised = Set(advertisedServiceUUIDs(from: advertisementData).map { $0.uuidString.uppercased() })
        return advertised == [genericAccessServiceUUID.uuidString.uppercased()]
    }

    private func formatUUIDs(_ uuids: [CBUUID]) -> String {
        guard !uuids.isEmpty else { return "none" }
        return uuids.map { $0.uuidString.uppercased() }.sorted().joined(separator: ",")
    }

    private func logAdvertisement(
        peripheral: CBPeripheral,
        id: String,
        advertisementData: [String: Any],
        rssi: NSNumber,
        isNew: Bool
    ) {
        let serviceUUIDs = advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] ?? []
        let overflowUUIDs = advertisementData[CBAdvertisementDataOverflowServiceUUIDsKey] as? [CBUUID] ?? []
        let solicitedUUIDs = advertisementData[CBAdvertisementDataSolicitedServiceUUIDsKey] as? [CBUUID] ?? []
        let manufacturerData = advertisementData[CBAdvertisementDataManufacturerDataKey] as? Data
        let status = SonyAdvertisementParser.parse(manufacturerData: manufacturerData)
        let manufacturerBytes = manufacturerData?.count ?? 0
        let statusSummary = status?.summary ?? "manufacturerBytes=\(manufacturerBytes) sonyStatus=unknown"
        let message = "Advertisement Sony camera \(peripheral.name ?? id) rssi=\(rssi) saved=\(storage.record(for: id) != nil) foreground=\(isForeground) services=\(formatUUIDs(serviceUUIDs)) overflow=\(formatUUIDs(overflowUUIDs)) solicited=\(formatUUIDs(solicitedUUIDs)) \(statusSummary)"
        if isNew {
            logStore.info(message)
        } else {
            logStore.debug(message)
        }
    }

    private func learnServiceUUIDs(identifier: String, name: String?, source: String, uuids: [CBUUID]) {
        let id = identifier.uppercased()
        guard storage.record(for: id) != nil else { return }
        let before = Set(storage.record(for: id)?.learnedServiceUUIDs.map { $0.uppercased() } ?? [])
        let incoming = Set(uuids.map { $0.uuidString.uppercased() }.filter { isSonyVendorServiceUUID($0) })
        guard !incoming.isEmpty else { return }
        let newUUIDs = incoming.subtracting(before)
        let merged = storage.mergeLearnedServiceUUIDs(identifier: id, name: name, serviceUUIDs: Array(incoming))
        guard !newUUIDs.isEmpty else { return }
        logStore.info("Learned Sony service UUIDs source=\(source) device=\(name ?? id) new=\(newUUIDs.sorted().joined(separator: ",")) total=\(merged.count)")
        syncScanning()
    }

    private func shouldAutoConnectDiscoveredPeripheral(_ peripheral: CBPeripheral, advertisementData: [String: Any]) -> Bool {
        let id = peripheral.identifier.uuidString.uppercased()
        guard settings.isAppEnabled,
              storage.record(for: id)?.isDeviceEnabled == true,
              peripheral.state != .connected,
              sessions[id]?.phase != .connecting,
              sessions[id]?.phase != .transmitting else {
            return false
        }
        if let status = SonyAdvertisementParser.parse(manufacturerData: advertisementData[CBAdvertisementDataManufacturerDataKey] as? Data),
           !status.shouldAutoConnect {
            logStore.info("Auto-connect skipped for \(peripheral.name ?? id): Sony advertisement indicates camera off \(status.summary)")
            return false
        }
        if let nextAttempt = nextAutoConnectAttemptAt[id], nextAttempt > Date() {
            return false
        }

        let sonyProtocolAdvertisement = hasSonyProtocolService(in: advertisementData)
        let genericOnlyAdvertisement = isGenericOnlyAdvertisement(advertisementData)
        let status = SonyAdvertisementParser.parse(manufacturerData: advertisementData[CBAdvertisementDataManufacturerDataKey] as? Data)
        if sonyProtocolAdvertisement {
            return true
        }
        if genericOnlyAdvertisement, status?.locationFunctionEnabled == true {
            logStore.info("Auto-connecting generic-only Sony advertisement for probe \(peripheral.name ?? id) status=\(status?.summary ?? "unknown")")
            return true
        }
        if genericOnlyAdvertisement {
            logStore.debug("Auto-connect skipped for \(peripheral.name ?? id): generic-only advertisement status=\(status?.summary ?? "unknown")")
        }
        return false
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
            return DeviceRow(
                id: id,
                name: displayName(for: id),
                transferState: transferState(for: session, isSaved: record != nil),
                isSaved: record != nil,
                isRemoteFeatureActive: session?.remoteFeatureActive == true
            )
        }
    }

    private func displayName(for identifier: String) -> String {
        discovered[identifier]?.name ?? storage.record(for: identifier)?.name ?? "Unknown device"
    }

    private func transferState(for session: CameraSession?, isSaved: Bool) -> DeviceTransferState {
        guard let session else {
            return isSaved ? .waitingForCamera : .tapToConnect
        }

        switch session.phase {
        case .disconnected:
            return isSaved ? .waitingForCamera : .tapToConnect
        case .connecting:
            return .connecting
        case .connected, .discoveringServices:
            return .discoveringServices
        case .readingConfig, .enablingGps, .lockingGps, .syncingTime:
            return .preparingLocationLink
        case .transmitting:
            return transmittingState(for: session)
        case .error:
            return .connectionFailed
        }
    }

    private func transmittingState(for session: CameraSession) -> DeviceTransferState {
        switch locationTrackingState {
        case .stopped:
            return .cameraConnected
        case .requestingAuthorization:
            return .waitingForLocationPermission
        case .active:
            if hasRecentLocationWriteSuccess(session) {
                return .providingLocation
            }
            if latestLocation == nil {
                return .waitingForLocationFix
            }
            if session.lastLocationSendAttemptAt != nil {
                return .sendingLocation
            }
            return .cameraConnected
        case .unavailable(let reason), .failed(let reason):
            return .locationUnavailable(reason)
        }
    }

    private func hasRecentLocationWriteSuccess(_ session: CameraSession?) -> Bool {
        guard let successAt = session?.lastLocationWriteSuccessAt else { return false }
        return Date().timeIntervalSince(successAt) <= SonyBluetoothConstants.locationTransmissionFreshnessInterval
    }

    private func readySessions() -> [CameraSession] {
        sessions.values.filter { $0.phase == .transmitting }
    }

    private func cancelBackgroundIdleDisconnects() {
        sessions.values.forEach {
            $0.backgroundIdleDisconnectTask?.cancel()
            $0.backgroundIdleDisconnectTask = nil
        }
    }

    private func scheduleBackgroundIdleDisconnect(for session: CameraSession, reason: String) {
        guard !isForeground, settings.isAppEnabled, session.phase == .transmitting else { return }
        session.backgroundIdleDisconnectTask?.cancel()
        session.backgroundIdleDisconnectTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(backgroundIdleDisconnectDelay * 1_000_000_000))
            guard !Task.isCancelled,
                  !self.isForeground,
                  self.sessions[session.identifier] === session,
                  session.phase == .transmitting else {
                return
            }
            self.logStore.info("Background idle disconnect for \(session.peripheral.name ?? session.identifier) reason=\(reason) delay=\(Int(self.backgroundIdleDisconnectDelay))s")
            self.disconnect(identifier: session.identifier)
        }
    }

    private func onDeviceReady(_ session: CameraSession) {
        startLocationUpdatesIfNeeded()
        sendImmediateIfCached(to: session)
        scheduleBackgroundIdleDisconnect(for: session, reason: "ready in background")
    }

    private func updateLocationTracking() {
        if readySessions().isEmpty || !settings.isAppEnabled {
            stopLocationUpdates()
        } else {
            startLocationUpdatesIfNeeded()
        }
        refreshDevices()
    }

    private var canStartLocationUpdates: Bool {
        switch locationTrackingState {
        case .stopped, .requestingAuthorization, .active:
            return true
        case .unavailable, .failed:
            return false
        }
    }

    private func startLocationAuthorizationSessionIfNeeded() {
        guard locationServiceSession == nil else { return }

        let session = CLServiceSession(authorization: .always)
        locationServiceSession = session
        locationTrackingState = .requestingAuthorization
        logStore.info("Core Location service session started authorization=always")

        locationDiagnosticsTask = Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                for try await diagnostic in session.diagnostics {
                    guard !Task.isCancelled else { break }
                    handleLocationDiagnostic(diagnostic)
                }
            } catch {
                guard !Task.isCancelled else { return }
                locationTrackingState = .failed(error.localizedDescription)
                logStore.warning("Location service diagnostics failed: \(error.localizedDescription)")
                refreshDevices()
            }
        }
    }

    private func handleLocationDiagnostic(_ diagnostic: CLServiceSession.Diagnostic) {
        isFullAccuracyDenied = diagnostic.fullAccuracyDenied

        if diagnostic.authorizationRequestInProgress {
            locationTrackingState = .requestingAuthorization
        } else if diagnostic.authorizationDeniedGlobally {
            locationTrackingState = .unavailable("Location Services disabled")
        } else if diagnostic.authorizationDenied || diagnostic.alwaysAuthorizationDenied || diagnostic.authorizationRestricted {
            locationTrackingState = .unavailable("Location permission unavailable")
        } else if diagnostic.fullAccuracyDenied {
            locationTrackingState = .active
            showPreciseLocationAlert = isForeground
        } else {
            locationTrackingState = .active
        }

        logStore.debug("Location service diagnostic requestInProgress=\(diagnostic.authorizationRequestInProgress) denied=\(diagnostic.authorizationDenied) alwaysDenied=\(diagnostic.alwaysAuthorizationDenied) globallyDenied=\(diagnostic.authorizationDeniedGlobally) restricted=\(diagnostic.authorizationRestricted) fullAccuracyDenied=\(diagnostic.fullAccuracyDenied)")
        if locationTrackingState == .active {
            startLocationUpdatesIfNeeded()
        } else {
            refreshDevices()
        }
    }

    private func startLocationUpdatesIfNeeded() {
        guard settings.isAppEnabled, !readySessions().isEmpty else { return }

        startLocationAuthorizationSessionIfNeeded()
        guard canStartLocationUpdates else {
            refreshDevices()
            return
        }

        latestLocation = latestLocation?.timestamp.timeIntervalSinceNow.magnitude ?? .infinity <= SonyBluetoothConstants.maxImmediateFixAge ? latestLocation : nil

        if backgroundActivitySession == nil {
            backgroundActivitySession = CLBackgroundActivitySession()
            logStore.info("Core Location background activity session started")
        }

        guard locationUpdatesTask == nil else {
            locationTrackingState = .active
            refreshDevices()
            return
        }

        locationTrackingState = .active
        locationUpdatesTask = Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let updates = CLLocationUpdate.liveUpdates()
                for try await update in updates {
                    guard !Task.isCancelled else { break }
                    if let location = update.location {
                        handleLocationUpdate(location)
                    }
                }
            } catch {
                guard !Task.isCancelled else { return }
                locationTrackingState = .failed(error.localizedDescription)
                logStore.warning("Location live updates failed: \(error.localizedDescription)")
                refreshDevices()
            }
        }
        logStore.info("Starting live location updates")
        refreshDevices()
    }

    private func stopLocationUpdates() {
        locationUpdatesTask?.cancel()
        locationUpdatesTask = nil
        locationDiagnosticsTask?.cancel()
        locationDiagnosticsTask = nil
        locationServiceSession?.invalidate()
        locationServiceSession = nil
        backgroundActivitySession?.invalidate()
        backgroundActivitySession = nil
        hasSessionLocation = false
        isFullAccuracyDenied = false
        locationTrackingState = .stopped
        logStore.info("Stopped live location updates")
        refreshDevices()
    }

    private func handleLocationUpdate(_ location: CLLocation) {
        guard shouldAcceptLocation(location) else { return }
        let hadLocation = latestLocation != nil
        latestLocation = location
        latestLocationReceivedAt = Date()
        hasSessionLocation = true
        logStore.debug("Location received accuracy=\(Int(location.horizontalAccuracy)) timestamp=\(location.timestamp)")
        if !hadLocation {
            readySessions().forEach { sendLocation(location, to: $0, force: true) }
        } else {
            readySessions().forEach { sendLocation(location, to: $0, force: false) }
        }
        refreshDevices()
    }

    private func sendImmediateIfCached(to session: CameraSession) {
        guard let location = latestLocation else {
            logStore.debug("No cached location available for immediate send to \(session.peripheral.name ?? session.identifier)")
            return
        }
        let age = -location.timestamp.timeIntervalSinceNow
        guard hasSessionLocation || age <= SonyBluetoothConstants.maxImmediateFixAge else {
            logStore.warning("Cached location too old for immediate send age=\(Int(age))s")
            return
        }
        logStore.info("Sending cached location immediately age=\(Int(age))s to \(session.peripheral.name ?? session.identifier)")
        sendLocation(location, to: session, force: true)
    }

    private func sendLocation(_ location: CLLocation, to session: CameraSession, force: Bool) {
        if !force,
           let lastAttempt = session.lastLocationSendAttemptAt,
           Date().timeIntervalSince(lastAttempt) < SonyBluetoothConstants.locationUpdateInterval {
            return
        }

        session.lastLocationSendAttemptAt = Date()
        let packet = LocationPacketBuilder.buildLocationDataPacket(
            config: session.locationConfig,
            latitude: location.coordinate.latitude,
            longitude: location.coordinate.longitude
        )
        logStore.debug("Location send attempt to \(session.peripheral.name ?? session.identifier) bytes=\(packet.count)")
        enqueue(identifier: session.identifier) { [weak self] in
            guard let self else { return }
            let result = await write(SonyBluetoothConstants.locationWriteUUID, value: packet, session: session)
            switch result {
            case .success:
                session.lastLocationWriteSuccessAt = Date()
                logStore.debug("Location write succeeded for \(session.peripheral.name ?? session.identifier) bytes=\(packet.count)")
            case .failure, .timeout, .notInitiated:
                session.lastLocationWriteFailureAt = Date()
                logStore.warning("Location write failed for \(session.peripheral.name ?? session.identifier) result=\(result)")
            }
            refreshDevices()
            scheduleBackgroundIdleDisconnect(for: session, reason: "location write completed")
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
            logStore.info("Remote status monitoring enabled for \(session.peripheral.name ?? id)")
            enqueue(identifier: id) { [weak self] in
                guard let self else { return }
                _ = await performOperation(.subscribe(CBUUID(string: SonyBluetoothConstants.remoteStatusUUID)), session: session, timeout: 15)
            }
            guard hasCharacteristic(SonyBluetoothConstants.remoteCommandUUID, in: session) else {
                logStore.warning("Remote command characteristic missing for \(session.peripheral.name ?? id)")
                return
            }
            session.remoteProbeTask = Task { @MainActor in
                try? await Task.sleep(nanoseconds: 500_000_000)
                while !Task.isCancelled, session.phase == .transmitting, !session.remoteFeatureActive {
                    let result = await self.write(SonyBluetoothConstants.remoteCommandUUID, value: SonyBluetoothConstants.probeCommand, session: session)
                    self.logStore.debug("Remote status probe sent to \(session.peripheral.name ?? session.identifier) result=\(result)")
                    try? await Task.sleep(nanoseconds: 3_000_000_000)
                }
            }
        }
    }

    private func triggerShutterSequence(identifier: String) {
        let id = identifier.uppercased()
        guard let session = sessions[id], session.phase == .transmitting, session.remoteFeatureActive else {
            logStore.warning("Shutter sequence ignored for \(id): session not ready or remote inactive")
            return
        }
        guard session.shutterSequenceTask == nil else {
            logStore.warning("Shutter sequence ignored for \(session.peripheral.name ?? id): sequence already running")
            return
        }
        logStore.info("Shutter sequence started for \(session.peripheral.name ?? id)")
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
        logStore.info("Bluetooth state restoration received peripherals=\(peripherals.count)")
        peripherals.forEach { peripheral in
            let id = peripheral.identifier.uuidString.uppercased()
            guard storage.record(for: id)?.isDeviceEnabled ?? true else {
                central.cancelPeripheralConnection(peripheral)
                return
            }
            discovered[id] = peripheral
            peripheral.delegate = self
            if peripheral.state == .connected {
                logStore.info("System restored already-connected peripheral \(peripheral.name ?? id); resuming handshake")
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
        guard isSonyAdvertisement(advertisementData) else { return }
        let id = peripheral.identifier.uuidString.uppercased()
        let isNew = discovered[id] == nil
        discovered[id] = peripheral
        logAdvertisement(peripheral: peripheral, id: id, advertisementData: advertisementData, rssi: RSSI, isNew: isNew)
        learnServiceUUIDs(identifier: id, name: peripheral.name, source: "advertisement", uuids: advertisedServiceUUIDs(from: advertisementData))

        beginAutomaticConnection(to: peripheral, advertisementData: advertisementData, reason: "advertisement")

        refreshDevices()
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        let id = peripheral.identifier.uuidString.uppercased()
        nextAutoConnectAttemptAt.removeValue(forKey: id)
        logStore.info("CoreBluetooth didConnect \(peripheral.name ?? id)")
        _ = storage.upsertRecord(identifier: id, name: peripheral.name)
        attachConnectedPeripheral(peripheral)
        beginHandshake(for: id)
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        let id = peripheral.identifier.uuidString.uppercased()
        let message = error?.localizedDescription ?? "unknown error"
        sessions[id]?.phase = .error
        sessions[id]?.backgroundIdleDisconnectTask?.cancel()
        sessions.removeValue(forKey: id)
        logStore.error("Failed to connect to \(peripheral.name ?? id): \(message)")

        nextAutoConnectAttemptAt[id] = Date().addingTimeInterval(10)
        refreshDevices()
        syncScanning()
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        let id = peripheral.identifier.uuidString.uppercased()
        sessions[id]?.pendingOperation?.timeoutTask?.cancel()
        sessions[id]?.remoteProbeTask?.cancel()
        sessions[id]?.shutterSequenceTask?.cancel()
        sessions[id]?.backgroundIdleDisconnectTask?.cancel()
        sessions[id]?.operationChain?.cancel()
        sessions.removeValue(forKey: id)
        logStore.info("Disconnected from \(peripheral.name ?? id) error=\(error?.localizedDescription ?? "none")")
        refreshDevices()
        updateLocationTracking()
        syncScanning()
    }
}

extension CameraConnectionService: CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        let id = peripheral.identifier.uuidString.uppercased()
        guard let session = sessions[id] else { return }
        guard error == nil, let services = peripheral.services, !services.isEmpty else {
            logStore.error("Service discovery failed for \(peripheral.name ?? id): \(error?.localizedDescription ?? "no services")")
            completePending(for: session, result: .failure)
            return
        }
        let discoveredServices = services.map { $0.uuid }
        logStore.info("Discovered services count=\(services.count) for \(peripheral.name ?? id) services=\(formatUUIDs(discoveredServices))")
        learnServiceUUIDs(identifier: id, name: peripheral.name, source: "gatt", uuids: discoveredServices)

        let protocolServices = services.filter { serviceUUIDs.contains($0.uuid) }
        guard !protocolServices.isEmpty else {
            logStore.error("No known Sony protocol services found for \(peripheral.name ?? id)")
            completePending(for: session, result: .failure)
            return
        }
        session.discoveredServiceCount = protocolServices.count
        protocolServices.forEach { service in
            logStore.debug("Discovering characteristics for service \(service.uuid.uuidString)")
            peripheral.discoverCharacteristics(nil, for: service)
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didModifyServices invalidatedServices: [CBService]) {
        logStore.warning("Peripheral services modified for \(peripheral.name ?? peripheral.identifier.uuidString): invalidated=\(invalidatedServices.map { $0.uuid.uuidString }.joined(separator: ","))")
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        let id = peripheral.identifier.uuidString.uppercased()
        guard let session = sessions[id] else { return }
        if let error {
            logStore.error("Characteristic discovery failed for service \(service.uuid.uuidString): \(error.localizedDescription)")
        }
        if error == nil {
            logStore.info("Discovered characteristics service=\(service.uuid.uuidString) count=\(service.characteristics?.count ?? 0)")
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
            logStore.info("Pairing gate subscribe characteristic=\(gate.uuid.uuidString)")
            peripheral.setNotifyValue(true, for: gate)
        } else {
            logStore.info("No pairing gate characteristic found; continuing handshake")
            completePending(for: session, result: .success(nil))
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        let id = peripheral.identifier.uuidString.uppercased()
        guard let session = sessions[id] else { return }
        if session.pairingGateCharacteristic === characteristic {
            if let nsError = error as NSError?, nsError.code == 5 || nsError.code == 15 {
                session.pairingRetryCount += 1
                logStore.warning("Pairing gate auth error retry=\(session.pairingRetryCount) characteristic=\(characteristic.uuid.uuidString)")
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
                logStore.info("Pairing gate succeeded characteristic=\(characteristic.uuid.uuidString)")
                peripheral.setNotifyValue(false, for: characteristic)
            } else if let error {
                logStore.warning("Pairing gate non-auth error characteristic=\(characteristic.uuid.uuidString): \(error.localizedDescription)")
            }
            session.pairingGateCharacteristic = nil
            completePending(for: session, result: .success(nil))
            return
        }
        completePendingSubscribe(for: session, uuid: characteristic.uuid, result: error == nil ? .success(nil) : .failure)
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        let id = peripheral.identifier.uuidString.uppercased()
        guard let session = sessions[id] else { return }
        let value = characteristic.value ?? Data()
        if characteristic.uuid == CBUUID(string: SonyBluetoothConstants.configReadUUID) {
            completePendingRead(for: session, uuid: characteristic.uuid, result: error == nil ? .success(value) : .failure)
            return
        }
        if characteristic.uuid == CBUUID(string: SonyBluetoothConstants.remoteStatusUUID) {
            let wasActive = session.remoteFeatureActive
            let active = RemoteControlParser.isRemoteFeatureActive(value)
            session.remoteFeatureActive = active
            logStore.info("Remote status update active=\(active) bytes=\(value.count) value=\(value.map { String(format: "%02X", $0) }.joined(separator: " "))")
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
        completePendingWrite(for: session, uuid: characteristic.uuid, result: error == nil ? .success(nil) : .failure)
    }
}
