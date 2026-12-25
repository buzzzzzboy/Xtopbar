import SwiftUI
import AppKit

/// 悬浮条 / 预览面板的背景。
///
/// 材质（用户在设置里选）：
///   1. `NSGlassEffectView`（液态玻璃，默认）—— 系统原生，会自动跟随
///      外观（浅色/深色）、「降低透明度」「增强对比度」等辅助功能开关，
///      也会跟系统设置里的 Liquid Glass 强度一起变。不需要自己写任何适配。
///   2. `NSVisualEffectView`（HUD 毛玻璃）。
///   3. 纯色层。
struct GlassBackdrop: NSViewRepresentable {
    var style: GlassStyle = .liquid
    var cornerRadius: CGFloat = 16
    /// 背景颜色（透明度 = 浓淡）。nil = 不上色。只有工作列和「背景執行」小方块会传
    var tint: NSColor?

    func makeNSView(context: Context) -> BackdropView {
        let view = BackdropView()
        view.frame = .zero
        view.vibrancyBlending = context.environment.isLookPreview ? .withinWindow : .behindWindow
        view.apply(style: style, radius: cornerRadius, tint: tint)
        return view
    }

    func updateNSView(_ nsView: BackdropView, context: Context) {
        nsView.apply(style: style, radius: cornerRadius, tint: tint)
    }
}

/// 材质容器：切换样式时只换子视图，不重建自己，避免闪一下。
final class BackdropView: NSView {

    /// 毛玻璃透出窗口后面，还是窗口里（设定页的预览）
    var vibrancyBlending: NSVisualEffectView.BlendingMode = .behindWindow

    private var installed: GlassStyle?
    private var radius: CGFloat = 16
    private var glass: NSGlassEffectView?
    private var vibrancy: NSVisualEffectView?
    private var solid: CALayer?
    /// 毛玻璃上面叠的一层颜色
    private var wash: CALayer?
    private var tint: NSColor?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
    }

    required init?(coder: NSCoder) { fatalError() }

    override func layout() {
        super.layout()
        // NSGlassEffectView 会自己管理内部层级，不强制 frame 也铺满的话
        // 在面板被 setFrame 拉伸后玻璃只覆盖一块小区域。
        glass?.frame = bounds
        vibrancy?.frame = bounds
        solid?.frame = bounds
        wash?.frame = bounds
    }

    func apply(style: GlassStyle, radius: CGFloat, tint: NSColor? = nil) {
        let wanted = style
        self.radius = radius

        if installed != wanted {
            teardown()
            self.tint = nil
            switch wanted {
            case .liquid:  installGlass()
            case .frosted: installVibrancy()
            case .solid:   installSolid()
            }
            installed = wanted
            TTLog("backdrop → \(wanted.rawValue)")
        }
        if self.tint != tint {
            self.tint = tint
            applyTint()
        }

        glass?.cornerRadius = radius
        vibrancy?.layer?.cornerRadius = radius
        solid?.cornerRadius = radius
        needsLayout = true
    }

    /// 纯色层存的是算好的颜色，深浅色一换要重算；玻璃和毛玻璃系统自己会跟
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        solid?.backgroundColor = solidColor
    }

    /// 三种材质各自的上色办法，浓淡都由颜色的透明度决定
    private func applyTint() {
        glass?.tintColor = tint
        wash?.removeFromSuperlayer()
        wash = nil
        if let vibrancy, let tint {
            let l = CALayer()
            l.backgroundColor = tint.cgColor
            l.frame = bounds
            vibrancy.layer?.addSublayer(l)
            wash = l
        }
        solid?.backgroundColor = solidColor
    }

    private var solidColor: CGColor {
        var color = NSColor.windowBackgroundColor.cgColor
        effectiveAppearance.performAsCurrentDrawingAppearance {
            let base = NSColor.windowBackgroundColor
            let mixed = tint.flatMap { base.blended(withFraction: $0.alphaComponent, of: $0.withAlphaComponent(1)) }
            color = (mixed ?? base).withAlphaComponent(0.94).cgColor
        }
        return color
    }

    // MARK: - 三种材质

    private func installGlass() {
        let view = NSGlassEffectView()
        view.style = .regular
        view.cornerRadius = radius
        view.frame = bounds
        view.autoresizingMask = [.width, .height]
        addSubview(view)
        glass = view
    }

    private func installVibrancy() {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = vibrancyBlending
        view.state = .followsWindowActiveState
        view.wantsLayer = true
        view.layer?.cornerRadius = radius
        view.layer?.masksToBounds = true
        view.frame = bounds
        view.autoresizingMask = [.width, .height]
        addSubview(view)
        vibrancy = view
    }

    private func installSolid() {
        let l = CALayer()
        l.backgroundColor = solidColor
        l.cornerRadius = radius
        l.cornerCurve = .continuous
        l.frame = bounds
        layer?.addSublayer(l)
        solid = l
    }

    private func teardown() {
        glass?.removeFromSuperview()
        vibrancy?.removeFromSuperview()
        solid?.removeFromSuperlayer()
        glass = nil
        vibrancy = nil
        solid = nil
        wash = nil
    }
}
