import SwiftUI

struct SearchView: View {
    @State private var keyword = ""
    @State private var submitted = ""
    @State private var suggestions: [String] = []
    @State private var items: [VideoItem] = []
    @State private var total = 0
    @State private var page = 1
    @State private var order = "totalrank"
    @State private var duration = 0
    @State private var loading = false
    @State private var error: String?

    private struct OrderOption: Identifiable {
        let key: String
        let name: String
        var id: String { key }
    }
    private struct DurationOption: Identifiable {
        let value: Int
        let name: String
        var id: Int { value }
    }
    private let orders: [OrderOption] = [
        .init(key: "totalrank", name: "综合"), .init(key: "click", name: "播放"),
        .init(key: "pubdate", name: "最新"), .init(key: "dm", name: "弹幕"),
        .init(key: "stow", name: "收藏"),
    ]
    private let durations: [DurationOption] = [
        .init(value: 0, name: "全部时长"), .init(value: 1, name: "0-10 分"),
        .init(value: 2, name: "10-30 分"), .init(value: 3, name: "30-60 分"),
        .init(value: 4, name: "60 分以上"),
    ]

    init(initialKeyword: String = "") {
        _submitted = State(initialValue: initialKeyword)
        _keyword = State(initialValue: initialKeyword)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if !submitted.isEmpty {
                    filters
                    Text("共 \(Format.count(total)) 个结果")
                        .font(.caption)
                        .foregroundStyle(Theme.textDim)
                        .padding(.horizontal)
                }

                StateView(loading: loading && items.isEmpty, error: error,
                          empty: items.isEmpty && !loading && !submitted.isEmpty) {
                    Task { await search(reset: true) }
                }

                if items.isEmpty && submitted.isEmpty {
                    hotPlaceholder
                } else {
                    VideoGrid(items: items)
                    if !items.isEmpty && items.count < total {
                        Button {
                            Task { await search(reset: false) }
                        } label: {
                            Text(loading ? "加载中…" : "加载更多")
                                .font(.subheadline)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                        }
                        .disabled(loading)
                    }
                }
            }
            .padding(.top, 8)
        }
        .navigationTitle(submitted.isEmpty ? "搜索" : submitted)
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $keyword, placement: .navigationBarDrawer(displayMode: .always),
                    prompt: "搜索视频、UP 主、番剧")
        .onSubmit(of: .search) {
            submitted = keyword.trimmingCharacters(in: .whitespaces)
            items = []
            page = 1
            Task { await search(reset: true) }
        }
        .onChange(of: keyword) { _, newValue in
            let q = newValue.trimmingCharacters(in: .whitespaces)
            guard !q.isEmpty else { suggestions = []; return }
            Task {
                suggestions = (try? await BiliService.suggest(q)) ?? []
            }
        }
        .overlay(alignment: .top) {
            if !suggestions.isEmpty && keyword != submitted && !keyword.isEmpty {
                suggestionList
            }
        }
        .task {
            if !submitted.isEmpty { await search(reset: true) }
        }
        .refreshable {
            guard !submitted.isEmpty else { return }
            await search(reset: true)
        }
    }

    private var filters: some View {
        VStack(alignment: .leading, spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(orders) { o in
                        chip(o.name, active: order == o.key) {
                            order = o.key; items = []; page = 1
                            Task { await search(reset: true) }
                        }
                    }
                }.padding(.horizontal)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(durations) { d in
                        chip(d.name, active: duration == d.value) {
                            duration = d.value; items = []; page = 1
                            Task { await search(reset: true) }
                        }
                    }
                }.padding(.horizontal)
            }
        }
    }

    private func chip(_ title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption)
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(active ? Theme.accent : Theme.card,
                            in: Capsule())
                .foregroundStyle(active ? .white : .primary)
        }
        .buttonStyle(.plain)
    }

    private var suggestionList: some View {
        VStack(spacing: 0) {
            ForEach(suggestions.prefix(8), id: \.self) { s in
                Button {
                    keyword = s
                    submitted = s
                    suggestions = []
                    items = []
                    page = 1
                    Task { await search(reset: true) }
                } label: {
                    HStack {
                        Image(systemName: "magnifyingglass")
                            .foregroundStyle(Theme.textDim)
                        Text(s).foregroundStyle(.primary)
                        Spacer()
                    }
                    .padding(.horizontal)
                    .padding(.vertical, 10)
                }
                Divider()
            }
        }
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .padding(.horizontal)
        .padding(.top, 4)
    }

    private var hotPlaceholder: some View {
        VStack(spacing: 12) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 44))
                .foregroundStyle(Theme.textFaint)
            Text("搜索你感兴趣的视频")
                .font(.headline)
            Text("支持按播放量、发布时间、弹幕数排序，可按时长筛选")
                .font(.caption)
                .foregroundStyle(Theme.textDim)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 70)
        .padding(.horizontal)
    }

    private func search(reset: Bool) async {
        guard !submitted.isEmpty, !loading else { return }
        loading = true
        error = nil
        defer { loading = false }
        do {
            let (list, count) = try await BiliService.search(
                keyword: submitted, order: order, duration: duration, page: page
            )
            total = count
            if reset { items = list }
            else {
                let existing = Set(items.map(\.id))
                items.append(contentsOf: list.filter { !existing.contains($0.id) })
            }
            if !list.isEmpty { page += 1 }
        } catch let e {
            error = e.localizedDescription
        }
    }
}
