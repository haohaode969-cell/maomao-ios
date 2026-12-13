import SwiftUI

struct NodesView: View {
    @EnvironmentObject private var state: AppState
    var isModal: Bool = false

    @State private var showImport = false
    @State private var search = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                if state.subscriptions.isEmpty {
                    emptyState
                } else {
                    list
                }
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("节点")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if isModal {
                        Button("关闭") { dismiss() }
                            .foregroundColor(Theme.gold)
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 14) {
                        Button {
                            Task { await state.testAllLatency() }
                        } label: {
                            Image(systemName: "speedometer")
                                .foregroundColor(Theme.gold)
                        }
                        Button {
                            showImport = true
                        } label: {
                            Image(systemName: "plus")
                                .foregroundColor(Theme.gold)
                        }
                    }
                }
            }
            .sheet(isPresented: $showImport) {
                SubscribeView()
                    .environmentObject(state)
            }
        }
    }

    private var list: some View {
        List {
            ForEach(state.subscriptions) { sub in
                Section {
                    ForEach(filteredNodes(of: sub)) { node in
                        NodeRowView(node: node, selected: node.id == state.selectedNodeID)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                state.select(node)
                                if isModal { dismiss() }
                            }
                            .listRowBackground(Theme.surface)
                    }
                } header: {
                    HStack {
                        Text(sub.name)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(Theme.textSecondary)
                        Spacer()
                        Text("\(sub.nodes.count) 个 · \(sub.used > 0 ? sub.usageText : sub.expireText)")
                            .font(.system(size: 11))
                            .foregroundColor(Theme.textSecondary)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .searchable(text: $search, prompt: "搜索节点名或地址")
        .refreshable {
            await state.refreshAllSubscriptions()
        }
    }

    private func filteredNodes(of sub: Subscription) -> [ProxyNode] {
        guard !search.isEmpty else { return sub.nodes }
        return sub.nodes.filter {
            $0.name.localizedCaseInsensitiveContains(search)
                || $0.server.localizedCaseInsensitiveContains(search)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "tray")
                .font(.system(size: 44, weight: .light))
                .foregroundColor(Theme.textSecondary)
            Text("还没有订阅")
                .font(.system(size: 17, weight: .semibold))
                .foregroundColor(Theme.textPrimary)
            Text("粘贴服务商给的订阅链接，导入后即可选择节点")
                .font(.system(size: 13))
                .foregroundColor(Theme.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
            Button {
                showImport = true
            } label: {
                Text("导入订阅")
            }
            .buttonStyle(GoldButtonStyle())
            .padding(.horizontal, 60)
            Spacer()
        }
    }
}

struct NodeRowView: View {
    @EnvironmentObject private var state: AppState
    let node: ProxyNode
    let selected: Bool

    var body: some View {
        HStack(spacing: 12) {
            Text(node.proto.badge)
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(selected ? .black : Theme.gold)
                .frame(width: 30, height: 26)
                .background(
                    RoundedRectangle(cornerRadius: 7)
                        .fill(selected ? Theme.gold : Theme.gold.opacity(0.14))
                )

            VStack(alignment: .leading, spacing: 3) {
                Text(node.name)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(Theme.textPrimary)
                    .lineLimit(1)
                Text("\(node.endpoint) · \(node.transportText) · \(node.securityText)")
                    .font(.system(size: 11))
                    .foregroundColor(Theme.textSecondary)
                    .lineLimit(1)
            }

            Spacer()

            Text(state.latencyText(for: node))
                .font(.system(size: 12, weight: .medium, design: .monospaced))
                .foregroundColor(latencyColor)

            if selected {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundColor(Theme.gold)
            }
        }
        .padding(.vertical, 4)
    }

    private var latencyColor: Color {
        guard let value = state.latencies[node.id] else { return Theme.textSecondary }
        if value < 0 { return Theme.red }
        if value < 200 { return Theme.green }
        if value < 500 { return Theme.gold }
        return Theme.red
    }
}
