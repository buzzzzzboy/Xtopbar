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

    /// 閃爍按鈕的重畫時間表（`TimelineView(.explicit)`）：現在 + 之後每個相位交界，
    /// 最後一個是閃完那一刻；之後穩定橘色，不再重畫（不用 `.periodic` 一直每 0.53s 跑下去）
    static func phaseDates(start: Date, now: Date) -> [Date] {
        let boundaries = (1...(flashes * 2)).map { start.addingTimeInterval(interval * Double($0)) }
        return [now] + boundaries.filter { $0 > now }
    }
}

/// 通知區時鐘的字串（純邏輯，進 `scripts/test-widgets.sh`）。
/// 照繁中 XP：「下午 03:42」（12 小時制、小時補零）；懸停提示「2026年12月9日 星期三」。
/// 固定用繁中字樣，不跟系統語言 / 地區格式走（XP 版介面一律繁中）
enum XPClockText {
    private static let weekdays = ["日", "一", "二", "三", "四", "五", "六"]

    static func short(_ date: Date, calendar: Calendar) -> String {
        let c = calendar.dateComponents([.hour, .minute], from: date)
        let hour = c.hour ?? 0, minute = c.minute ?? 0
        let h12 = hour % 12 == 0 ? 12 : hour % 12
        return (hour < 12 ? "上午 " : "下午 ") + String(format: "%02d:%02d", h12, minute)
    }

    static func long(_ date: Date, calendar: Calendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day, .weekday], from: date)
        let weekday = weekdays[((c.weekday ?? 1) - 1 + 7) % 7]
        return "\(c.year ?? 0)年\(c.month ?? 0)月\(c.day ?? 0)日 星期\(weekday)"
    }
}
