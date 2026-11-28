import SwiftUI
import Foundation

enum Theme {
    static let accent = Color("AccentColor")
    static let bg = Color(uiColor: .systemGroupedBackground)
    static let card = Color(uiColor: .secondarySystemGroupedBackground)
    static let textDim = Color(uiColor: .secondaryLabel)
    static let textFaint = Color(uiColor: .tertiaryLabel)

    static let appName = "SmoothBili"
    static let appNameCN = "哔哩滑滑"
}

enum Format {
    static func count(_ n: Int) -> String {
        if n >= 100_000_000 { return String(format: "%.1f亿", Double(n) / 1e8) }
        if n >= 10_000 { return String(format: "%.1f万", Double(n) / 1e4) }
        return "\(n)"
    }

    static func duration(_ seconds: Int) -> String {
        guard seconds > 0 else { return "--:--" }
        let h = seconds / 3600
        let m = (seconds % 3600) / 60
        let s = seconds % 60
        if h > 0 { return String(format: "%d:%02d:%02d", h, m, s) }
        return String(format: "%02d:%02d", m, s)
    }

    static func relative(_ timestamp: Int) -> String {
        guard timestamp > 0 else { return "" }
        let d = Date().timeIntervalSince1970 - Double(timestamp)
        if d < 3600 { return "\(max(1, Int(d / 60))) 分钟前" }
        if d < 86400 { return "\(Int(d / 3600)) 小时前" }
        if d < 86400 * 7 { return "\(Int(d / 86400)) 天前" }
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date(timeIntervalSince1970: Double(timestamp)))
    }

    static func quality(_ qn: Int) -> String {
        switch qn {
        case 16: return "360P"
        case 32: return "480P"
        case 64: return "720P"
        case 80: return "1080P"
        case 112: return "1080P+"
        case 116: return "4K"
        case 120: return "HDR"
        case 125: return "杜比视界"
        default: return "\(qn)P"
        }
    }
}
