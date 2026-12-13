import SwiftUI
import UIKit

struct RootView: View {
    @EnvironmentObject private var state: AppState
    @State private var tab: Int = 0

    var body: some View {
        TabView(selection: $tab) {
            HomeView()
                .tabItem {
                    Label("首页", systemImage: "bolt.horizontal.fill")
                }
                .tag(0)

            NodesView()
                .tabItem {
                    Label("节点", systemImage: "globe.asia.australia.fill")
                }
                .tag(1)

            RoutingView()
                .tabItem {
                    Label("路由", systemImage: "arrow.triangle.branch")
                }
                .tag(2)

            SettingsView()
                .tabItem {
                    Label("设置", systemImage: "gearshape.fill")
                }
                .tag(3)
        }
        .tint(Theme.gold)
        .onAppear {
            let appearance = UITabBarAppearance()
            appearance.configureWithOpaqueBackground()
            appearance.backgroundColor = UIColor(Theme.background)
            UITabBar.appearance().standardAppearance = appearance
            UITabBar.appearance().scrollEdgeAppearance = appearance
        }
    }
}
