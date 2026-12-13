import Foundation

/// 支持的代理协议
enum ProxyProtocol: String, Codable, CaseIterable {
    case vmess
    case vless
    case trojan
    case shadowsocks
    case hysteria2
    case socks
    case http

    var displayName: String {
        switch self {
        case .vmess: return "VMess"
        case .vless: return "VLESS"
        case .trojan: return "Trojan"
        case .shadowsocks: return "SS"
        case .hysteria2: return "Hysteria2"
        case .socks: return "SOCKS"
        case .http: return "HTTP"
        }
    }

    var badge: String {
        switch self {
        case .vmess: return "VM"
        case .vless: return "VL"
        case .trojan: return "TR"
        case .shadowsocks: return "SS"
        case .hysteria2: return "HY"
        case .socks: return "SO"
        case .http: return "HT"
        }
    }
}

/// 单个节点
struct ProxyNode: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var name: String
    var proto: ProxyProtocol
    var server: String
    var port: Int
    /// 原始分享链接，重装或重新生成配置时用来还原
    var uri: String
    /// 协议私有参数（uuid / password / method / sni / path / host / flow / aid ...）
    var params: [String: String] = [:]

    var endpoint: String { "\(server):\(port)" }

    var tag: String { "\(name)#\(id.uuidString.prefix(4))" }

    var transportText: String {
        if let net = params["net"], !net.isEmpty, net != "tcp" {
            return net.uppercased()
        }
        return "TCP"
    }

    var securityText: String {
        let sec = params["security"] ?? params["tls"] ?? ""
        if sec == "reality" { return "REALITY" }
        if sec == "tls" || sec == "true" { return "TLS" }
        return "NONE"
    }
}
