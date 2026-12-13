import SwiftUI

struct LogView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                if state.logs.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "doc.text")
                            .font(.system(size: 40, weight: .light))
                            .foregroundColor(Theme.textSecondary)
                        Text("暂无日志")
                            .font(.system(size: 14))
                            .foregroundColor(Theme.textSecondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List {
                        ForEach(state.logs) { entry in
                            HStack(alignment: .top, spacing: 10) {
                                Text(entry.timeText)
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundColor(Theme.textSecondary)
                                Text(entry.level.rawValue)
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundColor(color(for: entry.level))
                                    .frame(width: 42, alignment: .leading)
                                Text(entry.message)
                                    .font(.system(size: 12))
                                    .foregroundColor(Theme.textPrimary)
                            }
                            .listRowBackground(Theme.surface)
                        }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                }
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("运行日志")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("清空") { state.clearLogs() }
                        .foregroundColor(Theme.gold)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("关闭") { dismiss() }
                        .foregroundColor(Theme.gold)
                }
            }
        }
    }

    private func color(for level: LogEntry.Level) -> Color {
        switch level {
        case .info: return Theme.gold
        case .warn: return .orange
        case .error: return Theme.red
        }
    }
}
