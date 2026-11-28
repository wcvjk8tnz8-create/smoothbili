import SwiftUI

struct VideoDetailView: View {
    let bvid: String

    @EnvironmentObject private var credentials: CredentialStore
    @Environment(\.dismiss) private var dismiss

    @AppStorage("smoothbili.quality") private var quality = 64

    @State private var detail: VideoDetail?
    @State private var playData: PlayUrlData?
    @State private var danmakus: [DanmakuItem] = []
    @State private var comments: [CommentItem] = []
    @State private var related: [VideoItem] = []
    @State private var selectedCid = 0
    @State private var loading = false
    @State private var playLoading = false
    @State private var error: String?
    @State private var showLogin = false
    @State private var toast: String?
    @State private var liked = false
    @State private var coined = false

    private var item: VideoItem? { detail?.asItem }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                BiliPlayerView(
                    url: playData.flatMap { $0.preferredURL },
                    danmakus: danmakus,
                    onQualityChange: { q in
                        Task { await loadPlayback(cid: selectedCid, quality: q) }
                    },
                    onProgress: { sec in
                        guard credentials.isLogin, selectedCid > 0 else { return }
                        Task { try? await BiliService.heartbeat(bvid: bvid, cid: selectedCid, progress: sec) }
                    }
                )
                .background(Color.black)

                if playLoading {
                    HStack { Spacer(); ProgressView(); Spacer() }
                }

                StateView(loading: loading && detail == nil, error: error,
                          empty: false) { Task { await load() } }

                if let item {
                    titleSection(item)
                    actionSection(item)
                    if item.pageList.count > 1 { pagesSection(item) }
                    if !item.descText.isEmpty { descriptionSection(item) }
                }

                if !comments.isEmpty { commentsSection }

                if !related.isEmpty {
                    Text("相关推荐")
                        .font(.headline)
                        .padding(.horizontal)
                    LazyVStack(spacing: 12) {
                        ForEach(related) { v in
                            VideoRow(item: v).padding(.horizontal)
                            Divider().padding(.leading)
                        }
                    }
                }
            }
            .padding(.bottom, 24)
        }
        .navigationTitle(detail?.asItem.displayTitle ?? "视频")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .refreshable { await load() }
        .sheet(isPresented: $showLogin) {
            LoginView().environmentObject(credentials)
        }
        .overlay(alignment: .bottom) {
            if let toast {
                Text(toast)
                    .font(.subheadline)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .background(.regularMaterial, in: Capsule())
                    .padding(.bottom, 28)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
    }

    // MARK: 区块

    private func titleSection(_ item: VideoItem) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(item.displayTitle)
                .font(.headline)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 14) {
                Label(Format.count(item.viewCount), systemImage: "play.fill")
                Label(Format.count(item.danmakuCount), systemImage: "text.bubble.fill")
                Label(Format.count(item.likeCount), systemImage: "hand.thumbsup.fill")
                Text(Format.duration(item.durationSeconds))
            }
            .font(.caption)
            .foregroundStyle(Theme.textDim)

            if !item.pubdateText.isEmpty {
                Text(item.pubdateText)
                    .font(.caption2)
                    .foregroundStyle(Theme.textFaint)
            }

            if item.uploaderMid > 0 {
                NavigationLink {
                    SpaceView(mid: item.uploaderMid)
                } label: {
                    HStack(spacing: 10) {
                        RemoteImage(url: item.uploaderFace) { Circle().fill(Theme.card) }
                            .frame(width: 34, height: 34)
                            .clipShape(Circle())
                        Text(item.uploaderName)
                            .font(.subheadline)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption)
                            .foregroundStyle(Theme.textFaint)
                    }
                    .padding(10)
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal)
    }

    private func actionSection(_ item: VideoItem) -> some View {
        HStack(spacing: 0) {
            actionButton(liked ? "hand.thumbsup.fill" : "hand.thumbsup", liked ? "已赞" : "点赞") {
                await doLike(item)
            }
            actionButton(coined ? "dollarsign.circle.fill" : "dollarsign.circle", coined ? "已投币" : "投币") {
                await doCoin(item)
            }
            actionButton("star", "收藏") {
                await doFavorite(item)
            }
            actionButton("sparkles", "三连") {
                await doTriple(item)
            }
        }
        .padding(.vertical, 6)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 12))
        .padding(.horizontal)
    }

    private func actionButton(
        _ icon: String, _ title: String, action: @escaping () async -> Void
    ) -> some View {
        Button {
            Task { await action() }
        } label: {
            VStack(spacing: 5) {
                Image(systemName: icon).font(.title3)
                Text(title).font(.caption2)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.primary)
    }

    private func pagesSection(_ item: VideoItem) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("选集（\(item.pageList.count)）").font(.headline)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(item.pageList) { p in
                        let active = p.cidValue == selectedCid
                        Button {
                            selectedCid = p.cidValue
                            Task { await loadPlayback(cid: p.cidValue) }
                        } label: {
                            Text("P\(p.pageNumber) \(p.partName)")
                                .font(.caption)
                                .lineLimit(1)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                                .background(active ? Theme.accent : Theme.card,
                                            in: RoundedRectangle(cornerRadius: 8))
                                .foregroundStyle(active ? .white : .primary)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(.horizontal)
    }

    private func descriptionSection(_ item: VideoItem) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("简介").font(.headline)
            Text(item.descText)
                .font(.caption)
                .foregroundStyle(Theme.textDim)
        }
        .padding(.horizontal)
    }

    private var commentsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("评论（\(comments.count)）").font(.headline).padding(.horizontal)
            ForEach(comments) { c in
                CommentRow(comment: c)
                    .padding(.horizontal)
                Divider().padding(.leading, 54)
            }
        }
    }

    // MARK: 数据

    private func load() async {
        guard !bvid.isEmpty else {
            error = "缺少 BV 号"
            return
        }
        loading = true
        error = nil
        defer { loading = false }
        do {
            let d = try await BiliService.view(bvid: bvid)
            detail = d
            let v = d.asItem
            let cid = v.cidInt > 0 ? v.cidInt : (v.pageList.first?.cidValue ?? 0)
            selectedCid = cid
            await loadPlayback(cid: cid)
            async let rel = BiliService.related(bvid: bvid)
            async let cmt = BiliService.comments(aid: v.aidInt)
            related = (try? await rel) ?? []
            comments = (try? await cmt) ?? []
        } catch let e {
            error = e.localizedDescription
        }
    }

    private func loadPlayback(cid: Int, quality qn: Int? = nil) async {
        guard cid > 0 else { return }
        playLoading = true
        defer { playLoading = false }
        do {
            let data = try await BiliService.playURL(
                bvid: bvid, cid: cid, qn: qn ?? quality, fnval: 1
            )
            playData = data
            danmakus = (try? await BiliService.danmaku(cid: cid)) ?? []
        } catch let e {
            toast = e.localizedDescription
        }
    }

    // MARK: 互动

    private func requireLogin() -> Bool {
        if !credentials.isLogin { showLogin = true; return false }
        return true
    }

    private func doLike(_ item: VideoItem) async {
        guard requireLogin() else { return }
        do {
            try await BiliService.like(bvid: bvid, like: !liked)
            liked.toggle()
            showToast(liked ? "点赞成功" : "已取消点赞")
        } catch let e { showToast(e.localizedDescription) }
    }

    private func doCoin(_ item: VideoItem) async {
        guard requireLogin() else { return }
        do {
            try await BiliService.coin(aid: item.aidInt, bvid: bvid, count: 1)
            coined = true
            showToast("投币成功")
        } catch let e { showToast(e.localizedDescription) }
    }

    private func doFavorite(_ item: VideoItem) async {
        guard requireLogin() else { return }
        do {
            let folders = try await BiliService.favFolders()
            guard let first = folders.first, let fid = first.id.intValue else {
                showToast("没有可用收藏夹")
                return
            }
            try await BiliService.favorite(aid: item.aidInt, mediaIds: [fid])
            showToast("已收藏到「\(first.title.string)」")
        } catch let e { showToast(e.localizedDescription) }
    }

    private func doTriple(_ item: VideoItem) async {
        guard requireLogin() else { return }
        do {
            try await BiliService.triple(aid: item.aidInt, bvid: bvid)
            liked = true
            coined = true
            showToast("三连成功")
        } catch let e { showToast(e.localizedDescription) }
    }

    private func showToast(_ text: String) {
        withAnimation { toast = text }
        Task {
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            withAnimation { toast = nil }
        }
    }
}

// MARK: - 评论行

struct CommentRow: View {
    let comment: CommentItem

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            RemoteImage(url: comment.avatarURL) { Circle().fill(Theme.card) }
                .frame(width: 34, height: 34)
                .clipShape(Circle())

            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(comment.userName)
                        .font(.caption.bold())
                    Text(comment.timeText)
                        .font(.caption2)
                        .foregroundStyle(Theme.textFaint)
                }
                Text(comment.text)
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 14) {
                    Label("\(comment.likeCount)", systemImage: "hand.thumbsup")
                    if comment.replyCount > 0 {
                        Text("\(comment.replyCount) 条回复")
                    }
                }
                .font(.caption2)
                .foregroundStyle(Theme.textFaint)

                ForEach(comment.childReplies.prefix(3)) { r in
                    HStack(alignment: .top, spacing: 4) {
                        Text(r.userName).font(.caption2.bold())
                        Text("：").font(.caption2)
                        Text(r.text).font(.caption2)
                            .lineLimit(2)
                    }
                    .foregroundStyle(Theme.textDim)
                    .padding(6)
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: 6))
                }
            }
        }
    }
}
