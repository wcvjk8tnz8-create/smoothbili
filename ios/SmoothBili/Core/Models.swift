import Foundation

// MARK: - 容错基础类型
// B 站同一字段在不同接口里类型不一致：duration 有时是 Int 秒、有时是 "12:34"；
// view 有时是 Int、有时是 "--"。用这两个类型兜底，避免整页解码失败。
//
// 重要：属性一律声明成 `LooseX?`（双层 Optional 的来源）。
// 取值时**必须**用 `field.flatMap { $0.value }`，不要写 `field?.value` ——
// 后者是 `T??`，传给 `String?` / 赋给 `String` 都会编译失败。

struct LooseInt: Decodable {
    let value: Int?
    init(_ value: Int?) { self.value = value }
    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let i = try? c.decode(Int.self) { value = i; return }
        if let d = try? c.decode(Double.self) { value = Int(d); return }
        if let s = try? c.decode(String.self) {
            let t = s.trimmingCharacters(in: .whitespaces)
            if let i = Int(t) { value = i; return }
            let parts = t.split(separator: ":").compactMap { Int($0) }
            if parts.count == 2 { value = parts[0] * 60 + parts[1]; return }
            if parts.count == 3 { value = parts[0] * 3600 + parts[1] * 60 + parts[2]; return }
            value = nil
            return
        }
        value = nil
    }
}

struct LooseString: Decodable {
    let value: String?
    init(value: String?) { self.value = value }
    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let s = try? c.decode(String.self) { value = s; return }
        if let i = try? c.decode(Int.self) { value = String(i); return }
        value = nil
    }
}

extension Optional where Wrapped == LooseInt {
    var intValue: Int? { flatMap { $0.value } }
    var int: Int { flatMap { $0.value } ?? 0 }
}

extension Optional where Wrapped == LooseString {
    var stringValue: String? { flatMap { $0.value } }
    var string: String { flatMap { $0.value } ?? "" }
}

// MARK: - 通用响应包装

struct BiliResponse<T: Decodable>: Decodable {
    let code: Int
    let message: String
    let data: T?
    let ttl: Int?

    enum CodingKeys: String, CodingKey { case code, message, data, ttl }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        code = (try? c.decode(Int.self, forKey: .code)) ?? -1
        message = (try? c.decode(String.self, forKey: .message)) ?? ""
        ttl = try? c.decode(Int.self, forKey: .ttl)
        // 关键容错：B 站偶尔把对象型 data 返回成 []，不能让整页挂掉
        if let d = try? c.decodeIfPresent(T.self, forKey: .data) {
            data = d
        } else {
            data = nil
        }
    }
}

struct BiliError: LocalizedError {
    let code: Int
    let text: String
    var errorDescription: String? {
        switch code {
        case -352, -403: return "风控校验失败（\(code)）：稍后重试，或登录账号"
        case -101: return "账号未登录"
        case 412: return "请求被网关拦截（412），请更新 App"
        default: return text.isEmpty ? "B 站接口返回 \(code)" : "\(text)（\(code)）"
        }
    }
}

// MARK: - 视频

struct Owner: Decodable {
    let mid: LooseInt?
    let name: LooseString?
    let face: LooseString?
    var midValue: Int { mid.int }
    var displayName: String { name.string }
    var faceURL: URL? { CDN.normalize(face.stringValue) }
}

struct Stat: Decodable {
    let view: LooseInt?
    let danmaku: LooseInt?
    let reply: LooseInt?
    let like: LooseInt?
    let coin: LooseInt?
    let favorite: LooseInt?
    let share: LooseInt?
    var views: Int { view.int }
    var danmakus: Int { danmaku.int }
    var replies: Int { reply.int }
    var likes: Int { like.int }
    var coins: Int { coin.int }
    var favorites: Int { favorite.int }
    var shares: Int { share.int }
}

struct VideoPage: Decodable, Identifiable {
    let cid: LooseInt?
    let page: LooseInt?
    let part: LooseString?
    let duration: LooseInt?
    var id: Int { cid.int }
    var cidValue: Int { cid.int }
    var pageNumber: Int { page.int }
    var partName: String { part.string }
}

struct VideoItem: Decodable, Identifiable {
    let bvid: LooseString?
    let aid: LooseInt?
    let cid: LooseInt?
    let title: LooseString?
    let pic: LooseString?
    let desc: LooseString?
    let duration: LooseInt?
    let pubdate: LooseInt?
    let owner: Owner?
    let author: LooseString?
    let stat: Stat?
    let pages: [VideoPage]?
    let rcmdReason: LooseString?
    let badge: LooseString?
    let score: LooseString?

    var id: String { bvid.stringValue ?? "aid-\(aid.int)" }
    var bvidString: String { bvid.string }
    var aidInt: Int { aid.int }
    var cidInt: Int { cid.int }
    var displayTitle: String { title.string.removingHTMLEntities }
    var coverURL: URL? { CDN.normalize(pic.stringValue) }
    var uploaderName: String {
        if let o = owner, !o.displayName.isEmpty { return o.displayName }
        return author.string
    }
    var uploaderFace: URL? { owner.flatMap { $0.faceURL } }
    var uploaderMid: Int { owner?.midValue ?? 0 }
    var viewCount: Int { stat?.views ?? 0 }
    var danmakuCount: Int { stat?.danmakus ?? 0 }
    var likeCount: Int { stat?.likes ?? 0 }
    var durationSeconds: Int { duration.int }
    var pubdateText: String { Format.relative(pubdate.int) }
    var descText: String { desc.string }
    var pageList: [VideoPage] { pages ?? [] }
}

struct VideoDetail: Decodable {
    let bvid: LooseString?
    let aid: LooseInt?
    let cid: LooseInt?
    let title: LooseString?
    let pic: LooseString?
    let desc: LooseString?
    let duration: LooseInt?
    let pubdate: LooseInt?
    let owner: Owner?
    let stat: Stat?
    let pages: [VideoPage]?

    var asItem: VideoItem {
        VideoItem(
            bvid: bvid, aid: aid, cid: cid, title: title, pic: pic, desc: desc,
            duration: duration, pubdate: pubdate, owner: owner, author: nil,
            stat: stat, pages: pages, rcmdReason: nil, badge: nil, score: nil
        )
    }
}

extension String {
    var removingHTMLEntities: String {
        self
            .replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

// MARK: - 播放地址

struct DashStream: Decodable {
    let id: LooseInt?
    let baseUrl: LooseString?
    let bandwidth: LooseInt?
    let codecs: LooseString?
    let width: LooseInt?
    let height: LooseInt?
    let frameRate: LooseString?
    let mimeType: LooseString?

    var url: URL? { CDN.normalize(baseUrl.stringValue) }
}

struct DashInfo: Decodable {
    let duration: LooseInt?
    let video: [DashStream]?
    let audio: [DashStream]?
}

struct DurlItem: Decodable {
    let order: LooseInt?
    let length: LooseInt?
    let size: LooseInt?
    let url: LooseString?
    let backupUrl: [LooseString]?
}

struct PlayUrlData: Decodable {
    let quality: LooseInt?
    let format: LooseString?
    let timelength: LooseInt?
    let acceptQuality: [LooseInt]?
    let dash: DashInfo?
    let durl: [DurlItem]?

    /// 优先 durl（AVPlayer 原生可播 MP4），没有再退回 DASH 的第一条
    var preferredURL: URL? {
        if let first = durl?.first,
           let raw = first.url.stringValue,
           let url = CDN.normalize(raw) { return url }
        if let d = dash, let v = d.video?.first, let u = v.url { return u }
        if let d = dash, let a = d.audio?.first, let u = a.url { return u }
        return nil
    }
    var availableQualities: [Int] {
        (acceptQuality ?? []).compactMap(\.value).removingDuplicates().sorted()
    }
}

extension Array where Element: Hashable {
    func removingDuplicates() -> [Element] {
        var seen = Set<Element>()
        return filter { seen.insert($0).inserted }
    }
}

// MARK: - 评论

struct CommentMember: Decodable {
    let mid: LooseString?
    let uname: LooseString?
    let avatar: LooseString?
    let levelInfo: CommentLevel?
    struct CommentLevel: Decodable { let currentLevel: LooseInt? }
    var displayName: String { uname.string }
    var avatarURL: URL? { CDN.normalize(avatar.stringValue) }
}

struct CommentItem: Decodable, Identifiable {
    let rpid: LooseInt?
    let oid: LooseInt?
    let mid: LooseInt?
    let root: LooseInt?
    let parent: LooseInt?
    let message: LooseString?
    let ctime: LooseInt?
    let like: LooseInt?
    let rcount: LooseInt?
    let member: CommentMember?
    let replies: [CommentItem]?

    var id: Int { rpid.int }
    var text: String { message.string }
    var userName: String { member?.displayName ?? "用户" }
    var avatarURL: URL? { member.flatMap { $0.avatarURL } }
    var likeCount: Int { like.int }
    var timeText: String { Format.relative(ctime.int) }
    var replyCount: Int { rcount.int }
    var childReplies: [CommentItem] { replies ?? [] }
}

struct CommentPage: Decodable {
    let replies: [CommentItem]?
    let cursor: CommentCursor?
    struct CommentCursor: Decodable { let allCount: LooseInt? }
}

// MARK: - 弹幕（XML 解析，不走 Codable）

struct DanmakuItem: Identifiable {
    let id = UUID()
    let text: String
    let time: TimeInterval   // 视频内出现秒数
    let mode: Int            // 1 滚动 / 4 底部 / 5 顶部
    let fontSize: Int
    let color: UInt32
}

// MARK: - 搜索 / 排行 / 热搜

struct SearchVideoItem: Decodable, Identifiable {
    let bvid: LooseString?
    let aid: LooseInt?
    let title: LooseString?
    let pic: LooseString?
    let description: LooseString?
    let duration: LooseInt?
    let author: LooseString?
    let play: LooseInt?
    let videoReview: LooseInt?
    let pubdate: LooseInt?

    var id: String { bvid.stringValue ?? "s-\(aid.int)" }
    var asItem: VideoItem {
        VideoItem(
            bvid: bvid, aid: aid, cid: nil, title: title, pic: pic,
            desc: description, duration: duration, pubdate: pubdate,
            owner: nil, author: author,
            stat: Stat(view: play, danmaku: videoReview, reply: nil, like: nil,
                       coin: nil, favorite: nil, share: nil),
            pages: nil, rcmdReason: nil, badge: nil, score: nil
        )
    }
}

struct SearchResult: Decodable {
    let result: [SearchVideoItem]?
    let numResults: LooseInt?
    let numPages: LooseInt?
    var total: Int { numResults.int }
}

struct RankItem: Decodable, Identifiable {
    let bvid: LooseString?
    let aid: LooseInt?
    let title: LooseString?
    let pic: LooseString?
    let owner: Owner?
    let stat: Stat?
    let score: LooseInt?

    var id: String { bvid.stringValue ?? "r-\(aid.int)" }
    var rankTitle: String { title.string.removingHTMLEntities }
    var rankCover: URL? { CDN.normalize(pic.stringValue) }
    var rankUploader: String { owner?.displayName ?? "" }
    var rankViews: Int { stat?.views ?? 0 }
    var rankScore: String { score.intValue.map(String.init) ?? "" }
    var asItem: VideoItem {
        VideoItem(
            bvid: bvid, aid: aid, cid: nil, title: title, pic: pic, desc: nil,
            duration: nil, pubdate: nil, owner: owner, author: nil, stat: stat,
            pages: nil, rcmdReason: nil, badge: nil, score: nil
        )
    }
}

struct HotWordItem: Decodable, Identifiable {
    let keyword: LooseString?
    let showName: LooseString?
    let icon: LooseString?
    var id: String { keyword.stringValue ?? showName.stringValue ?? "hotword" }
    var text: String { showName.stringValue ?? keyword.string }
}

struct HotWordData: Decodable { let trending: HotWordTrending? }
struct HotWordTrending: Decodable { let list: [HotWordItem]? }

struct SuggestItem: Decodable, Identifiable {
    let term: LooseString?
    let value: LooseString?
    var id: String { value.stringValue ?? term.stringValue ?? "suggest" }
    var text: String { value.stringValue ?? term.string }
}
struct SuggestData: Decodable { let tag: [SuggestItem]? }

// MARK: - 用户 / 空间

struct UserCard: Decodable {
    let card: UserCardDetail?
    let follower: LooseInt?
    let archiveCount: LooseInt?
}
struct UserCardDetail: Decodable {
    let mid: LooseString?
    let name: LooseString?
    let face: LooseString?
    let sign: LooseString?
    let levelInfo: UserLevel?
    struct UserLevel: Decodable { let currentLevel: LooseInt? }
    var faceURL: URL? { CDN.normalize(face.stringValue) }
}

struct SpaceVideo: Decodable, Identifiable {
    let bvid: LooseString?
    let aid: LooseInt?
    let title: LooseString?
    let pic: LooseString?
    let description: LooseString?
    let length: LooseInt?
    let play: LooseInt?
    let comment: LooseInt?
    let created: LooseInt?
    var id: String { bvid.stringValue ?? "sv-\(aid.int)" }
    var asItem: VideoItem {
        VideoItem(
            bvid: bvid, aid: aid, cid: nil, title: title, pic: pic,
            desc: description, duration: length, pubdate: created,
            owner: nil, author: nil,
            stat: Stat(view: play, danmaku: nil, reply: comment, like: nil,
                       coin: nil, favorite: nil, share: nil),
            pages: nil, rcmdReason: nil, badge: nil, score: nil
        )
    }
}
struct SpaceArcList: Decodable { let vlist: [SpaceVideo]? }

struct MyInfo: Decodable {
    let mid: LooseInt?
    let name: LooseString?
    let face: LooseString?
    let level: LooseInt?
    let coins: LooseInt?
}

// MARK: - 登录

struct QrcodeGenerate: Decodable {
    let url: LooseString?
    let qrcodeKey: LooseString?
    var urlString: String { url.string }
    var key: String { qrcodeKey.string }
}

struct QrcodePoll: Decodable {
    let url: LooseString?
    let refreshToken: LooseString?
    let code: LooseInt?
    let message: LooseString?

    var bizCode: Int { code.int }
    var bizMessage: String { message.string }
    var refresh: String { refreshToken.string }

    /// B 站把登录 Cookie 放在这个回调 URL 的 query 上
    var callbackCookies: [String: String] {
        guard let raw = url.stringValue,
              let q = raw.split(separator: "?", maxSplits: 1).last else { return [:] }
        var out: [String: String] = [:]
        for seg in String(q).split(separator: "&") {
            let pair = seg.split(separator: "=", maxSplits: 1)
            guard pair.count == 2 else { continue }
            out[String(pair[0])] = String(pair[1]).removingPercentEncoding ?? String(pair[1])
        }
        return out
    }
}

// MARK: - 登录凭据

struct Credential: Codable {
    var sessdata: String = ""
    var biliJct: String = ""
    var dedeUserID: String = ""
    var dedeUserIDCkMd5: String = ""
    var refreshToken: String = ""
    var uname: String = ""
    var face: String = ""
    var mid: Int = 0

    var isLogin: Bool { !sessdata.isEmpty && !dedeUserID.isEmpty }

    var cookieHeader: String {
        [
            "SESSDATA=\(sessdata)",
            "bili_jct=\(biliJct)",
            "DedeUserID=\(dedeUserID)",
            "DedeUserID__ckMd5=\(dedeUserIDCkMd5)",
        ].filter { !$0.hasSuffix("=") }.joined(separator: "; ")
    }
}
