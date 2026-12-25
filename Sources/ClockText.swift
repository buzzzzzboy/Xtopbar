import Foundation

/// 工作列时钟的文字。纯逻辑，不碰 AppKit
enum ClockText {

    /// 日期星期和时间分两段格式化再用空格接起来：合成一个格式的话，英文会变成「Fri 25 Dec at 14:30」。
    /// `jmm` 跟系统的 12 / 24 小时制走
    static func string(_ date: Date, showDate: Bool, showWeekday: Bool, locale: Locale, timeZone: TimeZone) -> String {
        formatters(showDate: showDate, showWeekday: showWeekday, locale: locale, timeZone: timeZone)
            .map { $0.string(from: date) }.joined(separator: " ")
    }

    /// 估宽用的样本：一周七天 × 早晚各一个两位数的时间，取最宽的，数字跳动时宽度不变
    static func widthSamples(showDate: Bool, showWeekday: Bool, locale: Locale) -> [String] {
        let utc = TimeZone(identifier: "UTC")!
        let formatters = formatters(showDate: showDate, showWeekday: showWeekday, locale: locale, timeZone: utc)
        // 2026-12-20 10:58 UTC（星期日）起
        let start = Date(timeIntervalSince1970: 1_797_764_280)
        return (0..<7).flatMap { day in
            [0, 12].map { hours in
                let date = start.addingTimeInterval(Double(day * 24 + hours) * 3600)
                return formatters.map { $0.string(from: date) }.joined(separator: " ")
            }
        }
    }

    static func nextMinute(after date: Date) -> Date {
        Date(timeIntervalSinceReferenceDate: (date.timeIntervalSinceReferenceDate / 60).rounded(.down) * 60 + 60)
    }

    private static func formatters(showDate: Bool, showWeekday: Bool, locale: Locale, timeZone: TimeZone) -> [DateFormatter] {
        [(showDate ? "MMMd" : "") + (showWeekday ? "EEE" : ""), "jmm"].filter { !$0.isEmpty }.map { template in
            let f = DateFormatter()
            f.locale = locale
            f.timeZone = timeZone
            f.setLocalizedDateFormatFromTemplate(template)
            return f
        }
    }
}
