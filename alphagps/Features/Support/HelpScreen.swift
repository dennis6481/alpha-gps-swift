//
//  HelpScreen.swift
//  alphagps
//
//  Created by Rui Ma on 16/07/2026.
//

import SwiftUI

struct HelpScreen: View {
    let onOpenTroubleshooting: () -> Void

    private let faqItems: [(question: String, answer: String)] = [
        (
            "Is there documentation?",
            "See the GitHub README for setup details and use the repository issue tracker for questions or bug reports."
        ),
        (
            "How about privacy?",
            "Alpha GPS is focused on live geotagging. Location is used to transmit coordinates to your connected camera and is not sold or used for ads."
        ),
        (
            "How do I connect my camera?",
            "Enable Bluetooth on both devices, put the camera into pairing mode, then tap it in the Nearby Cameras section."
        ),
        (
            "Why is my camera not appearing?",
            "Make sure the camera is discoverable and remove any old pairings from both iPhone Bluetooth settings and the camera before trying again."
        ),
        (
            "Why does the app ask for permissions?",
            "Bluetooth is required to discover and communicate with the camera. Location is requested when a camera is ready to receive GPS coordinates."
        ),
        (
            "How do I know background GPS is active?",
            "iOS shows its own location indicator while Alpha GPS is allowed to receive background location. In the app, use the camera status and recent log entries to confirm coordinates are reaching the camera."
        )
    ]

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text("About Alpha GPS")
                        .font(.headline)
                    Text("Open-source Sony camera geotagging for iPhone, backed by a native iOS Bluetooth and location engine.")
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            }

            Section {
                Button(action: onOpenTroubleshooting) {
                    HStack(alignment: .center, spacing: 12) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Troubleshooting Guide")
                                .font(.headline)
                                .foregroundStyle(.primary)
                            Text("Step-by-step recovery flow for pairing, permissions, location link, and remote control issues.")
                                .foregroundStyle(.secondary)
                        }

                        Spacer(minLength: 12)

                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            Section("FAQ") {
                ForEach(Array(faqItems.enumerated()), id: \.offset) { _, item in
                    DisclosureGroup(item.question) {
                        Text(item.answer)
                            .foregroundStyle(.secondary)
                            .padding(.top, 4)
                    }
                }
            }

            Section {
                Text("Need more help? Check the Logs screen from the top menu, then review your iPhone permissions and camera settings.")
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Help & FAQ")
    }
}

#Preview {
    NavigationStack {
        HelpScreen(onOpenTroubleshooting: {})
    }
}
