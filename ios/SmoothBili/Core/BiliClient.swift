import Foundation

/// 统一请求层：WBI 签名 / 设备指纹 / 风控重试 / 内存缓存 / Cookie 注入
///
/// 与 Web 版最大的区别：**没有代理层**。原生 App 用 URLSession 直连 B 站，
/// 出口 IP 就是用户自己的蜂窝或宽带 —— 这也正是 PiliPlus 不撞风控的原因。
actor BiliClient {
    static let shared = BiliClient()

    private struct CacheEntry { let data: Data; let expire: Date }
    private var cache: [String: CacheEntry] = [:]
    private var wbiKeys: WbiKeys?
    private var wbiFetchedAt: Date = .distantPast
    private let keysTTL: TimeInterval = 2 * 60 * 60

    private let session: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 15
        cfg.timeoutIntervalForResource = 30
        cfg.httpMaximumConnectionsPerHost = 6
        cfg.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: cfg)
    }()

    // MARK: - 解码

    nonisolated static func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        decoder.dateDecodingStrategy = .secondsSince1970
        return try decoder.decode(type, from: data)
    }

    nonisolated static func unwrap<T: Decodable>(
        _ type: T.Type, from data: Data
    ) throws -> T? {
        let resp = try decode(BiliResponse<T>.self, from: data)
        guard resp.code == 0 else {
            throw BiliError(code: resp.code, text: resp.message)
        }
        return resp.data
    }

    /// 业务码在 data.code 上的接口（登录轮询），不能按外层 code 判错
    nonisolated static func raw<T: Decodable>(_ type: T.Type, from data: Data) throws -> T? {
        let resp = try decode(BiliResponse<T>.self, from: data)
        return resp.data
    }

    // MARK: - 请求

    struct Options {
        var base: String = API.base
        var params: [String: String] = [:]
        var wbi: Bool = false
        var cred: Credential?
        var cacheSeconds: TimeInterval = 0
        var method: String = "GET"
        var form: [String: String]? = nil
        var extraHeaders: [String: String] = [:]
        var referer: String = API.referer
    }

    func request(path: String, _ opts: Options = Options()) async throws -> Data {
        let stored = CredentialStore.shared.credential
        let fallback: Credential? = stored.isLogin ? stored : nil
        let cred = opts.cred ?? fallback
        let isLogin = cred?.isLogin ?? false

        let cacheKey = cacheKeyFor(path: path, opts: opts, isLogin: isLogin)
        if opts.method == "GET", opts.cacheSeconds > 0,
           let hit = cache[cacheKey], hit.expire > Date() {
            return hit.data
        }

        var lastError: Error?
        for attempt in 0..<2 {
            do {
                let data = try await perform(path: path, opts: opts, cred: cred,
                                             isLogin: isLogin, dropKeys: attempt > 0)
                // 风控 / 签名过期 → 丢密钥重试一次
                if let envelope = try? Self.decode(BiliResponse<IgnoreData>.self, from: data),
                   envelope.code == -352 || envelope.code == -403 {
                    if attempt == 0 {
                        wbiKeys = nil
                        continue
                    }
                    throw BiliError(code: envelope.code, text: envelope.message)
                }
                if opts.method == "GET", opts.cacheSeconds > 0 {
                    cache[cacheKey] = CacheEntry(
                        data: data, expire: Date().addingTimeInterval(opts.cacheSeconds)
                    )
                }
                return data
            } catch let e as BiliError {
                throw e
            } catch {
                lastError = error
                if attempt == 0 { continue }   // 网络抖动重试一次
            }
        }
        throw lastError ?? BiliError(code: -1, text: "请求失败")
    }

    private struct IgnoreData: Decodable {}

    private func perform(
        path: String, opts: Options, cred: Credential?, isLogin: Bool, dropKeys: Bool
    ) async throws -> Data {
        var params = opts.params

        if opts.wbi {
            if dropKeys { wbiKeys = nil }
            let keys = try await freshWbiKeys(cred: cred)
            params.merge(DeviceIdentity.sharedRiskParams(isLogin: isLogin)) { _, new in new }
            // sign 会返回完整 query（含原始值 + w_rid + wts），
            // 这里手工拼 URL 以精确控制编码
            let signed = WBI.sign(params: params, keys: keys)
            let sep = path.contains("?") ? "&" : "?"
            return try await send(
                urlString: opts.base + path + sep + signed,
                opts: opts, cred: cred
            )
        }

        var comps = URLComponents(string: opts.base + path)
        if !params.isEmpty {
            comps?.queryItems = params.map { URLQueryItem(name: $0.key, value: $0.value) }
        }
        let urlString = comps?.url?.absoluteString ?? (opts.base + path)
        return try await send(urlString: urlString, opts: opts, cred: cred)
    }

    private func send(urlString: String, opts: Options, cred: Credential?) async throws -> Data {
        guard let url = URL(string: urlString) else {
            throw BiliError(code: -1, text: "无效 URL")
        }
        var req = URLRequest(url: url, timeoutInterval: 15)
        req.httpMethod = opts.method
        req.setValue(API.ua, forHTTPHeaderField: "User-Agent")
        req.setValue(opts.referer, forHTTPHeaderField: "Referer")
        req.setValue(API.origin, forHTTPHeaderField: "Origin")
        req.setValue("application/json, text/plain, */*", forHTTPHeaderField: "Accept")
        req.setValue("zh-CN,zh;q=0.9", forHTTPHeaderField: "Accept-Language")
        let cookie = await DeviceIdentity.shared.fullCookieHeader(cred: cred)
        req.setValue(cookie, forHTTPHeaderField: "Cookie")
        for (k, v) in opts.extraHeaders { req.setValue(v, forHTTPHeaderField: k) }

        if let form = opts.form {
            var c = URLComponents()
            c.queryItems = form.map { URLQueryItem(name: $0.key, value: $0.value) }
            req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            req.httpBody = c.query?.data(using: .utf8)
        }

        let (data, response) = try await session.data(for: req)
        guard let http = response as? HTTPURLResponse else {
            throw BiliError(code: -1, text: "无 HTTP 响应")
        }
        // 412 / 403 常见于风控，把状态码带回去方便上层提示
        guard (200...299).contains(http.statusCode) else {
            throw BiliError(code: http.statusCode == 412 ? 412 : -http.statusCode,
                            text: "HTTP \(http.statusCode)")
        }
        return data
    }

    // MARK: - WBI 密钥

    private func freshWbiKeys(cred: Credential?) async throws -> WbiKeys {
        if let k = wbiKeys, Date().timeIntervalSince(wbiFetchedAt) < keysTTL { return k }

        guard let url = URL(string: API.base + API.nav) else {
            throw BiliError(code: -1, text: "nav URL 无效")
        }
        var req = URLRequest(url: url, timeoutInterval: 10)
        req.setValue(API.ua, forHTTPHeaderField: "User-Agent")
        req.setValue(API.referer, forHTTPHeaderField: "Referer")
        let cookie = await DeviceIdentity.shared.fullCookieHeader(cred: cred)
        req.setValue(cookie, forHTTPHeaderField: "Cookie")

        let (data, _) = try await session.data(for: req)
        // 这里不能用 BiliResponse 泛型（data 结构复杂），直接取字段
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let d = json["data"] as? [String: Any],
              let wbi = d["wbi_img"] as? [String: Any],
              let img = wbi["img_url"] as? String,
              let sub = wbi["sub_url"] as? String else {
            throw BiliError(code: -1, text: "无法获取 WBI 密钥（检查网络或稍后重试）")
        }
        let keys = WBI.parseKeys(imgURL: img, subURL: sub)
        guard !keys.imgKey.isEmpty, !keys.subKey.isEmpty else {
            throw BiliError(code: -1, text: "WBI 密钥为空")
        }
        wbiKeys = keys
        wbiFetchedAt = Date()
        return keys
    }

    func dropWbiKeys() { wbiKeys = nil }
    func clearCache() { cache.removeAll() }

    private func cacheKeyFor(path: String, opts: Options, isLogin: Bool) -> String {
        let sorted = opts.params.sorted { $0.key < $1.key }
            .map { "\($0.key)=\($0.value)" }.joined(separator: "&")
        return "\(opts.method):\(path):\(sorted):login=\(isLogin)"
    }
}

// MARK: - 便捷调用

extension BiliClient {
    func get<T: Decodable>(
        _ path: String, as type: T.Type, params: [String: String] = [:],
        wbi: Bool = false, cred: Credential? = nil, cache: TimeInterval = 0
    ) async throws -> T? {
        var o = Options(params: params, wbi: wbi, cred: cred, cacheSeconds: cache)
        o.base = API.base
        let data = try await request(path: path, o)
        return try Self.unwrap(type, from: data)
    }
}

/// 同步可读的风控常量（无需 await，避免 actor  hops）
extension DeviceIdentity {
    nonisolated static func sharedRiskParams(isLogin: Bool) -> [String: String] {
        if isLogin { return ["dm_img_switch": "0"] }
        return [
            "dm_img_list": "[]",
            "dm_img_str": "V2ViR0wgMS4wIChPcGVuR0wgRVMgMi4wIENocm9taXVtKQ",
            "dm_cover_img_str": "QU5HTEUgKEludGVsLCBJbnRlbChSKSBVSEQgR3JhcGhpY3MgNjMwICgweDAwMDAzRTk4KSBEaXJlY3QzRDExIHZzXzVfMCBwc181XzAsIEQzRDExKUdvb2dsZSBJbmMuIChJbnRlbC",
            "dm_img_inter": "{\"ds\":[],\"wh\":[2332,-136,36],\"of\":[130,260,130]}",
        ]
    }
}
