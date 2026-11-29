import Foundation

/// 薪水累积器的设定。时间一律存「当天第几分钟」；上班日用 `Calendar` 的 weekday（1 = 周日）。
/// 解码容忍缺栏位：之后加栏位，旧资料不会整份作废
struct SalaryConfig: Codable, Equatable {
    var monthlySalary: Int = 0
    var currency: String = "NT$"
    var startMinute: Int = 9 * 60
    var endMinute: Int = 18 * 60
    var lunchEnabled: Bool = true
    var lunchStartMinute: Int = 12 * 60
    var lunchEndMinute: Int = 13 * 60
    var workdays: Set<Int> = [2, 3, 4, 5, 6]
    /// 0 或 2
    var fractionDigits: Int = 2
    /// 工作列上显示本月累计（否则今天已赚）
    var showMonth: Bool = false
    var hideAmount: Bool = false

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = SalaryConfig()
        monthlySalary = try c.decodeIfPresent(Int.self, forKey: .monthlySalary) ?? d.monthlySalary
        currency = try c.decodeIfPresent(String.self, forKey: .currency) ?? d.currency
        startMinute = try c.decodeIfPresent(Int.self, forKey: .startMinute) ?? d.startMinute
        endMinute = try c.decodeIfPresent(Int.self, forKey: .endMinute) ?? d.endMinute
        lunchEnabled = try c.decodeIfPresent(Bool.self, forKey: .lunchEnabled) ?? d.lunchEnabled
        lunchStartMinute = try c.decodeIfPresent(Int.self, forKey: .lunchStartMinute) ?? d.lunchStartMinute
        lunchEndMinute = try c.decodeIfPresent(Int.self, forKey: .lunchEndMinute) ?? d.lunchEndMinute
        workdays = try c.decodeIfPresent(Set<Int>.self, forKey: .workdays) ?? d.workdays
        fractionDigits = try c.decodeIfPresent(Int.self, forKey: .fractionDigits) ?? d.fractionDigits
        showMonth = try c.decodeIfPresent(Bool.self, forKey: .showMonth) ?? d.showMonth
        hideAmount = try c.decodeIfPresent(Bool.self, forKey: .hideAmount) ?? d.hideAmount
    }
}

/// 薪水累积器的纯计算：日薪 = 月薪 ÷ 当月实际上班日数；午休不累积。全是时间的纯函式，
/// 不靠累加，睡眠唤醒或计时器迟到都不会算错
enum SalaryMath {
    static func monthWorkdays(_ c: SalaryConfig, containing date: Date, calendar: Calendar) -> Int {
        guard let month = calendar.dateInterval(of: .month, for: date) else { return 0 }
        return workdays(c, from: month.start, to: month.end, calendar: calendar)
    }

    static func earnedToday(_ c: SalaryConfig, at date: Date, calendar: Calendar) -> Double {
        let total = effectiveSeconds(c, upTo: nil, on: date, calendar: calendar)
        guard total > 0, isWorkday(c, date, calendar) else { return 0 }
        let worked = effectiveSeconds(c, upTo: date, on: date, calendar: calendar)
        return dailyPay(c, date, calendar) * worked / total
    }

    static func earnedMonth(_ c: SalaryConfig, at date: Date, calendar: Calendar) -> Double {
        guard effectiveSeconds(c, upTo: nil, on: date, calendar: calendar) > 0,
              let month = calendar.dateInterval(of: .month, for: date) else { return 0 }
        let past = workdays(c, from: month.start, to: calendar.startOfDay(for: date), calendar: calendar)
        return dailyPay(c, date, calendar) * Double(past) + earnedToday(c, at: date, calendar: calendar)
    }

    static func isAccruing(_ c: SalaryConfig, at date: Date, calendar: Calendar) -> Bool {
        guard c.monthlySalary > 0, isWorkday(c, date, calendar) else { return false }
        return intervals(c, on: date, calendar: calendar).contains { $0.start <= date && date < $0.end }
    }

    /// 不在累积时，下一次金额会变的时刻：今天剩下的上班 / 午休 / 下班时刻与下一个午夜，取最早
    static func nextBoundary(_ c: SalaryConfig, after date: Date, calendar: Calendar) -> Date {
        let day = calendar.startOfDay(for: date)
        let midnight = calendar.date(byAdding: .day, value: 1, to: day) ?? date.addingTimeInterval(86400)
        guard isWorkday(c, date, calendar) else { return midnight }
        let marks = [c.startMinute, c.endMinute, c.lunchStartMinute, c.lunchEndMinute]
            .map { time(day, $0, calendar) }
            .filter { $0 > date }
        return (marks + [midnight]).min()!
    }

    static func format(_ amount: Double, _ c: SalaryConfig) -> String {
        if c.hideAmount { return c.currency + "•••" }
        let f = NumberFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.numberStyle = .decimal
        f.usesGroupingSeparator = true
        f.groupingSeparator = ","
        f.roundingMode = .down
        f.minimumFractionDigits = c.fractionDigits
        f.maximumFractionDigits = c.fractionDigits
        return c.currency + (f.string(from: NSNumber(value: max(amount, 0))) ?? "0")
    }

    /// 估宽用的最长字串：本月最多赚到月薪
    static func widthSample(_ c: SalaryConfig) -> String {
        var shown = c
        shown.hideAmount = false
        return "本月 " + format(Double(max(c.monthlySalary, 0)), shown)
    }

    // MARK: - 内部

    private static func isWorkday(_ c: SalaryConfig, _ date: Date, _ calendar: Calendar) -> Bool {
        c.workdays.contains(calendar.component(.weekday, from: date))
    }

    private static func dailyPay(_ c: SalaryConfig, _ date: Date, _ calendar: Calendar) -> Double {
        let days = monthWorkdays(c, containing: date, calendar: calendar)
        guard days > 0, c.monthlySalary > 0 else { return 0 }
        return Double(c.monthlySalary) / Double(days)
    }

    /// [from, to) 之间有几天是上班日
    private static func workdays(_ c: SalaryConfig, from: Date, to: Date, calendar: Calendar) -> Int {
        var n = 0
        var day = calendar.startOfDay(for: from)
        while day < to {
            if isWorkday(c, day, calendar) { n += 1 }
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return n
    }

    private static func time(_ day: Date, _ minute: Int, _ calendar: Calendar) -> Date {
        calendar.date(byAdding: .minute, value: minute, to: day) ?? day
    }

    /// 当天实际累积的时段：上班时段扣掉午休（午休无效就不扣）
    private static func intervals(_ c: SalaryConfig, on date: Date, calendar: Calendar) -> [DateInterval] {
        guard c.endMinute > c.startMinute else { return [] }
        let day = calendar.startOfDay(for: date)
        let start = time(day, c.startMinute, calendar), end = time(day, c.endMinute, calendar)
        guard c.lunchEnabled, c.lunchEndMinute > c.lunchStartMinute else {
            return [DateInterval(start: start, end: end)]
        }
        let ls = min(max(time(day, c.lunchStartMinute, calendar), start), end)
        let le = min(max(time(day, c.lunchEndMinute, calendar), start), end)
        return [DateInterval(start: start, end: ls), DateInterval(start: le, end: end)].filter { $0.duration > 0 }
    }

    /// 当天有效秒数；`upTo` 给了就只算到那个时刻
    private static func effectiveSeconds(_ c: SalaryConfig, upTo: Date?, on date: Date, calendar: Calendar) -> Double {
        intervals(c, on: date, calendar: calendar).reduce(0) { sum, i in
            guard let upTo else { return sum + i.duration }
            return sum + max(0, min(upTo, i.end).timeIntervalSince(i.start))
        }
    }
}
