import Foundation

// MARK: - 私有包装结构

private struct RcmdData: Decodable { let item: [VideoItem]? }
private struct PopularData: Decodable { let list: [VideoItem]? }
private struct RankData: Decodable { let list: [RankItem]? }
private struct SpaceData: Decodable { let list: SpaceArcList? }
private struct FavFolderData: Decodable { let list: [FavFolder]? }
private struct HistoryData: Decodable { let list: [HistoryItem]? }

struct FavFolder: Decodable {
    let id: LooseInt?
    let title: LooseString?
    let mediaCount: LooseInt?
}

struct HistoryItem: Decodable {
    let title: LooseString?
    let cover: LooseString?
    let authorName: LooseString?
    let history: HistoryInner?
    struct HistoryInner: Decodable {
        let bvid: LooseString?
        let cid: LooseInt?
        let duration: LooseInt?
    }
    /// flatMap 展平双层 Optional，避免传给 memberwise init 时类型不匹配
    private var bv: LooseString? { history.flatMap { $0.bvid } }
    private var cv: LooseInt? { history.flatMap { $0.cid } }
    private var dv: LooseInt? { history.flatMap { $0.duration } }
    var asItem: VideoItem {
        VideoItem(
            bvid: bv, aid: nil, cid: cv,
            title: title, pic: cover, desc: nil,
            duration: dv, pubdate: nil,
            owner: nil, author: authorName, stat: nil, pages: nil,
            rcmdReason: nil, badge: nil, score: nil
        )
    }
}

// MARK: - 服务

enum BiliService {
    private static func cred() -> Credential? {
        let c = CredentialStore.shared.credential
        return c.isLogin ? c : nil
    }

    private static func opts(
        base: String = API.base, params: [String: String] = [:],
        wbi: Bool = false, cache: TimeInterval = 0
    ) -> BiliClient.Options {
        var o = BiliClient.Options(params: params, wbi: wbi, cred: cred(), cacheSeconds: cache)
        o.base = base
        return o
    }

    // MARK: 首页 / 发现

    static func recommend(freshIdx: Int = 0) async throws -> [VideoItem] {
        let data = try await BiliClient.shared.request(
            path: API.rcmd,
            opts(params: [
                "ps": "12", "fresh_type": "4", "fresh_idx": String(freshIdx),
                "fresh_idx_1h": String(freshIdx),
            ], wbi: true, cache: 60)
        )
        return (try BiliClient.unwrap(RcmdData.self, from: data))?.item ?? []
    }

    static func popular(page: Int = 1) async throws -> [VideoItem] {
        let data = try await BiliClient.shared.request(
            path: API.popular,
            opts(params: ["pn": String(page), "ps": "20"], cache: 300)
        )
        return (try BiliClient.unwrap(PopularData.self, from: data))?.list ?? []
    }

    static func ranking(rid: Int = 0) async throws -> [RankItem] {
        let data = try await BiliClient.shared.request(
            path: API.ranking,
            opts(params: ["rid": String(rid), "type": "all"], cache: 600)
        )
        return (try BiliClient.unwrap(RankData.self, from: data))?.list ?? []
    }

    static func hotWords() async throws -> [HotWordItem] {
        let data = try await BiliClient.shared.request(
            path: API.hotWord, opts(params: ["limit": "20"], cache: 600)
        )
        return (try BiliClient.unwrap(HotWordData.self, from: data))?.trending?.list ?? []
    }

    static func suggest(_ term: String) async throws -> [String] {
        var o = opts(base: API.search, params: ["term": term, "main_ver": "v1"], cache: 120)
        o.referer = API.referer
        let data = try await BiliClient.shared.request(path: API.searchSuggest, o)
        // s.search.bilibili.com 的响应没有 code 字段，不能走 BiliResponse
        let d = try? BiliClient.decode(SuggestData.self, from: data)
        return (d?.tag ?? []).compactMap(\.text)
    }

    /// order: totalrank / click / pubdate / dm / stow
    /// duration: 0 全部 / 1 <10min / 2 10-30 / 3 30-60 / 4 >60min
    static func search(
        keyword: String, order: String = "totalrank",
        duration: Int = 0, page: Int = 1
    ) async throws -> ([VideoItem], Int) {
        var p: [String: String] = [
            "search_type": "video", "keyword": keyword,
            "order": order, "page": String(page),
        ]
        if duration > 0 { p["duration"] = String(duration) }
        let data = try await BiliClient.shared.request(
            path: API.searchType, opts(params: p, wbi: true)
        )
        let r = try BiliClient.unwrap(SearchResult.self, from: data)
        return ((r?.result ?? []).map(\.asItem), r?.total ?? 0)
    }

    // MARK: 视频详情 / 播放

    static func view(bvid: String) async throws -> VideoDetail {
        let data = try await BiliClient.shared.request(
            path: API.view, opts(params: ["bvid": bvid], cache: 300)
        )
        guard let d = try BiliClient.unwrap(VideoDetail.self, from: data) else {
            throw BiliError(code: -1, text: "视频不存在或已被删除")
        }
        return d
    }

    /// fnval=1 → durl MP4（AVPlayer 原生可播）；fnval=4048 → DASH（备用）
    static func playURL(
        bvid: String, cid: Int, qn: Int = 64, fnval: Int = 1
    ) async throws -> PlayUrlData {
        let data = try await BiliClient.shared.request(
            path: API.playURL,
            opts(params: [
                "bvid": bvid, "cid": String(cid), "qn": String(qn),
                "fnval": String(fnval), "fnver": "0", "fourk": "1",
            ], wbi: true)
        )
        guard let d = try BiliClient.unwrap(PlayUrlData.self, from: data) else {
            throw BiliError(code: -1, text: "未获取到播放地址（检查登录状态或稍后重试）")
        }
        return d
    }

    static func related(bvid: String) async throws -> [VideoItem] {
        let data = try await BiliClient.shared.request(
            path: API.related, opts(params: ["bvid": bvid], cache: 300)
        )
        return (try? BiliClient.unwrap([VideoItem].self, from: data)) ?? []
    }

    static func danmaku(cid: Int) async throws -> [DanmakuItem] {
        var o = opts(params: ["oid": String(cid)], cache: 300)
        o.extraHeaders["Accept"] = "*/*"
        let data = try await BiliClient.shared.request(path: API.danmaku, o)
        let parser = DanmakuXMLParser()
        return parser.parse(data)
    }

    static func comments(aid: Int, page: Int = 1) async throws -> [CommentItem] {
        let data = try await BiliClient.shared.request(
            path: API.commentMain,
            opts(params: [
                "oid": String(aid), "type": "1", "mode": "3",
                "ps": "20", "pn": String(page),
            ], wbi: true, cache: 60)
        )
        return (try BiliClient.unwrap(CommentPage.self, from: data))?.replies ?? []
    }

    static func replies(aid: Int, root: Int, page: Int = 1) async throws -> [CommentItem] {
        let data = try await BiliClient.shared.request(
            path: API.commentReply,
            opts(params: [
                "oid": String(aid), "type": "1", "root": String(root),
                "ps": "20", "pn": String(page),
            ], cache: 60)
        )
        return (try? BiliClient.unwrap(CommentPage.self, from: data))?.replies ?? []
    }

    // MARK: 互动（需登录）

    static func post(path: String, params: [String: String]) async throws {
        guard let c = cred(), !c.biliJct.isEmpty else {
            throw BiliError(code: -101, text: "请先登录")
        }
        var form = params
        form["csrf"] = c.biliJct
        var o = opts(params: [:])
        o.method = "POST"
        o.form = form
        _ = try await BiliClient.shared.request(path: path, o)
    }

    static func like(bvid: String, like: Bool) async throws {
        try await post(path: API.like, params: ["bvid": bvid, "like": like ? "1" : "2"])
    }

    static func coin(aid: Int, bvid: String, count: Int) async throws {
        // coin/add 用 aid；同时带 bvid 兼容新版网关
        try await post(path: API.coin,
                       params: ["aid": String(aid), "bvid": bvid,
                                "multiply": String(count), "select_like": "0"])
    }

    static func favorite(aid: Int, mediaIds: [Int], add: Bool = true) async throws {
        // fav/resource/deal 的 rid 是 avid，不是 bvid
        let ids = mediaIds.map(String.init).joined(separator: ",")
        try await post(
            path: API.fav,
            params: [
                "rid": String(aid), "type": "2",
                "add_media_ids": add ? ids : "",
                "del_media_ids": add ? "" : ids,
            ]
        )
    }

    static func triple(aid: Int, bvid: String) async throws {
        try await like(bvid: bvid, like: true)
        try await coin(aid: aid, bvid: bvid, count: 2)
    }

    static func heartbeat(bvid: String, cid: Int, progress: Int) async throws {
        guard cred() != nil else { return }
        try await post(
            path: API.heartbeat,
            params: ["bvid": bvid, "cid": String(cid), "played_time": String(progress)]
        )
    }

    // MARK: 用户 / 个人

    static func card(mid: Int) async throws -> UserCard? {
        let data = try await BiliClient.shared.request(
            path: API.card,
            opts(params: ["mid": String(mid), "photo": "false"], cache: 300)
        )
        return try BiliClient.unwrap(UserCard.self, from: data)
    }

    static func spaceVideos(mid: Int, page: Int = 1, order: String = "pubdate") async throws -> [VideoItem] {
        let data = try await BiliClient.shared.request(
            path: API.spaceArc,
            opts(params: [
                "mid": String(mid), "pn": String(page), "ps": "30",
                "order": order, "index": "1",
            ], wbi: true, cache: 120)
        )
        let list = (try? BiliClient.unwrap(SpaceData.self, from: data))?.list?.vlist ?? []
        return list.map(\.asItem)
    }

    static func myInfo() async throws -> MyInfo? {
        let data = try await BiliClient.shared.request(path: API.myInfo, opts(cache: 60))
        return try BiliClient.unwrap(MyInfo.self, from: data)
    }

    static func history() async throws -> [VideoItem] {
        let data = try await BiliClient.shared.request(
            path: API.history, opts(params: ["ps": "30"], cache: 60)
        )
        let list = (try? BiliClient.unwrap(HistoryData.self, from: data))?.list ?? []
        return list.map(\.asItem)
    }

    static func favFolders() async throws -> [FavFolder] {
        guard let c = cred(), c.mid > 0 else { return [] }
        let data = try await BiliClient.shared.request(
            path: API.favFolder, opts(params: ["up_mid": String(c.mid)], cache: 300)
        )
        return (try? BiliClient.unwrap(FavFolderData.self, from: data))?.list ?? []
    }

    // MARK: 登录

    static func qrcodeGenerate() async throws -> QrcodeGenerate {
        let data = try await BiliClient.shared.request(
            path: API.qrcodeGenerate,
            opts(base: API.passport, params: ["source": "main-fe-header"])
        )
        guard let g = try BiliClient.unwrap(QrcodeGenerate.self, from: data) else {
            throw BiliError(code: -1, text: "二维码生成失败")
        }
        return g
    }

    /// 轮询结果。业务状态码在 data.code 上：
    /// 86038 已失效 / 86039 等待扫码 / 86090 已扫码待确认 / 0 成功
    static func qrcodePoll(key: String) async throws -> QrcodePoll? {
        let data = try await BiliClient.shared.request(
            path: API.qrcodePoll,
            opts(base: API.passport,
                 params: ["qrcode_key": key, "source": "main-fe-header"])
        )
        return try BiliClient.raw(QrcodePoll.self, from: data)
    }
}

// MARK: - 弹幕 XML 解析

final class DanmakuXMLParser: NSObject, XMLParserDelegate {
    private var items: [DanmakuItem] = []
    private var textBuffer = ""
    private var currentP = ""

    func parse(_ data: Data) -> [DanmakuItem] {
        items = []
        let parser = XMLParser(data: data)
        parser.delegate = self
        parser.parse()
        return items.sorted { $0.time < $1.time }
    }

    func parser(
        _ parser: XMLParser, didStartElement elementName: String,
        namespaceURI: String?, qualifiedName qName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        if elementName == "d" {
            currentP = attributeDict["p"] ?? ""
            textBuffer = ""
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        textBuffer += string
    }

    func parser(
        _ parser: XMLParser, didEndElement elementName: String,
        namespaceURI: String?, qualifiedName qName: String?
    ) {
        guard elementName == "d" else { return }
        let p = currentP.split(separator: ",", omittingEmptySubsequences: false).map(String.init)
        let time = Double(p.first ?? "0") ?? 0
        let mode = Int(p.count > 1 ? p[1] : "1") ?? 1
        let size = Int(p.count > 2 ? p[2] : "25") ?? 25
        let color = UInt32(p.count > 3 ? p[3] : "16777215") ?? 16_777_215
        let text = textBuffer.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty {
            items.append(DanmakuItem(text: text, time: time, mode: mode,
                                     fontSize: size, color: color))
        }
        textBuffer = ""
    }
}
