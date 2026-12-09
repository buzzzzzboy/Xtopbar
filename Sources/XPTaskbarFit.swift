import Foundation
import CoreGraphics

/// XP 工作列排版：先把按鈕等寬縮窄，縮到最小寬仍放不下才合併視窗最多的一格（純邏輯）
enum XPTaskbarFit {
    struct Slot: Equatable {
        var windows: Int
        var alwaysMerge = false
        var neverMerge = false
    }
    /// 擠滿時才合併 / 永不合併 / 依 App 合併
    enum Mode { case shrinkThenGroup, shrinkOnly, byApp }
    struct Result: Equatable {
        var merged: Set<Int>
        var buttonWidth: CGFloat
    }

    static func fit(_ slots: [Slot], mode: Mode, available: CGFloat,
                    maxButton: CGFloat = 160, minButton: CGFloat = 60, gap: CGFloat = 3) -> Result {
        var merged = Set<Int>()

        func width() -> CGFloat {
            var n = 0
            for (i, s) in slots.enumerated() {
                n += (s.alwaysMerge || mode == .byApp || merged.contains(i)) ? 1 : max(s.windows, 1)
            }
            if n == 0 { return maxButton }
            return min(maxButton, floor((available - gap * CGFloat(n - 1)) / CGFloat(n)))
        }

        var w = width()
        if mode == .shrinkThenGroup {
            while w < minButton {
                var pick: Int?
                for (i, s) in slots.enumerated()
                where !merged.contains(i) && !s.alwaysMerge && !s.neverMerge && s.windows >= 2 {
                    if pick == nil || s.windows >= slots[pick!].windows { pick = i }
                }
                guard let p = pick else { break }
                merged.insert(p)
                w = width()
            }
        }
        return Result(merged: merged, buttonWidth: max(w, minButton))
    }
}
