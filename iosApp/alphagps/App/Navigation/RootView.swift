import SwiftUI
import UIKit

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var model = AlphaGPSAppModel()
    @State private var path: [Route] = []

    var body: some View {
        Group {
            if model.showWelcome {
                WelcomeScreen(onGetStarted: {
                    path = []
                    model.completeWelcome()
                })
            } else {
                NavigationStack(path: $path) {
                    DevicesScreen(
                        devices: model.devices,
                        isAppEnabled: model.settings.isAppEnabled,
                        isAutoScanEnabled: model.settings.isAutoScanEnabled,
                        onOpenSettings: { path.append(.settings) },
                        onOpenHelp: { path.append(.help) },
                        onOpenTroubleshooting: { path.append(.troubleshooting) },
                        onOpenLogs: { path.append(.logs) },
                        onOpenDetails: { path.append(.deviceDetail($0)) },
                        onConnect: model.confirmConnect,
                        onTriggerAction: model.triggerAction(for:),
                        onDelete: model.forget
                    )
                    .navigationDestination(for: Route.self) { route in
                        switch route {
                        case .settings:
                            SettingsScreen(
                                settings: model.settings,
                                onSetAppEnabled: model.setAppEnabled,
                                onSetAutoScanEnabled: model.setAutoScanEnabled,
                                onSetLogLevel: model.setLogLevel
                            )
                        case .help:
                            HelpScreen(onOpenTroubleshooting: { path.append(.troubleshooting) })
                        case .troubleshooting:
                            TroubleshootingScreen()
                        case .logs:
                            LogsScreen(lines: model.logs, onClear: model.clearLogs)
                        case .deviceDetail(let device):
                            DeviceDetailScreen(device: device)
                        }
                    }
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
        .onChange(of: path) { _, _ in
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
                    path.append(.troubleshooting)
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

    private func syncVisibleState() {
        model.setDevicesScreenVisible(!model.showWelcome && path.isEmpty)
    }
}
