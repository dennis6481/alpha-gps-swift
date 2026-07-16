import ActivityKit
import Foundation

@MainActor
final class AlphaGPSLiveActivityManager {
    static let shared = AlphaGPSLiveActivityManager()

    private var activity: Activity<AlphaGPSLiveActivityAttributes>?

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

    private func makeState(settings: SettingsState, devices: [DeviceRow]) -> AlphaGPSLiveActivityAttributes.ContentState {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        let lastUpdateText = "Updated " + formatter.string(from: Date())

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
                subtitle: "Open a saved Sony camera to connect",
                cameraName: "",
                lastUpdateText: lastUpdateText
            )
        }

        return AlphaGPSLiveActivityAttributes.ContentState(
            status: "setup",
            title: "No saved camera",
            subtitle: "Save a camera to enable background linking",
            cameraName: "",
            lastUpdateText: lastUpdateText
        )
    }

    @available(iOS 16.1, *)
    private func startOrUpdate(with state: AlphaGPSLiveActivityAttributes.ContentState) async {
        if activity == nil {
            activity = Activity<AlphaGPSLiveActivityAttributes>.activities.first
        }

        let content = ActivityContent(state: state, staleDate: nil)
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
                pushType: nil
            )
            AppLogStore.shared.info("Live Activity started")
        } catch {
            AppLogStore.shared.warning("Live Activity start failed: \(error.localizedDescription)")
        }
    }

    @available(iOS 16.1, *)
    private func end(with state: AlphaGPSLiveActivityAttributes.ContentState) async {
        if activity == nil {
            activity = Activity<AlphaGPSLiveActivityAttributes>.activities.first
        }

        guard let activity else { return }
        await activity.end(ActivityContent(state: state, staleDate: nil), dismissalPolicy: .immediate)
        self.activity = nil
        AppLogStore.shared.info("Live Activity ended")
    }
}
