import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var credentials: CredentialStore
    @State private var section = 0            // 0 推荐 / 1 热门
    @State private var items: [VideoItem] = []
    @State private var hotWords: [HotWordItem] = []
    @State private var loading = false
    @State private var error: String?
    @State private var page = 1
    @State private var hasMore = true

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Picker("", selection: $section) {
                    Text("推荐").tag(0)
                    Text("热门").tag(1)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .onChange(of: section) { _, _ in
                    items = []
                    page = 1
                    hasMore = true
                    Task { await load(reset: true) }
                }

                if !hotWords.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("大家都在搜")
                            .font(.headline)
                            .padding(.horizontal)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(Array(hotWords.prefix(12)), id: \.id) { w in
                                    NavigationLink {
                                        SearchView(initialKeyword: w.text)
                                    } label: {
                                        Text(w.text)
                                            .font(.caption)
                                            .lineLimit(1)
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 7)
                                            .background(Theme.card, in: Capsule())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal)
                        }
                    }
                }

                StateView(loading: loading && items.isEmpty, error: error,
                          empty: items.isEmpty && !loading) { Task { await load(reset: true) } }

                VideoGrid(items: items)

                if hasMore && !items.isEmpty {
                    Button {
                        Task { await loadMore() }
                    } label: {
                        HStack {
                            if loading { ProgressView().scaleEffect(0.8) }
                            Text(loading ? "加载中…" : "加载更多")
                        }
                        .font(.subheadline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                    }
                    .disabled(loading)
                }

                Text("数据来自 B 站公开接口 · 无广告 · 不追踪")
                    .font(.caption2)
                    .foregroundStyle(Theme.textFaint)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
            }
            .padding(.top, 10)
        }
        .refreshable { await load(reset: true) }
        .task { await load(reset: true) }
        .task { await loadHotWords() }
    }

    private func load(reset: Bool) async {
        if loading { return }
        loading = true
        error = nil
        defer { loading = false }
        do {
            let fresh: [VideoItem]
            if section == 0 {
                fresh = try await BiliService.recommend()
                hasMore = false
            } else {
                fresh = try await BiliService.popular(page: 1)
                hasMore = fresh.count >= 20
            }
            items = fresh
            page = 1
        } catch let e {
            self.error = e.localizedDescription
        }
    }

    private func loadMore() async {
        guard section == 1, !loading, hasMore else { return }
        loading = true
        defer { loading = false }
        do {
            let next = try await BiliService.popular(page: page + 1)
            if next.isEmpty { hasMore = false }
            else {
                let existing = Set(items.map(\.id))
                items.append(contentsOf: next.filter { !existing.contains($0.id) })
                page += 1
            }
        } catch { /* 保留已有内容 */ }
    }

    private func loadHotWords() async {
        hotWords = (try? await BiliService.hotWords()) ?? []
    }
}
