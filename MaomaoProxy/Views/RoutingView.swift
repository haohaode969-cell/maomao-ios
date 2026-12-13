import SwiftUI

struct RoutingView: View {
    @EnvironmentObject private var state: AppState
    @State private var newRule = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("分流模式", selection: $state.settings.mode) {
                        ForEach(RoutingMode.allCases) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Theme.surface)

                    Text(state.settings.mode.detail)
                        .font(.system(size: 12))
                        .foregroundColor(Theme.textSecondary)
                        .listRowBackground(Theme.surface)
                } header: {
                    Text("模式")
                }

                Section {
                    Toggle("国内直连", isOn: $state.settings.bypassCN)
                        .tint(Theme.gold)
                    Toggle("拦截广告域名", isOn: $state.settings.blockAds)
                        .tint(Theme.gold)
                    Toggle("启用 IPv6", isOn: $state.settings.ipv6)
                        .tint(Theme.gold)
                } header: {
                    Text("规则")
                } footer: {
                    Text("国内直连开启后，访问国内站点不消耗节点流量。")
                        .font(.system(size: 11))
                }
                .listRowBackground(Theme.surface)

                Section {
                    HStack {
                        Text("远程 DNS")
                            .font(.system(size: 14))
                        Spacer()
                        TextField("https://1.1.1.1/dns-query", text: $state.settings.remoteDNS)
                            .multilineTextAlignment(.trailing)
                            .font(.system(size: 13, design: .monospaced))
                            .foregroundColor(Theme.gold)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                    }
                    HStack {
                        Text("本地 DNS")
                            .font(.system(size: 14))
                        Spacer()
                        TextField("223.5.5.5", text: $state.settings.localDNS)
                            .multilineTextAlignment(.trailing)
                            .font(.system(size: 13, design: .monospaced))
                            .foregroundColor(Theme.gold)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                    }
                } header: {
                    Text("DNS")
                } footer: {
                    Text("远程 DNS 走代理查询，可防止域名污染。")
                        .font(.system(size: 11))
                }
                .listRowBackground(Theme.surface)

                Section {
                    ForEach(state.settings.customRules, id: \.self) { rule in
                        Text(rule)
                            .font(.system(size: 13, design: .monospaced))
                            .foregroundColor(Theme.textPrimary)
                            .listRowBackground(Theme.surface)
                    }
                    .onDelete { indexSet in
                        state.settings.customRules.remove(atOffsets: indexSet)
                        state.save()
                    }

                    HStack {
                        TextField("domain:google.com", text: $newRule)
                            .font(.system(size: 13, design: .monospaced))
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                        Button("添加") {
                            let trimmed = newRule.trimmingCharacters(in: .whitespaces)
                            guard !trimmed.isEmpty else { return }
                            state.settings.customRules.append(trimmed)
                            newRule = ""
                            state.save()
                        }
                        .foregroundColor(Theme.gold)
                    }
                    .listRowBackground(Theme.surface)
                } header: {
                    Text("自定义规则")
                } footer: {
                    Text("支持 domain: 域名后缀、ip: 网段、direct: 强制直连三种写法。")
                        .font(.system(size: 11))
                }

                Section {
                    Picker("TUN 栈", selection: $state.settings.stack) {
                        Text("gvisor").tag("gvisor")
                        Text("system").tag("system")
                        Text("mixed").tag("mixed")
                    }
                    .listRowBackground(Theme.surface)
                } header: {
                    Text("高级")
                } footer: {
                    Text("连接异常时可切换 TUN 栈后重试。")
                        .font(.system(size: 11))
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("路由")
            .navigationBarTitleDisplayMode(.inline)
            .onChange(of: state.settings) { _ in
                state.save()
            }
        }
    }
}
