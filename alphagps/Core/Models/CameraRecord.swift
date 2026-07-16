//
//  CameraRecord.swift
//  alphagps
//
//  Created by Rui Ma on 16/07/2026.
//

import Foundation

struct CameraRecord: Codable, Identifiable, Hashable {
    let id: String
    var name: String
    var isDeviceEnabled: Bool
    var isRemoteControlEnabled: Bool
    var learnedServiceUUIDs: [String]

    init(
        id: String,
        name: String,
        isDeviceEnabled: Bool,
        isRemoteControlEnabled: Bool,
        learnedServiceUUIDs: [String] = []
    ) {
        self.id = id
        self.name = name
        self.isDeviceEnabled = isDeviceEnabled
        self.isRemoteControlEnabled = isRemoteControlEnabled
        self.learnedServiceUUIDs = learnedServiceUUIDs
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case name
        case isDeviceEnabled
        case isRemoteControlEnabled
        case learnedServiceUUIDs
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        isDeviceEnabled = try container.decode(Bool.self, forKey: .isDeviceEnabled)
        isRemoteControlEnabled = try container.decode(Bool.self, forKey: .isRemoteControlEnabled)
        learnedServiceUUIDs = try container.decodeIfPresent([String].self, forKey: .learnedServiceUUIDs) ?? []
    }
}
