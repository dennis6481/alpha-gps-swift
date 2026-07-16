//
//  Route.swift
//  alphagps
//
//  Created by Rui Ma on 16/07/2026.
//

enum Route: Hashable {
    case settings
    case help
    case troubleshooting
    case logs
    case deviceDetail(DeviceRow)
}
