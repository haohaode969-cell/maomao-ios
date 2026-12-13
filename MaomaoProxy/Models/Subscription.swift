import Foundation

/// 一份订阅
struct Subscription: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var name: String
    var url: String
    var updatedAt: Date = Date()
    var nodes: [ProxyNode] = []

    // 服务端返回的流量信息（subscription-userinfo）
    var upload: Int64 = 0
    var download: Int64 = 0
    var total: Int64 = 0
    var expireAt: Date?

    var used: Int64 { upload + download }

    var usageRatio: Double {
        guard total > 0 else { return 0 }
        return min(1.0, Double(used) / Double(total))
    }

    var usageText: String {
        guard total > 0 else { return "流量信息未提供" }
        return "\(Self.bytes(used)) / \(Self.bytes(total))"
    }

    var expireText: String {
        guard let expireAt else { return "长期有效" }
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: expireAt)
    }

    var isExpired: Bool {
        guard let expireAt else { return false }
        return expireAt < Date()
    }

    static func bytes(_ value: Int64) -> String {
        let units = ["B", "KB", "MB", "GB", "TB"]
        var v = Double(value)
        var idx = 0
        while v >= 1024 && idx < units.count - 1 {
            v /= 1024
            idx += 1
        }
        return String(format: idx == 0 ? "%.0f%@" : "%.2f%@", v, units[idx])
    }
}
