import Foundation

/// 工作列时钟的文字。纯逻辑，不碰 AppKit
enum ClockText {

    /// 日期星期和时间分两段格式化再用空格接起来：合成一个格式的话，英文会变成「Fri 25 Dec at 14:30」。
    /// `jmm` 跟系统的 12 / 24 小时制走
    static func string(_ date: Date, showDate: Bool, showWeekday: Bool, locale: Locale, timeZone: TimeZone) -> String {
        formatters(showDate: showDate, showWeekday: showWeekday, locale: locale, timeZone: timeZone)
            .map { $0.string(from: date) }.joined(separator: " ")
    }

    /// 估宽用的样本：每个月 × 每个星期几 × 上下午，日期和时间都是两位数。数字用等宽字体画，
    /// 所以取最宽的一个就够全年用，数字跳动、换月份时宽度都不变。没显示的部分不必逐一列
    static func widthSamples(showDate: Bool, showWeekday: Bool, locale: Locale) -> [String] {
        let utc = TimeZone(identifier: "UTC")!
        let formatters = formatters(showDate: showDate, showWeekday: showWeekday, locale: locale, timeZone: utc)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = utc
        return (showDate ? 1...12 : 12...12).flatMap { month in
            (showWeekday ? 20...26 : 20...20).flatMap { day in
                [10, 22].map { hour in
                    let date = calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour, minute: 58))!
                    return formatters.map { $0.string(from: date) }.joined(separator: " ")
                }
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
