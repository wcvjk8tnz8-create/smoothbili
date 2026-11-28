import Foundation

/// B 站 WBI 签名（与 PiliPlus `lib/utils/wbi_sign.dart` 及 Web 版逐字符一致）
///
/// 1. nav 接口取 img_url / sub_url 文件名 → imgKey / subKey
/// 2. raw = imgKey + subKey，按 MIXIN_KEY_ENC_TAB 重排取前 32 位 → mixinKey
/// 3. 参数加 wts → 键名升序 → 值过滤 !'()* → 百分号编码（对齐 encodeURIComponent）→ 拼接
/// 4. md5(query + mixinKey) = w_rid
struct WbiKeys {
    let imgKey: String
    let subKey: String
}

enum WBI {
    static let mixinKeyEncTab: [Int] = [
        46, 47, 18, 2, 53, 8, 23, 32, 15, 50, 10, 31, 58, 3, 45, 35,
        27, 43, 5, 49, 33, 9, 42, 19, 29, 28, 14, 39, 12, 38, 41, 13,
        37, 48, 7, 16, 24, 55, 40, 61, 26, 17, 0, 1, 60, 51, 30, 4,
        22, 25, 54, 21, 56, 59, 6, 63, 57, 62, 11, 36, 20, 34, 44, 52,
    ]

    /// 从 wbi_img 的两个 URL 里取文件名（去扩展名）
    static func parseKeys(imgURL: String, subURL: String) -> WbiKeys {
        func name(_ u: String) -> String {
            let last = (u as NSString).lastPathComponent
            if let dot = last.lastIndex(of: ".") {
                return String(last[..<dot])
            }
            return last
        }
        return WbiKeys(imgKey: name(imgURL), subKey: name(subURL))
    }

    static func mixinKey(_ keys: WbiKeys) -> String {
        let raw = Array(keys.imgKey + keys.subKey)
        var out = ""
        for i in 0..<32 {
            let idx = mixinKeyEncTab[i]
            if idx < raw.count { out.append(raw[idx]) }
        }
        return out
    }

    /// 精确对齐 JS encodeURIComponent：只保留 ASCII 字母数字与 - _ . ~
    /// （!'()* 已在 sanitize 里过滤；用 .alphanumerics 会误把中文当字母不编码，务必不要改）
    static func encodeComponent(_ s: String) -> String {
        let allowed = CharacterSet(
            charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_.~"
        )
        return s.addingPercentEncoding(withAllowedCharacters: allowed) ?? s
    }

    private static func sanitize(_ s: String) -> String {
        s.filter { !"!'()*".contains($0) }
    }

    /// 生成带 w_rid / wts 的查询串（未做 URL 排序以外的处理）
    static func sign(params: [String: String], keys: WbiKeys, wts: Int? = nil) -> String {
        let ts = wts ?? Int(Date().timeIntervalSince1970)
        let mixin = mixinKey(keys)

        var entries: [(String, String)] = []
        for (k, v) in params where !v.isEmpty {
            entries.append((encodeComponent(k), encodeComponent(sanitize(v))))
        }
        entries.append(("wts", String(ts)))
        entries.sort { $0.0 < $1.0 }

        let query = entries.map { "\($0.0)=\($0.1)" }.joined(separator: "&")
        let rid = MD5.hex(query + mixin)

        // 返回给请求用的是「原始值」，不是编码后的值；
        // URLComponents 会负责最终编码，签名用的是编码后的串。
        var result: [String] = []
        for (k, v) in params where !v.isEmpty {
            result.append("\(encodeComponent(k))=\(encodeComponent(v))")
        }
        result.append("w_rid=\(rid)")
        result.append("wts=\(ts)")
        return result.joined(separator: "&")
    }
}
