import Foundation

// MARK: - 算法自检
//
// 这份测试**不需要 Xcode 工程、不需要模拟器**，只依赖 Foundation：
//   swiftc -O -o /tmp/at MD5.swift WBI.swift AlgorithmTests.swift && /tmp/at
//
// 用 @main 入口而不是顶层代码：swiftc 编译多个文件时，
// 顶层可执行代码只允许出现在 main.swift 里，@main 则不受文件名限制。
//
// 期望值由一份独立的 Python 实现（按 bilibili-API-collect 规范重写）算出，
// 属于跨语言对拍，能抓出编码、排序、字符过滤、字节序等字节级错误。
// MD5 前两组是 RFC 1321 标准测试向量。

@main
struct AlgorithmTests {
    static func main() {
        var failures: [String] = []
        var passed = 0

        func check(_ name: String, _ actual: String, _ expected: String) {
            if actual == expected {
                passed += 1
                print("  ✓ \(name)")
            } else {
                failures.append("\(name): 期望 \(expected)，实际 \(actual)")
                print("  ✗ \(name)\n      期望 \(expected)\n      实际 \(actual)")
            }
        }

        func parameter(_ name: String, in query: String) -> String? {
            for seg in query.split(separator: "&") {
                let pair = seg.split(separator: "=", maxSplits: 1)
                if pair.count == 2, String(pair[0]) == name {
                    return String(pair[1])
                }
            }
            return nil
        }

        print("SmoothBili 算法自检")
        print("────────────────────────────────")

        // 1) MD5（RFC 1321 标准向量 + 中文）
        print("MD5")
        check("空串", MD5.hex(""), "d41d8cd98f00b204e9800998ecf8427e")
        check("abc", MD5.hex("abc"), "900150983cd24fb0d6963f7d28e17f72")
        check("smoothbili", MD5.hex("smoothbili"), "789a03ea9450f336e1fa2525cb63c101")
        check("中文 UTF-8", MD5.hex("哔哩滑滑"), "e000304c113195e8f3ead41d0ba37292")
        check("Data 入口", MD5.hex(Data("abc".utf8)), "900150983cd24fb0d6963f7d28e17f72")

        // 2) WBI 密钥重排（官方示例）
        print("WBI 密钥")
        let keys = WBI.parseKeys(
            imgURL: "https://i0.hdslb.com/bfs/wbi/7cd084941338484aae1ad9425b84077c.png",
            subURL: "https://i0.hdslb.com/bfs/wbi/4932caff0ff746eab6f01bf08b70ac.png"
        )
        check("imgKey", keys.imgKey, "7cd084941338484aae1ad9425b84077c")
        check("subKey", keys.subKey, "4932caff0ff746eab6f01bf08b70ac")
        check("mixinKey", WBI.mixinKey(keys), "ea1db124af3c7062474693fa704f4ff8")

        // 3) encodeComponent 必须对齐 JS encodeURIComponent（含中文与保留字）
        print("百分号编码")
        check("中文", WBI.encodeComponent("哔哩滑滑"),
              "%E5%93%94%E5%93%A9%E6%BB%91%E6%BB%91")
        check("保留 -_.~", WBI.encodeComponent("a-_.~b"), "a-_.~b")
        check("空格与符号", WBI.encodeComponent("a b&c=d"), "a%20b%26c%3Dd")
        check("斜杠也要编码", WBI.encodeComponent("a/b?c"), "a%2Fb%3Fc")

        // 4) 签名：官方示例参数集
        print("WBI 签名")
        let official = WBI.sign(
            params: ["foo": "one", "bar": "two", "baz": "three"],
            keys: keys, wts: 1_702_204_169
        )
        check("官方示例 w_rid", parameter("w_rid", in: official) ?? "(缺失)",
              "d326d0a33d1df2c1f47b8f1158f0d30d")
        check("官方示例 wts", parameter("wts", in: official) ?? "(缺失)", "1702204169")
        check("原始参数不被过滤", parameter("foo", in: official) ?? "(缺失)", "one")

        // 5) 签名：中文 + !'()* 过滤 + 特殊字符（最容易写错的一组）
        let tricky = WBI.sign(
            params: ["q": "哔哩滑滑!'()* 测试", "x": "a b&c=d"],
            keys: keys, wts: 1_700_000_000
        )
        check("中文特殊字符 w_rid", parameter("w_rid", in: tricky) ?? "(缺失)",
              "042e25e3e65aa49d4b2e6c0b1143f9ec")
        // 返回给请求的是原始值（不做 !'()* 过滤），只检查它确实带上了中文内容
        let trickyQ = parameter("q", in: tricky) ?? ""
        check("中文参数已回传",
              trickyQ.contains("%E5%93%94%E5%93%A9%E6%BB%91%E6%BB%91") ? "yes" : "no",
              "yes")

        // 6) 空值参数应被跳过
        let withEmpty = WBI.sign(
            params: ["keep": "1", "skip": ""], keys: keys, wts: 1_700_000_000
        )
        check("空值被跳过", parameter("skip", in: withEmpty) ?? "已跳过", "已跳过")
        check("非空值保留", parameter("keep", in: withEmpty) ?? "(缺失)", "1")

        print("────────────────────────────────")
        if failures.isEmpty {
            print("全部通过：\(passed) 项")
            exit(0)
        } else {
            print("失败 \(failures.count) 项 / 通过 \(passed) 项")
            for f in failures { print("  • \(f)") }
            exit(1)
        }
    }
}
