//  YanyanaDaysWidget.swift
//
//  NOT part of the Xcode project yet. This is reference source for the
//  Widget Extension target described in ios/WidgetExtensionSource/README.md.
//  Once that target exists in Xcode, copy this file's contents into its
//  generated Swift file (replacing the Xcode template).
//
//  `appGroupId` and `kind` below must exactly match
//  WidgetSyncService.appGroupId / WidgetSyncService.iOSWidgetKind in
//  lib/core/services/widget_sync_service.dart.

import WidgetKit
import SwiftUI

private let appGroupId = "group.com.sudekazan.yanyana"

struct DaysEntry: TimelineEntry {
    let date: Date
    let days: Int?
    let isPaired: Bool
}

struct DaysProvider: TimelineProvider {
    func placeholder(in context: Context) -> DaysEntry {
        DaysEntry(date: Date(), days: 128, isPaired: true)
    }

    func getSnapshot(in context: Context, completion: @escaping (DaysEntry) -> Void) {
        completion(loadEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<DaysEntry>) -> Void) {
        // The count only changes once a day, so one refresh right after local
        // midnight is enough; iOS may still refresh opportunistically.
        let entry = loadEntry()
        let next = Calendar.current.nextDate(
            after: Date(),
            matching: DateComponents(hour: 0, minute: 1),
            matchingPolicy: .nextTime
        ) ?? Date().addingTimeInterval(86400)
        completion(Timeline(entries: [entry], policy: .after(next)))
    }

    private func loadEntry() -> DaysEntry {
        let defaults = UserDefaults(suiteName: appGroupId)
        let isPaired = defaults?.bool(forKey: "is_paired") ?? false
        guard let startString = defaults?.string(forKey: "relationship_start_date"),
              let startDate = ISO8601DateFormatter().date(from: startString)
        else {
            return DaysEntry(date: Date(), days: nil, isPaired: isPaired)
        }
        let days = Calendar.current.dateComponents([.day], from: startDate, to: Date()).day
        return DaysEntry(date: Date(), days: days, isPaired: isPaired)
    }
}

struct YanyanaDaysWidgetView: View {
    var entry: DaysEntry

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.89, green: 0.36, blue: 0.42), Color(red: 1, green: 0.49, blue: 0.45)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            VStack(alignment: .leading, spacing: 4) {
                Image(systemName: "heart.fill")
                    .foregroundColor(.white)
                if let days = entry.days {
                    Text("\(days)")
                        .font(.system(size: 34, weight: .heavy, design: .rounded))
                        .foregroundColor(.white)
                    Text("gün birlikte")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white.opacity(0.9))
                } else {
                    Text("Yanyana")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(.white)
                }
            }
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}

struct YanyanaDaysWidget: Widget {
    let kind: String = "YanyanaDaysWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: DaysProvider()) { entry in
            YanyanaDaysWidgetView(entry: entry)
        }
        .configurationDisplayName("Yanyana")
        .description("Birlikte geçirdiğiniz gün sayısını gösterir.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

@main
struct YanyanaWidgetBundle: WidgetBundle {
    var body: some Widget {
        YanyanaDaysWidget()
    }
}
