import SwiftUI
import UIKit

/// 基于 CATextLayer + CADisplayLink 的弹幕层。
/// 相比 SwiftUI TimelineView 逐帧重绘，这种方式只移动 layer，滚动大量弹幕也不掉帧。
struct DanmakuLayer: UIViewRepresentable {
    let items: [DanmakuItem]
    let currentTime: TimeInterval
    let enabled: Bool
    let opacity: Double
    let fontSize: Double
    let area: Double

    func makeUIView(context: Context) -> DanmakuCanvasView {
        let v = DanmakuCanvasView()
        v.backgroundColor = .clear
        v.isUserInteractionEnabled = false
        return v
    }

    func updateUIView(_ view: DanmakuCanvasView, context: Context) {
        view.items = items
        view.enabled = enabled
        view.opacityValue = CGFloat(opacity)
        view.fontSizeValue = CGFloat(fontSize)
        view.areaValue = CGFloat(area)
        view.updateTime(currentTime)
        view.isHidden = !enabled
        if enabled { view.start() } else { view.stop() }
        view.setNeedsLayout()
    }

    static func dismantleUIView(_ view: DanmakuCanvasView, coordinator: ()) {
        view.stop()
    }
}

final class DanmakuCanvasView: UIView {
    var items: [DanmakuItem] = []
    var enabled = true
    var opacityValue: CGFloat = 0.85
    var fontSizeValue: CGFloat = 16
    var areaValue: CGFloat = 0.75

    private var displayLink: CADisplayLink?
    private var lastTimestamp: CFTimeInterval = 0
    private var spawned = Set<UUID>()
    private var lastTime: TimeInterval = 0
    private var lane = 0

    private struct Active {
        let layer: CATextLayer
        let speed: CGFloat
    }
    private var active: [Active] = []

    func start() {
        guard displayLink == nil else { return }
        let link = CADisplayLink(target: self, selector: #selector(tick(_:)))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    func stop() {
        displayLink?.invalidate()
        displayLink = nil
        lastTimestamp = 0
    }

    /// 检测 seek：倒退或跳跃超过 2 秒时重建弹幕池
    func updateTime(_ time: TimeInterval) {
        if time < lastTime - 0.5 || time - lastTime > 2.0 {
            clear()
        }
        lastTime = time
    }

    private func clear() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for a in active { a.layer.removeFromSuperlayer() }
        CATransaction.commit()
        active.removeAll()
        spawned.removeAll()
    }

    @objc private func tick(_ link: CADisplayLink) {
        let now = link.timestamp
        let dt = lastTimestamp == 0 ? 0 : min(now - lastTimestamp, 0.1)
        lastTimestamp = now
        guard enabled, bounds.width > 10, bounds.height > 10 else { return }

        // 1) 生成到点弹幕（限制每帧数量，避免 seek 后瞬间炸屏）
        var budget = 6
        for item in items where budget > 0 && !spawned.contains(item.id) {
            if item.time <= lastTime + 0.25, item.time >= lastTime - 1.5 {
                spawn(item)
                spawned.insert(item.id)
                budget -= 1
            }
        }

        // 2) 推进已有弹幕
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        var i = active.count - 1
        while i >= 0 {
            let a = active[i]
            var pos = a.layer.position
            pos.x -= a.speed * CGFloat(dt)
            a.layer.position = pos
            if pos.x + a.layer.bounds.width < -20 {
                a.layer.removeFromSuperlayer()
                active.remove(at: i)
            }
            i -= 1
        }
        CATransaction.commit()
    }

    private func spawn(_ item: DanmakuItem) {
        let text = item.text as NSString
        let font = UIFont.systemFont(ofSize: fontSizeValue, weight: .medium)
        let size = text.size(withAttributes: [.font: font])

        let layer = CATextLayer()
        layer.string = item.text
        layer.font = font
        layer.fontSize = fontSizeValue
        layer.foregroundColor = UIColor.fromBili(item.color).cgColor
        layer.alignmentMode = .left
        layer.contentsScale = UIScreen.main.scale
        layer.opacity = Float(opacityValue)
        layer.bounds = CGRect(x: 0, y: 0, width: size.width + 4, height: size.height + 4)
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.6
        layer.shadowRadius = 1
        layer.shadowOffset = .zero

        let maxHeight = bounds.height * areaValue
        let laneHeight = fontSizeValue + 8
        let laneCount = max(1, Int(maxHeight / laneHeight))
        let track = lane % laneCount
        lane += 1
        let y = laneHeight * (CGFloat(track) + 0.5)

        let isFixed = item.mode == 4 || item.mode == 5
        if isFixed {
            layer.position = CGPoint(x: bounds.width / 2, y: item.mode == 5 ? y : maxHeight - y)
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            layer.opacity = Float(opacityValue)
            self.layer.addSublayer(layer)
            CATransaction.commit()
            // 固定弹幕 4 秒后移除
            DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self, weak layer] in
                guard let layer else { return }
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                layer.removeFromSuperlayer()
                CATransaction.commit()
                if let idx = self?.active.firstIndex(where: { $0.layer === layer }) {
                    self?.active.remove(at: idx)
                }
            }
            active.append(Active(layer: layer, speed: 0))
        } else {
            layer.position = CGPoint(x: bounds.width + size.width / 2, y: y)
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            self.layer.addSublayer(layer)
            CATransaction.commit()
            let speed = (bounds.width + size.width) / 8.0
            active.append(Active(layer: layer, speed: speed))
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        // 尺寸变化（旋屏 / 全屏）时清理旧弹幕，避免位置错乱
        clear()
    }
}

extension UIColor {
    /// B 站弹幕颜色是十进制 RGB（16777215 = 白）
    static func fromBili(_ value: UInt32) -> UIColor {
        let r = CGFloat((value >> 16) & 0xff) / 255
        let g = CGFloat((value >> 8) & 0xff) / 255
        let b = CGFloat(value & 0xff) / 255
        return UIColor(red: r, green: g, blue: b, alpha: 1)
    }
}
