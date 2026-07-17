//
//  alphagpsTests.swift
//  alphagpsTests
//
//  Created by Rui Ma on 17/07/2026.
//

import Testing
@testable import alphagps

struct alphagpsTests {
    @Test func transferStateStatusTextUsesBusinessSemantics() {
        #expect(DeviceTransferState.tapToConnect.statusText == "Tap to connect")
        #expect(DeviceTransferState.waitingForCamera.statusText == "Waiting for camera")
        #expect(DeviceTransferState.connecting.statusText == "Connecting...")
        #expect(DeviceTransferState.discoveringServices.statusText == "Discovering services...")
        #expect(DeviceTransferState.preparingLocationLink.statusText == "Preparing location link...")
        #expect(DeviceTransferState.cameraConnected.statusText == "Camera connected")
        #expect(DeviceTransferState.waitingForLocationPermission.statusText == "Waiting for location permission")
        #expect(DeviceTransferState.waitingForLocationFix.statusText == "Waiting for location fix")
        #expect(DeviceTransferState.sendingLocation.statusText == "Sending location to camera")
        #expect(DeviceTransferState.providingLocation.statusText == "Providing location to camera")
        #expect(DeviceTransferState.locationUnavailable("Location Services disabled").statusText == "Location Services disabled")
        #expect(DeviceTransferState.connectionFailed.statusText == "Connection failed")
    }

    @Test func onlyConfirmedLocationWritesAreTransmissionActive() {
        #expect(DeviceTransferState.providingLocation.isTransmissionActive)

        let nonTransmittingStates: [DeviceTransferState] = [
            .tapToConnect,
            .waitingForCamera,
            .connecting,
            .discoveringServices,
            .preparingLocationLink,
            .cameraConnected,
            .waitingForLocationPermission,
            .waitingForLocationFix,
            .sendingLocation,
            .locationUnavailable("Location permission unavailable"),
            .connectionFailed
        ]

        for state in nonTransmittingStates {
            #expect(!state.isTransmissionActive)
        }
    }

    @Test func connectedStateDoesNotImplyActiveTransmission() {
        let connectedButNotTransmitting: [DeviceTransferState] = [
            .cameraConnected,
            .waitingForLocationPermission,
            .waitingForLocationFix,
            .sendingLocation,
            .locationUnavailable("Location permission unavailable")
        ]

        for state in connectedButNotTransmitting {
            #expect(state.isConnected)
            #expect(!state.isTransmissionActive)
        }
    }

    @Test func connectionProgressIsLimitedToBluetoothSetupPhases() {
        #expect(DeviceTransferState.connecting.isConnectionInProgress)
        #expect(DeviceTransferState.discoveringServices.isConnectionInProgress)
        #expect(DeviceTransferState.preparingLocationLink.isConnectionInProgress)

        #expect(!DeviceTransferState.waitingForLocationPermission.isConnectionInProgress)
        #expect(!DeviceTransferState.waitingForLocationFix.isConnectionInProgress)
        #expect(!DeviceTransferState.providingLocation.isConnectionInProgress)
        #expect(!DeviceTransferState.connectionFailed.isConnectionInProgress)
    }

    @Test func deviceRowDerivesCompatibilityPropertiesFromTransferState() {
        let row = DeviceRow(
            id: "camera-1",
            name: "Sony ILCE-7M4",
            transferState: .providingLocation,
            isSaved: true,
            isRemoteFeatureActive: true
        )

        #expect(row.id == "camera-1")
        #expect(row.name == "Sony ILCE-7M4")
        #expect(row.statusText == "Providing location to camera")
        #expect(row.isConnected)
        #expect(row.isTransmissionActive)
        #expect(!row.isConnectionInProgress)
        #expect(row.isSaved)
        #expect(row.isRemoteFeatureActive)
    }
}
