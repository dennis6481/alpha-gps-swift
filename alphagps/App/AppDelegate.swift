//
//  AppDelegate.swift
//  alphagps
//
//  Created by Rui Ma on 16/07/2026.
//

import UIKit

class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        CameraConnectionService.shared.ensureInitialized()
        return true
    }

    func applicationWillTerminate(_ application: UIApplication) {
        AlphaGPSLiveActivityManager.shared.endImmediately(reason: "App stopped")
    }
}
