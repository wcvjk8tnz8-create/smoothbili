import SwiftUI

struct RootView: View {
    @State private var selection = 0

    var body: some View {
        TabView(selection: $selection) {
            NavigationStack {
                HomeView()
                    .navigationTitle("SmoothBili")
                    .navigationBarTitleDisplayMode(.inline)
            }
            .tabItem { Label("首页", systemImage: "house.fill") }
            .tag(0)

            NavigationStack {
                SearchView()
            }
            .tabItem { Label("搜索", systemImage: "magnifyingglass") }
            .tag(1)

            NavigationStack {
                RankingView()
                    .navigationTitle("排行榜")
            }
            .tabItem { Label("排行", systemImage: "chart.bar.fill") }
            .tag(2)

            NavigationStack {
                ProfileView()
                    .navigationTitle("我的")
            }
            .tabItem { Label("我的", systemImage: "person.crop.circle.fill") }
            .tag(3)
        }
    }
}
