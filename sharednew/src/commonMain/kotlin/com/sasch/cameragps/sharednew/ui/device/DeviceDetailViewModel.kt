package com.sasch.cameragps.sharednew.ui.device

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.launch

class DeviceDetailViewModel(
    dataSource: DeviceDetailDataSource,
    private val serviceActions: DeviceDetailServiceActions,
) : ViewModel() {

    private val stateStore = DeviceDetailStateStore(dataSource)
    val uiState: StateFlow<DeviceDetailToggleState> = stateStore.uiState

    fun load(address: String, deviceName: String? = null) {
        viewModelScope.launch {
            stateStore.load(address, deviceName)
        }
    }

    fun setDeviceEnabled(isEnabled: Boolean, device: String) {
        viewModelScope.launch {
            stateStore.setDeviceEnabled(device, isEnabled)
        }
    }

    fun setRemoteControlStatus(enabled: Boolean, device: String) {
        val normalizedDevice = device.uppercase()
        viewModelScope.launch {
            stateStore.setRemoteControlEnabled(normalizedDevice, enabled)
            serviceActions.setRemoteControlMonitoring(normalizedDevice, enabled)
        }
    }
}
