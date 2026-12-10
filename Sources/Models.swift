import Foundation

let kAppGroupID = "group.com.opensource.trafficwidget"
let kSnapshotDefaultsKey = "traffic_widget_snapshot_v1"

struct DailyTrafficItem: Identifiable, Equatable, Codable {
    let id: String // YYYY-MM-DD
    let dateLabel: String // MM/dd
    let billedBytes: Int64
    let uploadBytes: Int64
    let downloadBytes: Int64
    let rateText: String?

    var dayOnlyLabel: String {
        String(id.suffix(2))
    }

    var billedFormatted: String { ByteFormatter.format(billedBytes) }
    var rawTotalFormatted: String { ByteFormatter.format(uploadBytes + downloadBytes) }
}

struct SubscriptionSummary: Equatable, Codable {
    let usedBytes: Int64
    let totalBytes: Int64
    let resetDay: Int?
    let expiredAt: Date?

    var progress: Double {
        guard totalBytes > 0 else { return 0 }
        return min(max(Double(usedBytes) / Double(totalBytes), 0), 1)
    }

    var usedFormatted: String { ByteFormatter.format(usedBytes) }
    var totalFormatted: String { ByteFormatter.format(totalBytes) }
}

struct TrafficSnapshot: Codable, Equatable {
    let updatedAt: Date
    let dailyItems: [DailyTrafficItem]
    let subscription: SubscriptionSummary?
    let statusMessage: String?

    static func save(_ snapshot: TrafficSnapshot) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        if let defaults = UserDefaults(suiteName: kAppGroupID) {
            defaults.set(data, forKey: kSnapshotDefaultsKey)
            defaults.synchronize()
        }
        if let containerURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: kAppGroupID) {
            try? data.write(to: containerURL.appendingPathComponent("traffic_snapshot.json"), options: .atomic)
        }
    }

    static func load() -> TrafficSnapshot? {
        if let containerURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: kAppGroupID),
           let data = try? Data(contentsOf: containerURL.appendingPathComponent("traffic_snapshot.json")),
           let snap = try? JSONDecoder().decode(TrafficSnapshot.self, from: data) {
            return snap
        }
        if let defaults = UserDefaults(suiteName: kAppGroupID),
           let data = defaults.data(forKey: kSnapshotDefaultsKey),
           let snap = try? JSONDecoder().decode(TrafficSnapshot.self, from: data) {
            return snap
        }
        return nil
    }
}

enum SyncState: Equatable {
    case idle
    case unconfigured
    case loading(String)
    case needsChallenge(String)
    case synced(Date)
    case error(String)
}

enum ByteFormatter {
    static func format(_ bytes: Int64) -> String {
        let value = Double(max(0, bytes))
        if value >= 1_073_741_824 { return String(format: "%.2f GB", value / 1_073_741_824.0) }
        if value >= 1_048_576 { return String(format: "%.1f MB", value / 1_048_576.0) }
        if value >= 1024 { return String(format: "%.0f KB", value / 1024.0) }
        return "\(Int64(value)) B"
    }

    static func formatCompactGB(_ bytes: Int64) -> String {
        let gb = Double(max(0, bytes)) / 1_073_741_824.0
        if gb >= 10 { return String(format: "%.1fG", gb) }
        if gb >= 0.1 { return String(format: "%.2fG", gb) }
        return String(format: "%.0fM", Double(max(0, bytes)) / 1_048_576.0)
    }

    static func formatShortGB(_ bytes: Int64) -> String {
        let gb = Double(max(0, bytes)) / 1_073_741_824.0
        if gb >= 10 { return String(format: "%.0fG", gb) }
        if gb >= 0.1 { return String(format: "%.1fG", gb) }
        return String(format: "%.0fM", Double(max(0, bytes)) / 1_048_576.0)
    }
}
