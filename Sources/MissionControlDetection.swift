import CoreGraphics

/// 调度中心开没开的判断（纯逻辑，不碰 AppKit，`scripts/test-widgets.sh` 会测）。
///
/// 只看 Dock 的窗口分不出来：macOS 27 的 Dock 条本身就画在一张 layer 20、盖满整块屏幕的
/// 窗口里，自动隐藏的 Dock 一露出来（App 要求注意在弹跳、鼠标碰底边）它就上屏；
/// 调度中心 / App Exposé 里看到的也是**同一张**（窗口编号都一样，各字段没有差别）。
/// 所以它只当「可能是」的前提，再由下面两样之一确认。
enum MissionControlDetection {

    struct Window {
        var owner: String
        var layer: Int
        var size: CGSize
    }

    /// Dock 无障碍树最上层多出来的那一组的 AXIdentifier：调度中心是 `mc`、App Exposé 是 `appexpose`。
    /// 显示桌面不算 —— 那时窗口被推开了，条正好用得上
    static let exposeIdentifiers: Set<String> = ["mc", "appexpose"]
    /// kCGDockWindowLevel
    static let dockLayer = 20
    /// 调度中心期间 WindowManager 铺的那张全屏窗口，比 Dock 低一层
    static let windowManagerLayer = 19

    /// 必要条件：Dock 那张全屏窗口在屏上。平时（Dock 藏着）没有，不用往下问
    static func dockCoversScreen(_ windows: [Window], screens: [CGSize]) -> Bool {
        windows.contains { $0.owner == "Dock" && $0.layer == dockLayer && coversScreen($0, screens) }
    }

    /// - Parameter dockIdentifiers: Dock 无障碍树最上层各元素的 AXIdentifier；
    ///   问不到（没有辅助功能权限、Dock 没回应）传 nil，退回看 WindowManager 的窗口
    static func isActive(dockIdentifiers: [String]?, windows: [Window], screens: [CGSize]) -> Bool {
        guard dockCoversScreen(windows, screens: screens) else { return false }
        if let dockIdentifiers {
            return dockIdentifiers.contains { exposeIdentifiers.contains($0) }
        }
        return windows.contains {
            $0.owner == "WindowManager" && $0.layer == windowManagerLayer && coversScreen($0, screens)
        }
    }

    private static func coversScreen(_ window: Window, _ screens: [CGSize]) -> Bool {
        screens.contains { abs($0.width - window.size.width) < 1 && abs($0.height - window.size.height) < 1 }
    }
}
