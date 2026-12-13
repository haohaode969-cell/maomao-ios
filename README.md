# 猫猫云 iOS 客户端（MaomaoProxy）

基于 sing-box 内核的 iOS 代理客户端完整工程。界面为 SwiftUI，内核通过 Network Extension 接管系统流量。

## 一、工程结构

```
MaomaoProxy/
├── project.yml                       XcodeGen 工程描述（生成 .xcodeproj）
├── MaomaoProxy/                      主 App
│   ├── App/
│   │   ├── MaomaoProxyApp.swift      程序入口
│   │   └── AppState.swift            全局状态、订阅管理、连接控制、日志
│   ├── Models/
│   │   ├── ProxyNode.swift           节点模型（7 种协议）
│   │   └── Subscription.swift        订阅模型（流量、到期）
│   ├── Core/
│   │   ├── SubscriptionParser.swift  订阅解析（base64 / 明文 / 单条链接）
│   │   ├── SingBoxConfigBuilder.swift sing-box 配置生成
│   │   ├── TunnelManager.swift       隧道创建与启停
│   │   └── LatencyTester.swift       节点延迟测速
│   ├── Views/
│   │   ├── RootView.swift            底部四个标签
│   │   ├── HomeView.swift            首页（连接开关、当前节点、速率、流量）
│   │   ├── NodesView.swift           节点列表（分组、搜索、测速）
│   │   ├── RoutingView.swift         路由与 DNS 设置
│   │   ├── SettingsView.swift        订阅管理、日志、关于
│   │   ├── SubscribeView.swift       订阅导入
│   │   ├── LogView.swift             运行日志
│   │   └── Theme.swift               黑金配色与通用样式
│   ├── Assets.xcassets               图标、启动背景色、强调色
│   ├── Info.plist
│   └── MaomaoProxy.entitlements      Network Extension + App Group
└── PacketTunnel/                     隧道扩展
    ├── PacketTunnelProvider.swift    NEPacketTunnelProvider 实现
    ├── Info.plist
    └── PacketTunnel.entitlements
```

## 二、功能清单

- 订阅导入：支持 vmess / vless（含 REALITY）/ trojan / shadowsocks / hysteria2 / socks / http，支持 base64 订阅与 `subscription-userinfo` 流量信息
- 节点管理：按订阅分组、搜索、一键批量测速（TCP 握手延迟）、手动切换
- 连接控制：一键连接 / 断开，实时上下行速率、本次累计流量
- 分流：规则 / 全局 / 直连三档；国内直连、广告拦截、IPv6 开关
- DNS：远程 DoH（走代理防污染）与本地 DNS 分别配置
- 自定义规则：`domain:` 域名后缀、`ip:` 网段、`direct:` 强制直连
- 高级：TUN 栈切换（gvisor / system / mixed）
- 日志：分级记录，支持清空

## 三、五分钟出包

### 方式 A：Xcode（推荐，最稳）

1. 把整个 `MaomaoProxy` 文件夹拷到 Mac
2. 终端执行 `brew install xcodegen`，然后在项目根目录执行 `xcodegen generate`
   （或者按下面「方式 C」手动建工程，不用 xcodegen）
3. 打开生成的 `MaomaoProxy.xcodeproj`
4. `Signing & Capabilities` 里选择你的 Team，两个 target（MaomaoProxy、PacketTunnel）都要选
5. 确认两个 target 都带 `Network Extensions` 能力（工程已配置 entitlements，Team 选好后自动生效）
6. 手机连上 Mac，选真机 → Run

### 方式 B：云打包（没有 Mac）

1. 用 HBuilderX 云打包 / AppCenter / Codemagic 之类的 iOS 云构建服务，导入本工程 zip
2. 上传你的 `.p12` 证书和 `.mobileprovision` 描述文件
3. 构建完成后下载 ipa

注意：云打包服务通常要求工程里已经有 `.xcodeproj`，因此先在任意一台能跑 xcodegen 的机器（Windows 上装 WSL 也够）生成一次，把 `.xcodeproj` 一起打包上传。

### 方式 C：手动建工程（不用 xcodegen）

Xcode → File → New → Project → App，名字 `MaomaoProxy`，Interface 选 SwiftUI，Language 选 Swift，然后把本工程的 `MaomaoProxy/` 下的源码拖进主 target。
再 File → New → Target → Network Extension → Packet Tunnel，名字 `PacketTunnel`，加入 `PacketTunnel/PacketTunnelProvider.swift`，bundle id 设为 `com.zaka.maomaoproxy.tunnel`（必须与 `TunnelManager.providerBundleID` 一致）。

## 四、接入 sing-box 内核（关键一步）

现在工程里 `PacketTunnelProvider.swift` 的内核启动部分用 `#if canImport(Libbox)` 包着。没有加入 Libbox 时，App 能正常打开、能导入订阅、能测速，但点连接会提示「尚未接入 sing-box 内核」。

接入方法（在 Mac 上执行）：

```bash
# 1. 装 Go 1.20+
brew install go

# 2. 取 sing-box 源码（含 libbox 移动端库）
git clone https://github.com/SagerNet/sing-box.git
cd sing-box

# 3. 编出 iOS 用的 xcframework（官方 makefile 已支持）
make lib_ios

# 产物在 build/libbox/Libbox.xcframework
```

4. 把 `Libbox.xcframework` 拖进 Xcode 工程，Embed 设为 **Do Not Embed**，两个 target 都链接
5. 在 `PacketTunnel` target 的 Build Settings → Other Linker Flags 加 `-ObjC`
6. 重新编译，点连接即可真正接管流量

内核版本建议锁在 1.8 或 1.9，配置字段与 `SingBoxConfigBuilder.swift` 一致。

## 五、签名说明（务必先看）

| 方式 | 能否安装 | 能否真正连接 | 说明 |
| --- | --- | --- | --- |
| 付费开发者账号（688 元/年） | 可以 | 可以 | 唯一能完整使用的路径，Network Extension 权限只有付费账号才有 |
| 免费 Apple ID + Sideloadly | 可以装，7 天有效 | 不能 | 免费证书不含 Network Extension 权限，隧道会启动失败 |
| 越狱 + TrollStore | 可以 | 可以 | 需要设备已越狱 |
| 企业签名 | 取决于证书权限 | 取决于证书权限 | 必须带 network-extension entitlement |

如果只用免费 Apple ID 装起来看界面：在 Xcode 里把 `PacketTunnel` target 删除，并清空 `MaomaoProxy.entitlements` 里的 `com.apple.developer.networking.networkextension` 数组，即可正常安装运行（此时连接按钮不可用）。

## 六、二次开发指引

- 换配色：`Views/Theme.swift` 顶部几个颜色常量
- 换名称与图标：`Info.plist` 的 `CFBundleDisplayName`，替换 `Assets.xcassets/AppIcon.appiconset/icon-1024.png`
- 加协议：`Models/ProxyNode.swift` 的 `ProxyProtocol` 加枚举，`SubscriptionParser` 加解析函数，`SingBoxConfigBuilder.outbound(for:)` 加出站映射
- 改分流规则：`Core/SingBoxConfigBuilder.swift` 的 `routeRules` 与 `ruleSets`
- 内核上报流量：`AppState.interfaceCounters()` 目前用系统网卡计数，接上内核后可改为读取 Libbox 的统计接口

## 七、常见问题

**导入订阅报「订阅地址返回异常」**
检查链接是否需要订阅转换、是否需要特定的 User-Agent。部分服务商只接受 `Clash` 或 `sing-box` 的 UA，本工程默认带 `Clash/1.18.0 sing-box/1.8.0`。

**点连接后立刻断开**
多为签名缺少 Network Extension 权限，或描述文件未包含 `packet-tunnel-provider`。用付费证书重签，并在 Xcode 里确认两个 target 的 entitlements 都生效。

**节点全部测速超时**
先确认本地网络能直连节点端口；部分节点禁 ping 但 TCP 可连，测速基于 TCP 握手，若仍超时说明节点不可达。

**如何验证隧道真的生效**
连接后打开浏览器访问 `ip.sb`，出口 IP 应变成节点所在地区；App 内首页的上下行速率也应出现数值。
