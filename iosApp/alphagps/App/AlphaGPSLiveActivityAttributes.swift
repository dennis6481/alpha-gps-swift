import ActivityKit
import Foundation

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
