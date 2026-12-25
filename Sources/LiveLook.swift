import SwiftUI
import AppKit

/// 拖滑杆、拖把手期间的临时长相。
///
/// 不直接改 `Preferences`：它是一个大 ObservableObject，改它会让所有观察它的视图
/// （每条悬浮条、藏着的开始菜单、设定窗口）整个重算，外加每拍写一次 UserDefaults ——
/// 跟手的时候根本跟不上。拖动中只有工作列和预览观察这个小对象，松手再写回偏好。
@MainActor
final class LiveLook: ObservableObject {
    static let shared = LiveLook()

    /// nil = 没在拖，用偏好里存着的
    @Published private(set) var value: Look?
    private var idle: DispatchWorkItem?

    private init() {}

    func edit(_ body: (inout Look) -> Void) {
        var look = value ?? Preferences.shared.lookLibrary.current
        body(&look)
        look = look.normalized()
        if look != value { value = look }
        commitWhenIdle()
    }

    /// 依 id 写回那一套（记一步复原），再清掉临时值：先写再清，中间不会闪回旧的样子
    func commit() {
        idle?.cancel()
        idle = nil
        guard let look = value else { return }
        Preferences.shared.saveLive(look)
        value = nil
    }

    /// 兜底：没收到「放开」的（点滑杆轨道、用键盘调）半秒后自己写回。
    /// 滑鼠还按着就再等，不然按住不动一下会把一次拖曳拆成两步
    private func commitWhenIdle() {
        idle?.cancel()
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                NSEvent.pressedMouseButtons == 0 ? self?.commit() : self?.commitWhenIdle()
            }
        }
        idle = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
    }
}

extension LookColor {
    var nsColor: NSColor { NSColor(srgbRed: r, green: g, blue: b, alpha: a) }
    var color: Color { Color(nsColor: nsColor) }
}

/// 开始钮除了 Logo 以外可以选的图案（SF Symbols）
enum StartSymbols {
    static let all = ["square.grid.2x2.fill", "circle.grid.3x3.fill", "apple.logo", "star.fill", "house.fill", "command"]
}

extension LookMetrics {
    /// 现在该画的长相的尺寸
    @MainActor static var current: LookMetrics { LookMetrics(Preferences.shared.look) }
}

private struct LookMetricsKey: EnvironmentKey {
    static let defaultValue = LookMetrics(.make(.plain))
}

extension EnvironmentValues {
    /// 条上的视图一律从这里读尺寸，由 `TabBarView` 根部设定
    var lookMetrics: LookMetrics {
        get { self[LookMetricsKey.self] }
        set { self[LookMetricsKey.self] = newValue }
    }
}
