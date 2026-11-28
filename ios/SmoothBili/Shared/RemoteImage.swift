import SwiftUI
import UIKit

/// B 站图床校验 Referer，必须自己带请求头下载；
/// 用系统 URLCache + NSCache 双层缓存，列表滚动不重复请求。
final class ImageCache {
    static let shared = ImageCache()
    private let cache = NSCache<NSURL, UIImage>()
    private init() {
        cache.countLimit = 300
        cache.totalCostLimit = 60 * 1024 * 1024
    }
    func get(_ url: URL) -> UIImage? { cache.object(forKey: url as NSURL) }
    func set(_ image: UIImage, for url: URL) {
        cache.setObject(image, forKey: url as NSURL,
                        cost: Int(image.size.width * image.size.height * 4))
    }
    func clear() { cache.removeAllObjects() }
}

struct RemoteImage: View {
    let url: URL?
    let contentMode: ContentMode
    let placeholder: AnyView

    @State private var image: UIImage?

    /// 默认占位（无自定义时），不依赖泛型推断
    init(url: URL?, contentMode: ContentMode = .fill) {
        self.url = url
        self.contentMode = contentMode
        self.placeholder = AnyView(Rectangle().fill(Color.gray.opacity(0.15)))
    }

    /// 自定义占位（头像用圆形等）
    init<P: View>(
        url: URL?,
        contentMode: ContentMode = .fill,
        @ViewBuilder placeholder: () -> P
    ) {
        self.url = url
        self.contentMode = contentMode
        self.placeholder = AnyView(placeholder())
    }

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
            } else {
                placeholder
            }
        }
        .task(id: url) {
            await load()
        }
        .onChange(of: url) { _, _ in image = nil }
    }

    private func load() async {
        guard let url else { image = nil; return }
        if let cached = ImageCache.shared.get(url) {
            image = cached
            return
        }
        var req = URLRequest(url: url, timeoutInterval: 12)
        req.setValue(API.ua, forHTTPHeaderField: "User-Agent")
        req.setValue(API.referer, forHTTPHeaderField: "Referer")
        req.setValue("image/webp,image/*,*/*;q=0.8", forHTTPHeaderField: "Accept")
        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            guard (response as? HTTPURLResponse)?.statusCode == 200,
                  let img = UIImage(data: data) else { return }
            ImageCache.shared.set(img, for: url)
            if self.url == url { image = img }
        } catch { /* 保留占位 */ }
    }
}

/// 圆角封面快捷封装
struct CoverImage: View {
    let url: URL?
    let aspect: CGFloat
    let duration: Int

    init(url: URL?, aspect: CGFloat = 16 / 9, duration: Int = 0) {
        self.url = url
        self.aspect = aspect
        self.duration = duration
    }

    var body: some View {
        RemoteImage(url: url) {
            ZStack {
                Rectangle().fill(Color.gray.opacity(0.12))
                Image(systemName: "play.rectangle")
                    .foregroundStyle(.tertiary)
            }
        }
        .aspectRatio(aspect, contentMode: .fill)
        .clipped()
        .overlay(alignment: .bottomTrailing) {
            if duration > 0 {
                Text(Format.duration(duration))
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(.black.opacity(0.65), in: RoundedRectangle(cornerRadius: 4))
                    .padding(6)
            }
        }
    }
}
