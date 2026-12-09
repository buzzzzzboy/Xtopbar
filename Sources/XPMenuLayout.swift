import Foundation
import CoreGraphics

/// XP 層疊選單（所有程式、開始選單資料夾）的純排版邏輯（不碰 AppKit，進 `scripts/test-widgets.sh` 測）。
///
/// 座標系一律是**原點左上、y 向下**（CG 螢幕座標，與 `tabFrames`、`XPFlyoutKind` 的 anchor 同一套）。
enum XPMenuLayout {
    /// 項目太多時照 XP 分成多欄、不捲動：每欄最多 `maxRows` 列，由左到右填。
    /// `maxRows` 小於 1 當 1 看（螢幕再矮也至少一列一欄）
    static func columns(count: Int, maxRows: Int) -> [Range<Int>] {
        guard count > 0 else { return [] }
        let rows = max(1, maxRows)
        return stride(from: 0, to: count, by: rows).map { $0..<min($0 + rows, count) }
    }

    /// 飛出面板左上角的位置：
    /// - 預設貼在 anchor 右緣、頂端對齊 anchor 頂
    /// - 右邊放不下 → 改貼 anchor 左緣往左開；左邊也放不下 → 貼螢幕左緣
    /// - 底部超出 → 往上推到螢幕內；再高也不超過螢幕頂
    /// - Parameter screen: anchor 所在螢幕的可用範圍
    static func origin(anchor: CGRect, size: CGSize, screen: CGRect) -> CGPoint {
        var x = anchor.maxX
        if x + size.width > screen.maxX {
            x = anchor.minX - size.width
            if x < screen.minX { x = screen.minX }
        }
        var y = anchor.minY
        if y + size.height > screen.maxY { y = screen.maxY - size.height }
        if y < screen.minY { y = screen.minY }
        return CGPoint(x: x, y: y)
    }

    /// 右鍵選單左上角的位置（XP 的 TrackPopupMenu：選單從指標往右下開）：
    /// - 預設左上角貼在指標
    /// - 右邊放不下 → 右緣貼指標往左開；左邊也放不下 → 貼螢幕左緣
    /// - 下面放不下（工作列上右鍵）→ 下緣貼指標往上開；上面也放不下 → 貼螢幕頂
    /// - Parameter screen: 指標所在螢幕的可用範圍
    static func contextOrigin(point: CGPoint, size: CGSize, screen: CGRect) -> CGPoint {
        var x = point.x
        if x + size.width > screen.maxX {
            x = point.x - size.width
            if x < screen.minX { x = screen.minX }
        }
        var y = point.y
        if y + size.height > screen.maxY {
            y = point.y - size.height
            if y < screen.minY { y = screen.minY }
        }
        return CGPoint(x: x, y: y)
    }

    /// 每欄的寬：照最寬的項目；欄數多到總寬超過螢幕時，每欄縮到剛好放得下（字截斷），
    /// 直立的小螢幕上 App 再多也不會跑出螢幕
    static func columnWidth(natural: CGFloat, columns: Int, screenWidth: CGFloat) -> CGFloat {
        guard columns > 0 else { return natural }
        return min(natural, (screenWidth / CGFloat(columns)).rounded(.down))
    }
}
