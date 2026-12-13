import Foundation
import SwiftUI
import Combine
import UIKit

struct LogEntry: Identifiable, Hashable {
    enum Level: String {
        case info = "INFO"
        case warn = "WARN"
        case error = "ERROR"
    }

    var id = UUID()
    var date = Date()
    var level: Level
    var message: String

    var timeText: String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f.string(from: date)
    }
}

/// 全局状态
@MainActor
final class AppState: ObservableObject {

    // 数据
    @Published var subscriptions: [Subscription] = []
    @Published var selectedNodeID: UUID?
    @Published var settings = RouteSettings()

    // 运行态
    @Published var latencies: [UUID: Int] = [:]
    @Published var testingLatency = false
    @Published var logs: [LogEntry] = []

    // 流量
    @Published var uploadSpeed: Double = 0     // B/s
    @Published var downloadSpeed: Double = 0   // B/s
    @Published var totalUpload: Int64 = 0
    @Published var totalDownload: Int64 = 0

    let tunnel = TunnelManager.shared

    private var cancellables = Set<AnyCancellable>()
    private var speedTimer: Timer?

    static let storageKey = "com.zaka.maomaoproxy.state.v2"

    private struct Snapshot: Codable {
        var subscriptions: [Subscription]
        var selectedNodeID: UUID?
        var settings: RouteSettings
        var totalUpload: Int64
        var totalDownload: Int64
    }

    init() {
        load()
        tunnel.$status
            .receive(on: RunLoop.main)
            .sink { [weak self] status in
                guard let self else { return }
                switch status {
                case .connected:
                    self.appendLog(.info, "隧道已连接")
                    self.startSpeedSampling()
                case .disconnected:
                    self.stopSpeedSampling()
                case .connecting:
                    self.appendLog(.info, "正在建立隧道")
                case .disconnecting:
                    self.appendLog(.info, "正在断开隧道")
                default:
                    break
                }
            }
            .store(in: &cancellables)
    }

    // MARK: - 便利属性

    var allNodes: [ProxyNode] {
        subscriptions.flatMap { $0.nodes }
    }

    var selectedNode: ProxyNode? {
        guard let selectedNodeID else { return allNodes.first }
        return allNodes.first { $0.id == selectedNodeID } ?? allNodes.first
    }

    var isConnected: Bool { tunnel.isConnected }

    var statusText: String { tunnel.statusText }

    var totalTrafficText: String {
        "↑ \(Subscription.bytes(totalUpload))  ↓ \(Subscription.bytes(totalDownload))"
    }

    // MARK: - 节点

    func select(_ node: ProxyNode) {
        selectedNodeID = node.id
        save()
        appendLog(.info, "已切换节点：\(node.name)")
    }

    func testAllLatency() async {
        guard !testingLatency else { return }
        testingLatency = true
        latencies.removeAll()
        let nodes = allNodes
        appendLog(.info, "开始测速，共 \(nodes.count) 个节点")
        await LatencyTester.measureAll(nodes: nodes) { id, value in
            Task { @MainActor in
                self.latencies[id] = value ?? -1
            }
        }
        testingLatency = false
        appendLog(.info, "测速完成")
    }

    func latencyText(for node: ProxyNode) -> String {
        guard let value = latencies[node.id] else { return "--" }
        if value < 0 { return "超时" }
        return "\(value) ms"
    }

    // MARK: - 订阅

    func importSubscription(url: String, name: String? = nil) async throws {
        guard let parsedURL = URL(string: url.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            throw NSError(domain: "MaomaoProxy", code: 20,
                          userInfo: [NSLocalizedDescriptionKey: "订阅地址格式不正确"])
        }

        var request = URLRequest(url: parsedURL)
        request.timeoutInterval = 20
        request.setValue("Clash/1.18.0 sing-box/1.8.0", forHTTPHeaderField: "User-Agent")
        request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw NSError(domain: "MaomaoProxy", code: 21,
                          userInfo: [NSLocalizedDescriptionKey: "订阅地址返回异常，请检查链接或网络"])
        }

        let userInfo = http.value(forHTTPHeaderField: "subscription-userinfo")
        let parsed = try SubscriptionParser.parse(body: data, userInfoHeader: userInfo)

        let title = name?.isEmpty == false
            ? name!
            : (parsedURL.host ?? "订阅")

        let sub = Subscription(
            name: title,
            url: url,
            updatedAt: Date(),
            nodes: parsed.nodes,
            upload: parsed.upload,
            download: parsed.download,
            total: parsed.total,
            expireAt: parsed.expireAt
        )

        // 同名订阅直接覆盖
        if let idx = subscriptions.firstIndex(where: { $0.url == url }) {
            subscriptions[idx] = sub
        } else {
            subscriptions.append(sub)
        }

        if selectedNodeID == nil {
            selectedNodeID = parsed.nodes.first?.id
        }

        save()
        appendLog(.info, "订阅导入成功：\(title)，\(parsed.nodes.count) 个节点")
    }

    func refreshAllSubscriptions() async {
        let urls = subscriptions.map { ($0.url, $0.name) }
        for (url, name) in urls {
            do {
                try await importSubscription(url: url, name: name)
            } catch {
                appendLog(.error, "订阅刷新失败：\(name) - \(error.localizedDescription)")
            }
        }
    }

    func removeSubscription(_ sub: Subscription) {
        subscriptions.removeAll { $0.id == sub.id }
        if let selectedNodeID, !allNodes.contains(where: { $0.id == selectedNodeID }) {
            self.selectedNodeID = allNodes.first?.id
        }
        save()
        appendLog(.info, "已删除订阅：\(sub.name)")
    }

    // MARK: - 连接

    func toggleConnection() async {
        if tunnel.isConnected {
            tunnel.stop()
            appendLog(.info, "已请求断开")
            return
        }

        guard let node = selectedNode else {
            appendLog(.error, "没有可用节点，请先导入订阅")
            return
        }

        do {
            let json = try SingBoxConfigBuilder.buildJSON(
                nodes: allNodes,
                selected: node,
                settings: settings
            )
            appendLog(.info, "使用节点：\(node.name)（\(node.proto.displayName)）")
            try await tunnel.start(configJSON: json)
        } catch {
            appendLog(.error, "连接失败：\(error.localizedDescription)")
        }
    }

    // MARK: - 日志

    func appendLog(_ level: LogEntry.Level, _ message: String) {
        logs.insert(LogEntry(level: level, message: message), at: 0)
        if logs.count > 500 {
            logs.removeLast(logs.count - 500)
        }
    }

    func clearLogs() {
        logs.removeAll()
    }

    // MARK: - 速度采样

    private func startSpeedSampling() {
        speedTimer?.invalidate()
        speedTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.tunnel.isConnected else { return }
                // 用系统网卡计数差值估算速率
                let counters = Self.interfaceCounters()
                let upDelta = counters.sent - self.lastSent
                let downDelta = counters.received - self.lastReceived
                self.uploadSpeed = max(0, Double(upDelta) / 2.0)
                self.downloadSpeed = max(0, Double(downDelta) / 2.0)
                self.lastSent = counters.sent
                self.lastReceived = counters.received
                self.totalUpload += max(0, upDelta)
                self.totalDownload += max(0, downDelta)
            }
        }
    }

    private func stopSpeedSampling() {
        speedTimer?.invalidate()
        speedTimer = nil
        uploadSpeed = 0
        downloadSpeed = 0
    }

    private var lastSent: Int64 = 0
    private var lastReceived: Int64 = 0

    nonisolated private static func interfaceCounters() -> (sent: Int64, received: Int64) {
        var sent: Int64 = 0
        var received: Int64 = 0
        var addrs: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&addrs) == 0, let first = addrs else { return (0, 0) }
        defer { freeifaddrs(addrs) }

        var pointer: UnsafeMutablePointer<ifaddrs>? = first
        while let current = pointer {
            let ifa = current.pointee
            if ifa.ifa_addr?.pointee.sa_family == UInt8(AF_LINK),
               let data = ifa.ifa_data {
                let networkData = data.assumingMemoryBound(to: if_data.self)
                sent += Int64(networkData.pointee.ifi_obytes)
                received += Int64(networkData.pointee.ifi_ibytes)
            }
            pointer = ifa.ifa_next
        }
        return (sent, received)
    }

    // MARK: - 持久化

    func save() {
        let snapshot = Snapshot(
            subscriptions: subscriptions,
            selectedNodeID: selectedNodeID,
            settings: settings,
            totalUpload: totalUpload,
            totalDownload: totalDownload
        )
        if let data = try? JSONEncoder().encode(snapshot) {
            UserDefaults.standard.set(data, forKey: Self.storageKey)
        }
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: Self.storageKey),
              let snapshot = try? JSONDecoder().decode(Snapshot.self, from: data)
        else { return }
        subscriptions = snapshot.subscriptions
        selectedNodeID = snapshot.selectedNodeID
        settings = snapshot.settings
        totalUpload = snapshot.totalUpload
        totalDownload = snapshot.totalDownload
    }
}
