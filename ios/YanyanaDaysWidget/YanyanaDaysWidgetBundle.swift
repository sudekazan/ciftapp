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
    // Control and Live Activity widgets are Xcode's template defaults, not
    // part of the v1 scope (just the day counter) — left unreferenced here
    // rather than deleted, so the extra template files still compile.
    var body: some Widget {
        YanyanaDaysWidget()
    }
}
