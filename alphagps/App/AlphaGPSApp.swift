//
//  AlphaGPSApp.swift
//  alphagps
//
//  Created by Sascha Rudolf on 16.03.26.
//  Modified by Rui Ma on 16/07/2026.
//

import SwiftUI

@main
struct AlphaGPSApp: App {

    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        WindowGroup {
            RootView()
        }
    }
}
