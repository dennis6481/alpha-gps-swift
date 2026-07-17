//
//  DevicesScreen.swift
//  alphagps
//
//  Created by Rui Ma on 16/07/2026.
//

import SwiftUI
import UIKit

struct DevicesScreen: View {
    let devices: [DeviceRow]
    let isAppEnabled: Bool
    let isAutoScanEnabled: Bool
    let onOpenSettings: () -> Void
    let onConnect: (DeviceRow) -> Void
    let onDelete: (DeviceRow) -> Void

    @State private var deviceToPair: DeviceRow?
    @State private var deviceToDelete: DeviceRow?

    private var savedDevices: [DeviceRow] { devices.filter(\.isSaved) }
    private var nearbyDevices: [DeviceRow] { devices.filter { !$0.isSaved } }

    var body: some View {
        Group {
            if !isAppEnabled {
                EmptyStateView(
                    title: "App is disabled",
                    message: "Enable the app in Settings to scan for nearby cameras.",
                    actionTitle: "Open Settings",
                    action: onOpenSettings
                )
            } else if devices.isEmpty && !isAutoScanEnabled {
                EmptyStateView(
                    title: "Scanning is paused",
                    message: "Turn on automatic scanning in Settings to look for nearby cameras.",
                    actionTitle: "Open Settings",
                    action: onOpenSettings
                )
            } else if devices.isEmpty {
                VStack(spacing: 12) {
                    ProgressView()
                    Text("Scanning for cameras...")
                        .font(.headline)
                    Text("Make sure Bluetooth is on and your camera is discoverable or in pairing mode.")
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(24)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        if !savedDevices.isEmpty {
                            DeviceSectionTitle("Saved Devices")

                            ForEach(savedDevices) { device in
                                DeviceCard(device: device, onTap: {
                                    handleTap(on: device)
                                })
                                .contextMenu {
                                    Button(role: .destructive) {
                                        deviceToDelete = device
                                    } label: {
                                        Label("Delete", systemImage: "trash")
                                    }
                                }
                            }
                        }

                        if !nearbyDevices.isEmpty {
                            DeviceSectionTitle("Nearby Cameras")
                                .padding(.top, savedDevices.isEmpty ? 0 : 12)

                            ForEach(nearbyDevices) { device in
                                DeviceCard(device: device, onTap: {
                                    handleTap(on: device)
                                })
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                }
            }
        }
        .navigationTitle("My Cameras")
        .alert("Enable pairing mode", isPresented: Binding(
            get: { deviceToPair != nil },
            set: { if !$0 { deviceToPair = nil } }
        ), presenting: deviceToPair) { device in
            Button("Continue") {
                onConnect(device)
                deviceToPair = nil
            }
            Button("Cancel", role: .cancel) {
                deviceToPair = nil
            }
        } message: { device in
            Text("Put \(device.name) into Bluetooth pairing mode, then continue.")
        }
        .alert("Delete device", isPresented: Binding(
            get: { deviceToDelete != nil },
            set: { if !$0 { deviceToDelete = nil } }
        ), presenting: deviceToDelete) { device in
            Button("Delete", role: .destructive) {
                onDelete(device)
                deviceToDelete = nil
            }
            Button("Cancel", role: .cancel) {
                deviceToDelete = nil
            }
        } message: { device in
            Text("Remove \(device.name) from saved devices and disconnect it?")
        }
    }

    private func handleTap(on device: DeviceRow) {
        if device.isConnected {
            // Remote shutter support is intentionally hidden, matching the old Kotlin UI where
            // the trigger button existed but was commented out. Re-enable this call only when
            // a visible shutter control is added back to the card.
            // onTriggerAction(device)
        } else {
            deviceToPair = device
        }
    }
}

private struct DeviceSectionTitle: View {
    let title: String

    init(_ title: String) {
        self.title = title
    }

    var body: some View {
        Text(title)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.secondary)
            .textCase(.uppercase)
            .padding(.horizontal, 4)
    }
}

private struct DeviceCard: View {
    let device: DeviceRow
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(alignment: .top, spacing: 12) {
                Circle()
                    .fill(statusColor)
                    .frame(width: 12, height: 12)
                    .padding(.top, 6)

                VStack(alignment: .leading, spacing: 6) {
                    Text(device.name)
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Text(device.statusText)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(statusTextColor)
                }

                Spacer(minLength: 12)
            }
            .padding(16)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color(uiColor: .secondarySystemBackground))
            )
        }
        .buttonStyle(.plain)
    }

    private var statusColor: Color {
        if device.isTransmissionActive {
            return .green
        }
        if device.isConnectionInProgress {
            return .orange
        }
        if device.statusText == "Connection failed" {
            return .red
        }
        if device.statusText == "Waiting for camera" || device.statusText == "Waiting for location fix" {
            return .blue
        }
        if device.statusText == "Location permission unavailable" {
            return .red
        }
        return Color.gray.opacity(0.35)
    }

    private var statusTextColor: Color {
        if device.isConnected {
            return .blue
        }
        if device.isConnectionInProgress {
            return .orange
        }
        if device.statusText == "Connection failed" {
            return .red
        }
        if device.statusText == "Waiting for camera" || device.statusText == "Waiting for location fix" {
            return .blue
        }
        if device.statusText == "Location permission unavailable" {
            return .red
        }
        return .secondary
    }
}

#Preview("Saved and nearby cameras") {
    NavigationStack {
        DevicesScreen(
            devices: [.previewConnectedDevice, .previewNearbyDevice],
            isAppEnabled: true,
            isAutoScanEnabled: true,
            onOpenSettings: {},
            onConnect: { _ in },
            onDelete: { _ in }
        )
    }
}

#Preview("Scanning") {
    NavigationStack {
        DevicesScreen(
            devices: [],
            isAppEnabled: true,
            isAutoScanEnabled: true,
            onOpenSettings: {},
            onConnect: { _ in },
            onDelete: { _ in }
        )
    }
}
