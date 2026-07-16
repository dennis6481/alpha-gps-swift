//
//  alphagps_widgetBundle.swift
//  alphagps-widget
//
//  Created by Rui Ma on 16/07/2026.
//

import WidgetKit
import SwiftUI

@main
struct alphagps_widgetBundle: WidgetBundle {
    var body: some Widget {
        alphagps_widget()
        alphagps_widgetControl()
        alphagps_widgetLiveActivity()
    }
}
