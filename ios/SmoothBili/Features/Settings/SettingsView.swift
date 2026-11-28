import SwiftUI
import Foundation

struct SettingsView: View {
    @AppStorage("smoothbili.appearance") private var appearance = 0
    @AppStorage("smoothbili.quality") private var quality = 64
    @AppStorage("smoothbili.danmaku.enabled") private var danmakuEnabled = true
    @AppStorage("smoothbili.danmaku.opacity") private var danmakuOpacity = 0.85
    @AppStorage("smoothbili.danmaku.fontSize") private var danmakuFontSize = 16.0
    @AppStorage("smoothbili.danmaku.area") private var danmakuArea = 0.75
    @AppStorage("smoothbili.autoplay") private var autoplay = true
    @AppStorage("smoothbili.rate") private var playbackRate = 1.0

    @State private var cacheCleared = false

    private let qualities = [16, 32, 64, 80, 112, 116]

    var body: some View {
        Form {
            Section("外观") {
                Picker("主题", selection: $appearance) {
                    Text("跟随系统").tag(0)
                    Text("浅色").tag(1)
                    Text("深色").tag(2)
                }
            }

            Section("播放") {
                Picker("默认清晰度", selection: $quality) {
                    ForEach(qualities, id: \.self) { q in
                        Text(Format.quality(q)).tag(q)
                    }
                }
                Picker("默认倍速", selection: $playbackRate) {
                    Text("0.75×").tag(0.75)
                    Text("1.0×").tag(1.0)
                    Text("1.25×").tag(1.25)
                    Text("1.5×").tag(1.5)
                    Text("2.0×").tag(2.0)
                }
                Toggle("进入详情页自动播放", isOn: $autoplay)
                Text("未登录账号最高 480P，登录后最高 1080P，大会员可解锁 1080P+ / 4K。"
                     + "画质上限由 B 站账号决定，App 不做限制。")
                    .font(.caption)
                    .foregroundStyle(Theme.textDim)
            }

            Section("弹幕") {
                Toggle("显示弹幕", isOn: $danmakuEnabled)
                if danmakuEnabled {
                    HStack {
                        Text("不透明度")
                        Slider(value: $danmakuOpacity, in: 0.2...1.0)
                        Text("\(Int(danmakuOpacity * 100))%")
                            .font(.caption.monospacedDigit())
                            .frame(width: 42, alignment: .trailing)
                    }
                    HStack {
                        Text("字号")
                        Slider(value: $danmakuFontSize, in: 12...28, step: 1)
                        Text("\(Int(danmakuFontSize))")
                            .font(.caption.monospacedDigit())
                            .frame(width: 42, alignment: .trailing)
                    }
                    HStack {
                        Text("显示区域")
                        Slider(value: $danmakuArea, in: 0.25...1.0)
                        Text("\(Int(danmakuArea * 100))%")
                            .font(.caption.monospacedDigit())
                            .frame(width: 42, alignment: .trailing)
                    }
                }
            }

            Section("存储") {
                Button {
                    ImageCache.shared.clear()
                    URLCache.shared.removeAllCachedResponses()
                    Task { await BiliClient.shared.clearCache() }
                    cacheCleared = true
                } label: {
                    HStack {
                        Text("清除图片与接口缓存")
                        Spacer()
                        if cacheCleared { Image(systemName: "checkmark") }
                    }
                }
            }

            Section {
                LabeledContent("版本",
                    value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0")
                LabeledContent("网络", value: "直连 B 站，无中转服务器")
            }
        }
        .navigationTitle("设置")
    }
}
