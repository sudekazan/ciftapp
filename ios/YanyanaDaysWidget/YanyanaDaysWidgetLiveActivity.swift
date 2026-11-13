//
//  YanyanaDaysWidgetLiveActivity.swift
//  YanyanaDaysWidget
//
//  Created by Sude on 5.11.2026.
//

import ActivityKit
import WidgetKit
import SwiftUI

struct YanyanaDaysWidgetAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        // Dynamic stateful properties about your activity go here!
        var emoji: String
    }

    // Fixed non-changing properties about your activity go here!
    var name: String
}

struct YanyanaDaysWidgetLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: YanyanaDaysWidgetAttributes.self) { context in
            // Lock screen/banner UI goes here
            VStack {
                Text("Hello \(context.state.emoji)")
            }
            .activityBackgroundTint(Color.cyan)
            .activitySystemActionForegroundColor(Color.black)

        } dynamicIsland: { context in
            DynamicIsland {
                // Expanded UI goes here.  Compose the expanded UI through
                // various regions, like leading/trailing/center/bottom
                DynamicIslandExpandedRegion(.leading) {
                    Text("Leading")
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text("Trailing")
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Text("Bottom \(context.state.emoji)")
                    // more content
                }
            } compactLeading: {
                Text("L")
            } compactTrailing: {
                Text("T \(context.state.emoji)")
            } minimal: {
                Text(context.state.emoji)
            }
            .widgetURL(URL(string: "http://www.apple.com"))
            .keylineTint(Color.red)
        }
    }
}

extension YanyanaDaysWidgetAttributes {
    fileprivate static var preview: YanyanaDaysWidgetAttributes {
        YanyanaDaysWidgetAttributes(name: "World")
    }
}

extension YanyanaDaysWidgetAttributes.ContentState {
    fileprivate static var smiley: YanyanaDaysWidgetAttributes.ContentState {
        YanyanaDaysWidgetAttributes.ContentState(emoji: "😀")
     }
     
     fileprivate static var starEyes: YanyanaDaysWidgetAttributes.ContentState {
         YanyanaDaysWidgetAttributes.ContentState(emoji: "🤩")
     }
}

#Preview("Notification", as: .content, using: YanyanaDaysWidgetAttributes.preview) {
   YanyanaDaysWidgetLiveActivity()
} contentStates: {
    YanyanaDaysWidgetAttributes.ContentState.smiley
    YanyanaDaysWidgetAttributes.ContentState.starEyes
}
