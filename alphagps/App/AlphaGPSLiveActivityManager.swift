//
//  AlphaGPSLiveActivityManager.swift
//  alphagps
//
//  Created by Rui Ma on 16/07/2026.
//

import ActivityKit
import Foundation

@MainActor
final class AlphaGPSLiveActivityManager {
    static let shared = AlphaGPSLiveActivityManager()

    private var activity: Activity<AlphaGPSLiveActivityAttributes>?
    private var latestState: AlphaGPSLiveActivityAttributes.ContentState?
    private var heartbeatTask: Task<Void, Never>?
    private let heartbeatIntervalNanoseconds: UInt64 = 1_000_000_000
    private let staleInterval: TimeInterval = 3

    private init() {
        activity = Activity<AlphaGPSLiveActivityAttributes>.activities.first
    }

    func sync(settings: SettingsState, devices: [DeviceRow]) {
        guard #available(iOS 16.1, *) else { return }

        let state = makeState(settings: settings, devices: devices)
        Task { @MainActor in
            if settings.isAppEnabled {
                await startOrUpdate(with: state)
            } else {
                await end(with: state)
            }
        }
    }

    func endImmediately(reason: String) {
        guard #available(iOS 16.1, *) else { return }

        Task { @MainActor in
            await end(with: AlphaGPSLiveActivityAttributes.ContentState(
                status: "off",
                title: "Alpha GPS off",
                subtitle: reason,
                cameraName: "",
                lastUpdateText: ""
            ))
        }
    }

    private func makeState(settings: SettingsState, devices: [DeviceRow]) -> AlphaGPSLiveActivityAttributes.ContentState {
        let lastUpdateText = ""

        if !settings.isAppEnabled {
            return AlphaGPSLiveActivityAttributes.ContentState(
                status: "off",
                title: "Alpha GPS off",
                subtitle: "Background camera link is disabled",
                cameraName: "",
                lastUpdateText: lastUpdateText
            )
        }

        if let device = devices.first(where: { $0.isConnected }) {
            let subtitle = device.isTransmissionActive
                ? "Sending location to " + device.name
                : "Connected to " + device.name
            return AlphaGPSLiveActivityAttributes.ContentState(
                status: "connected",
                title: "Camera connected",
                subtitle: subtitle,
                cameraName: device.name,
                lastUpdateText: lastUpdateText
            )
        }

        if devices.contains(where: { $0.isSaved }) {
            return AlphaGPSLiveActivityAttributes.ContentState(
                status: "waiting",
                title: "Waiting for camera",
                subtitle: "Turn on a saved camera to connect",
                cameraName: "",
                lastUpdateText: lastUpdateText
            )
        }

        return AlphaGPSLiveActivityAttributes.ContentState(
            status: "setup",
            title: "No saved camera",
            subtitle: "Manually connect a camera in app to continue",
            cameraName: "",
            lastUpdateText: lastUpdateText
        )
    }

    @available(iOS 16.1, *)
    private func makeContent(for state: AlphaGPSLiveActivityAttributes.ContentState) -> ActivityContent<AlphaGPSLiveActivityAttributes.ContentState> {
        ActivityContent(
            state: state,
            staleDate: Date().addingTimeInterval(staleInterval),
            relevanceScore: 100
        )
    }

    @available(iOS 16.1, *)
    private func startOrUpdate(with state: AlphaGPSLiveActivityAttributes.ContentState) async {
        latestState = state
        startHeartbeatIfNeeded()

        if activity == nil {
            activity = Activity<AlphaGPSLiveActivityAttributes>.activities.first
        }

        let content = makeContent(for: state)
        if let activity {
            await activity.update(content)
            return
        }

        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            AppLogStore.shared.warning("Live Activity unavailable: activities are disabled")
            return
        }

        do {
            activity = try Activity.request(
                attributes: AlphaGPSLiveActivityAttributes(name: "Alpha GPS"),
                content: content,
                pushType: nil,
                style: .standard
            )
            if let activity {
                await activity.update(content)
            }
            AppLogStore.shared.info("Live Activity started")
        } catch {
            AppLogStore.shared.warning("Live Activity start failed: \(error.localizedDescription)")
        }
    }

    @available(iOS 16.1, *)
    private func startHeartbeatIfNeeded() {
        guard heartbeatTask == nil else { return }

        heartbeatTask = Task { @MainActor in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: heartbeatIntervalNanoseconds)
                guard let latestState else { continue }
                if activity == nil {
                    activity = Activity<AlphaGPSLiveActivityAttributes>.activities.first
                }
                guard let activity else { continue }
                await activity.update(makeContent(for: latestState))
            }
        }
    }

    private func stopHeartbeat() {
        heartbeatTask?.cancel()
        heartbeatTask = nil
        latestState = nil
    }

    @available(iOS 16.1, *)
    private func end(with state: AlphaGPSLiveActivityAttributes.ContentState) async {
        stopHeartbeat()

        if activity == nil {
            activity = Activity<AlphaGPSLiveActivityAttributes>.activities.first
        }

        guard let activity else { return }
        await activity.end(makeContent(for: state), dismissalPolicy: .immediate)
        self.activity = nil
        AppLogStore.shared.info("Live Activity ended")
    }
}
