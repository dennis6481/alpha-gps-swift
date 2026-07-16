//
//  alphagps_widgetLiveActivity.swift
//  alphagps-widget
//
//  Created by Rui Ma on 16/07/2026.
//

import ActivityKit
import SwiftUI
import WidgetKit

struct AlphaGPSLiveActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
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
            LockScreenLiveActivityView(state: context.state)
                .activityBackgroundTint(Color(.systemBackground))
                .activitySystemActionForegroundColor(.primary)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    StatusHeader(state: context.state)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text("GPS")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(context.state.subtitle)
                            .font(.caption)
                            .lineLimit(2)
                        Text(context.state.lastUpdateText)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            } compactLeading: {
                StatusDot(status: context.state.status)
            } compactTrailing: {
                Text(compactLabel(for: context.state.status))
                    .font(.caption2.weight(.semibold))
            } minimal: {
                StatusDot(status: context.state.status)
            }
            .keylineTint(statusColor(for: context.state.status))
        }
    }
}

private struct LockScreenLiveActivityView: View {
    let state: AlphaGPSLiveActivityAttributes.ContentState

    var body: some View {
        HStack(spacing: 12) {
            StatusDot(status: state.status)
                .frame(width: 14, height: 14)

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

            Text(state.lastUpdateText)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(.vertical, 6)
    }
}

private struct StatusHeader: View {
    let state: AlphaGPSLiveActivityAttributes.ContentState

    var body: some View {
        HStack(spacing: 6) {
            StatusDot(status: state.status)
            Text(state.title)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
        }
    }
}

private struct StatusDot: View {
    let status: String

    var body: some View {
        Circle()
            .fill(statusColor(for: status))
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
    default:
        return .secondary
    }
}

private func compactLabel(for status: String) -> String {
    switch status {
    case "connected":
        return "On"
    case "waiting":
        return "Wait"
    case "setup":
        return "Set"
    default:
        return "Off"
    }
}

extension AlphaGPSLiveActivityAttributes {
    fileprivate static var preview: AlphaGPSLiveActivityAttributes {
        AlphaGPSLiveActivityAttributes(name: "Alpha GPS")
    }
}

extension AlphaGPSLiveActivityAttributes.ContentState {
    fileprivate static var waiting: AlphaGPSLiveActivityAttributes.ContentState {
        AlphaGPSLiveActivityAttributes.ContentState(
            status: "waiting",
            title: "Waiting for camera",
            subtitle: "Open a saved Sony camera to connect",
            cameraName: "",
            lastUpdateText: "Updated 10:24"
        )
    }

    fileprivate static var connected: AlphaGPSLiveActivityAttributes.ContentState {
        AlphaGPSLiveActivityAttributes.ContentState(
            status: "connected",
            title: "Camera connected",
            subtitle: "Sending location to ILCE-7CM2",
            cameraName: "ILCE-7CM2",
            lastUpdateText: "Updated 10:25"
        )
    }
}

#Preview("Notification", as: .content, using: AlphaGPSLiveActivityAttributes.preview) {
    alphagps_widgetLiveActivity()
} contentStates: {
    AlphaGPSLiveActivityAttributes.ContentState.waiting
    AlphaGPSLiveActivityAttributes.ContentState.connected
}
