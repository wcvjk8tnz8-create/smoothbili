import SwiftUI

struct SponsorView: View {
    @State private var copied = false

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                VStack(spacing: 8) {
                    Image(systemName: "heart.fill")
                        .font(.system(size: 40))
                        .foregroundStyle(.pink)
                    Text("请开发者喝杯咖啡")
                        .font(.title3.bold())
                    Text("SmoothBili 永久免费、无广告、非盈利。\n赞助不解锁任何特权，只用于覆盖开发成本。")
                        .font(.subheadline)
                        .foregroundStyle(Theme.textDim)
                        .multilineTextAlignment(.center)
                }
                .padding(.top)

                VStack(spacing: 12) {
                    Text("AlipayHK 扫码")
                        .font(.headline)
                    Image("AlipayHK")
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: 260)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(.quaternary))
                        .shadow(radius: 4)
                    Text("长按图片可保存到相册")
                        .font(.caption2)
                        .foregroundStyle(Theme.textFaint)
                }
                .padding()
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 16))
                .padding(.horizontal)

                VStack(alignment: .leading, spacing: 12) {
                    Text("成本明细")
                        .font(.headline)
                    costRow("域名", "约 ¥90 / 年")
                    costRow("服务器", "¥0（本项目为原生 App，无需服务器）")
                    costRow("Apple 开发者账号", "¥0（使用免费签名侧载）")
                    costRow("开发与维护", "用爱发电 ☕")
                    Divider()
                    Text("也可以点个 Star、提 Issue、分享给朋友 —— 这些同样是支持。")
                        .font(.caption)
                        .foregroundStyle(Theme.textDim)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 16))
                .padding(.horizontal)

                Text("本项目不接受任何形式的商业合作与广告投放。")
                    .font(.caption2)
                    .foregroundStyle(Theme.textFaint)
                    .padding(.bottom)
            }
        }
        .navigationTitle("赞助开发者")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func costRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title).font(.subheadline)
            Spacer()
            Text(value)
                .font(.subheadline)
                .foregroundStyle(Theme.textDim)
                .multilineTextAlignment(.trailing)
        }
    }
}
