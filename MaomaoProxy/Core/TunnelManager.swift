import Foundation
import NetworkExtension

/// 隧道管理：创建 / 启动 / 停止 Network Extension 隧道
@MainActor
final class TunnelManager: ObservableObject {

    static let shared = TunnelManager()

    /// 必须和 PacketTunnel target 的 bundle id 一致
    static let providerBundleID = "com.zaka.maomaoproxy.tunnel"

    @Published private(set) var status: NEVPNStatus = .invalid
    @Published private(set) var lastError: String?

    private var manager: NETunnelProviderManager?
    private var observer: NSObjectProtocol?

    private init() {
        observer = NotificationCenter.default.addObserver(
            forName: .NEVPNStatusDidChange,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard let self,
                  let connection = note.object as? NEVPNConnection else { return }
            Task { @MainActor in
                self.status = connection.status
            }
        }
        Task { await self.reload() }
    }

    deinit {
        if let observer {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    var isConnected: Bool {
        status == .connected
    }

    var statusText: String {
        switch status {
        case .connected: return "已连接"
        case .connecting: return "正在连接"
        case .disconnecting: return "正在断开"
        case .reasserting: return "正在重连"
        case .disconnected: return "未连接"
        case .invalid: return "未配置"
        @unknown default: return "未知状态"
        }
    }

    // MARK: - 加载

    func reload() async {
        do {
            let managers = try await NETunnelProviderManager.loadAllFromPreferences()
            if let existing = managers.first {
                manager = existing
                status = existing.connection.status
            } else {
                status = .invalid
            }
        } catch {
            lastError = error.localizedDescription
        }
    }

    private func ensureManager() async throws -> NETunnelProviderManager {
        if let manager { return manager }
        let managers = try await NETunnelProviderManager.loadAllFromPreferences()
        let target = managers.first ?? NETunnelProviderManager()
        target.localizedDescription = "猫猫云"
        target.isEnabled = true
        self.manager = target
        return target
    }

    // MARK: - 启停

    func start(configJSON: String) async throws {
        let manager = try await ensureManager()

        let proto = NETunnelProviderProtocol()
        proto.providerBundleIdentifier = Self.providerBundleID
        proto.serverAddress = "MaomaoProxy"
        proto.providerConfiguration = ["config": configJSON]
        proto.disconnectOnSleep = false
        manager.protocolConfiguration = proto

        try await manager.saveToPreferences()
        try await manager.loadFromPreferences()

        do {
            try manager.connection.startVPNTunnel()
            lastError = nil
        } catch {
            lastError = error.localizedDescription
            throw error
        }
    }

    func stop() {
        manager?.connection.stopVPNTunnel()
    }
}
