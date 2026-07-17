//
//  TroubleshootingScreen.swift
//  alphagps
//
//  Created by Rui Ma on 16/07/2026.
//

import SwiftUI

struct TroubleshootingScreen: View {
    private let sections: [(title: String, steps: [String])] = [
        (
            "Location Link on the camera",
            [
                "Enable Bluetooth-based location linking on the camera body.",
                "Confirm the camera is set to receive time and GPS updates from the phone.",
                "Keep Remote Control available if your camera model requires it for status negotiation."
            ]
        ),
        (
            "Repair the camera cleanly",
            [
                "On iPhone: Settings → Bluetooth → tap the camera → Forget This Device.",
                "On the camera: remove the old phone pairing.",
                "If Sony Creators' App or Imaging Edge Mobile paired it before, remove that pairing too.",
                "Return to Alpha GPS, start a fresh scan, and pair again."
            ]
        ),
        (
            "Remote control",
            [
                "Enable the camera's Bluetooth remote-control setting.",
                "If Alpha GPS shows a remote-control option for your camera, keep it off unless you need app-triggered shutter actions."
            ]
        ),
        (
            "Background location and camera status",
            [
                "iPhone Settings → Privacy & Security → Location Services → Alpha GPS → Precise Location → On.",
                "Use the iOS location indicator to confirm background location access is active.",
                "Use the camera status or Logs screen to confirm recent location writes reached the camera.",
                "If you force quit Alpha GPS, reopen the app before expecting location transfer to resume."
            ]
        )
    ]

    var body: some View {
        List {
            Section {
                Text("Work through these steps in order when pairing or GPS sync fails.")
                    .foregroundStyle(.secondary)
            }

            ForEach(Array(sections.enumerated()), id: \.offset) { _, section in
                Section(section.title) {
                    ForEach(Array(section.steps.enumerated()), id: \.offset) { index, step in
                        HStack(alignment: .top, spacing: 12) {
                            Text("\(index + 1).")
                                .fontWeight(.semibold)
                            Text(step)
                        }
                    }
                }
            }
        }
        .navigationTitle("Troubleshooting Guide")
    }
}

#Preview {
    NavigationStack {
        TroubleshootingScreen()
    }
}
