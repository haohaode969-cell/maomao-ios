import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var state: AppState
    @State private var showNodes = false
    @State private var busy = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    statusHeader
                    connectButton
                    currentNodeCard
                    speedRow
                    trafficCard
                    quickActions
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 24)
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationBarHidden(true)
            .sheet(isPresented: $showNodes) {
                NodesView(isModal: true)
                    .environmentObject(state)
            }
        }
    }

    private var statusHeader: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("猫猫云")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundColor(Theme.textPrimary)
                Text(state.isConnected ? "隧道已建立，流量经节点转发" : "未连接，点击下方按钮开始")
                    .font(.system(size: 13))
                    .foregroundColor(Theme.textSecondary)
            }
            Spacer()
            HStack(spacing: 6) {
                Circle()
                    .fill(state.isConnected ? Theme.green : Theme.textSecondary.opacity(0.5))
                    .frame(width: 7, height: 7)
                Text(state.statusText)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(state.isConnected ? Theme.green : Theme.textSecondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                Capsule().fill(Theme.surfaceHigh)
            )
        }
        .padding(.top, 8)
    }

    private var connectButton: some View {
        Button {
            guard !busy else { return }
            busy = true
            Task {
                await state.toggleConnection()
                busy = false
            }
        } label: {
            ZStack {
                Circle()
                    .stroke(Theme.divider, lineWidth: 1)
                    .frame(width: 210, height: 210)

                Circle()
                    .fill(state.isConnected
                          ? LinearGradient(colors: [Theme.goldLight, Theme.gold],
                                           startPoint: .top, endPoint: .bottom)
                          : LinearGradient(colors: [Theme.surfaceHigh, Theme.surface],
                                           startPoint: .top, endPoint: .bottom))
                    .frame(width: 178, height: 178)
                    .shadow(color: state.isConnected ? Theme.gold.opacity(0.35) : .clear,
                            radius: 24, x: 0, y: 0)

                VStack(spacing: 8) {
                    Image(systemName: "power")
                        .font(.system(size: 38, weight: .light))
                        .foregroundColor(state.isConnected ? .black : Theme.textSecondary)
                    Text(state.isConnected ? "点击断开" : "点击连接")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(state.isConnected ? .black : Theme.textSecondary)
                }
            }
            .padding(.vertical, 12)
        }
        .buttonStyle(.plain)
    }

    private var currentNodeCard: some View {
        Button {
            showNodes = true
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10)
                        .fill(Theme.surfaceHigh)
                        .frame(width: 40, height: 40)
                    Text(state.selectedNode?.proto.badge ?? "--")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(Theme.gold)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(state.selectedNode?.name ?? "未选择节点")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(Theme.textPrimary)
                        .lineLimit(1)
                    Text(state.selectedNode.map { "\($0.endpoint) · \($0.transportText) · \($0.securityText)" } ?? "先导入订阅链接")
                        .font(.system(size: 12))
                        .foregroundColor(Theme.textSecondary)
                        .lineLimit(1)
                }

                Spacer()

                if let node = state.selectedNode {
                    Text(state.latencyText(for: node))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(Theme.gold)
                }

                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(Theme.textSecondary)
            }
            .card()
        }
        .buttonStyle(.plain)
    }

    private var speedRow: some View {
        HStack(spacing: 12) {
            speedCell(title: "上传", value: rate(state.uploadSpeed), icon: "arrow.up")
            speedCell(title: "下载", value: rate(state.downloadSpeed), icon: "arrow.down")
        }
    }

    private func speedCell(title: String, value: String, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .bold))
                Text(title)
                    .font(.system(size: 12))
            }
            .foregroundColor(Theme.textSecondary)

            Text(value)
                .font(.system(size: 20, weight: .semibold, design: .rounded))
                .foregroundColor(Theme.textPrimary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(padding: 14)
    }

    private var trafficCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "本次流量")
            HStack {
                Text(state.totalTrafficText)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(Theme.textPrimary)
                Spacer()
                Text(state.settings.mode.title)
                    .font(.system(size: 12))
                    .foregroundColor(Theme.gold)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Theme.gold.opacity(0.14)))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private var quickActions: some View {
        HStack(spacing: 12) {
            Button {
                showNodes = true
            } label: {
                actionLabel(icon: "list.bullet", title: "节点列表")
            }
            .buttonStyle(.plain)

            Button {
                Task { await state.testAllLatency() }
            } label: {
                actionLabel(icon: "speedometer", title: state.testingLatency ? "测速中" : "一键测速")
            }
            .buttonStyle(.plain)
        }
    }

    private func actionLabel(icon: String, title: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .light))
                .foregroundColor(Theme.gold)
            Text(title)
                .font(.system(size: 13))
                .foregroundColor(Theme.textPrimary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
        .background(RoundedRectangle(cornerRadius: 14).fill(Theme.surface))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.divider, lineWidth: 1))
    }

    private func rate(_ bytesPerSecond: Double) -> String {
        if bytesPerSecond < 1 { return "0 KB/s" }
        let kb = bytesPerSecond / 1024
        if kb < 1024 {
            return String(format: "%.1f KB/s", kb)
        }
        return String(format: "%.2f MB/s", kb / 1024)
    }
}
