//
//  YanyanaDaysWidgetBundle.swift
//  YanyanaDaysWidget
//
//  Created by Sude on 5.11.2026.
//

import WidgetKit
import SwiftUI

@main
struct YanyanaDaysWidgetBundle: WidgetBundle {
    // Only the day counter; Xcode's Control and Live Activity templates were removed.
    var body: some Widget {
        YanyanaDaysWidget()
    }
}
