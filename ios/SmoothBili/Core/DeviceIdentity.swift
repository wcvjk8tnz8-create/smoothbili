import Foundation
import CryptoKit

/// 设备身份：buvid3 / buvid4 / b_nut / bili_ticket / dm_img
///
/// 与 Web 版 `bilibase.ts` 完全对齐的四层风控，但原生 App 有一个天然优势：
/// 这些指纹由**同一台设备**稳定持有，不存在 Serverless 多实例导致 buvid 漂移的问题。
actor DeviceIdentity {
    static let shared = DeviceIdentity()

    private static let ticketKey = "XgwSnGZ1p"   // B 站 GenWebTicket 的固定 HMAC 密钥
    private let defaults = UserDefaults.standard

    private var buvid3: String = ""
    private var buvid4: String = ""
    private var ticket: String = ""
    private var ticketExpire: Date = .distantPast
    private var ticketTask: Task<String, Never>?
    private var fetchTask: Task<Void, Never>?

    /// 首次访问时确保设备指纹已就绪（含 ExClimbWuzhi 激活）
    func ensureReady() async {
        if !buvid3.isEmpty { return }
        if let existing = defaults.string(forKey: "smoothbili.buvid3"),
           !existing.isEmpty {
            buvid3 = existing
            buvid4 = defaults.string(forKey: "smoothbili.buvid4") ?? ""
        } else {
            await fetchFromServer()
        }
        await activateIfNeeded()
    }

    private func fetchFromServer() async {
        guard var comps = URLComponents(string: API.base + API.fingerSpi) else { return }
        comps.queryItems = nil
        guard let url = comps.url else { return }
        var req = URLRequest(url: url, timeoutInterval: 10)
        req.setValue(API.ua, forHTTPHeaderField: "User-Agent")
        req.setValue(API.referer, forHTTPHeaderField: "Referer")
        do {
            let (data, _) = try await URLSession.shared.data(for: req)
            if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let d = json["data"] as? [String: Any],
               let b3 = d["b_3"] as? String, !b3.isEmpty {
                buvid3 = b3
                buvid4 = d["b_4"] as? String ?? ""
                defaults.set(b3, forKey: "smoothbili.buvid3")
                defaults.set(buvid4, forKey: "smoothbili.buvid4")
                defaults.set(Date().timeIntervalSince1970, forKey: "smoothbili.buvidTimestamp")
                return
            }
        } catch { /* 走本地兜底 */ }

        // 本地生成（格式与 B 站一致：UUID + infoc）
        buvid3 = UUID().uuidString.uppercased() + "infoc"
        buvid4 = UUID().uuidString.uppercased()
        defaults.set(buvid3, forKey: "smoothbili.buvid3")
        defaults.set(buvid4, forKey: "smoothbili.buvid4")
    }

    /// buvid 必须激活一次才算有效设备指纹，否则 B 站会拒绝部分接口
    private func activateIfNeeded() async {
        guard !defaults.bool(forKey: "smoothbili.buvidActivated") else { return }
        defaults.set(true, forKey: "smoothbili.buvidActivated")  // 只尝试一次，失败不阻塞

        let payload: [String: Any] = [
            "3064": 1,
            "5062": String(Int(Date().timeIntervalSince1970 * 1000)),
            "03bf": "https%3A%2F%2Fwww.bilibili.com%2F",
            "39c8": "333.1007.fp.risk",
            "34f1": "",
            "d402": "",
            "654a": "",
            "6e7c": "1179x2556",
            "3c43": [
                "2673": 1, "5766": 24, "6527": 0, "7003": 1, "807e": 1,
                "b8ce": API.ua,
            ],
        ]
        guard let url = URL(string: API.base + API.gaiaExClimb),
              let body = try? JSONSerialization.data(withJSONObject: payload) else { return }
        var req = URLRequest(url: url, timeoutInterval: 8)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(API.ua, forHTTPHeaderField: "User-Agent")
        req.setValue(API.referer, forHTTPHeaderField: "Referer")
        req.setValue(API.origin, forHTTPHeaderField: "Origin")
        req.setValue(cookieHeader(), forHTTPHeaderField: "Cookie")
        req.httpBody = body
        _ = try? await URLSession.shared.data(for: req)
    }

    /// bili_ticket：JWT 设备票据，有效期约 3 天，非必需但能显著降低风控概率
    private func getTicket(cred: Credential?) async -> String {
        if !ticket.isEmpty, ticketExpire > Date() { return ticket }
        if let t = ticketTask { return await t.value }

        let task = Task<String, Never> { [weak self] in
            guard let self else { return "" }
            return await self.requestTicket(cred: cred)
        }
        ticketTask = task
        let result = await task.value
        ticketTask = nil
        return result
    }

    private func requestTicket(cred: Credential?) async -> String {
        let ts = Int(Date().timeIntervalSince1970)
        let key = SymmetricKey(data: Data(Self.ticketKey.utf8))
        let mac = HMAC<SHA256>.authenticationCode(
            for: Data("ts\(ts)".utf8), using: key
        )
        let hexsign = mac.map { String(format: "%02x", $0) }.joined()

        var form = URLComponents()
        form.queryItems = [
            URLQueryItem(name: "key_id", value: "ec02"),
            URLQueryItem(name: "hexsign", value: hexsign),
            URLQueryItem(name: "context[ts]", value: String(ts)),
            URLQueryItem(name: "csrf", value: cred?.biliJct ?? ""),
        ]
        guard let url = URL(string: API.base + API.genWebTicket) else { return "" }
        var req = URLRequest(url: url, timeoutInterval: 8)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.setValue(API.ua, forHTTPHeaderField: "User-Agent")
        req.setValue(API.referer, forHTTPHeaderField: "Referer")
        req.setValue(cookieHeader(cred: cred), forHTTPHeaderField: "Cookie")
        req.httpBody = form.query?.data(using: .utf8)

        do {
            let (data, _) = try await URLSession.shared.data(for: req)
            if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let d = json["data"] as? [String: Any],
               let t = d["ticket"] as? String, !t.isEmpty {
                let ttl = (d["ttl"] as? Int) ?? 259_200
                ticket = t
                ticketExpire = Date().addingTimeInterval(Double(ttl) - 60)
                return t
            }
        } catch { /* 非必需，静默降级 */ }
        return ""
    }

    /// 拼出所有设备 Cookie（不含登录态）
    func cookieHeader(cred: Credential? = nil) -> String {
        var parts: [String] = [
            "buvid3=\(buvid3)",
            "b_nut=\(Int(Date().timeIntervalSince1970))",
            "CURRENT_FNVAL=4048",
            "home_feed_column=5",
            "browser_resolution=1179-2556",
        ]
        if !buvid4.isEmpty { parts.append("buvid4=\(buvid4)") }
        if !ticket.isEmpty, ticketExpire > Date() { parts.append("bili_ticket=\(ticket)") }
        if let c = cred, c.isLogin {
            parts.append(c.cookieHeader)
        }
        return parts.joined(separator: "; ")
    }

    /// 同时触发一次 ticket 获取（并发去重），返回最终 Cookie 头
    func fullCookieHeader(cred: Credential?) async -> String {
        await ensureReady()
        _ = await getTicket(cred: cred)
        return cookieHeader(cred: cred)
    }

    /// dm_img 风控参数：B 站 wbi 网关缺失时 playurl 直接返 412。
    /// 服务端只校验存在性不验真，用公开常量即可（与 yt-dlp / Web 版一致）。
    func riskParams(isLogin: Bool) -> [String: String] {
        if isLogin { return ["dm_img_switch": "0"] }
        return [
            "dm_img_list": "[]",
            "dm_img_str": "V2ViR0wgMS4wIChPcGVuR0wgRVMgMi4wIENocm9taXVtKQ",
            "dm_cover_img_str": "QU5HTEUgKEludGVsLCBJbnRlbChSKSBVSEQgR3JhcGhpY3MgNjMwICgweDAwMDAzRTk4KSBEaXJlY3QzRDExIHZzXzVfMCBwc181XzAsIEQzRDExKUdvb2dsZSBJbmMuIChJbnRlbC",
            "dm_img_inter": "{\"ds\":[],\"wh\":[2332,-136,36],\"of\":[130,260,130]}",
        ]
    }
}
