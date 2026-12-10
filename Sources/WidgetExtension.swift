import WidgetKit
import SwiftUI

struct TrafficTimelineEntry: TimelineEntry {
    let date: Date
    let snapshot: TrafficSnapshot?
}

struct TrafficTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> TrafficTimelineEntry {
        TrafficTimelineEntry(date: Date(), snapshot: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (TrafficTimelineEntry) -> Void) {
        fetchBestSnapshot { completion(TrafficTimelineEntry(date: Date(), snapshot: $0)) }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TrafficTimelineEntry>) -> Void) {
        fetchBestSnapshot { snap in
            let next = Calendar.current.date(byAdding: .minute, value: 15, to: Date()) ?? Date().addingTimeInterval(900)
            completion(Timeline(entries: [TrafficTimelineEntry(date: Date(), snapshot: snap)], policy: .after(next)))
        }
    }

    private func fetchBestSnapshot(completion: @escaping (TrafficSnapshot?) -> Void) {
        if let appGroup = TrafficSnapshot.load(), !appGroup.dailyItems.isEmpty { completion(appGroup); return }
        guard let url = URL(string: "http://127.0.0.1:48921/snapshot.json") else { completion(loadLocalCache()); return }
        var req = URLRequest(url: url); req.timeoutInterval = 1.5
        URLSession.shared.dataTask(with: req) { data, _, _ in
            if let data, let snap = try? JSONDecoder().decode(TrafficSnapshot.self, from: data), !snap.dailyItems.isEmpty {
                UserDefaults.standard.set(data, forKey: kSnapshotDefaultsKey)
                completion(snap); return
            }
            completion(self.loadLocalCache())
        }.resume()
    }

    private func loadLocalCache() -> TrafficSnapshot? {
        guard let data = UserDefaults.standard.data(forKey: kSnapshotDefaultsKey) else { return nil }
        return try? JSONDecoder().decode(TrafficSnapshot.self, from: data)
    }
}

struct TrafficDesktopWidgetView: View {
    @Environment(\.widgetFamily) var family
    let entry: TrafficTimelineEntry

    private var todayItem: DailyTrafficItem? {
        guard let items = entry.snapshot?.dailyItems, !items.isEmpty else { return nil }
        let fmt = DateFormatter(); fmt.dateFormat = "yyyy-MM-dd"
        return items.first(where: { $0.id == fmt.string(from: Date()) }) ?? items.first
    }

    private var recent7Days: [DailyTrafficItem] { Array((entry.snapshot?.dailyItems ?? []).prefix(7).reversed()) }

    var body: some View {
        Group {
            if let snap = entry.snapshot, !snap.dailyItems.isEmpty {
                switch family {
                case .systemSmall: smallView(snap: snap)
                case .systemMedium: mediumView(snap: snap)
                default: largeView(snap: snap)
                }
            } else {
                VStack(spacing: 6) {
                    Image(systemName: "antenna.radiowaves.left.and.right").font(.system(size: 20)).foregroundStyle(.secondary)
                    Text("流量统计").font(.system(size: 13, weight: .semibold))
                    Text("请先打开主程序配置面板与账号").font(.system(size: 10)).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .widgetURL(URL(string: "trafficwidget://open"))
        .containerBackground(for: .widget) { Color.clear }
    }

    private func smallView(snap: TrafficSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                Image(systemName: "antenna.radiowaves.left.and.right").font(.system(size: 11, weight: .semibold)).widgetAccentable()
                Text("流量统计").font(.system(size: 12, weight: .semibold))
                Spacer()
                Text(timeString(snap.updatedAt)).font(.system(size: 9)).foregroundStyle(.secondary).monospacedDigit()
            }
            Spacer(minLength: 2)
            Text("今日计费流量").font(.system(size: 10, weight: .medium)).foregroundStyle(.secondary)
            Text(todayItem?.billedFormatted ?? "--").font(.system(size: 24, weight: .bold, design: .rounded)).monospacedDigit().minimumScaleFactor(0.7).lineLimit(1).widgetAccentable()
            if let item = todayItem {
                HStack(spacing: 8) {
                    Label(ByteFormatter.formatCompactGB(item.uploadBytes), systemImage: "arrow.up")
                    Label(ByteFormatter.formatCompactGB(item.downloadBytes), systemImage: "arrow.down")
                }.font(.system(size: 9.5, weight: .medium)).foregroundStyle(.secondary).monospacedDigit()
            }
            if let sub = snap.subscription, sub.totalBytes > 0 { progressBar(sub: sub) }
        }.padding(2)
    }

    private func mediumView(snap: TrafficSnapshot) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 4) {
                    Image(systemName: "antenna.radiowaves.left.and.right").font(.system(size: 11, weight: .semibold)).widgetAccentable()
                    Text("流量统计").font(.system(size: 12, weight: .semibold))
                }
                Spacer(minLength: 2)
                Text("今日计费流量").font(.system(size: 10, weight: .medium)).foregroundStyle(.secondary)
                Text(todayItem?.billedFormatted ?? "--")
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
                    .widgetAccentable()
                if let item = todayItem {
                    HStack(spacing: 6) {
                        Label(ByteFormatter.formatShortGB(item.uploadBytes), systemImage: "arrow.up")
                        Label(ByteFormatter.formatShortGB(item.downloadBytes), systemImage: "arrow.down")
                    }.font(.system(size: 9)).foregroundStyle(.secondary).monospacedDigit().lineLimit(1)
                }
                if let sub = snap.subscription, sub.totalBytes > 0 { progressBar(sub: sub) }
            }.frame(width: 118, alignment: .leading)

            barChart(days: recent7Days, maxBarHeight: 60, compact: true)
        }.padding(2)
    }

    private func largeView(snap: TrafficSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                HStack(spacing: 5) {
                    Image(systemName: "antenna.radiowaves.left.and.right").font(.system(size: 12, weight: .semibold)).widgetAccentable()
                    Text("流量统计").font(.system(size: 13, weight: .semibold))
                }
                Spacer()
                Text("更新于 \(timeString(snap.updatedAt))").font(.system(size: 10)).foregroundStyle(.secondary).monospacedDigit()
            }
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("今日计费流量").font(.system(size: 10, weight: .medium)).foregroundStyle(.secondary)
                    Text(todayItem?.billedFormatted ?? "--").font(.system(size: 28, weight: .bold, design: .rounded)).monospacedDigit().widgetAccentable()
                }
                Spacer()
                if let sub = snap.subscription, sub.totalBytes > 0 {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("周期已用").font(.system(size: 9.5)).foregroundStyle(.secondary)
                        Text("\(sub.usedFormatted) / \(sub.totalFormatted)").font(.system(size: 10.5, weight: .medium)).monospacedDigit()
                    }
                }
            }
            barChart(days: recent7Days, maxBarHeight: 64, compact: false)
            VStack(spacing: 4) {
                ForEach(snap.dailyItems.prefix(5)) { item in
                    HStack {
                        Text(item.id).font(.system(size: 10.5, weight: .medium)).monospacedDigit()
                        Spacer()
                        Text(item.billedFormatted).font(.system(size: 10.5, weight: .semibold)).monospacedDigit()
                    }
                }
            }
        }.padding(2)
    }

    private func barChart(days: [DailyTrafficItem], maxBarHeight: CGFloat, compact: Bool) -> some View {
        let maxBytes = max(days.map(\.billedBytes).max() ?? 1, 1)
        return VStack(alignment: .leading, spacing: 4) {
            Text("近 7 日计费流量").font(.system(size: 9.5, weight: .medium)).foregroundStyle(.secondary)
            HStack(alignment: .bottom, spacing: compact ? 3 : 6) {
                ForEach(days) { item in
                    let h = max(6, CGFloat(item.billedBytes) / CGFloat(maxBytes) * maxBarHeight)
                    let isLast = item.id == days.last?.id
                    VStack(spacing: 3) {
                        Text(compact ? ByteFormatter.formatShortGB(item.billedBytes) : ByteFormatter.formatCompactGB(item.billedBytes))
                            .font(.system(size: compact ? 8 : 8.5))
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .allowsTightening(true)

                        RoundedRectangle(cornerRadius: 4)
                            .fill(isLast ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary.opacity(0.35)))
                            .frame(height: h)

                        Text(compact ? item.dayOnlyLabel : item.dateLabel)
                            .font(.system(size: compact ? 9 : 8.5, weight: isLast ? .semibold : .regular))
                            .foregroundStyle(isLast ? .primary : .secondary)
                            .monospacedDigit()
                            .lineLimit(1)
                    }.frame(maxWidth: .infinity)
                }
            }
        }
    }

    private func progressBar(sub: SubscriptionSummary) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.primary.opacity(0.12))
                    Capsule().fill(.tint).frame(width: max(4, geo.size.width * sub.progress))
                }
            }.frame(height: 4)
            Text("\(sub.usedFormatted) / \(sub.totalFormatted)")
                .font(.system(size: 8.5))
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }

    private func timeString(_ date: Date) -> String {
        let fmt = DateFormatter(); fmt.dateFormat = "HH:mm"; return fmt.string(from: date)
    }
}

@main
struct TrafficWidgetExtension: Widget {
    let kind: String = "TrafficWidget"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: TrafficTimelineProvider()) { entry in
            TrafficDesktopWidgetView(entry: entry)
        }
        .configurationDisplayName("Traffic Widget")
        .description("查看 V2Board / Xboard 面板每日计费流量")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}
