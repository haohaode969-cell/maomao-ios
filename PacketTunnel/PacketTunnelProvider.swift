import Foundation
import NetworkExtension

#if canImport(Libbox)
import Libbox
#endif

/// 隧道扩展：负责把 sing-box 内核拉起来，接管系统 TUN
final class PacketTunnelProvider: NEPacketTunnelProvider {

    private var startedAt: Date?
    private var libboxStarted = false

    override func startTunnel(options: [String: NSObject]? = nil) async throws {
        guard let proto = protocolConfiguration as? NETunnelProviderProtocol,
              let configJSON = proto.providerConfiguration?["config"] as? String,
              !configJSON.isEmpty
        else {
            throw NSError(
                domain: "com.zaka.maomaoproxy.tunnel",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "隧道配置为空，请先在 App 内选择节点并重新连接"]
            )
        }

        // 写入配置文件，内核与调试都从这里读
        let configURL = try Self.writeConfig(configJSON)

        #if canImport(Libbox)
        try startSingBox(configPath: configURL.path)
        #else
        _ = configURL
        throw NSError(
            domain: "com.zaka.maomaoproxy.tunnel",
            code: 2,
            userInfo: [NSLocalizedDescriptionKey: "尚未接入 sing-box 内核（Libbox）。请在 Xcode 工程中加入 Libbox.xcframework 后重新编译，详见 README。"])
        #endif
    }

    override func stopTunnel(with reason: NEProviderStopReason) async {
        #if canImport(Libbox)
        if libboxStarted {
            LibboxStop()
            libboxStarted = false
        }
        #endif
        startedAt = nil
    }

    override func handleAppMessage(_ messageData: Data) async -> Data? {
        let response: [String: Any] = [
            "connected": libboxStarted,
            "uptime": startedAt.map { Int(Date().timeIntervalSince($0)) } ?? 0
        ]
        // 需要内核版本或流量统计时，按所用 Libbox 版本的接口在此补充
        return try? JSONSerialization.data(withJSONObject: response)
    }

    // MARK: - 内核

    #if canImport(Libbox)
    private func startSingBox(configPath: String) throws {
        let options = LibboxSetupOptions()
        options.basePath = Self.workDirectory().path
        options.configContent = try String(contentsOfFile: configPath, encoding: .utf8)

        var setupError: NSError?
        LibboxSetup(options, nil, &setupError)
        if let setupError {
            throw setupError
        }

        var startError: NSError?
        LibboxStart(nil, &startError)
        if let startError {
            throw startError
        }
        libboxStarted = true
        startedAt = Date()
    }
    #endif

    // MARK: - 文件

    private static func workDirectory() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        let dir = base.appendingPathComponent("maomaoproxy", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private static func writeConfig(_ json: String) throws -> URL {
        let url = workDirectory().appendingPathComponent("config.json")
        try json.write(to: url, atomically: true, encoding: .utf8)
        return url
    }
}
