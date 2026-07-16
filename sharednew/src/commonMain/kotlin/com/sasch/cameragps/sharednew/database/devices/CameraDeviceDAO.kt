package com.sasch.cameragps.sharednew.database.devices

import androidx.room.Dao
import androidx.room.Delete
import androidx.room.Insert
import androidx.room.OnConflictStrategy.Companion.IGNORE
import androidx.room.Query

@Dao
interface CameraDeviceDAO {

    @Query("SELECT * FROM camera_devices")
    suspend fun getAllCameraDevices(): List<CameraDevice>

    @Insert(onConflict = IGNORE)
    suspend fun insertDevice(device: CameraDevice)

    @Delete
    suspend fun deleteDevice(device: CameraDevice)

    @Query("UPDATE camera_devices SET deviceEnabled = :enabled WHERE mac = UPPER(:deviceId)")
    suspend fun setDeviceEnabled(deviceId: String, enabled: Boolean)

    @Query("SELECT deviceEnabled FROM camera_devices WHERE mac = UPPER(:address)")
    suspend fun isDeviceEnabled(address: String): Boolean

    @Query("SELECT deviceEnabled FROM camera_devices WHERE mac = UPPER(:address)")
    suspend fun findDeviceEnabled(address: String): Boolean?

    @Query("UPDATE camera_devices SET remoteControlEnabled = :enabled WHERE mac = UPPER(:deviceId)")
    suspend fun setRemoteControlEnabled(deviceId: String, enabled: Boolean): Int

    @Query("SELECT remoteControlEnabled FROM camera_devices WHERE mac = UPPER(:address)")
    suspend fun isRemoteControlEnabled(address: String): Boolean
}
