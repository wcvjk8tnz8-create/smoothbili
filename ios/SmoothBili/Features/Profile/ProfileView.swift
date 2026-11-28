import SwiftUI
import Foundation

struct ProfileView: View {
    @EnvironmentObject private var credentials: CredentialStore
    @State private var showLogin = false
    @State private var showLogoutConfirm = false

    var body: some View {
        List {
            Section {
                if credentials.isLogin {
                    profileHeader
                } else {
                    Button {
                        showLogin = true
                    } label: {
                        HStack(spacing: 14) {
                            Image(systemName: "person.crop.circle.badge.plus")
                                .font(.system(size: 42))
                                .foregroundStyle(Theme.accent)
                            VStack(alignment: .leading, spacing: 4) {
                                Text("登录 B 站账号")
                                    .font(.headline)
                                Text("解锁 1080P+ / 4K、历史记录、收藏夹、三连")
                                    .font(.caption)
                                    .foregroundStyle(Theme.textDim)
                            }
                        }
                        .padding(.vertical, 6)
                    }
                }
            }

            Section("我的内容") {
                NavigationLink { HistoryListView() } label: {
                    Label("观看历史", systemImage: "clock.arrow.circlepath")
                }
                NavigationLink { FavFoldersView() } label: {
                    Label("我的收藏夹", systemImage: "star.square")
                }
            }
            .disabled(!credentials.isLogin)

            Section("应用") {
                NavigationLink { SettingsView() } label: {
                    Label("设置", systemImage: "gearshape")
                }
                NavigationLink { SponsorView() } label: {
                    Label("赞助开发者", systemImage: "heart.fill")
                }
                NavigationLink { AboutView() } label: {
                    Label("关于 SmoothBili", systemImage: "info.circle")
                }
            }

            if credentials.isLogin {
                Section {
                    Button(role: .destructive) {
                        showLogoutConfirm = true
                    } label: {
                        Text("退出登录").frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .sheet(isPresented: $showLogin) {
            LoginView().environmentObject(credentials)
        }
        .confirmationDialog("退出后将清除本机保存的登录凭据",
                            isPresented: $showLogoutConfirm, titleVisibility: .visible) {
            Button("退出登录", role: .destructive) { credentials.logout() }
            Button("取消", role: .cancel) {}
        }
    }

    private var profileHeader: some View {
        HStack(spacing: 14) {
            RemoteImage(url: CDN.normalize(credentials.credential.face)) {
                Circle().fill(Theme.card)
            }
            .frame(width: 58, height: 58)
            .clipShape(Circle())

            VStack(alignment: .leading, spacing: 5) {
                Text(credentials.credential.uname.isEmpty
                     ? "UID \(credentials.credential.dedeUserID)"
                     : credentials.credential.uname)
                    .font(.headline)
                Text("UID \(credentials.credential.mid)")
                    .font(.caption)
                    .foregroundStyle(Theme.textDim)
                Text("凭据仅存本机 Keychain")
                    .font(.caption2)
                    .foregroundStyle(Theme.textFaint)
            }
        }
        .padding(.vertical, 6)
    }
}

// MARK: - 历史记录

struct HistoryListView: View {
    @State private var items: [VideoItem] = []
    @State private var loading = false
    @State private var error: String?

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                StateView(loading: loading && items.isEmpty, error: error,
                          empty: items.isEmpty && !loading) { Task { await load() } }
                ForEach(items) { item in
                    VideoRow(item: item).padding(.horizontal)
                    Divider().padding(.leading)
                }
            }
            .padding(.vertical)
        }
        .navigationTitle("观看历史")
        .refreshable { await load() }
        .task { await load() }
    }

    private func load() async {
        loading = true
        error = nil
        defer { loading = false }
        do { items = try await BiliService.history() }
        catch let e { error = e.localizedDescription }
    }
}

// MARK: - 收藏夹

struct FavFoldersView: View {
    @State private var folders: [FavFolder] = []
    @State private var loading = false
    @State private var error: String?

    var body: some View {
        List {
            StateView(loading: loading && folders.isEmpty, error: error,
                      empty: folders.isEmpty && !loading) { Task { await load() } }
            ForEach(folders.indices, id: \.self) { i in
                let f = folders[i]
                VStack(alignment: .leading, spacing: 4) {
                    Text(f.title.string)
                        .font(.subheadline)
                    Text("\(f.mediaCount.int) 个内容")
                        .font(.caption)
                        .foregroundStyle(Theme.textDim)
                }
            }
        }
        .navigationTitle("我的收藏夹")
        .refreshable { await load() }
        .task { await load() }
    }

    private func load() async {
        loading = true
        defer { loading = false }
        do { folders = try await BiliService.favFolders() }
        catch let e { error = e.localizedDescription }
    }
}

// MARK: - 关于

struct AboutView: View {
    var body: some View {
        List {
            Section {
                VStack(spacing: 8) {
                    Image(systemName: "play.rectangle.on.rectangle")
                        .font(.system(size: 46))
                        .foregroundStyle(Theme.accent)
                    Text("SmoothBili · 哔哩滑滑")
                        .font(.headline)
                    Text("无广告 · 不追踪 · 非盈利")
                        .font(.caption)
                        .foregroundStyle(Theme.textDim)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical)
            }

            Section("说明") {
                Text("这是一个个人学习性质的第三方哔哩哔哩客户端，与哔哩哔哩官方无任何关联。"
                     + "站内视频、封面、弹幕等内容的版权归哔哩哔哩及原作者所有。"
                     + "本 App 全部数据直连 B 站公开接口，不经过任何第三方服务器。")
                    .font(.caption)
                    .foregroundStyle(Theme.textDim)
            }

            Section("版本") {
                LabeledContent("版本", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0")
                LabeledContent("构建", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1")
                LabeledContent("许可", value: "AGPL-3.0")
            }
        }
        .navigationTitle("关于")
    }
}
