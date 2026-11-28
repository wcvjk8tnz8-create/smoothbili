import SwiftUI

struct SpaceView: View {
    let mid: Int

    @State private var card: UserCard?
    @State private var videos: [VideoItem] = []
    @State private var order = "pubdate"
    @State private var loading = false
    @State private var error: String?

    private let orders = [
        (key: "pubdate", name: "最新发布"),
        (key: "click", name: "最多播放"),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let card {
                    header(card)
                }

                Picker("排序", selection: $order) {
                    ForEach(orders.indices, id: \.self) { i in
                        Text(orders[i].name).tag(orders[i].key)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .onChange(of: order) { _, _ in
                    videos = []
                    Task { await load() }
                }

                StateView(loading: loading && videos.isEmpty, error: error,
                          empty: videos.isEmpty && !loading) { Task { await load() } }

                VideoGrid(items: videos)
            }
            .padding(.top)
        }
        .navigationTitle("UP 主主页")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .refreshable { await load() }
    }

    private func header(_ card: UserCard) -> some View {
        HStack(spacing: 14) {
            RemoteImage(url: card.card.flatMap { $0.faceURL }) {
                Circle().fill(Theme.card)
            }
            .frame(width: 64, height: 64)
            .clipShape(Circle())

            VStack(alignment: .leading, spacing: 5) {
                Text(card.card.flatMap { $0.name.stringValue } ?? "UID \(mid)")
                    .font(.headline)
                Text("粉丝 \(Format.count(card.follower.int)) · 投稿 \(Format.count(card.archiveCount.int))")
                    .font(.caption)
                    .foregroundStyle(Theme.textDim)
                let sign = card.card.flatMap { $0.sign.stringValue } ?? ""
                if !sign.isEmpty {
                    Text(sign)
                        .font(.caption2)
                        .foregroundStyle(Theme.textFaint)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal)
    }

    private func load() async {
        loading = true
        error = nil
        defer { loading = false }
        do {
            async let c = BiliService.card(mid: mid)
            async let v = BiliService.spaceVideos(mid: mid, order: order)
            card = try await c
            videos = try await v
        } catch let e {
            error = e.localizedDescription
        }
    }
}
