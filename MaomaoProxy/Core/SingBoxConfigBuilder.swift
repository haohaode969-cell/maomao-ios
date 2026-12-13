import Foundation

/// 分流模式
enum RoutingMode: String, Codable, CaseIterable, Identifiable {
    case rule
    case global
    case direct

    var id: String { rawValue }

    var title: String {
        switch self {
        case .rule: return "规则分流"
        case .global: return "全局代理"
        case .direct: return "全局直连"
        }
    }

    var detail: String {
        switch self {
        case .rule: return "国内直连，境外走代理，按规则自动判断"
        case .global: return "所有流量都走所选节点"
        case .direct: return "所有流量都不走代理"
        }
    }
}

/// 路由与 DNS 设置
struct RouteSettings: Codable, Hashable {
    var mode: RoutingMode = .rule
    var bypassCN: Bool = true
    var blockAds: Bool = true
    var ipv6: Bool = false
    var remoteDNS: String = "https://1.1.1.1/dns-query"
    var localDNS: String = "223.5.5.5"
    var customRules: [String] = []
    var stack: String = "gvisor"
    var autoConnect: Bool = false
}

/// sing-box 配置生成
enum SingBoxConfigBuilder {

    static func build(
        nodes: [ProxyNode],
        selected: ProxyNode?,
        settings: RouteSettings,
        tunAddresses: [String] = ["172.19.0.1/30", "fdfe:dcba:9876::1/126"]
    ) throws -> [String: Any] {

        guard let selected else {
            throw NSError(domain: "MaomaoProxy", code: 10,
                          userInfo: [NSLocalizedDescriptionKey: "未选择节点"])
        }

        var outbounds: [[String: Any]] = nodes.compactMap { outbound(for: $0) }
        let nodeTags = nodes.map { $0.tag }

        var selectorOutbounds = nodeTags
        selectorOutbounds.append("direct")

        outbounds.append([
            "type": "selector",
            "tag": "proxy",
            "outbounds": selectorOutbounds,
            "default": selected.tag
        ])
        outbounds.append(["type": "direct", "tag": "direct"])
        outbounds.append(["type": "block", "tag": "block"])
        outbounds.append(["type": "dns", "tag": "dns-out"])

        // DNS
        var dnsServers: [[String: Any]] = [
            ["tag": "local", "address": settings.localDNS, "detour": "direct"],
            ["tag": "remote", "address": settings.remoteDNS, "detour": "proxy"]
        ]
        if settings.blockAds {
            dnsServers.append([
                "tag": "block",
                "address": "rcode://success"
            ])
        }

        var dnsRules: [[String: Any]] = []
        if settings.blockAds {
            dnsRules.append([
                "rule_set": ["geosite-ads"],
                "action": "reject"
            ])
        }
        dnsRules.append(["outbound": "any", "server": "local"])

        let dns: [String: Any] = [
            "servers": dnsServers,
            "rules": dnsRules,
            "final": "remote",
            "strategy": settings.ipv6 ? "prefer_ipv4" : "ipv4_only"
        ]

        // TUN
        var tun: [String: Any] = [
            "type": "tun",
            "tag": "tun-in",
            "address": settings.ipv6 ? tunAddresses : [tunAddresses[0]],
            "mtu": 9000,
            "auto_route": true,
            "strict_route": true,
            "stack": settings.stack,
            "sniff": true,
            "sniff_override_destination": false
        ]
        if settings.ipv6 {
            tun["route_exclude_address"] = ["192.168.0.0/16", "10.0.0.0/8", "172.16.0.0/12"]
        }

        // 路由
        var routeRules: [[String: Any]] = [
            ["protocol": "dns", "outbound": "dns-out"],
            ["protocol": "quic", "outbound": "block"]
        ]

        if settings.bypassCN {
            routeRules.append(["rule_set": ["geosite-cn", "geoip-cn"], "outbound": "direct"])
        }
        if settings.blockAds {
            routeRules.append(["rule_set": ["geosite-ads"], "outbound": "block"])
        }

        for rule in settings.customRules {
            let trimmed = rule.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { continue }
            if trimmed.hasPrefix("domain:") {
                routeRules.append([
                    "domain_suffix": [String(trimmed.dropFirst("domain:".count))],
                    "outbound": settings.mode == .direct ? "direct" : "proxy"
                ])
            } else if trimmed.hasPrefix("ip:") {
                routeRules.append([
                    "ip_cidr": [String(trimmed.dropFirst("ip:".count))],
                    "outbound": settings.mode == .direct ? "direct" : "proxy"
                ])
            } else if trimmed.hasPrefix("direct:") {
                routeRules.append([
                    "domain_suffix": [String(trimmed.dropFirst("direct:".count))],
                    "outbound": "direct"
                ])
            }
        }

        var finalOutbound = "proxy"
        switch settings.mode {
        case .global: finalOutbound = "proxy"
        case .direct: finalOutbound = "direct"
        case .rule: finalOutbound = "proxy"
        }

        let route: [String: Any] = [
            "rules": routeRules,
            "rule_set": ruleSets(bypassCN: settings.bypassCN, blockAds: settings.blockAds),
            "final": finalOutbound,
            "auto_detect_interface": true
        ]

        let config: [String: Any] = [
            "log": [
                "level": "info",
                "timestamp": true
            ],
            "dns": dns,
            "inbounds": [tun],
            "outbounds": outbounds,
            "route": route,
            "experimental": [
                "cache_file": ["enabled": true],
                "clash_api": ["external_controller": "127.0.0.1:9090"]
            ]
        ]

        return config
    }

    static func buildJSON(
        nodes: [ProxyNode],
        selected: ProxyNode?,
        settings: RouteSettings
    ) throws -> String {
        let dict = try build(nodes: nodes, selected: selected, settings: settings)
        let data = try JSONSerialization.data(withJSONObject: dict, options: [.prettyPrinted, .sortedKeys])
        return String(data: data, encoding: .utf8) ?? "{}"
    }

    // MARK: - 出站

    private static func outbound(for node: ProxyNode) -> [String: Any]? {
        var base: [String: Any] = [
            "tag": node.tag,
            "server": node.server,
            "server_port": node.port
        ]

        switch node.proto {
        case .vmess:
            base["type"] = "vmess"
            base["uuid"] = node.params["uuid"] ?? ""
            base["security"] = "auto"
            base["alter_id"] = Int(node.params["aid"] ?? "0") ?? 0
            if let tls = tlsConfig(node) { base["tls"] = tls }
            if let transport = transportConfig(node) { base["transport"] = transport }

        case .vless:
            base["type"] = "vless"
            base["uuid"] = node.params["uuid"] ?? ""
            if let flow = node.params["flow"], !flow.isEmpty { base["flow"] = flow }
            if let tls = tlsConfig(node) { base["tls"] = tls }
            if let transport = transportConfig(node) { base["transport"] = transport }

        case .trojan:
            base["type"] = "trojan"
            base["password"] = node.params["password"] ?? ""
            base["tls"] = tlsConfig(node) ?? ["enabled": true]
            if let transport = transportConfig(node) { base["transport"] = transport }

        case .shadowsocks:
            base["type"] = "shadowsocks"
            base["method"] = node.params["method"] ?? "aes-256-gcm"
            base["password"] = node.params["password"] ?? ""

        case .hysteria2:
            base["type"] = "hysteria2"
            base["password"] = node.params["password"] ?? ""
            var tls: [String: Any] = ["enabled": true]
            if let sni = node.params["sni"], !sni.isEmpty { tls["server_name"] = sni }
            if node.params["insecure"] == "1" { tls["insecure"] = true }
            base["tls"] = tls

        case .socks:
            base["type"] = "socks"
            if let user = node.params["username"], !user.isEmpty {
                base["username"] = user
                base["password"] = node.params["password"] ?? ""
            }

        case .http:
            base["type"] = "http"
            if let user = node.params["username"], !user.isEmpty {
                base["username"] = user
                base["password"] = node.params["password"] ?? ""
            }
        }

        return base
    }

    private static func tlsConfig(_ node: ProxyNode) -> [String: Any]? {
        let security = node.params["security"] ?? ""
        let alpn = (node.params["alpn"] ?? "")
            .components(separatedBy: ",")
            .filter { !$0.isEmpty }

        if security == "reality" {
            var tls: [String: Any] = [
                "enabled": true,
                "server_name": node.params["sni"] ?? node.server
            ]
            var reality: [String: Any] = [
                "enabled": true,
                "public_key": node.params["pbk"] ?? ""
            ]
            if let sid = node.params["sid"], !sid.isEmpty { reality["short_id"] = sid }
            tls["reality"] = reality
            if !alpn.isEmpty { tls["alpn"] = alpn }
            return tls
        }

        if security == "tls" || security == "true" || node.proto == .trojan {
            var tls: [String: Any] = ["enabled": true]
            if let sni = node.params["sni"], !sni.isEmpty {
                tls["server_name"] = sni
            }
            if !alpn.isEmpty { tls["alpn"] = alpn }
            return tls
        }

        return nil
    }

    private static func transportConfig(_ node: ProxyNode) -> [String: Any]? {
        let net = node.params["net"] ?? "tcp"
        switch net {
        case "ws":
            var ws: [String: Any] = [
                "type": "ws",
                "path": node.params["path"] ?? "/"
            ]
            if let host = node.params["host"], !host.isEmpty {
                ws["headers"] = ["Host": host]
            }
            return ws
        case "grpc":
            return [
                "type": "grpc",
                "service_name": node.params["serviceName"] ?? node.params["path"] ?? ""
            ]
        case "h2", "http":
            var h2: [String: Any] = [
                "type": "http",
                "path": node.params["path"] ?? "/"
            ]
            if let host = node.params["host"], !host.isEmpty {
                h2["host"] = [host]
            }
            return h2
        default:
            return nil
        }
    }

    private static func ruleSets(bypassCN: Bool, blockAds: Bool) -> [[String: Any]] {
        var sets: [[String: Any]] = []
        if bypassCN {
            sets.append([
                "tag": "geosite-cn",
                "type": "remote",
                "format": "binary",
                "url": "https://raw.githubusercontent.com/SagerNet/sing-geosite/rule-set/geosite-cn.srs"
            ])
            sets.append([
                "tag": "geoip-cn",
                "type": "remote",
                "format": "binary",
                "url": "https://raw.githubusercontent.com/SagerNet/sing-geoip/rule-set/geoip-cn.srs"
            ])
        }
        if blockAds {
            sets.append([
                "tag": "geosite-ads",
                "type": "remote",
                "format": "binary",
                "url": "https://raw.githubusercontent.com/SagerNet/sing-geosite/rule-set/geosite-category-ads-all.srs"
            ])
        }
        return sets
    }
}
