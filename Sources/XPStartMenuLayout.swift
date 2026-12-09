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

    /// 左欄清單區（搜尋框上面）放得下幾個「最近使用」：先扣已固定那幾列，
    /// 有已固定時再扣中間的分隔線；選單是固定高度，放不下就少列（XP 也是看空間決定列幾個）
    static func recentCapacity(listHeight: CGFloat, pinnedCount: Int,
                               rowHeight: CGFloat, separatorHeight: CGFloat) -> Int {
        guard rowHeight > 0 else { return 0 }
        let rest = listHeight - CGFloat(pinnedCount) * rowHeight - (pinnedCount > 0 ? separatorHeight : 0)
        return max(0, Int((rest / rowHeight).rounded(.down)))
    }

    /// 拖曳 App 經過資料夾列：指標落在中間那一半（上下各留 1/4）才算「放進資料夾」，
    /// 邊緣照常換位置 —— 不然 App 永遠拖不過資料夾
    static func dropsIntoFolder(pointerY: CGFloat, row: CGRect) -> Bool {
        let margin = row.height / 4
        return pointerY > row.minY + margin && pointerY < row.maxY - margin
    }
}
