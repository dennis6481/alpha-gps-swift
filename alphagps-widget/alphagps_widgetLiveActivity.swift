//
//  alphagps_widgetLiveActivity.swift
//  alphagps-widget
//
//  Created by Rui Ma on 16/07/2026.
//

import ActivityKit
import SwiftUI
import WidgetKit

nonisolated struct AlphaGPSLiveActivityAttributes: ActivityAttributes, Sendable {
    struct ContentState: Codable, Hashable, Sendable {
        var status: String
        var title: String
        var subtitle: String
        var cameraName: String
        var lastUpdateText: String
    }

    var name: String
}

struct alphagps_widgetLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: AlphaGPSLiveActivityAttributes.self) { context in
            LockScreenLiveActivityView(state: displayState(for: context))
                .activityBackgroundTint(Color(.systemBackground))
                .activitySystemActionForegroundColor(.primary)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    AppLogoMark(status: displayState(for: context).status, size: 30)
                        .padding(.leading, 6)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text("GPS")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.trailing, 6)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(displayState(for: context).title)
                            .font(.headline)
                            .lineLimit(1)
                        Text(displayState(for: context).subtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                        if !displayState(for: context).cameraName.isEmpty {
                            Text(displayState(for: context).cameraName)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14)
                    .padding(.top, 4)
                }
            } compactLeading: {
                AppLogoMark(status: displayState(for: context).status)
            } compactTrailing: {
                Text(compactLabel(for: displayState(for: context).status))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(minWidth: compactLabelWidth(for: displayState(for: context).status))
            } minimal: {
                AppLogoMark(status: displayState(for: context).status)
            }
            .keylineTint(statusColor(for: displayState(for: context).status))
        }
    }
}

private func displayState(for context: ActivityViewContext<AlphaGPSLiveActivityAttributes>) -> AlphaGPSLiveActivityAttributes.ContentState {
    guard context.isStale else { return context.state }

    return AlphaGPSLiveActivityAttributes.ContentState(
        status: "off",
        title: "App stopped",
        subtitle: "Tap to resume",
        cameraName: "",
        lastUpdateText: ""
    )
}

private struct LockScreenLiveActivityView: View {
    let state: AlphaGPSLiveActivityAttributes.ContentState

    var body: some View {
        HStack(spacing: 12) {
            AppLogoMark(status: state.status, size: 36)

            VStack(alignment: .leading, spacing: 4) {
                Text(state.title)
                    .font(.headline)
                    .lineLimit(1)
                Text(state.subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                if !state.cameraName.isEmpty {
                    Text(state.cameraName)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 8)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }
}

private struct StatusDot: View {
    let status: String

    var body: some View {
        Circle()
            .fill(statusColor(for: status))
    }
}

private struct AppLogoMark: View {
    let status: String
    var size: CGFloat = 24

    private var badgeSize: CGFloat {
        max(7, size * 0.28)
    }

    var body: some View {
        Image("AppLogoSmall")
            .resizable()
            .scaledToFit()
            .frame(width: size - 2, height: size - 2)
            .clipShape(RoundedRectangle(cornerRadius: max(5, size * 0.18), style: .continuous))
            .overlay(alignment: .bottomTrailing) {
                Circle()
                    .fill(statusColor(for: status))
                    .frame(width: badgeSize, height: badgeSize)
                    .overlay {
                        Circle()
                            .stroke(Color.primary.opacity(0.75), lineWidth: 1)
                    }
            }
            .frame(width: size, height: size)
    }
}

private func statusColor(for status: String) -> Color {
    switch status {
    case "connected":
        return .green
    case "waiting":
        return .blue
    case "setup":
        return .orange
    case "off":
        return .red
    default:
        return .secondary
    }
}

private func compactLabel(for status: String) -> String {
    switch status {
    case "connected":
        return "On"
    case "waiting":
        return "Scanning"
    case "setup":
        return "Connect"
    default:
        return "Off"
    }
}

private func compactLabelWidth(for status: String) -> CGFloat {
    switch status {
    case "waiting":
        return 58
    case "setup":
        return 50
    default:
        return 22
    }
}

extension AlphaGPSLiveActivityAttributes {
    fileprivate static var preview: AlphaGPSLiveActivityAttributes {
        AlphaGPSLiveActivityAttributes(name: "Alpha GPS")
    }
}

extension AlphaGPSLiveActivityAttributes.ContentState {
    fileprivate static var setup: AlphaGPSLiveActivityAttributes.ContentState {
        AlphaGPSLiveActivityAttributes.ContentState(
            status: "setup",
            title: "No saved camera",
            subtitle: "Manually connect a camera in app to continue",
            cameraName: "",
            lastUpdateText: ""
        )
    }

    fileprivate static var waiting: AlphaGPSLiveActivityAttributes.ContentState {
        AlphaGPSLiveActivityAttributes.ContentState(
            status: "waiting",
            title: "Waiting for camera",
            subtitle: "Turn on a saved camera to connect",
            cameraName: "",
            lastUpdateText: ""
        )
    }

    fileprivate static var connected: AlphaGPSLiveActivityAttributes.ContentState {
        AlphaGPSLiveActivityAttributes.ContentState(
            status: "connected",
            title: "Camera connected",
            subtitle: "Sending location to ILCE-7CM2",
            cameraName: "ILCE-7CM2",
            lastUpdateText: ""
        )
    }
}

#Preview("Notification", as: .content, using: AlphaGPSLiveActivityAttributes.preview) {
    alphagps_widgetLiveActivity()
} contentStates: {
    AlphaGPSLiveActivityAttributes.ContentState.setup
    AlphaGPSLiveActivityAttributes.ContentState.waiting
    AlphaGPSLiveActivityAttributes.ContentState.connected
}
