import CoreGraphics

/// XP 版工作列的垂直位置（純邏輯，進 `scripts/test-widgets.sh`）。
enum XPBarPlacement {
    /// 可用區底邊離螢幕底邊在這個距離內，不算系統 Dock 常駐（最小的 Dock 也比這高）
    static let ignoredReserve: CGFloat = 8

    /// 條的底邊：一般貼螢幕最底邊。接雙螢幕時系統會在某塊螢幕的底部多留一點點可用區，
    /// 跟著可用區走會在條底下露出一線桌布。系統 Dock 常駐時（保留一大截）才停在 Dock 上方
    static func bottom(screen: CGRect, visible: CGRect) -> CGFloat {
        visible.minY - screen.minY <= ignoredReserve ? screen.minY : visible.minY
    }
}
