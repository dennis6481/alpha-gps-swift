package com.sasch.cameragps.sharednew

import com.diamondedge.logging.KmLogging
import com.diamondedge.logging.LogLevel
import com.diamondedge.logging.VariableLogLevel
import com.sasch.cameragps.sharednew.bluetooth.BluetoothDeviceInfo
import com.sasch.cameragps.sharednew.bluetooth.IosBluetoothController
import com.sasch.cameragps.sharednew.database.getDatabaseBuilder
import com.sasch.cameragps.sharednew.database.logging.DatabaseLogger
import com.sasch.cameragps.sharednew.database.logging.LogRepository
import com.sasch.cameragps.sharednew.logging.IosLogFormatter
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.launch

class IosObservationToken internal constructor(
    private val onCancel: () -> Unit,
) {
    fun cancel() {
        onCancel()
    }
}

class IosSwiftDeviceSnapshot(
    val identifier: String,
    val name: String,
    val isConnected: Boolean,
    val isSaved: Boolean,
    val isTransmissionActive: Boolean,
    val isRemoteFeatureActive: Boolean,
)

class IosSwiftSettingsSnapshot(
    val showWelcomeOnLaunch: Boolean,
    val isAppEnabled: Boolean,
    val isAutoScanEnabled: Boolean,
    val logLevel: String,
    val availableLogLevels: List<String>,
)

class IosSwiftDeviceDetailSnapshot(
    val isDeviceEnabled: Boolean,
    val isRemoteControlEnabled: Boolean,
)

object IosSwiftUiBridge {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private val logRepository by lazy { LogRepository(getDatabaseBuilder()) }
    private val logFormatter by lazy { IosLogFormatter(logRepository) }
    private val deviceDao by lazy { IosBluetoothController.deviceDao }

    private fun ensureReady() {
        IosBluetoothController.ensureInitialized()
    }

    private fun applyLogLevel(level: String) {
        KmLogging.setLoggers(
            DatabaseLogger(
                logRepository,
                VariableLogLevel(LogLevel.valueOf(level))
            )
        )
    }

    fun settingsSnapshot(): IosSwiftSettingsSnapshot {
        ensureReady()
        return IosSwiftSettingsSnapshot(
            showWelcomeOnLaunch = IosAppPreferences.showWelcomeOnLaunch(),
            isAppEnabled = IosAppPreferences.isAppEnabled(),
            isAutoScanEnabled = IosAppPreferences.isAutoScanEnabled(),
            logLevel = IosAppPreferences.getLogLevel(),
            availableLogLevels = LogLevel.entries.map { it.name },
        )
    }

    fun completeWelcome() {
        IosAppPreferences.setShowWelcomeOnLaunch(false)
    }

    fun setShowWelcomeOnLaunch(show: Boolean) {
        IosAppPreferences.setShowWelcomeOnLaunch(show)
    }

    fun setAppEnabled(enabled: Boolean) {
        ensureReady()
        IosAppPreferences.setAppEnabled(enabled)
        scope.launch {
            IosBluetoothController.applyAppEnabledState(enabled)
        }
    }

    fun setAutoScanEnabled(enabled: Boolean) {
        IosAppPreferences.setAutoScanEnabled(enabled)
    }

    fun setLogLevel(level: String) {
        ensureReady()
        IosAppPreferences.setLogLevel(level)
        applyLogLevel(level)
    }

    fun hasPreciseAccuracyAuthorization(): Boolean {
        ensureReady()
        return IosBluetoothController.hasPreciseAccuracyAuthorization()
    }

    fun clearPairingFailure() {
        IosBluetoothController.clearPairingFailedDevice()
    }

    fun updateScanning(
        isDevicesScreenVisible: Boolean,
        isForeground: Boolean,
    ) {
        ensureReady()
        val shouldScan =
            isDevicesScreenVisible &&
                isForeground &&
                IosAppPreferences.isAppEnabled() &&
                IosAppPreferences.isAutoScanEnabled()

        scope.launch {
            if (shouldScan) {
                IosBluetoothController.startScan()
            } else {
                IosBluetoothController.stopScan()
            }
        }
    }

    fun observeDevices(
        onUpdate: (List<IosSwiftDeviceSnapshot>) -> Unit,
    ): IosObservationToken = observeJob {
        IosBluetoothController.devices.collectLatest { devices ->
            onUpdate(devices.map(::toDeviceSnapshot))
        }
    }

    fun observePairingFailedDevice(
        onUpdate: (String?) -> Unit,
    ): IosObservationToken = observeJob {
        IosBluetoothController.pairingFailedDevice.collectLatest { onUpdate(it) }
    }

    fun observeLogs(
        onUpdate: (List<String>) -> Unit,
    ): IosObservationToken = observeJob {
        logFormatter.format().collectLatest { onUpdate(it) }
    }

    fun clearLogs() {
        scope.launch {
            logRepository.clearAllLogs()
        }
    }

    fun connect(
        identifier: String,
        completion: (Boolean) -> Unit,
    ) {
        ensureReady()
        scope.launch {
            completion(IosBluetoothController.connect(identifier))
        }
    }

    fun forgetDevice(
        identifier: String,
        completion: () -> Unit,
    ) {
        ensureReady()
        scope.launch {
            IosBluetoothController.forgetDevice(identifier)
            completion()
        }
    }

    fun triggerShutterSequence(identifier: String): Boolean {
        ensureReady()
        return IosBluetoothController.triggerShutterSequence(identifier)
    }

    fun loadDeviceDetail(
        identifier: String,
        deviceName: String?,
        completion: (IosSwiftDeviceDetailSnapshot) -> Unit,
    ) {
        ensureReady()
        scope.launch {
            IosBluetoothController.ensureDeviceRecord(identifier.uppercase(), deviceName)
            completion(deviceDetailSnapshot(identifier))
        }
    }

    fun setDeviceEnabled(
        identifier: String,
        deviceName: String?,
        enabled: Boolean,
        completion: (IosSwiftDeviceDetailSnapshot) -> Unit,
    ) {
        ensureReady()
        scope.launch {
            val normalized = identifier.uppercase()
            IosBluetoothController.ensureDeviceRecord(normalized, deviceName)
            deviceDao.setDeviceEnabled(normalized, enabled)
            IosBluetoothController.applyDeviceEnabledState(identifier, enabled)
            completion(deviceDetailSnapshot(normalized))
        }
    }

    fun setRemoteControlEnabled(
        identifier: String,
        deviceName: String?,
        enabled: Boolean,
        completion: (IosSwiftDeviceDetailSnapshot) -> Unit,
    ) {
        ensureReady()
        scope.launch {
            val normalized = identifier.uppercase()
            IosBluetoothController.ensureDeviceRecord(normalized, deviceName)
            deviceDao.setRemoteControlEnabled(normalized, enabled)
            IosBluetoothController.setRemoteStatusMonitoringEnabled(normalized, enabled)
            completion(deviceDetailSnapshot(normalized))
        }
    }

    private fun observeJob(block: suspend CoroutineScope.() -> Unit): IosObservationToken {
        ensureReady()
        val job = scope.launch(block = block)
        return IosObservationToken { job.cancel() }
    }

    private suspend fun deviceDetailSnapshot(identifier: String): IosSwiftDeviceDetailSnapshot {
        val normalized = identifier.uppercase()
        return IosSwiftDeviceDetailSnapshot(
            isDeviceEnabled = deviceDao.isDeviceEnabled(normalized),
            isRemoteControlEnabled = deviceDao.isRemoteControlEnabled(normalized),
        )
    }

    private fun toDeviceSnapshot(device: BluetoothDeviceInfo): IosSwiftDeviceSnapshot {
        return IosSwiftDeviceSnapshot(
            identifier = device.identifier,
            name = device.name,
            isConnected = device.isConnected,
            isSaved = device.isSaved,
            isTransmissionActive = device.isTransmissionActive,
            isRemoteFeatureActive = device.isRemoteFeatureActive,
        )
    }
}
