import Foundation

struct ParsedSubscription {
    var nodes: [ProxyNode] = []
    var upload: Int64 = 0
    var download: Int64 = 0
    var total: Int64 = 0
    var expireAt: Date?
    var failedLines: Int = 0
}

enum SubscriptionParserError: LocalizedError {
    case empty
    case noNodes

    var errorDescription: String? {
        switch self {
        case .empty: return "订阅内容为空"
        case .noNodes: return "订阅里没有解析出可用节点"
        }
    }
}

/// 订阅链接内容解析：支持 base64 订阅、明文多行、Clash 之外的通用分享链接
enum SubscriptionParser {

    // MARK: - 入口

    static func parse(body: Data, userInfoHeader: String? = nil) throws -> ParsedSubscription {
        guard !body.isEmpty else { throw SubscriptionParserError.empty }

        var text = String(data: body, encoding: .utf8)
            ?? String(data: body, encoding: .isoLatin1)
            ?? ""

        // 如果整段是 base64（没有出现 scheme://），先解码
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.contains("://"), let decoded = base64Decode(trimmed), decoded.contains("://") {
            text = decoded
        }

        var result = ParsedSubscription()
        if let header = userInfoHeader ?? headerFromText(text) {
            applyUserInfo(header, to: &result)
        }

        let lines = text
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        for line in lines {
            if let node = parseLine(line) {
                result.nodes.append(node)
            } else if line.contains("://") {
                result.failedLines += 1
            }
        }

        guard !result.nodes.isEmpty else { throw SubscriptionParserError.noNodes }
        return result
    }

    /// 解析单条分享链接
    static func parseLine(_ raw: String) -> ProxyNode? {
        let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = line.lowercased()
        if lower.hasPrefix("vmess://") { return parseVmess(line) }
        if lower.hasPrefix("vless://") { return parseVless(line) }
        if lower.hasPrefix("trojan://") { return parseTrojan(line) }
        if lower.hasPrefix("ss://") { return parseShadowsocks(line) }
        if lower.hasPrefix("hysteria2://") || lower.hasPrefix("hy2://") { return parseHysteria2(line) }
        if lower.hasPrefix("socks://") || lower.hasPrefix("socks5://") { return parseSocksLike(line, proto: .socks) }
        if lower.hasPrefix("http://") || lower.hasPrefix("https://") { return parseSocksLike(line, proto: .http) }
        return nil
    }

    // MARK: - 各协议

    private static func parseVmess(_ uri: String) -> ProxyNode? {
        let payload = String(uri.dropFirst("vmess://".count))
        guard let decoded = base64Decode(payload),
              let data = decoded.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return nil }

        func str(_ key: String) -> String {
            if let v = json[key] as? String { return v }
            if let v = json[key] as? Int { return String(v) }
            if let v = json[key] as? Double { return String(Int(v)) }
            return ""
        }

        let host = str("add")
        let port = Int(str("port")) ?? 0
        guard !host.isEmpty, port > 0 else { return nil }

        var p: [String: String] = [:]
        p["uuid"] = str("id")
        p["aid"] = str("aid").isEmpty ? "0" : str("aid")
        p["net"] = str("net").isEmpty ? "tcp" : str("net")
        p["host"] = str("host")
        p["path"] = str("path")
        p["security"] = str("tls")
        p["sni"] = str("sni")
        p["alpn"] = str("alpn")

        let name = str("ps").isEmpty ? "\(host):\(port)" : str("ps")
        return ProxyNode(name: name, proto: .vmess, server: host, port: port, uri: uri, params: p)
    }

    private static func parseVless(_ uri: String) -> ProxyNode? {
        guard let comps = URLComponents(string: uri),
              let host = comps.host,
              let port = comps.port,
              let uuid = comps.user, !uuid.isEmpty
        else { return nil }

        let q = queryDict(comps)
        var p: [String: String] = [:]
        p["uuid"] = uuid
        p["net"] = q["type"] ?? "tcp"
        p["security"] = q["security"] ?? "none"
        p["sni"] = q["sni"] ?? q["peer"] ?? ""
        p["path"] = q["path"] ?? ""
        p["host"] = q["host"] ?? ""
        p["flow"] = q["flow"] ?? ""
        p["pbk"] = q["pbk"] ?? ""
        p["sid"] = q["sid"] ?? ""
        p["alpn"] = q["alpn"] ?? ""
        p["serviceName"] = q["serviceName"] ?? ""

        let name = fragmentName(comps) ?? "\(host):\(port)"
        return ProxyNode(name: name, proto: .vless, server: host, port: port, uri: uri, params: p)
    }

    private static func parseTrojan(_ uri: String) -> ProxyNode? {
        guard let comps = URLComponents(string: uri),
              let host = comps.host,
              let port = comps.port,
              let password = comps.user?.removingPercentEncoding, !password.isEmpty
        else { return nil }

        let q = queryDict(comps)
        var p: [String: String] = [:]
        p["password"] = password
        p["net"] = q["type"] ?? "tcp"
        p["security"] = q["security"] ?? "tls"
        p["sni"] = q["sni"] ?? q["peer"] ?? ""
        p["path"] = q["path"] ?? ""
        p["host"] = q["host"] ?? ""
        p["alpn"] = q["alpn"] ?? ""

        let name = fragmentName(comps) ?? "\(host):\(port)"
        return ProxyNode(name: name, proto: .trojan, server: host, port: port, uri: uri, params: p)
    }

    private static func parseShadowsocks(_ uri: String) -> ProxyNode? {
        let name = fragmentName(URLComponents(string: uri)) ?? "SS 节点"
        let body = String(uri.dropFirst("ss://".count))
        let withoutFragment = body.components(separatedBy: "#").first ?? body
        let withoutQuery = withoutFragment.components(separatedBy: "?").first ?? withoutFragment

        var method = ""
        var password = ""
        var host = ""
        var port = 0

        if let atIndex = withoutQuery.lastIndex(of: "@") {
            let credPart = String(withoutQuery[withoutQuery.startIndex..<atIndex])
            let hostPart = String(withoutQuery[withoutQuery.index(after: atIndex)...])
            // userinfo 可能是 base64(method:password)，也可能是明文
            let cred = decodeMaybeBase64(credPart)
            let parts = cred.split(separator: ":", maxSplits: 1).map(String.init)
            guard parts.count == 2 else { return nil }
            method = parts[0]
            password = parts[1]
            let hp = hostPart.split(separator: ":", maxSplits: 1).map(String.init)
            guard hp.count == 2, let p = Int(hp[1]) else { return nil }
            host = hp[0]
            port = p
        } else if let decoded = base64Decode(withoutQuery) {
            // 旧格式：base64(method:password@host:port)
            guard let atIndex = decoded.lastIndex(of: "@") else { return nil }
            let cred = String(decoded[decoded.startIndex..<atIndex])
            let hostPart = String(decoded[decoded.index(after: atIndex)...])
            let parts = cred.split(separator: ":", maxSplits: 1).map(String.init)
            let hp = hostPart.split(separator: ":", maxSplits: 1).map(String.init)
            guard parts.count == 2, hp.count == 2, let p = Int(hp[1]) else { return nil }
            method = parts[0]
            password = parts[1]
            host = hp[0]
            port = p
        } else {
            return nil
        }

        guard !host.isEmpty, port > 0 else { return nil }
        var p: [String: String] = ["method": method, "password": password]
        if let comps = URLComponents(string: uri), let plugin = queryDict(comps)["plugin"] {
            p["plugin"] = plugin
        }
        return ProxyNode(name: name, proto: .shadowsocks, server: host, port: port, uri: uri, params: p)
    }

    private static func parseHysteria2(_ uri: String) -> ProxyNode? {
        guard let comps = URLComponents(string: uri),
              let host = comps.host,
              let port = comps.port
        else { return nil }

        let q = queryDict(comps)
        var p: [String: String] = [:]
        p["password"] = comps.user?.removingPercentEncoding ?? ""
        p["sni"] = q["sni"] ?? ""
        p["insecure"] = q["insecure"] ?? "0"
        p["obfs"] = q["obfs"] ?? ""
        p["obfs-password"] = q["obfs-password"] ?? ""

        let name = fragmentName(comps) ?? "\(host):\(port)"
        return ProxyNode(name: name, proto: .hysteria2, server: host, port: port, uri: uri, params: p)
    }

    private static func parseSocksLike(_ uri: String, proto: ProxyProtocol) -> ProxyNode? {
        guard let comps = URLComponents(string: uri),
              let host = comps.host,
              let port = comps.port
        else { return nil }
        var p: [String: String] = [:]
        if let user = comps.user?.removingPercentEncoding {
            let parts = user.split(separator: ":", maxSplits: 1).map(String.init)
            p["username"] = parts.first ?? ""
            p["password"] = parts.count > 1 ? parts[1] : ""
        }
        let name = fragmentName(comps) ?? "\(host):\(port)"
        return ProxyNode(name: name, proto: proto, server: host, port: port, uri: uri, params: p)
    }

    // MARK: - 工具

    private static func queryDict(_ comps: URLComponents) -> [String: String] {
        var dict: [String: String] = [:]
        comps.queryItems?.forEach { item in
            dict[item.name] = item.value ?? ""
        }
        return dict
    }

    private static func fragmentName(_ comps: URLComponents?) -> String? {
        guard let fragment = comps?.fragment, !fragment.isEmpty else { return nil }
        return fragment.removingPercentEncoding ?? fragment
    }

    private static func decodeMaybeBase64(_ text: String) -> String {
        if text.contains(":") { return text }
        return base64Decode(text) ?? text
    }

    static func base64Decode(_ text: String) -> String? {
        var s = text
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
            .replacingOccurrences(of: "\n", with: "")
            .replacingOccurrences(of: "\r", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let remainder = s.count % 4
        if remainder > 0 {
            s += String(repeating: "=", count: 4 - remainder)
        }
        guard let data = Data(base64Encoded: s, options: .ignoreUnknownCharacters) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private static func headerFromText(_ text: String) -> String? {
        for line in text.components(separatedBy: .newlines) {
            let lower = line.lowercased()
            if lower.contains("upload=") && lower.contains("download=") {
                return line
            }
        }
        return nil
    }

    /// subscription-userinfo: upload=123; download=456; total=789; expire=1700000000
    static func applyUserInfo(_ header: String, to result: inout ParsedSubscription) {
        let parts = header.replacingOccurrences(of: "subscription-userinfo:", with: "")
            .components(separatedBy: ";")
        for part in parts {
            let kv = part.components(separatedBy: "=")
            guard kv.count == 2 else { continue }
            let key = kv[0].trimmingCharacters(in: .whitespaces).lowercased()
            let value = kv[1].trimmingCharacters(in: .whitespaces)
            switch key {
            case "upload":
                result.upload = Int64(value) ?? 0
            case "download":
                result.download = Int64(value) ?? 0
            case "total":
                result.total = Int64(value) ?? 0
            case "expire":
                if let ts = Double(value), ts > 0 {
                    result.expireAt = Date(timeIntervalSince1970: ts)
                }
            default:
                break
            }
        }
    }
}
