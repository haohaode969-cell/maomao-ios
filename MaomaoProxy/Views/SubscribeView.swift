import SwiftUI
import UIKit

struct SubscribeView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var urlText = ""
    @State private var nameText = ""
    @State private var loading = false
    @State private var errorText: String?

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 8) {
                    SectionHeader(title: "订阅链接")
                    TextEditor(text: $urlText)
                        .font(.system(size: 13, design: .monospaced))
                        .foregroundColor(Theme.textPrimary)
                        .scrollContentBackground(.hidden)
                        .frame(height: 110)
                        .padding(10)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Theme.surface))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.divider))
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                }

                HStack(spacing: 10) {
                    Button("从剪贴板粘贴") {
                        if let text = UIPasteboard.general.string {
                            urlText = text.trimmingCharacters(in: .whitespacesAndNewlines)
                        }
                    }
                    .font(.system(size: 13))
                    .foregroundColor(Theme.gold)

                    Spacer()

                    Button("清空") {
                        urlText = ""
                        errorText = nil
                    }
                    .font(.system(size: 13))
                    .foregroundColor(Theme.textSecondary)
                }

                VStack(alignment: .leading, spacing: 8) {
                    SectionHeader(title: "备注名（可选）")
                    TextField("例如：香港线路", text: $nameText)
                        .font(.system(size: 14))
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Theme.surface))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.divider))
                }

                if let errorText {
                    Text(errorText)
                        .font(.system(size: 12))
                        .foregroundColor(Theme.red)
                }

                Button {
                    importNow()
                } label: {
                    HStack {
                        if loading {
                            ProgressView()
                                .tint(.black)
                                .padding(.trailing, 6)
                        }
                        Text(loading ? "正在导入" : "导入订阅")
                    }
                }
                .buttonStyle(GoldButtonStyle())
                .disabled(loading || urlText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                Text("支持 vmess / vless / trojan / shadowsocks / hysteria2 等常见分享链接格式以及 base64 订阅。")
                    .font(.system(size: 11))
                    .foregroundColor(Theme.textSecondary)

                Spacer()
            }
            .padding(20)
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("导入订阅")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("关闭") { dismiss() }
                        .foregroundColor(Theme.gold)
                }
            }
        }
    }

    private func importNow() {
        let url = urlText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !url.isEmpty else { return }
        loading = true
        errorText = nil
        Task {
            do {
                try await state.importSubscription(url: url, name: nameText)
                loading = false
                dismiss()
            } catch {
                loading = false
                errorText = error.localizedDescription
            }
        }
    }
}
