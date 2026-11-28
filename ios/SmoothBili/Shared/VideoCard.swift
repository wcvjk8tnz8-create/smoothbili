import SwiftUI

/// 网格卡片（首页 / 搜索 / 排行榜通用）
struct VideoCard: View {
    let item: VideoItem
    var badge: String? = nil

    var body: some View {
        NavigationLink {
            VideoDetailView(bvid: item.bvidString)
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                ZStack(alignment: .topLeading) {
                    CoverImage(url: item.coverURL, duration: item.durationSeconds)
                        .clipShape(RoundedRectangle(cornerRadius: 10))

                    if let badge, !badge.isEmpty {
                        Text(badge)
                            .font(.caption2.bold())
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(Theme.accent, in: RoundedRectangle(cornerRadius: 5))
                            .padding(7)
                    }
                }

                Text(item.displayTitle)
                    .font(.subheadline)
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)

                HStack(spacing: 6) {
                    Image(systemName: "person.crop.circle")
                        .font(.caption2)
                    Text(item.uploaderName)
                        .font(.caption)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .foregroundStyle(Theme.textDim)

                HStack(spacing: 10) {
                    Label(Format.count(item.viewCount), systemImage: "play.fill")
                    if item.danmakuCount > 0 {
                        Label(Format.count(item.danmakuCount), systemImage: "text.bubble.fill")
                    }
                }
                .font(.caption2)
                .foregroundStyle(Theme.textFaint)
            }
        }
        .buttonStyle(.plain)
    }
}

/// 横向列表行（相关推荐 / 历史记录用）
struct VideoRow: View {
    let item: VideoItem

    var body: some View {
        NavigationLink {
            VideoDetailView(bvid: item.bvidString)
        } label: {
            HStack(alignment: .top, spacing: 12) {
                CoverImage(url: item.coverURL, aspect: 16 / 9, duration: item.durationSeconds)
                    .frame(width: 140)
                    .clipShape(RoundedRectangle(cornerRadius: 8))

                VStack(alignment: .leading, spacing: 6) {
                    Text(item.displayTitle)
                        .font(.subheadline)
                        .lineLimit(2)
                    Text(item.uploaderName)
                        .font(.caption)
                        .foregroundStyle(Theme.textDim)
                    Spacer(minLength: 0)
                    HStack(spacing: 10) {
                        Label(Format.count(item.viewCount), systemImage: "play.fill")
                        Label(Format.count(item.danmakuCount), systemImage: "text.bubble.fill")
                    }
                    .font(.caption2)
                    .foregroundStyle(Theme.textFaint)
                }
                .frame(maxHeight: 80)
            }
        }
        .buttonStyle(.plain)
    }
}

/// 两列自适应网格
struct VideoGrid<Data: RandomAccessCollection>: View where Data.Element == VideoItem {
    let items: Data
    let columns = [GridItem(.adaptive(minimum: 165), spacing: 14)]

    var body: some View {
        LazyVGrid(columns: columns, spacing: 18) {
            ForEach(Array(items), id: \.id) { item in
                VideoCard(item: item)
            }
        }
        .padding(.horizontal)
    }
}

/// 通用状态视图
struct StateView: View {
    let loading: Bool
    let error: String?
    let empty: Bool
    let retry: () -> Void

    var body: some View {
        if loading {
            ProgressView().padding(.vertical, 40)
        } else if let error {
            VStack(spacing: 12) {
                Image(systemName: "wifi.exclamationmark")
                    .font(.largeTitle)
                    .foregroundStyle(Theme.textDim)
                Text(error)
                    .font(.subheadline)
                    .foregroundStyle(Theme.textDim)
                    .multilineTextAlignment(.center)
                Button("重试", action: retry)
                    .buttonStyle(.bordered)
            }
            .padding(.vertical, 40)
            .padding(.horizontal)
        } else if empty {
            ContentUnavailableView("暂无内容", systemImage: "tray",
                                   description: Text("下拉刷新试试"))
        }
    }
}
