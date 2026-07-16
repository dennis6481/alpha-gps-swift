import SwiftUI

struct HelpScreen: View {
    let onOpenTroubleshooting: () -> Void

    private let faqItems: [(question: String, answer: String)] = [
        (
            "Is there documentation?",
            "See the GitHub README for setup details and the project website for release notes. You can also contact saschl.ra@web.de."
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
            "Bluetooth keeps the camera connection alive. Location is required so the shared Kotlin location sender can transmit GPS coordinates."
        ),
        (
            "How do I improve GPS accuracy?",
            "Enable Precise Location in iOS Settings and keep the phone where it has a clear GPS signal."
        )
    ]

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text("About Alpha GPS")
                        .font(.headline)
                    Text("Open-source Sony camera geotagging for iPhone, backed by the same Kotlin BLE and database core used across the project.")
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            }

            Section {
                Button(action: onOpenTroubleshooting) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Troubleshooting Guide")
                            .font(.headline)
                        Text("Step-by-step recovery flow for pairing, permissions, location link, and remote control issues.")
                            .foregroundStyle(.secondary)
                    }
                }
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
