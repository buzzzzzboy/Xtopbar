import Foundation
import CoreGraphics

/// XP 開始選單左欄的純邏輯（不碰 AppKit / SwiftUI，進 `scripts/test-widgets.sh` 測）。
enum XPStartMenuLayout {
    /// 「最近使用」要列哪些：照最近順序、去重，跳過已固定的與解析不到的（App 被刪掉），最多 `limit` 個
    static func recentIDs(_ recent: [String], pinned: Set<String>, limit: Int,
                          resolvable: (String) -> Bool) -> [String] {
        guard limit > 0 else { return [] }
        var seen = Set<String>()
        var out: [String] = []
        for id in recent where !pinned.contains(id) && seen.insert(id).inserted && resolvable(id) {
            out.append(id)
            if out.count == limit { break }
        }
        return out
    }

    /// 算選單高度用的固定尺寸（畫面取自 `XPValues`，測試自己給）
    struct Metrics: Equatable {
        /// 左欄一列（已固定 / 最近使用）
        var rowHeight: CGFloat
        /// 分隔線含上下留白
        var separatorHeight: CGFloat
        /// 欄的上、下留白（各一份）
        var columnPaddingV: CGFloat
        var searchBoxHeight: CGFloat
        var allProgramsHeight: CGFloat
        /// 已固定、最近使用都沒有時，提示文字那一塊
        var emptyListHeight: CGFloat
        /// 右欄內容總高（含上下留白）
        var rightColumnHeight: CGFloat
        /// 藍色橫幅 + 橘線
        var headerHeight: CGFloat
        var bottomHeight: CGFloat
    }

    struct MenuSize: Equatable {
        var height: CGFloat
        /// 「最近使用」列幾個
        var recentCount: Int
    }

    /// 左欄總高：清單（已固定 →（兩者都有才有）分隔線 → 最近使用）+ 分隔 + 搜尋框 + 分隔 + 所有程式
    static func leftColumnHeight(pinned: Int, recent: Int, metrics m: Metrics) -> CGFloat {
        let list = pinned == 0 && recent == 0
            ? m.emptyListHeight
            : CGFloat(pinned + recent) * m.rowHeight + (pinned > 0 && recent > 0 ? m.separatorHeight : 0)
        return m.columnPaddingV * 2 + list + m.separatorHeight * 2 + m.searchBoxHeight + m.allProgramsHeight
    }

    /// XP 開始選單跟著內容長高：已固定全列、最近使用最多 `maxRecent` 個。
    /// 超過 `cap`（螢幕可用高 − 工作列高）就從最近使用的尾端一個一個拿掉，但至少留 1 個（本來就沒有就是 0）；
    /// 拿到剩 1 個還是超過（已固定太多）→ 高度取 `cap`，清單自己捲
    static func menuSize(pinnedCount: Int, recentAvailable: Int, maxRecent: Int,
                         metrics m: Metrics, cap: CGFloat) -> MenuSize {
        func total(_ recent: Int) -> CGFloat {
            m.headerHeight + max(leftColumnHeight(pinned: pinnedCount, recent: recent, metrics: m),
                                 m.rightColumnHeight) + m.bottomHeight
        }
        let floor = min(1, recentAvailable)
        var recent = max(0, min(recentAvailable, maxRecent))
        while recent > floor, total(recent) > cap { recent -= 1 }
        return MenuSize(height: min(total(recent), cap), recentCount: recent)
    }

    /// 拖 App 經過資料夾列要做什麼
    enum FolderDropAction: Equatable {
        /// 換位置（指標到了離被拖那列較遠的 1/4）
        case reorder
        /// 放進資料夾（中段）
        case drop
        /// 不動（剛進來、靠近被拖那列的 1/4）：不然一碰到資料夾列就換位置，資料夾被挪走，永遠拖不進去
        case none
    }

    /// - Parameter draggingDown: 被拖的那列在資料夾列上面（往下拖，指標從資料夾列上緣進來）
    static func folderDropAction(pointerY: CGFloat, row: CGRect, draggingDown: Bool) -> FolderDropAction {
        let quarter = row.height / 4
        if pointerY < row.minY + quarter { return draggingDown ? .none : .reorder }
        if pointerY >= row.maxY - quarter { return draggingDown ? .reorder : .none }
        return .drop
    }
}
