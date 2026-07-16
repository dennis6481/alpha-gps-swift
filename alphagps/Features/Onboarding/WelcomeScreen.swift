//
//  WelcomeScreen.swift
//  alphagps
//
//  Created by Rui Ma on 16/07/2026.
//

import SwiftUI

struct WelcomeScreen: View {
    let onGetStarted: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Welcome to Alpha GPS Geotagging")
                        .font(.largeTitle.bold())
                    Text("Pair your Sony camera once and keep GPS coordinates flowing from your iPhone while you shoot.")
                        .font(.body)
                        .foregroundStyle(.secondary)
                }

                FeatureCard(
                    title: "Pair and reconnect",
                    description: "Reconnect to saved cameras quickly and let iOS restore Bluetooth sessions when the camera returns."
                )
                FeatureCard(
                    title: "Continuous GPS sync",
                    description: "The native iOS session engine keeps location transfer and remote-status handling consistent."
                )
                FeatureCard(
                    title: "Device-level control",
                    description: "Enable remote control or disable a specific camera without losing its saved record."
                )

                Button(action: onGetStarted) {
                    Text("Get Started")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)

                Text("You can change app and scanning settings later from the top-right menu.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .padding(24)
        }
    }
}

private struct FeatureCard: View {
    let title: String
    let description: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.headline)
            Text(description)
                .font(.body)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 20))
    }
}

#Preview {
    WelcomeScreen(onGetStarted: {})
}
