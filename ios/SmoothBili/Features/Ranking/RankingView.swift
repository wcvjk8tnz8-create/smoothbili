import SwiftUI

struct RankingView: View {
    private struct Zone: Identifiable {
        let rid: Int
        let name: String
        var id: Int { rid }
    }
    private let zones: [Zone] = [
        .init(rid: 0, name: "全站"),
        .init(rid: 1, name: "动画"), .init(rid: 168, name: "国创"),
        .init(rid: 3, name: "音乐"), .init(rid: 129, name: "舞蹈"),
        .init(rid: 4, name: "游戏"), .init(rid: 36, name: "知识"),
        .init(rid: 188, name: "科技"), .init(rid: 234, name: "运动"),
        .init(rid: 223, name: "汽车"), .init(rid: 160, name: "生活"),
        .init(rid: 211, name: "美食"), .init(rid: 217, name: "动物圈"),
        .init(rid: 119, name: "鬼畜"), .init(rid: 155, name: "时尚"),
        .init(rid: 5, name: "娱乐"), .init(rid: 181, name: "影视"),
    ]

    @State private var rid = 0
    @State private var items: [RankItem] = []
    @State private var loading = false
    @State private var error: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(zones) { z in
                            Button {
                                rid = z.rid
                                items = []
                                Task { await load() }
                            } label: {
                                Text(z.name)
                                    .font(.caption)
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 6)
                                    .background(rid == z.rid ? Theme.accent : Theme.card,
                                                in: Capsule())
                                    .foregroundStyle(rid == z.rid ? .white : .primary)
                            }
                            .buttonStyle(.plain)
                        }
                    }.padding(.horizontal)
                }

                StateView(loading: loading && items.isEmpty, error: error,
                          empty: items.isEmpty && !loading) { Task { await load() } }

                LazyVStack(spacing: 12) {
                    ForEach(items) { item in
                        rankRow(item)
                    }
                }
                .padding(.horizontal)
            }
            .padding(.top, 8)
        }
        .refreshable { await load() }
        .task { await load() }
    }

    private func rankRow(_ item: RankItem) -> some View {
        let idx = items.firstIndex { $0.id == item.id } ?? 0
        return NavigationLink {
            VideoDetailView(bvid: item.bvid.stringValue ?? "")
        } label: {
            HStack(alignment: .top, spacing: 12) {
                Text("\(idx + 1)")
                    .font(.title3.bold().monospacedDigit())
                    .foregroundStyle(idx < 3 ? Theme.accent : Theme.textFaint)
                    .frame(width: 28)

                CoverImage(url: item.rankCover, aspect: 16 / 9)
                    .frame(width: 130)
                    .clipShape(RoundedRectangle(cornerRadius: 8))

                VStack(alignment: .leading, spacing: 6) {
                    Text(item.rankTitle)
                        .font(.subheadline)
                        .lineLimit(2)
                    Text(item.rankUploader)
                        .font(.caption)
                        .foregroundStyle(Theme.textDim)
                    Spacer(minLength: 0)
                    Label(Format.count(item.rankViews), systemImage: "play.fill")
                        .font(.caption2)
                        .foregroundStyle(Theme.textFaint)
                    if !item.rankScore.isEmpty {
                        Text("综合得分 \(item.rankScore)")
                            .font(.caption2)
                            .foregroundStyle(Theme.accent)
                    }
                }
                .frame(maxHeight: 76)
            }
        }
        .buttonStyle(.plain)
    }

    private func load() async {
        loading = true
        error = nil
        defer { loading = false }
        do {
            items = try await BiliService.ranking(rid: rid)
        } catch let e {
            error = e.localizedDescription
        }
    }
}
