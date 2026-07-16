import SwiftUI
import UIKit

struct DevicesScreen: View {
    let devices: [DeviceRow]
    let isAppEnabled: Bool
    let isAutoScanEnabled: Bool
    let onOpenSettings: () -> Void
    let onOpenHelp: () -> Void
    let onOpenTroubleshooting: () -> Void
    let onOpenLogs: () -> Void
    let onOpenDetails: (DeviceRow) -> Void
    let onConnect: (DeviceRow) -> Void
    let onTriggerAction: (DeviceRow) -> Void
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
                List {
                    if !savedDevices.isEmpty {
                        Section("Saved Devices") {
                            ForEach(savedDevices) { device in
                                DeviceCard(device: device, onOpenDetails: {
                                    onOpenDetails(device)
                                }, onTap: {
                                    handleTap(on: device)
                                })
                                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                    Button(role: .destructive) {
                                        deviceToDelete = device
                                    } label: {
                                        Label("Delete", systemImage: "trash")
                                    }
                                }
                                .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                                .listRowBackground(Color.clear)
                            }
                        }
                    }

                    if !nearbyDevices.isEmpty {
                        Section("Nearby Cameras") {
                            ForEach(nearbyDevices) { device in
                                DeviceCard(device: device, onOpenDetails: {
                                    onOpenDetails(device)
                                }, onTap: {
                                    handleTap(on: device)
                                })
                                .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                                .listRowBackground(Color.clear)
                            }
                        }
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
        }
        .navigationTitle("My Cameras")
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button(action: onOpenHelp) {
                    Image(systemName: "info.circle")
                }
                Button(action: onOpenLogs) {
                    Image(systemName: "list.bullet.rectangle")
                }
                Button(action: onOpenSettings) {
                    Image(systemName: "gearshape")
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            Button("Need help?") {
                onOpenTroubleshooting()
            }
            .buttonStyle(.bordered)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(.ultraThinMaterial)
        }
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
            onTriggerAction(device)
        } else {
            deviceToPair = device
        }
    }
}

private struct DeviceCard: View {
    let device: DeviceRow
    let onOpenDetails: () -> Void
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(alignment: .top, spacing: 12) {
                Circle()
                    .fill(device.isTransmissionActive ? Color.green : Color.gray.opacity(0.35))
                    .frame(width: 12, height: 12)
                    .padding(.top, 6)

                VStack(alignment: .leading, spacing: 6) {
                    Text(device.name)
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Text(statusText)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(device.isConnected ? .blue : .secondary)
                }

                Spacer()

                Button(action: onOpenDetails) {
                    Image(systemName: "chevron.right")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
            .padding(16)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color(uiColor: .secondarySystemBackground))
            )
        }
        .buttonStyle(.plain)
    }

    private var statusText: String {
        if device.isConnected {
            return "Connected • " + (device.isRemoteFeatureActive ? "Remote active" : "Remote inactive")
        }
        return "Tap to connect"
    }
}

#Preview("Saved and nearby cameras") {
    NavigationStack {
        DevicesScreen(
            devices: [.previewConnectedDevice, .previewNearbyDevice],
            isAppEnabled: true,
            isAutoScanEnabled: true,
            onOpenSettings: {},
            onOpenHelp: {},
            onOpenTroubleshooting: {},
            onOpenLogs: {},
            onOpenDetails: { _ in },
            onConnect: { _ in },
            onTriggerAction: { _ in },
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
            onOpenHelp: {},
            onOpenTroubleshooting: {},
            onOpenLogs: {},
            onOpenDetails: { _ in },
            onConnect: { _ in },
            onTriggerAction: { _ in },
            onDelete: { _ in }
        )
    }
}
