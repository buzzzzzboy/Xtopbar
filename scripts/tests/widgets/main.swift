import Foundation
import CoreGraphics

// 工作列小工具的纯逻辑回归测试：`./scripts/test-widgets.sh`
/// 主程序的 TTLog 在 FloatingPanel.swift（带 AppKit），测试里放个空的
func TTLog(_ message: String) {}

var failures = 0
func check(_ ok: Bool, _ name: String) {
    if ok { print("PASS \(name)") } else { failures += 1; print("FAIL \(name)") }
}

func w(_ kind: TaskbarWidget.Kind, _ slot: TaskbarWidgetSlot) -> TaskbarWidget {
    TaskbarWidget(kind: kind, slot: slot)
}

// arrangeKeepsOrderWithinSlot
do {
    let a = w(.nowPlaying, .afterBar), b = w(.systemStats, .afterBar), c = w(.folder(UUID()), .afterBar)
    let r = WidgetArrangement.arrange([a, b, c], isVisible: { _ in true }, hasTabs: true)
    check(r.afterBar.map(\.id) == [a.id, b.id, c.id], "arrangeKeepsOrderWithinSlot")
}

// invisibleWidgetsDropped
do {
    let a = w(.nowPlaying, .beforeStart), b = w(.systemStats, .beforeStart)
    let r = WidgetArrangement.arrange([a, b], isVisible: { $0.id != a.id }, hasTabs: true)
    let all = r.beforeStart + r.afterStart + r.beforeBar + r.barLeading + r.barTrailing + r.afterBar
    check(!all.contains { $0.id == a.id } && r.beforeStart.map(\.id) == [b.id], "invisibleWidgetsDropped")
}

// noTabsMovesInnerSlotsOutside
do {
    let l = w(.nowPlaying, .barLeading), t = w(.systemStats, .barTrailing)
    let b = w(.folder(UUID()), .beforeBar), rr = w(.folder(UUID()), .afterBar)
    let r = WidgetArrangement.arrange([l, t, b, rr], isVisible: { _ in true }, hasTabs: false)
    check(r.beforeBar.map(\.id) == [b.id, l.id] && r.afterBar.map(\.id) == [t.id, rr.id]
          && r.barLeading.isEmpty && r.barTrailing.isEmpty, "noTabsMovesInnerSlotsOutside")
}

// arrangementIsEmpty
do {
    check(WidgetArrangement.arrange([], isVisible: { _ in true }, hasTabs: true).isEmpty, "arrangementIsEmpty")
    check(!WidgetArrangement.arrange([w(.nowPlaying, .afterBar)], isVisible: { _ in true }, hasTabs: true).isEmpty,
          "arrangementNotEmpty")
}

// nowPlayingWidthFollowsTitle：宽度跟着歌名长度走，超过上限就不再变宽
do {
    func np(_ t: CGFloat) -> CGFloat {
        TaskbarWidgetMetrics.width(.nowPlaying, iconOnly: false, barBaseHeight: 42, folderName: nil,
                                   hasTrack: true, titleWidth: t)
    }
    check(np(60) < np(120), "nowPlayingWidthFollowsTitle")
    check(np(120) - np(60) == 60, "nowPlayingWidthGrowsByTitleDelta")
    check(np(500) == np(TaskbarWidgetMetrics.nowPlayingTitleCap), "nowPlayingWidthCapped")
    // 只显示图标样式不画歌名：歌名长短不影响
    let a = TaskbarWidgetMetrics.width(.nowPlaying, iconOnly: true, barBaseHeight: 58, folderName: nil,
                                       hasTrack: true, titleWidth: 20)
    let b = TaskbarWidgetMetrics.width(.nowPlaying, iconOnly: true, barBaseHeight: 58, folderName: nil,
                                       hasTrack: true, titleWidth: 140)
    check(a == b, "nowPlayingIconOnlyIgnoresTitle")
}

// nowPlayingCompactWithoutTrack：没有歌时缩成「图标 + ▶」，比有歌时窄很多，且两种样式都不超过 1.5 个条高
do {
    for (iconOnly, h) in [(false, CGFloat(42)), (true, CGFloat(58))] {
        let full = TaskbarWidgetMetrics.width(.nowPlaying, iconOnly: iconOnly, barBaseHeight: h,
                                              folderName: nil, hasTrack: true)
        let compact = TaskbarWidgetMetrics.width(.nowPlaying, iconOnly: iconOnly, barBaseHeight: h,
                                                 folderName: nil, hasTrack: false)
        check(compact < full && compact <= h * 1.5, "nowPlayingCompactWithoutTrack iconOnly=\(iconOnly)")
    }
}

// iconOnlyIsNarrower
do {
    let kinds: [TaskbarWidget.Kind] = [.nowPlaying, .systemStats, .folder(UUID())]
    let ok = kinds.allSatisfy {
        TaskbarWidgetMetrics.width($0, iconOnly: true, barBaseHeight: 58, folderName: "工具")
            < TaskbarWidgetMetrics.width($0, iconOnly: false, barBaseHeight: 58, folderName: "工具")
    }
    check(ok, "iconOnlyIsNarrower")
}

// folderWidthFollowsName：资料夹宽度跟着名字量出来的宽走，有上限；只显示图标样式就是一个条高
do {
    func f(_ w: CGFloat, _ iconOnly: Bool = false) -> CGFloat {
        TaskbarWidgetMetrics.width(.folder(UUID()), iconOnly: iconOnly, barBaseHeight: 42, folderName: "x",
                                   nameWidth: w)
    }
    check(f(80) - f(30) == 50, "folderWidthFollowsName")
    check(f(999) == f(TaskbarWidgetMetrics.folderNameCap), "folderWidthCapped")
    check(f(30, true) == 42 && f(200, true) == 42, "folderIconOnlyIsBarHeight")
}

// canAddRejectsDuplicates
do {
    let x = UUID(), y = UUID()
    let list = [w(.nowPlaying, .afterBar), w(.folder(x), .afterBar)]
    check(!TaskbarWidgetList.canAdd(.nowPlaying, to: list)
          && TaskbarWidgetList.canAdd(.systemStats, to: list)
          && !TaskbarWidgetList.canAdd(.folder(x), to: list)
          && TaskbarWidgetList.canAdd(.folder(y), to: list), "canAddRejectsDuplicates")
}

// movingAppendsToTargetSlot
do {
    let a = w(.nowPlaying, .beforeStart), b = w(.systemStats, .afterBar), c = w(.folder(UUID()), .afterBar)
    let r = TaskbarWidgetList.moving(a.id, to: .afterBar, in: [a, b, c])
    let after = r.filter { $0.slot == .afterBar }.map(\.id)
    check(after == [b.id, c.id, a.id], "movingAppendsToTargetSlot")
}

// shiftingStaysInSlot
do {
    let a = w(.nowPlaying, .afterBar), other = w(.systemStats, .beforeStart), b = w(.folder(UUID()), .afterBar)
    let list = [a, other, b]
    let down = TaskbarWidgetList.shifting(a.id, by: 1, in: list)
    check(down.filter { $0.slot == .afterBar }.map(\.id) == [b.id, a.id], "shiftingSwapsSameSlotNeighbour")
    check(TaskbarWidgetList.shifting(a.id, by: -1, in: list) == list, "shiftingFirstUpIsNoop")
    check(TaskbarWidgetList.shifting(other.id, by: 1, in: list) == list, "shiftingLoneInSlotIsNoop")
}

// removingFolderDropsWidget
do {
    let x = UUID(), y = UUID()
    let fx = w(.folder(x), .afterBar), fy = w(.folder(y), .afterBar), np = w(.nowPlaying, .afterBar)
    let r = TaskbarWidgetList.pruned([fx, fy, np], existingFolders: [y])
    check(r.map(\.id) == [fy.id, np.id], "removingFolderDropsWidget")
}

// codableRoundTrip
do {
    let list = [w(.nowPlaying, .beforeStart), w(.systemStats, .barTrailing), w(.folder(UUID()), .afterBar)]
    let data = try! JSONEncoder().encode(list)
    let back = try! JSONDecoder().decode([TaskbarWidget].self, from: data)
    check(back == list, "codableRoundTrip")
}

// 小工具的保留 id
do {
    let a = w(.nowPlaying, .afterBar)
    check(a.hitID == "__widget__\(a.id.uuidString)" && a.prevHitID == a.hitID + "__prev"
          && a.nextHitID == a.hitID + "__next", "hitIDs")
}

// SystemStatsMath
do {
    let a = CPUTicks(user: 100, system: 100, idle: 800, nice: 0)
    let b = CPUTicks(user: 150, system: 150, idle: 900, nice: 0)
    check(abs(SystemStatsMath.cpuUsage(from: a, to: b) - 0.5) < 1e-9, "cpuUsageFromDeltas")
    check(SystemStatsMath.cpuUsage(from: a, to: a) == 0, "cpuUsageZeroDelta")
    check(SystemStatsMath.memoryUsage(activePages: 10_000, wiredPages: 10_000, compressedPages: 10_000,
                                      pageSize: 16384, physicalBytes: 65_536_000) == 1.0, "memoryUsageClamped")
    let m = SystemStatsMath.memoryUsage(activePages: 1000, wiredPages: 500, compressedPages: 500,
                                        pageSize: 16384, physicalBytes: 65_536_000)
    check(abs(m - 0.5) < 1e-9, "memoryUsageTypical")
    check(SystemStatsMath.warningThreshold == 0.8, "warningThreshold")
}

// relayoutOnlyWhenRelevant：没有对应的小工具时，换歌 / 播放器开关 / 资料夹改名都不必重排
do {
    let none: [TaskbarWidget] = []
    let np = [w(.nowPlaying, .afterBar)]
    let fd = [w(.folder(UUID()), .afterBar)]
    let st = [w(.systemStats, .afterBar)]
    check(!TaskbarWidgetList.needsRelayout(for: .track, widgets: none)
          && !TaskbarWidgetList.needsRelayout(for: .player, widgets: none)
          && !TaskbarWidgetList.needsRelayout(for: .folderNames, widgets: none), "relayoutSkippedWithoutWidgets")
    check(TaskbarWidgetList.needsRelayout(for: .track, widgets: np)
          && TaskbarWidgetList.needsRelayout(for: .player, widgets: np)
          && !TaskbarWidgetList.needsRelayout(for: .folderNames, widgets: np), "relayoutNowPlayingOnly")
    check(TaskbarWidgetList.needsRelayout(for: .folderNames, widgets: fd)
          && !TaskbarWidgetList.needsRelayout(for: .track, widgets: fd), "relayoutFolderOnly")
    check(!TaskbarWidgetList.needsRelayout(for: .track, widgets: st), "relayoutStatsIgnoresTrack")
    check(TaskbarWidgetList.needsRelayout(for: .widgets, widgets: none), "relayoutWidgetListAlways")
}

// MARK: 薪水累积器
var salaryCal = Calendar(identifier: .gregorian)
salaryCal.timeZone = TimeZone(identifier: "Asia/Taipei")!
func at(_ y: Int, _ m: Int, _ d: Int, _ h: Int, _ min: Int) -> Date {
    salaryCal.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
}
do {
    let cal = salaryCal
    var c = SalaryConfig(); c.monthlySalary = 42000
    func near(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 0.001 }
    check(SalaryMath.monthWorkdays(c, containing: at(2026,11,15,10,0), calendar: cal) == 21, "monthWorkdaysNov")
    check(SalaryMath.monthWorkdays(c, containing: at(2026,12,1,10,0), calendar: cal) == 23, "monthWorkdaysDec")
    check(near(SalaryMath.earnedToday(c, at: at(2026,11,30,10,0), calendar: cal), 250), "todayMorning")
    check(near(SalaryMath.earnedToday(c, at: at(2026,11,30,12,30), calendar: cal), 750), "todayLunchPaused")
    check(near(SalaryMath.earnedToday(c, at: at(2026,11,30,13,30), calendar: cal), 875), "todayAfterLunch")
    check(near(SalaryMath.earnedToday(c, at: at(2026,11,30,19,0), calendar: cal), 2000), "todayAfterWork")
    check(SalaryMath.earnedToday(c, at: at(2026,11,30,8,0), calendar: cal) == 0, "todayBeforeWork")
    check(SalaryMath.earnedToday(c, at: at(2026,11,29,14,0), calendar: cal) == 0, "todayWeekendZero")
    check(near(SalaryMath.earnedMonth(c, at: at(2026,11,30,10,0), calendar: cal), 40250), "monthMidDay")
    check(near(SalaryMath.earnedMonth(c, at: at(2026,11,30,19,0), calendar: cal), 42000), "monthEndsAtSalary")
    check(SalaryMath.earnedMonth(c, at: at(2026,12,1,0,30), calendar: cal) == 0, "monthResetsAtMidnight")
    do { var n = c; n.lunchEnabled = false
         check(near(SalaryMath.earnedToday(n, at: at(2026,11,30,13,30), calendar: cal), 1000), "noLunch") }
    do { var n = c; n.lunchStartMinute = 13*60; n.lunchEndMinute = 12*60
         check(near(SalaryMath.earnedToday(n, at: at(2026,11,30,13,30), calendar: cal), 1000), "invertedLunchIgnored") }
    do { var a = c; a.endMinute = 8*60; var b = c; b.workdays = []; var z = c; z.monthlySalary = 0
         let t = at(2026,11,30,13,30)
         check([a, b, z].allSatisfy { SalaryMath.earnedToday($0, at: t, calendar: cal) == 0
                                      && SalaryMath.earnedMonth($0, at: t, calendar: cal) == 0 }, "badConfigIsZero") }
    check(SalaryMath.isAccruing(c, at: at(2026,11,30,10,0), calendar: cal), "accruingMorning")
    check(!SalaryMath.isAccruing(c, at: at(2026,11,30,12,30), calendar: cal), "notAccruingLunch")
    check(SalaryMath.nextBoundary(c, after: at(2026,11,30,12,30), calendar: cal) == at(2026,11,30,13,0), "nextBoundaryLunchEnd")
    check(SalaryMath.nextBoundary(c, after: at(2026,11,30,8,0), calendar: cal) == at(2026,11,30,9,0), "nextBoundaryStart")
    check(SalaryMath.nextBoundary(c, after: at(2026,11,30,19,0), calendar: cal) == at(2026,12,1,0,0), "nextBoundaryIncludesMidnight")
    check(SalaryMath.nextBoundary(c, after: at(2026,11,28,1,0), calendar: cal) == at(2026,11,29,0,0), "nextBoundaryWeekendMidnight")
    check(SalaryMath.format(1284.379, c) == "NT$1,284.37", "formatTwoDigits")
    do { var n = c; n.fractionDigits = 0; check(SalaryMath.format(1284.9, n) == "NT$1,284", "formatZeroDigits") }
    do { var n = c; n.hideAmount = true; check(SalaryMath.format(1284.37, n) == "NT$•••", "formatHidden") }
    check(SalaryMath.widthSample(c) == "本月 NT$42,000.00", "widthSample")
    do { let d = try? JSONDecoder().decode(SalaryConfig.self, from: Data(#"{"monthlySalary":50000}"#.utf8))
         check(d?.monthlySalary == 50000 && d?.currency == "NT$" && d?.workdays == [2,3,4,5,6], "decodeMissingFields") }
}

do {
    func sw(_ t: CGFloat) -> CGFloat { TaskbarWidgetMetrics.width(.salary, iconOnly: false, barBaseHeight: 42,
                                                                 folderName: nil, salaryTextWidth: t) }
    check(sw(120) - sw(80) == 40, "salaryWidthFollowsSalaryDigits")
    check(TaskbarWidgetMetrics.width(.salary, iconOnly: true, barBaseHeight: 42, folderName: nil) == 42, "salaryIconOnlyWidth")
    check(TaskbarWidgetList.needsRelayout(for: .salary, widgets: [w(.salary, .afterBar)]), "needsRelayoutSalary")
    check(!TaskbarWidgetList.needsRelayout(for: .salary, widgets: [w(.nowPlaying, .afterBar)]), "noRelayoutWithoutSalary")
    check(!TaskbarWidgetList.canAdd(.salary, to: [w(.salary, .afterBar)]), "salaryOnlyOnce")
}

// 背景预热节流：所有萤幕的条共用一个闸门，10 秒最多放行一次
do {
    let t0 = Date(timeIntervalSince1970: 1_000_000)
    var gate = WarmupGate()
    check(gate.admit(now: t0), "warmupFirstAdmitted")
    check(!gate.admit(now: t0.addingTimeInterval(3)), "warmupRejectedWithinInterval")
    // 被挡的那次不能重新计时，否则不停有人叫就永远不放行
    check(gate.admit(now: t0.addingTimeInterval(WarmupGate.interval)), "warmupAdmittedAfterInterval")

    // 两块萤幕各一条、各自每 3 秒叫一次（实测出事时的情形）：一分钟只在第 0/12/24/36/48 秒放行
    var shared = WarmupGate()
    var admitted = 0
    for second in stride(from: 0, to: 60, by: 3) {
        for _ in 0..<2 where shared.admit(now: t0.addingTimeInterval(TimeInterval(second))) { admitted += 1 }
    }
    check(admitted == 5, "warmupSharedAcrossBars")
    check(WarmupGate.prewarmFreshFor > WarmupGate.interval, "prewarmKeepsImagesAcrossTwoWarmups")
}

// 视窗预览模式：悬停弹不弹 + 旧开关迁移
do {
    func hover(_ m: PreviewMode, win: Bool, listed: Bool = false) -> Bool {
        PreviewPolicy.showsOnHover(mode: m, isWindowButton: win, isListed: listed)
    }
    check(!hover(.off, win: false) && !hover(.off, win: true, listed: true), "previewOffNeverHovers")
    check(hover(.all, win: true) && hover(.all, win: false), "previewAllHoversEverything")
    check(hover(.mergedOnly, win: false), "mergedOnlyHoversMergedButton")
    check(!hover(.mergedOnly, win: true), "mergedOnlySkipsWindowButton")
    check(hover(.mergedOnly, win: true, listed: true), "mergedOnlyKeepsListedWindowButton")
    check(!hover(.off, win: true, listed: true) && hover(.all, win: true, listed: false), "listIgnoredOutsideMergedOnly")

    // 从 v2.17.0 升级：预填当时写死的那几个（播放器 + 默认浏览器），之后由用户自己删
    let seed = PreviewPolicy.upgradeSeedIDs(hasModeKey: true, hasListKey: false, defaultBrowserID: "dev.serafim.fast")
    check(seed == ["com.spotify.client", "com.apple.Music", "com.sertacozercan.Kaset", "com.sertacozercan.KasetPlus", "dev.serafim.fast"], "seedFromV217")
    check(PreviewPolicy.upgradeSeedIDs(hasModeKey: true, hasListKey: false, defaultBrowserID: "com.apple.Music")?.filter { $0 == "com.apple.Music" }.count == 1, "seedNoDuplicate")
    check(PreviewPolicy.upgradeSeedIDs(hasModeKey: true, hasListKey: false, defaultBrowserID: nil)?.count == 4, "seedWithoutDefaultBrowser")
    check(PreviewPolicy.upgradeSeedIDs(hasModeKey: true, hasListKey: true, defaultBrowserID: "x") == nil, "seedOnlyWhenListKeyAbsent")
    check(PreviewPolicy.upgradeSeedIDs(hasModeKey: false, hasListKey: false, defaultBrowserID: "x") == nil, "noSeedOnFreshInstall")

    // 依 App 合并的 App 按钮只有一扇窗口时：跟视窗按钮同一套（清单 / 所有按钮），不看是不是播放器
    check(PreviewPolicy.showsSingleWindow(mode: .mergedOnly, isListed: true), "singleAppButtonListedShows")
    check(!PreviewPolicy.showsSingleWindow(mode: .mergedOnly, isListed: false), "singleAppButtonUnlistedHidden")
    check(PreviewPolicy.showsSingleWindow(mode: .all, isListed: false), "singleAppButtonAllModeShows")
    check(!PreviewPolicy.showsSingleWindow(mode: .off, isListed: true), "singleAppButtonOffHidden")

    // 连续启动两次（照 Preferences.init 的顺序：先定清单并写 key，再写 previewMode）：
    // 新安装 / 从 v2.16 以前升级，第二次启动也不能被当成 v2.17.0 预填
    func launch(_ store: inout [String: Any]) {
        let list = PreviewPolicy.loadSingleWindowApps(
            stored: store["previewSingleWindowApps"] as? [String: String],
            hasModeKey: store["previewMode"] != nil,
            defaultBrowserID: { "dev.serafim.fast" },
            name: { $0 == "com.sertacozercan.Kaset" || $0 == "com.sertacozercan.KasetPlus" ? nil : "N-\($0)" })
        store["previewSingleWindowApps"] = list
        store["previewMode"] = "mergedOnly"
    }
    var fresh: [String: Any] = [:]
    launch(&fresh); launch(&fresh)
    check((fresh["previewSingleWindowApps"] as? [String: String]) == [:], "twoLaunchFreshInstallStaysEmpty")
    var v216: [String: Any] = ["previewEnabled": true]
    launch(&v216); launch(&v216)
    check((v216["previewSingleWindowApps"] as? [String: String]) == [:], "twoLaunchV216StaysEmpty")
    var v217: [String: Any] = ["previewMode": "mergedOnly"]
    launch(&v217)
    let seeded = v217["previewSingleWindowApps"] as? [String: String]
    check(seeded?.keys.sorted() == ["com.apple.Music", "com.spotify.client", "dev.serafim.fast"], "v217SeedsInstalledOnly")
    v217["previewSingleWindowApps"] = [String: String]()   // 用户删光
    launch(&v217)
    check((v217["previewSingleWindowApps"] as? [String: String]) == [:], "v217EmptiedStaysEmpty")

    check(PreviewPolicy.resolvedMode(stored: nil, legacyEnabled: true) == .all, "migrateLegacyOn")
    check(PreviewPolicy.resolvedMode(stored: nil, legacyEnabled: false) == .off, "migrateLegacyOff")
    check(PreviewPolicy.resolvedMode(stored: nil, legacyEnabled: nil) == .mergedOnly, "freshInstallMergedOnly")
    check(PreviewPolicy.resolvedMode(stored: "off", legacyEnabled: true) == .off, "storedModeWins")
    check(PreviewPolicy.resolvedMode(stored: "bogus", legacyEnabled: true) == .all, "unknownStoredModeFallsBack")

    // 悬停被模式挡掉的按钮时，别人的预览要收起；自己的（点合并按钮开的）不收；没开着就不用管
    check(PreviewPolicy.dismissesOnHover(allowed: false, hoveredID: "B", shownID: "A"), "rejectedHoverDismissesOtherPreview")
    check(!PreviewPolicy.dismissesOnHover(allowed: false, hoveredID: "A", shownID: "A"), "rejectedHoverKeepsOwnPreview")
    check(!PreviewPolicy.dismissesOnHover(allowed: false, hoveredID: "B", shownID: nil), "rejectedHoverNothingShown")
    check(!PreviewPolicy.dismissesOnHover(allowed: true, hoveredID: "B", shownID: "A"), "allowedHoverLeavesItToShow")
}

// MARK: 播放器选单辨认（数据取自实机 AX 读出的 Spotify / Apple Music 选单列）

do {
    func k(_ vk: Int?, _ mods: Int, _ ch: String? = nil) -> PlayerMenuItem {
        PlayerMenuItem(virtualKey: vk, cmdChar: ch, modifiers: mods)
    }
    let none = k(nil, 8)
    // Spotify：「檢視」的返回 / 前进是 ⌥⌘←→（mods 2），「播放」选单的播放没有快捷键
    let spotify: [[PlayerMenuItem]] = [
        [k(nil, 0, "N"), k(nil, 1, "N")],                                   // 檔案
        [k(nil, 0, "0"), none, k(123, 2), k(124, 2), none, k(nil, 24, "F")], // 檢視
        [none, none, k(124, 0), k(123, 0), k(124, 1), k(123, 1), none, k(126, 0), k(125, 0)], // 播放
    ]
    check(PlayerMenuMatch.locate(.next, in: spotify) == .init(menu: 2, item: 2), "spotifyNextInPlaybackMenu")
    check(PlayerMenuMatch.locate(.previous, in: spotify) == .init(menu: 2, item: 3), "spotifyPreviousInPlaybackMenu")
    check(PlayerMenuMatch.locate(.playPause, in: spotify) == .init(menu: 2, item: 0), "spotifyPlayIsFirstItem")

    // Apple Music：播放是空白键（mods 8），「智選推薦隨機播放」是 ⌥空白键（mods 10）
    let music: [[PlayerMenuItem]] = [
        [k(nil, 0, "W"), k(nil, 2, "W")],                                  // 檔案
        [k(49, 10), k(49, 8, " "), k(nil, 0, "."), k(124, 0), k(123, 0), k(126, 0)], // 控制項目（故意把智選放前面）
    ]
    check(PlayerMenuMatch.locate(.playPause, in: music) == .init(menu: 1, item: 1), "musicPlayIsPlainSpace")
    check(PlayerMenuMatch.locate(.next, in: music) == .init(menu: 1, item: 3), "musicNext")
    check(PlayerMenuMatch.locate(.previous, in: music) == .init(menu: 1, item: 4), "musicPrevious")

    // 只有 ⌥⌘←→（浏览器的上一页 / 下一页之类）不算播放选单
    let browser: [[PlayerMenuItem]] = [[k(123, 2), k(124, 2), k(nil, 0, "[")]]
    check(PlayerMenuMatch.locate(.playPause, in: browser) == nil, "browserHasNoPlaybackMenu")
    check(PlayerMenuMatch.locate(.next, in: []) == nil, "emptyMenuBar")
    // 只有 ⌘→ 没有 ⌘← 也不算
    check(PlayerMenuMatch.locate(.next, in: [[k(124, 0)]]) == nil, "needsBothArrows")
}

if failures > 0 { print("\(failures) FAILED"); exit(1) }
print("ALL PASS")
