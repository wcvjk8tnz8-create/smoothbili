import SwiftUI
import UIKit
import CoreImage

struct LoginView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var credentials: CredentialStore

    @State private var tab = 0
    @State private var qrImage: UIImage?
    @State private var qrKey = ""
    @State private var status = "正在获取二维码…"
    @State private var isError = false
    @State private var pollTask: Task<Void, Never>?
    @State private var cookieText = ""
    @State private var busy = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Picker("", selection: $tab) {
                    Text("扫码登录").tag(0)
                    Text("粘贴 Cookie").tag(1)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .onChange(of: tab) { _, newValue in
                    stopPolling()
                    if newValue == 0 { startQR() }
                }

                if tab == 0 {
                    qrSection
                } else {
                    cookieSection
                }

                Spacer(minLength: 0)

                Text("凭据经 AES-GCM 之外的系统 Keychain 加密，只存本机；"
                     + "不上传、不共享。登录仅用于解锁更高画质与个人数据。")
                    .font(.caption2)
                    .foregroundStyle(Theme.textFaint)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 28)
                    .padding(.bottom)
            }
            .navigationTitle("登录 B 站")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("关闭") { dismiss() }
                }
            }
            .onAppear { startQR() }
            .onDisappear { stopPolling() }
        }
    }

    // MARK: 扫码

    private var qrSection: some View {
        VStack(spacing: 16) {
            ZStack {
                RoundedRectangle(cornerRadius: 14)
                    .fill(Color.white)
                    .frame(width: 220, height: 220)
                    .shadow(radius: 6)
                if let qrImage {
                    Image(uiImage: qrImage)
                        .interpolation(.none)
                        .resizable()
                        .frame(width: 200, height: 200)
                } else {
                    ProgressView()
                }
            }

            Text(status)
                .font(.subheadline)
                .foregroundStyle(isError ? .red : Theme.textDim)
                .multilineTextAlignment(.center)
                .padding(.horizontal)

            if isError || status.contains("失效") {
                Button {
                    startQR()
                } label: {
                    Label("刷新二维码", systemImage: "arrow.clockwise")
                }
                .buttonStyle(.bordered)
            }

            Text("打开 B 站 App → 左上角头像 → 扫一扫")
                .font(.caption)
                .foregroundStyle(Theme.textFaint)
        }
        .padding(.top, 8)
    }

    @MainActor
    private func startQR() {
        stopPolling()
        qrImage = nil
        isError = false
        status = "正在获取二维码…"
        Task {
            do {
                let g = try await BiliService.qrcodeGenerate()
                guard !g.urlString.isEmpty, !g.key.isEmpty else {
                    throw BiliError(code: -1, text: "二维码数据为空")
                }
                qrKey = g.key
                qrImage = Self.makeQRCode(g.urlString)
                status = "请用 B 站 App 扫码"
                startPolling(key: g.key)
            } catch let e {
                isError = true
                status = e.localizedDescription
            }
        }
    }

    @MainActor
    private func startPolling(key: String) {
        pollTask = Task {
            for _ in 0..<120 {
                if Task.isCancelled { return }
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                if Task.isCancelled { return }
                do {
                    guard let p = try await BiliService.qrcodePoll(key: key) else { continue }
                    switch p.bizCode {
                    case 86038:
                        await MainActor.run { isError = true; status = "二维码已失效，请刷新" }
                        return
                    case 86090:
                        await MainActor.run { status = "已扫码，请在手机上确认" }
                    case 86039:
                        await MainActor.run { status = "等待扫码…" }
                    case 0:
                        await handleSuccess(p.callbackCookies, refresh: p.refresh)
                        return
                    default:
                        await MainActor.run { status = p.bizMessage }
                    }
                } catch {
                    // 网络抖动继续轮询
                }
            }
            await MainActor.run { isError = true; status = "二维码超时，请刷新" }
        }
    }

    @MainActor
    private func stopPolling() {
        pollTask?.cancel()
        pollTask = nil
    }

    // MARK: Cookie 导入

    private var cookieSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("在电脑浏览器登录 bilibili.com → F12 → Network → 复制请求头里的整行 Cookie，粘贴到下面。"
                 + "需要包含 SESSDATA、bili_jct、DedeUserID 三项。")
                .font(.caption)
                .foregroundStyle(Theme.textDim)

            TextEditor(text: $cookieText)
                .font(.system(size: 12, design: .monospaced))
                .frame(height: 150)
                .padding(8)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(.quaternary))

            if isError {
                Text(status).font(.caption).foregroundStyle(.red)
            }

            Button {
                importCookie()
            } label: {
                HStack {
                    if busy { ProgressView().scaleEffect(0.8) }
                    Text("导入并登录")
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(busy || cookieText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .padding(.horizontal)
    }

    @MainActor
    private func importCookie() {
        busy = true
        isError = false
        let parsed = Self.parse(cookieText)
        guard !(parsed["SESSDATA"] ?? "").isEmpty,
              !(parsed["DedeUserID"] ?? "").isEmpty else {
            busy = false
            isError = true
            status = "缺少 SESSDATA 或 DedeUserID，请检查粘贴内容"
            return
        }
        Task {
            await finalize(parsed, refresh: "")
            await MainActor.run { busy = false }
        }
    }

    // MARK: 收尾

    @MainActor
    private func handleSuccess(_ cookies: [String: String], refresh: String) async {
        guard !(cookies["SESSDATA"] ?? "").isEmpty,
              !(cookies["DedeUserID"] ?? "").isEmpty else {
            isError = true
            status = "登录成功但未取到 Cookie，请重试或改用粘贴 Cookie"
            return
        }
        await finalize(cookies, refresh: refresh)
        status = "登录成功"
        dismiss()
    }

    @MainActor
    private func finalize(_ cookies: [String: String], refresh: String) async {
        var c = Credential()
        c.sessdata = cookies["SESSDATA"] ?? ""
        c.biliJct = cookies["bili_jct"] ?? ""
        c.dedeUserID = cookies["DedeUserID"] ?? ""
        c.dedeUserIDCkMd5 = cookies["DedeUserID__ckMd5"] ?? ""
        c.refreshToken = refresh
        credentials.save(c)

        // 补全昵称 / 头像 / mid（mid 用于收藏夹、空间等接口）
        if let info = try? await BiliService.myInfo() {
            var updated = c
            updated.uname = info.name.string
            updated.face = info.face.string
            updated.mid = info.mid.int
            if updated.mid == 0 { updated.mid = Int(c.dedeUserID) ?? 0 }
            credentials.save(updated)
        } else {
            var updated = c
            updated.mid = Int(c.dedeUserID) ?? 0
            credentials.save(updated)
        }
    }

    // MARK: 工具

    static func makeQRCode(_ text: String) -> UIImage? {
        guard let filter = CIFilter(name: "CIQRCodeGenerator") else { return nil }
        filter.setValue(Data(text.utf8), forKey: "inputMessage")
        filter.setValue("H", forKey: "inputCorrectionLevel")
        guard let ci = filter.outputImage else { return nil }
        let scaled = ci.transformed(by: CGAffineTransform(scaleX: 12, y: 12))
        let context = CIContext()
        guard let cg = context.createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cg)
    }

    static func parse(_ text: String) -> [String: String] {
        var out: [String: String] = [:]
        let normalized = text
            .replacingOccurrences(of: "\n", with: "; ")
            .replacingOccurrences(of: "\r", with: "")
            .replacingOccurrences(of: "\"", with: "")
        for seg in normalized.split(separator: ";") {
            let pair = seg.split(separator: "=", maxSplits: 1)
            guard pair.count == 2 else { continue }
            let k = String(pair[0]).trimmingCharacters(in: .whitespaces)
            let v = String(pair[1]).trimmingCharacters(in: .whitespaces)
            if !k.isEmpty { out[k] = v }
        }
        return out
    }
}
