package com.sasch.cameragps.sharednew.ui.device

import com.sasch.cameragps.sharednew.bluetooth.IosBluetoothController

/**
 * iOS implementation of [DeviceDetailServiceActions].
 * Remote control monitoring is delegated to the BLE controller.
 */
class IosDeviceDetailServiceActions : DeviceDetailServiceActions {

    override fun setRemoteControlMonitoring(deviceAddress: String, enabled: Boolean) {
        IosBluetoothController.setRemoteStatusMonitoringEnabled(deviceAddress, enabled)
    }
}
