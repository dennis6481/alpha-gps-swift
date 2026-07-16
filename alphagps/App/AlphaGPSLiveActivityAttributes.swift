import ActivityKit
import Foundation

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
