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

    private var isPairingFailurePresented: Binding<Bool> {
        Binding(
            get: { model.pairingFailedDeviceName != nil },
            set: { isPresented in
                if !isPresented {
                    model.dismissPairingFailure()
                }
            }
        )
    }

    var body: some View {
        rootContent
        .onAppear(perform: handleAppear)
        .onChange(of: model.showWelcome, handleVisibleStateChange)
        .onChange(of: selectedTab, handleVisibleStateChange)
        .onChange(of: cameraPath, handleVisibleStateChange)
        .onChange(of: scenePhase, handleScenePhaseChange)
        .alert(
            "Pairing Failed",
            isPresented: isPairingFailurePresented,
            presenting: model.pairingFailedDeviceName,
            actions: pairingFailureActions,
            message: pairingFailureMessage
        )
        .alert(
            "Precise Location",
            isPresented: $model.showPreciseLocationAlert,
            actions: preciseLocationActions,
            message: preciseLocationMessage
        )
    }

    @ViewBuilder
    private var rootContent: some View {
        if model.showWelcome {
            WelcomeScreen(onGetStarted: {
                resetNavigation()
                model.completeWelcome()
            })
        } else {
            tabContent
        }
    }

    private var tabContent: some View {
        TabView(selection: $selectedTab) {
            cameraTab
            settingsTab
            helpTab
        }
    }

    private var cameraTab: some View {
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
    }

    private var settingsTab: some View {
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
    }

    private var helpTab: some View {
        NavigationStack(path: $helpPath) {
            HelpScreen(onOpenTroubleshooting: { helpPath.append(.troubleshooting) })
                .navigationDestination(for: Route.self, destination: helpDestinationView)
        }
        .tabItem {
            Label("Help", systemImage: "questionmark.circle")
        }
        .tag(AppTab.help)
    }

    private func handleAppear() {
        syncVisibleState()
        model.setForeground(true)
    }

    private func handleVisibleStateChange<T>(oldValue: T, newValue: T) {
        syncVisibleState()
    }

    private func handleScenePhaseChange(oldValue: ScenePhase, newValue: ScenePhase) {
        model.setForeground(newValue == .active)
    }

    @ViewBuilder
    private func pairingFailureActions(for deviceName: String) -> some View {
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
    }

    private func pairingFailureMessage(for deviceName: String) -> Text {
        Text(
            """
            \(deviceName) could not finish pairing.

            Check that the camera is in pairing mode, remove any old Sony/phone Bluetooth pairings, then try again.
            """
        )
    }

    @ViewBuilder
    private func preciseLocationActions() -> some View {
        Button("Open Settings") {
            model.dismissPreciseLocationAlert()
            if let url = URL(string: UIApplication.openSettingsURLString) {
                UIApplication.shared.open(url)
            }
        }
        Button("Cancel", role: .cancel) {
            model.dismissPreciseLocationAlert()
        }
    }

    private func preciseLocationMessage() -> Text {
        Text("Open iOS Settings and enable Precise Location for Alpha GPS to improve geotag accuracy.")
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
