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
    @State private var showingDeleteAlert = false
    @State private var pendingDeleteDevice: DeviceRow?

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
                List {
                    if !savedDevices.isEmpty {
                        Section {
                            ForEach(savedDevices) { device in
                                DeviceCard(device: device, onTap: {
                                    handleTap(on: device)
                                })
                                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                    Button {
                                        requestDelete(device)
                                    } label: {
                                        Label("Delete", systemImage: "trash")
                                    }
                                    .tint(.red)
                                    .labelStyle(.iconOnly)
                                }
                                .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                                .listRowSeparator(.hidden)
                                .listRowBackground(Color.clear)
                            }
                        } header: {
                            DeviceSectionTitle("Saved Devices")
                        }
                    }

                    if !nearbyDevices.isEmpty {
                        Section {
                            ForEach(nearbyDevices) { device in
                                DeviceCard(device: device, onTap: {
                                    handleTap(on: device)
                                })
                                .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                                .listRowSeparator(.hidden)
                                .listRowBackground(Color.clear)
                            }
                        } header: {
                            DeviceSectionTitle("Nearby Cameras")
                        }
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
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
        .alert("Delete device", isPresented: $showingDeleteAlert) {
            Button("Delete", role: .destructive) {
                if let device = pendingDeleteDevice {
                    onDelete(device)
                }
                pendingDeleteDevice = nil
            }
            Button("Cancel", role: .cancel) {
                pendingDeleteDevice = nil
            }
        } message: {
            Text(deleteConfirmationMessage)
        }
    }

    private var deleteConfirmationMessage: String {
        guard let device = pendingDeleteDevice else {
            return "Remove this camera from saved devices and disconnect it?"
        }
        return "Remove \(device.name) from saved devices and disconnect it?"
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

    private func requestDelete(_ device: DeviceRow) {
        pendingDeleteDevice = device
        showingDeleteAlert = true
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
        switch device.transferState {
        case .providingLocation:
            return .green
        case .connecting, .discoveringServices, .preparingLocationLink, .waitingForLocationPermission, .sendingLocation:
            return .orange
        case .waitingForCamera, .waitingForLocationFix, .cameraConnected:
            return .blue
        case .locationUnavailable, .connectionFailed:
            return .red
        case .tapToConnect:
            return Color.gray.opacity(0.35)
        }
    }

    private var statusTextColor: Color {
        switch device.transferState {
        case .connecting, .discoveringServices, .preparingLocationLink, .waitingForLocationPermission, .sendingLocation:
            return .orange
        case .cameraConnected, .waitingForCamera, .waitingForLocationFix, .providingLocation:
            return .blue
        case .locationUnavailable, .connectionFailed:
            return .red
        case .tapToConnect:
            return .secondary
        }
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
