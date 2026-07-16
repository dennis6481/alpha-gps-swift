//
//  SettingsScreen.swift
//  alphagps
//
//  Created by Rui Ma on 16/07/2026.
//

import SwiftUI

struct SettingsScreen: View {
    let settings: SettingsState
    let onSetAppEnabled: (Bool) -> Void
    let onSetAutoScanEnabled: (Bool) -> Void
    let onSetLogLevel: (String) -> Void
    let onOpenTroubleshooting: () -> Void
    let onOpenLogs: () -> Void

    var body: some View {
        Form {
            Section("App Controls") {
                Toggle("Enable App", isOn: Binding(
                    get: { settings.isAppEnabled },
                    set: onSetAppEnabled
                ))

                Toggle("Scan on screen open", isOn: Binding(
                    get: { settings.isAutoScanEnabled },
                    set: onSetAutoScanEnabled
                ))
            }

            Section("Support") {
                Button(action: onOpenTroubleshooting) {
                    Label("Troubleshooting Guide", systemImage: "lifepreserver")
                }

                Button(action: onOpenLogs) {
                    Label("Logs", systemImage: "list.bullet.rectangle")
                }
            }

            Section("Log Settings") {
                Picker("Log Level", selection: Binding(
                    get: { settings.logLevel },
                    set: onSetLogLevel
                )) {
                    ForEach(settings.availableLogLevels, id: \.self) { level in
                        Text(level).tag(level)
                    }
                }
            }
        }
        .navigationTitle("Settings")
    }
}

#Preview {
    NavigationStack {
        SettingsScreen(
            settings: .preview,
            onSetAppEnabled: { _ in },
            onSetAutoScanEnabled: { _ in },
            onSetLogLevel: { _ in },
            onOpenTroubleshooting: {},
            onOpenLogs: {}
        )
    }
}
