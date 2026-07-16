//
//  RootView.swift
//  alphagps
//
//  Created by Rui Ma on 16/07/2026.
//

import SwiftUI
import UIKit

struct RootView: View {
    private enum AppTab: Hashable {
        case cameras
        case settings
        case help
    }

    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var model = AlphaGPSAppModel()
    @State private var selectedTab: AppTab = .cameras
    @State private var cameraPath: [Route] = []
    @State private var settingsPath: [Route] = []
    @State private var helpPath: [Route] = []

    var body: some View {
        Group {
            if model.showWelcome {
                WelcomeScreen(onGetStarted: {
                    resetNavigation()
                    model.completeWelcome()
                })
            } else {
                TabView(selection: $selectedTab) {
                    NavigationStack(path: $cameraPath) {
                        DevicesScreen(
                            devices: model.devices,
                            isAppEnabled: model.settings.isAppEnabled,
                            isAutoScanEnabled: model.settings.isAutoScanEnabled,
                            onOpenSettings: { selectedTab = .settings },
                            onConnect: model.confirmConnect,
                            onDelete: model.forget
                        )
                        .navigationDestination(for: Route.self, destination: cameraDestinationView)
                    }
                    .tabItem {
                        Label("My Cameras", systemImage: "camera")
                    }
                    .tag(AppTab.cameras)

                    NavigationStack(path: $settingsPath) {
                        SettingsScreen(
                            settings: model.settings,
                            onSetAppEnabled: model.setAppEnabled,
                            onSetAutoScanEnabled: model.setAutoScanEnabled,
                            onSetLogLevel: model.setLogLevel,
                            onOpenTroubleshooting: { settingsPath.append(.troubleshooting) },
                            onOpenLogs: { settingsPath.append(.logs) }
                        )
                        .navigationDestination(for: Route.self, destination: settingsDestinationView)
                    }
                    .tabItem {
                        Label("Settings", systemImage: "gear")
                    }
                    .tag(AppTab.settings)

                    NavigationStack(path: $helpPath) {
                        HelpScreen(onOpenTroubleshooting: { helpPath.append(.troubleshooting) })
                            .navigationDestination(for: Route.self, destination: helpDestinationView)
                    }
                    .tabItem {
                        Label("Help", systemImage: "questionmark.circle")
                    }
                    .tag(AppTab.help)
                }
            }
        }
        .onAppear {
            syncVisibleState()
            model.setForeground(true)
        }
        .onChange(of: model.showWelcome) { _, _ in
            syncVisibleState()
        }
        .onChange(of: selectedTab) { _, _ in
            syncVisibleState()
        }
        .onChange(of: cameraPath) { _, _ in
            syncVisibleState()
        }
        .onChange(of: scenePhase) { _, newPhase in
            model.setForeground(newPhase == .active)
        }
        .alert(
            "Pairing Failed",
            isPresented: Binding(
                get: { model.pairingFailedDeviceName != nil },
                set: { if !$0 { model.dismissPairingFailure() } }
            ),
            presenting: model.pairingFailedDeviceName
        ) { _ in
            Button("Troubleshooting") {
                model.dismissPairingFailure()
                if !model.showWelcome {
                    selectedTab = .settings
                    settingsPath.append(.troubleshooting)
                }
            }
            Button("Got it", role: .cancel) {
                model.dismissPairingFailure()
            }
        } message: { deviceName in
            Text(
                """
                \(deviceName) could not finish pairing.

                Check that the camera is in pairing mode, remove any old Sony/phone Bluetooth pairings, then try again.
                """
            )
        }
        .alert("Precise Location", isPresented: $model.showPreciseLocationAlert) {
            Button("Open Settings") {
                model.dismissPreciseLocationAlert()
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            Button("Cancel", role: .cancel) {
                model.dismissPreciseLocationAlert()
            }
        } message: {
            Text("Open iOS Settings and enable Precise Location for Alpha GPS to improve geotag accuracy.")
        }
    }

    @ViewBuilder
    private func cameraDestinationView(for route: Route) -> some View {
        switch route {
        case .deviceDetail(let device):
            DeviceDetailScreen(device: device)
        case .settings, .help, .troubleshooting, .logs:
            EmptyView()
        }
    }

    @ViewBuilder
    private func settingsDestinationView(for route: Route) -> some View {
        switch route {
        case .troubleshooting:
            TroubleshootingScreen()
        case .logs:
            LogsScreen(lines: model.logs, onClear: model.clearLogs)
        case .settings, .help, .deviceDetail:
            EmptyView()
        }
    }

    @ViewBuilder
    private func helpDestinationView(for route: Route) -> some View {
        switch route {
        case .troubleshooting:
            TroubleshootingScreen()
        case .settings, .help, .logs, .deviceDetail:
            EmptyView()
        }
    }

    private func resetNavigation() {
        selectedTab = .cameras
        cameraPath = []
        settingsPath = []
        helpPath = []
    }

    private func syncVisibleState() {
        model.setDevicesScreenVisible(!model.showWelcome && selectedTab == .cameras && cameraPath.isEmpty)
    }
}

#Preview {
    RootView()
}
