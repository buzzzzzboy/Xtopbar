import Foundation

/// 工作列按鈕「需要注意」的閃爍相位（純邏輯，進 `scripts/test-widgets.sh`）。
/// XP：一般 ↔ 橘色交替，每個相位 ~530ms，共閃 7 次（橘 + 一般 = 一次），閃完停在穩定橘色，
/// 直到使用者切到那扇視窗。第 0 個相位是橘色。
enum XPFlash {
    /// 一個相位（橘或一般）多長
    static let interval: TimeInterval = 0.53
    /// 閃幾次（一次 = 橘 + 一般兩個相位）
    static let flashes = 7

    /// 從開始需要注意算起過了 `elapsed` 秒，這一刻該畫橘色嗎
    static func isOrange(elapsed: TimeInterval) -> Bool {
        guard elapsed >= 0, elapsed < interval * 2 * Double(flashes) else { return true }
        return Int(elapsed / interval) % 2 == 0
    }
}
