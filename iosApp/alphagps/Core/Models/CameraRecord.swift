import Foundation

struct CameraRecord: Codable, Identifiable, Hashable {
    let id: String
    var name: String
    var isDeviceEnabled: Bool
    var isRemoteControlEnabled: Bool
}
