//
//  YanyanaDaysWidget.swift
//  YanyanaDaysWidget
//
//  Created by Sude on 5.11.2026.
//
//  Reads the relationship start date Flutter writes to the shared App Group
//  (see lib/core/services/widget_sync_service.dart) and shows the day count.
//  `appGroupId` and `kind` below must match that file's `appGroupId` /
//  `iOSWidgetKind` exactly.

import WidgetKit
import SwiftUI

private let appGroupId = "group.com.sudekazan.yanyana"

struct DaysEntry: TimelineEntry {
    let date: Date
    let days: Int?
    let isPaired: Bool
    /// Days left until the reunion (0 = today), when one is planned.
    var reunionDays: Int? = nil
    var reunionLocation: String? = nil
    var english: Bool = false
}

struct DaysProvider: TimelineProvider {
    func placeholder(in context: Context) -> DaysEntry {
        DaysEntry(date: Date(), days: 128, isPaired: true, reunionDays: 12)
    }

    func getSnapshot(in context: Context, completion: @escaping (DaysEntry) -> Void) {
        completion(loadEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<DaysEntry>) -> Void) {
        // The counts only change once a day, so one refresh right after local
        // midnight is enough; iOS may still refresh opportunistically.
        let entry = loadEntry()
        let next = Calendar.current.nextDate(
            after: Date(),
            matching: DateComponents(hour: 0, minute: 1),
            matchingPolicy: .nextTime
        ) ?? Date().addingTimeInterval(86400)
        completion(Timeline(entries: [entry], policy: .after(next)))
    }

    /// "yyyy-MM-dd" (new key) or the older local ISO text without a time zone.
    private static func parseDay(_ text: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.date(from: String(text.prefix(10)))
    }

    private func loadEntry() -> DaysEntry {
        let defaults = UserDefaults(suiteName: appGroupId)
        let isPaired = defaults?.bool(forKey: "is_paired") ?? false
        let english = defaults?.string(forKey: "language") == "en"
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())

        var reunionDays: Int? = nil
        if let ms = defaults?.object(forKey: "reunion_at_ms") as? Int {
            let reunion = calendar.startOfDay(for: Date(timeIntervalSince1970: Double(ms) / 1000))
            let left = calendar.dateComponents([.day], from: today, to: reunion).day ?? -1
            if left >= 0 { reunionDays = left }
        }
        let location = defaults?.string(forKey: "reunion_location")

        let startText = defaults?.string(forKey: "relationship_start_day")
            ?? defaults?.string(forKey: "relationship_start_date")
        guard let text = startText, let startDate = DaysProvider.parseDay(text) else {
            return DaysEntry(date: Date(), days: nil, isPaired: isPaired,
                             reunionDays: reunionDays, reunionLocation: location, english: english)
        }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: startDate), to: today).day
        return DaysEntry(date: Date(), days: days, isPaired: isPaired,
                         reunionDays: reunionDays, reunionLocation: location, english: english)
    }
}

struct YanyanaDaysWidgetView: View {
    var entry: DaysEntry
    @Environment(\.widgetFamily) private var family

    private var reunionText: String? {
        guard let left = entry.reunionDays else { return nil }
        if left == 0 { return entry.english ? "Reunion today! 💗" : "Bugün buluşma günü! 💗" }
        if entry.english { return left == 1 ? "1 day to reunion ✈️" : "\(left) days to reunion ✈️" }
        return "Buluşmaya \(left) gün ✈️"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: "heart.fill")
                .foregroundColor(.white)
            if let days = entry.days {
                Text("\(days)")
                    .font(.system(size: 34, weight: .heavy, design: .rounded))
                    .foregroundColor(.white)
                Text(entry.english ? (days == 1 ? "day together" : "days together") : "gün birlikte")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.white.opacity(0.9))
            } else {
                Text("Yanyana")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(.white)
            }
            if let reunion = reunionText {
                Spacer(minLength: 2)
                Text(reunion)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                if family != .systemSmall, let place = entry.reunionLocation, !place.isEmpty {
                    Text(place)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.white.opacity(0.85))
                        .lineLimit(1)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .containerBackground(for: .widget) {
            LinearGradient(
                colors: [Color(red: 0.89, green: 0.36, blue: 0.42), Color(red: 1, green: 0.49, blue: 0.45)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }
}

struct YanyanaDaysWidget: Widget {
    let kind: String = "YanyanaDaysWidget"

    /// Widget gallery text: Turkish on a Turkish phone, English otherwise.
    private static var galleryDescription: String {
        Locale.preferredLanguages.first?.hasPrefix("tr") == true
            ? "Birlikte geçirdiğiniz günleri ve buluşmaya kalan süreyi gösterir."
            : "Shows your days together and the time left until you meet."
    }

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: DaysProvider()) { entry in
            YanyanaDaysWidgetView(entry: entry)
        }
        .configurationDisplayName("Yanyana")
        .description(Self.galleryDescription)
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

#Preview(as: .systemSmall) {
    YanyanaDaysWidget()
} timeline: {
    DaysEntry(date: .now, days: 128, isPaired: true, reunionDays: 12)
    DaysEntry(date: .now, days: nil, isPaired: false)
}
