import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var state: AppState
    @State private var showImport = false
    @State private var showLogs = false
    @State private var showAbout = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(state.subscriptions) { sub in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(sub.name)
                                    .font(.system(size: 14, weight: .medium))
                                Spacer()
                                Text("\(sub.nodes.count) 个节点")
                                    .font(.system(size: 12))
                                    .foregroundColor(Theme.textSecondary)
                            }
                            Text(sub.url)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundColor(Theme.textSecondary)
                                .lineLimit(1)
                            HStack(spacing: 12) {
                                Text(sub.usageText)
                                Text("到期 \(sub.expireText)")
                            }
                            .font(.system(size: 11))
                            .foregroundColor(sub.isExpired ? Theme.red : Theme.gold)
                        }
                        .listRowBackground(Theme.surface)
                    }
                    .onDelete { indexSet in
                        indexSet.forEach { state.removeSubscription(state.subscriptions[$0]) }
                    }

                    Button {
                        showImport = true
                    } label: {
                        Label("添加订阅", systemImage: "plus.circle")
                            .foregroundColor(Theme.gold)
                    }
                    .listRowBackground(Theme.surface)

                    Button {
                        Task { await state.refreshAllSubscriptions() }
                    } label: {
                        Label("刷新全部订阅", systemImage: "arrow.clockwise")
                            .foregroundColor(Theme.gold)
                    }
                    .listRowBackground(Theme.surface)
                } header: {
                    Text("订阅")
                }

                Section {
                    Toggle("启动后自动连接", isOn: $state.settings.autoConnect)
                        .tint(Theme.gold)
                        .listRowBackground(Theme.surface)

                    Toggle("IPv6", isOn: $state.settings.ipv6)
                        .tint(Theme.gold)
                        .listRowBackground(Theme.surface)
                } header: {
                    Text("连接")
                }

                Section {
                    Button {
                        showLogs = true
                    } label: {
                        HStack {
                            Label("运行日志", systemImage: "doc.text.magnifyingglass")
                                .foregroundColor(Theme.textPrimary)
                            Spacer()
                            Text("\(state.logs.count)")
                                .font(.system(size: 12))
                                .foregroundColor(Theme.textSecondary)
                        }
                    }
                    .listRowBackground(Theme.surface)

                    Button {
                        showAbout = true
                    } label: {
                        HStack {
                            Label("关于", systemImage: "info.circle")
                                .foregroundColor(Theme.textPrimary)
                            Spacer()
                            Text("1.0.0")
                                .font(.system(size: 12))
                                .foregroundColor(Theme.textSecondary)
                        }
                    }
                    .listRowBackground(Theme.surface)
                } header: {
                    Text("其他")
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showImport) {
                SubscribeView().environmentObject(state)
            }
            .sheet(isPresented: $showLogs) {
                LogView().environmentObject(state)
            }
            .alert("关于", isPresented: $showAbout) {
                Button("好", role: .cancel) {}
            } message: {
                Text("猫猫云 1.0.0\n基于 sing-box 内核的代理客户端\n仅用于合法的网络调试与隐私保护")
            }
            .onChange(of: state.settings.autoConnect) { _ in
                state.save()
            }
        }
    }
}
