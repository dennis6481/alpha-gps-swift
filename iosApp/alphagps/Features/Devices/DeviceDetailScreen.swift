import Combine
import SwiftUI
import sharedKit

struct DeviceDetailState {
    var isDeviceEnabled: Bool
    var isRemoteControlEnabled: Bool

    init(isDeviceEnabled: Bool = true, isRemoteControlEnabled: Bool = false) {
        self.isDeviceEnabled = isDeviceEnabled
        self.isRemoteControlEnabled = isRemoteControlEnabled
    }

    init(snapshot: IosSwiftDeviceDetailSnapshot) {
        self.init(
            isDeviceEnabled: snapshot.isDeviceEnabled,
            isRemoteControlEnabled: snapshot.isRemoteControlEnabled
        )
    }
}

@MainActor
final class DeviceDetailModel: ObservableObject {
    @Published var state = DeviceDetailState()

    let device: DeviceRow

    init(device: DeviceRow) {
        self.device = device
    }

    func load() {
        IosSwiftUiBridge.shared.loadDeviceDetail(
            identifier: device.id,
            deviceName: device.name
        ) { [weak self] snapshot in
            self?.state = DeviceDetailState(snapshot: snapshot)
        }
    }

    func setDeviceEnabled(_ enabled: Bool) {
        state.isDeviceEnabled = enabled
        IosSwiftUiBridge.shared.setDeviceEnabled(
            identifier: device.id,
            deviceName: device.name,
            enabled: enabled
        ) { [weak self] snapshot in
            self?.state = DeviceDetailState(snapshot: snapshot)
        }
    }

    func setRemoteControlEnabled(_ enabled: Bool) {
        state.isRemoteControlEnabled = enabled
        IosSwiftUiBridge.shared.setRemoteControlEnabled(
            identifier: device.id,
            deviceName: device.name,
            enabled: enabled
        ) { [weak self] snapshot in
            self?.state = DeviceDetailState(snapshot: snapshot)
        }
    }
}

struct DeviceDetailScreen: View {
    @StateObject private var model: DeviceDetailModel

    init(device: DeviceRow) {
        _model = StateObject(wrappedValue: DeviceDetailModel(device: device))
    }

    var body: some View {
        DeviceDetailSettingsView(
            deviceName: model.device.name,
            state: model.state,
            onSetDeviceEnabled: model.setDeviceEnabled,
            onSetRemoteControlEnabled: model.setRemoteControlEnabled
        )
        .onAppear {
            model.load()
        }
    }
}

struct DeviceDetailSettingsView: View {
    let deviceName: String
    let state: DeviceDetailState
    let onSetDeviceEnabled: (Bool) -> Void
    let onSetRemoteControlEnabled: (Bool) -> Void

    var body: some View {
        Form {
            Section(deviceName) {
                Toggle("Enable device", isOn: Binding(
                    get: { state.isDeviceEnabled },
                    set: onSetDeviceEnabled
                ))

                Toggle("Enable remote control", isOn: Binding(
                    get: { state.isRemoteControlEnabled },
                    set: onSetRemoteControlEnabled
                ))
                .disabled(!state.isDeviceEnabled)
            }

            Section {
                Text("Remote control can consume more battery. Leave it off unless you need shutter actions from the app.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle(deviceName)
    }
}

#Preview {
    NavigationStack {
        DeviceDetailSettingsView(
            deviceName: "Sony ILCE-7M4",
            state: DeviceDetailState(isDeviceEnabled: true, isRemoteControlEnabled: true),
            onSetDeviceEnabled: { _ in },
            onSetRemoteControlEnabled: { _ in }
        )
    }
}
