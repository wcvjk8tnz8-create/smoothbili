import Foundation

/// 接口常量集中管理（形态参考 PiliPlus `lib/http/api.dart`）
///
/// 原生 App 直连 B 站，无 CORS、无 Referer 浏览器限制，
/// 因此**不需要任何服务端代理 / CDN / 中转** —— 出口 IP 就是用户自己的网络。
enum API {
    static let base = "https://api.bilibili.com"
    static let passport = "https://passport.bilibili.com"
    static let app = "https://app.bilibili.com"
    static let search = "https://s.search.bilibili.com"
    static let live = "https://api.live.bilibili.com"

    static let referer = "https://www.bilibili.com/"
    static let origin = "https://www.bilibili.com"
    static let ua =
        "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1"

    // 设备身份 / 签名
    static let fingerSpi = "/x/frontend/finger/spi"
    static let nav = "/x/web-interface/nav"
    static let gaiaExClimb = "/x/internal/gaia-gateway/ExClimbWuzhi"
    static let genWebTicket = "/bapis/bilibili.api.ticket.v1.Ticket/GenWebTicket"

    // 首页 / 发现
    static let rcmd = "/x/web-interface/wbi/index/top/feed/rcmd"
    static let popular = "/x/web-interface/popular"
    static let ranking = "/x/web-interface/ranking/v2"
    static let hotWord = "/x/web-interface/search/square"
    static let searchType = "/x/web-interface/wbi/search/type"
    static let searchSuggest = "/main/suggest"

    // 视频
    static let view = "/x/web-interface/view"
    static let playURL = "/x/player/wbi/playurl"
    static let playInfo = "/x/player/wbi/v2"
    static let related = "/x/web-interface/archive/related"
    static let danmaku = "/x/v1/dm/list.so"
    static let commentMain = "/x/v2/reply/wbi/main"
    static let commentReply = "/x/v2/reply/reply"
    static let onlineTotal = "/x/player/online/total"

    // 互动
    static let like = "/x/web-interface/archive/like"
    static let coin = "/x/web-interface/coin/add"
    static let fav = "/x/v3/fav/resource/deal"
    static let heartbeat = "/x/click-interface/web/heartbeat"
    static let historyReport = "/x/v2/history/report"

    // 用户 / 空间
    static let card = "/x/web-interface/card"
    static let spaceArc = "/x/space/wbi/arc/search"
    static let myInfo = "/x/space/myinfo"
    static let history = "/x/web-interface/history/cursor"
    static let favFolder = "/x/v3/fav/folder/created/list-all"
    static let favResource = "/x/v3/fav/resource/list"

    // 登录
    static let qrcodeGenerate = "/x/passport-login/web/qrcode/generate"
    static let qrcodePoll = "/x/passport-login/web/qrcode/poll"
}

/// B 站 CDN 域名白名单。仅用于把 `//host/path` 补全成 https，
/// 以及判断是否该带 Referer（原生 App 里所有 CDN 请求都会带）。
enum CDN {
    static let hosts = [
        "hdslb.com", "biliimg.com", "biliivideo.com", "bilivideo.com",
        "bilivideo.cn", "akamaized.net", "biliapi.net", "biliapi.com",
        "bilibili.com",
    ]

    /// B 站有些字段返回 `//xxx` 或 `http://xxx`，统一升级为 https
    static func normalize(_ url: String?) -> URL? {
        guard let url, !url.isEmpty else { return nil }
        var s = url
        if s.hasPrefix("//") { s = "https:" + s }
        else if s.hasPrefix("http://") { s = "https://" + String(s.dropFirst(7)) }
        guard let u = URL(string: s), u.scheme == "https" else { return nil }
        return u
    }

    static func isBiliCDN(_ url: URL) -> Bool {
        guard let host = url.host else { return false }
        return hosts.contains { host == $0 || host.hasSuffix("." + $0) }
    }
}
