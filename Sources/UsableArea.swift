import CoreGraphics

/// 条能用的那块区域（纯逻辑，不碰 AppKit，`scripts/test-widgets.sh` 会测）。
///
/// 为什么不直接用 `NSScreen.visibleFrame`：调度中心 / App Exposé 会把自动隐藏的 Dock 露出来，
/// 这时有 App 启动（Dock 变宽），系统就把 Dock 占的高度从 visibleFrame 里扣掉，
/// Dock 收回去之后**不会马上改回来**，要等 Dock 下次变动，可能好几分钟。
/// 这段时间连新开的程序读到的都是错值，重读没有用，照着摆条就会悬在半空压住窗口。
///
/// 自动隐藏的 Dock 本来就不占位子，所以直接不看它：只留菜单栏那一边。
enum UsableArea {
    static func rect(screen: CGRect, visible: CGRect, dockAutohides: Bool) -> CGRect {
        guard dockAutohides else { return visible }
        return CGRect(x: screen.minX, y: screen.minY,
                      width: screen.width, height: visible.maxY - screen.minY)
    }
}
