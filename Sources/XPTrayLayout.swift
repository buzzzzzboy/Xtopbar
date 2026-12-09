import Foundation

/// XP 版工作列小工具的兩個區（純邏輯，進 `scripts/test-widgets.sh`）。
/// 主版六個位置對應成：「開始按鈕左邊」「開始與搜尋之間」「搜尋右邊」「工作列開頭」→ 快速啟動列後面；
/// 「工作列結尾」「工作列右邊」→ 通知區。
enum XPWidgetZone { case afterQuickLaunch, tray }

enum XPTrayLayout {
    static func zone(_ slot: TaskbarWidgetSlot) -> XPWidgetZone {
        switch slot {
        case .beforeStart, .afterStart, .beforeBar, .barLeading: return .afterQuickLaunch
        case .barTrailing, .afterBar: return .tray
        }
    }

    /// 某一區要畫的小工具：照槽位先後（左 → 右），槽內照偏好先後。
    /// `arrangement` 要用 `hasTabs: true` 排（XP 條一律畫底色，不把條內兩端挪到條外）
    static func widgets(_ arrangement: WidgetArrangement, in zone: XPWidgetZone) -> [TaskbarWidget] {
        let a = arrangement
        let all = a.beforeStart + a.afterStart + a.beforeBar + a.barLeading + a.barTrailing + a.afterBar
        return all.filter { Self.zone($0.slot) == zone }
    }
}
