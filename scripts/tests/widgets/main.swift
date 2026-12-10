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

// MARK: - 捏合手势（PinchRecognizer / MultitouchDelivery，移植自 Lunchnpai）

/// n 根手指平均排在以 (0.5, 0.5) 为圆心、半径 r 的圆上
func ring(_ n: Int, radius r: Double) -> [TouchPoint] {
    (0..<n).map { i in
        let a = Double(i) / Double(n) * 2 * .pi
        return TouchPoint(x: 0.5 + r * cos(a), y: 0.5 + r * sin(a))
    }
}
func shifted(_ points: [TouchPoint], dx: Double, dy: Double = 0) -> [TouchPoint] {
    points.map { TouchPoint(x: $0.x + dx, y: $0.y + dy) }
}
func isCommit(_ p: PinchPhase) -> Bool { if case .ended(_, true) = p { return true }; return false }
func isChanged(_ p: PinchPhase) -> Bool { if case .changed = p { return true }; return false }

// pinchFiveFingerInFiresOnceThenOut
do {
    var rec = PinchRecognizer(threshold: 0.3, minFingers: 4, cooldown: 0.5)
    var events: [PinchDirection] = []
    var t = 0.0
    for r in stride(from: 0.30, through: 0.05, by: -0.01) {
        if let e = rec.process(ring(5, radius: r), at: t) { events.append(e) }
        t += 0.01
    }
    let repeatNone = rec.process(ring(5, radius: 0.05), at: t + 1) == nil
    let liftNone = rec.process([], at: t + 1.1) == nil
    var out: [PinchDirection] = []
    var t2 = t + 2
    for r in stride(from: 0.10, through: 0.30, by: 0.01) {
        if let e = rec.process(ring(5, radius: r), at: t2) { out.append(e) }
        t2 += 0.01
    }
    check(events == [.pinchIn] && repeatNone && liftNone && out == [.pinchOut], "pinchFiveFingerInFiresOnceThenOut")
}

// pinchProgressThenLatch
do {
    var rec = PinchRecognizer(threshold: 0.3, minFingers: 4, cooldown: 0)
    var ok = rec.track(ring(5, radius: 0.30), at: 0) == .none
    if case .changed(.pinchIn, let p) = rec.track(ring(5, radius: 0.30 * 0.85), at: 0.1) { ok = ok && abs(p - 0.5) < 0.01 } else { ok = false }
    if case .changed(.pinchIn, let p) = rec.track(ring(5, radius: 0.30 * 0.76), at: 0.2) { ok = ok && abs(p - 0.8) < 0.01 } else { ok = false }
    ok = ok && rec.track(ring(5, radius: 0.30 * 0.6), at: 0.3) == .ended(direction: .pinchIn, committed: true)
    ok = ok && rec.track(ring(5, radius: 0.1), at: 0.4) == .none && rec.track([], at: 0.5) == .none
    check(ok, "pinchProgressThenLatch")
}

// pinchSlowLiftCancelsAndReArms
do {
    var rec = PinchRecognizer(threshold: 0.3, minFingers: 4, cooldown: 0)
    _ = rec.track(ring(5, radius: 0.30), at: 0)
    _ = rec.track(ring(5, radius: 0.28), at: 0.5)
    _ = rec.track(ring(5, radius: 0.26), at: 1.0)
    var ok = rec.track(ring(2, radius: 0.26), at: 1.1) == .ended(direction: .pinchIn, committed: false)
    ok = ok && rec.track([], at: 1.2) == .none
    _ = rec.track(ring(5, radius: 0.30), at: 2)
    ok = ok && rec.track(ring(5, radius: 0.10), at: 2.1) == .ended(direction: .pinchIn, committed: true)
    check(ok, "pinchSlowLiftCancelsAndReArms")
}

// pinchInjectedEmptyFrameResolves（看门狗补的空白帧要能收尾）
do {
    var rec = PinchRecognizer(threshold: 0.3, minFingers: 4, cooldown: 0)
    _ = rec.track(ring(5, radius: 0.30), at: 0)
    var ok = isChanged(rec.track(ring(5, radius: 0.30 * 0.85), at: 0.1))
    ok = ok && rec.track([], at: 0.22) == .ended(direction: .pinchIn, committed: false)
    ok = ok && rec.track([], at: 0.3) == .none
    check(ok, "pinchInjectedEmptyFrameResolves")
}

// pinchFastFlickCommits
do {
    var rec = PinchRecognizer(threshold: 0.3, minFingers: 4, cooldown: 0)
    _ = rec.track(ring(5, radius: 0.30), at: 0)
    _ = rec.track(ring(5, radius: 0.30 * 0.94), at: 0.02)
    _ = rec.track(ring(5, radius: 0.30 * 0.85), at: 0.04)
    check(rec.track([], at: 0.05) == .ended(direction: .pinchIn, committed: true), "pinchFastFlickCommits")
}

// pinchFourFingersAcceptedThreeIgnored
do {
    var rec = PinchRecognizer(threshold: 0.3, minFingers: 4, cooldown: 0)
    var four: [PinchDirection] = []
    for r in stride(from: 0.30, through: 0.05, by: -0.02) {
        if let e = rec.process(ring(4, radius: r), at: 0) { four.append(e) }
    }
    var rec3 = PinchRecognizer(threshold: 0.3, minFingers: 4, cooldown: 0)
    var three: [PinchPhase] = []
    for r in stride(from: 0.30, through: 0.05, by: -0.02) { three.append(rec3.track(ring(3, radius: r), at: 0)) }
    check(four == [.pinchIn] && three.allSatisfy { $0 == .none }, "pinchFourFingersAcceptedThreeIgnored")
}

// pinchFiveOnlyIgnoresFour（设定「只认五指」）
do {
    var rec = PinchRecognizer(threshold: 0.3, minFingers: 5, cooldown: 0)
    var phases: [PinchPhase] = []
    for r in stride(from: 0.30, through: 0.05, by: -0.02) { phases.append(rec.track(ring(4, radius: r), at: 0)) }
    check(phases.allSatisfy { $0 == .none }, "pinchFiveOnlyIgnoresFour")
}

// pinchFingerCountChangeResetsBaseline
do {
    var rec = PinchRecognizer(threshold: 0.3, minFingers: 4, cooldown: 0)
    _ = rec.process(ring(4, radius: 0.30), at: 0)
    let a = rec.process(ring(5, radius: 0.18), at: 0.1) == nil
    let b = rec.process(ring(5, radius: 0.17), at: 0.2) == nil
    let c = rec.process(ring(5, radius: 0.12), at: 0.3) == .pinchIn
    check(a && b && c, "pinchFingerCountChangeResetsBaseline")
}

// pinchCooldownBlocksImmediateRepeat
do {
    var rec = PinchRecognizer(threshold: 0.3, minFingers: 4, cooldown: 0.5)
    _ = rec.process(ring(5, radius: 0.30), at: 0)
    var ok = rec.process(ring(5, radius: 0.10), at: 0.1) == .pinchIn
    _ = rec.process([], at: 0.15)
    _ = rec.process(ring(5, radius: 0.10), at: 0.2)
    ok = ok && rec.process(ring(5, radius: 0.30), at: 0.3) == nil
    _ = rec.process([], at: 0.4)
    _ = rec.process(ring(5, radius: 0.10), at: 1.0)
    ok = ok && rec.process(ring(5, radius: 0.30), at: 1.1) == .pinchOut
    check(ok, "pinchCooldownBlocksImmediateRepeat")
}

// pinchFourFingerSwipeNeverOpens（切桌面：四指横滑，间距晃动 15%）
do {
    var rec = PinchRecognizer(threshold: 0.3, minFingers: 4, cooldown: 0)
    var phases: [PinchPhase] = []
    for i in 0...20 {
        let k = Double(i) / 20
        let wobble = 1 - 0.15 * sin(.pi * k)
        phases.append(rec.track(shifted(ring(4, radius: 0.15 * wobble), dx: -0.3 * k), at: k * 0.3))
    }
    phases.append(rec.track([], at: 0.35))
    check(phases.allSatisfy { $0 == .none }, "pinchFourFingerSwipeNeverOpens")
}

// pinchVerticalSwipeWithFastLiftDoesNotFlick（指挥中心：快速上滑）
do {
    var rec = PinchRecognizer(threshold: 0.3, minFingers: 4, cooldown: 0)
    var phases: [PinchPhase] = []
    for i in 0...6 {
        let k = Double(i) / 6
        phases.append(rec.track(shifted(ring(4, radius: 0.15 * (1 - 0.1 * k)), dx: 0, dy: 0.25 * k), at: k * 0.06))
    }
    phases.append(rec.track([], at: 0.07))
    check(!phases.contains(where: isCommit) && !phases.contains(where: isChanged), "pinchVerticalSwipeWithFastLiftDoesNotFlick")
}

// pinchThatTurnsIntoSwipeRollsBack
do {
    var rec = PinchRecognizer(threshold: 0.3, minFingers: 4, cooldown: 0)
    _ = rec.track(ring(4, radius: 0.15), at: 0)
    var ok = isChanged(rec.track(ring(4, radius: 0.15 * 0.95), at: 0.02))
    ok = ok && rec.track(shifted(ring(4, radius: 0.15 * 0.95), dx: 0.1), at: 0.04) == .ended(direction: .pinchIn, committed: false)
    ok = ok && rec.track(ring(4, radius: 0.05), at: 0.06) == .none && rec.track([], at: 0.08) == .none
    _ = rec.track(ring(4, radius: 0.15), at: 1)
    ok = ok && rec.track(ring(4, radius: 0.05), at: 1.1) == .ended(direction: .pinchIn, committed: true)
    check(ok, "pinchThatTurnsIntoSwipeRollsBack")
}

// pinchWithDriftingCentroidStillCommits（真实五指捏合：重心会偏一点）
do {
    let start = [TouchPoint(x: 0.30, y: 0.70), TouchPoint(x: 0.42, y: 0.75), TouchPoint(x: 0.54, y: 0.74),
                 TouchPoint(x: 0.65, y: 0.68), TouchPoint(x: 0.35, y: 0.30)]
    let target = TouchPoint(x: 0.48, y: 0.60)
    var rec = PinchRecognizer(threshold: 0.3, minFingers: 4, cooldown: 0)
    var committed = false
    for i in 0...10 {
        let k = Double(i) / 10 * 0.7
        let frame = start.map { TouchPoint(x: $0.x + (target.x - $0.x) * k, y: $0.y + (target.y - $0.y) * k) }
        if rec.track(frame, at: Double(i) * 0.02) == .ended(direction: .pinchIn, committed: true) { committed = true }
    }
    check(committed, "pinchWithDriftingCentroidStillCommits")
}

// pinchWobbleBackPastStartNeverFlipsDirection
do {
    var rec = PinchRecognizer(threshold: 0.3, minFingers: 4, cooldown: 0)
    _ = rec.track(ring(4, radius: 0.15), at: 0)
    var ok = isChanged(rec.track(ring(4, radius: 0.14), at: 0.02))
    ok = ok && rec.track(ring(4, radius: 0.16), at: 0.04) == .changed(direction: .pinchIn, progress: 0)
    ok = ok && rec.track([], at: 0.06) == .ended(direction: .pinchIn, committed: false)
    check(ok, "pinchWobbleBackPastStartNeverFlipsDirection")
}

// pinchFingerLandingMidPinchRollsBack
do {
    var rec = PinchRecognizer(threshold: 0.3, minFingers: 4, cooldown: 0)
    _ = rec.track(ring(4, radius: 0.15), at: 0)
    var ok = isChanged(rec.track(ring(4, radius: 0.135), at: 0.02))
    ok = ok && rec.track(ring(5, radius: 0.135), at: 0.04) == .ended(direction: .pinchIn, committed: false)
    ok = ok && isChanged(rec.track(ring(5, radius: 0.10), at: 0.06))
    ok = ok && rec.track(ring(5, radius: 0.09), at: 0.08) == .ended(direction: .pinchIn, committed: true)
    check(ok, "pinchFingerLandingMidPinchRollsBack")
}

// pinchSwipeWithRestingThumbIsNotAPinch（大拇指放着、四指上下滑）
do {
    let thumb = TouchPoint(x: 0.346, y: 0.142)
    let fingers = [TouchPoint(x: 0.62, y: 0.80), TouchPoint(x: 0.72, y: 0.84),
                   TouchPoint(x: 0.80, y: 0.83), TouchPoint(x: 0.88, y: 0.78)]
    var ok = true
    for dy in [-0.25, 0.2] {
        var rec = PinchRecognizer(threshold: 0.3, minFingers: 4, cooldown: 0)
        var phases: [PinchPhase] = []
        for i in 0...30 {
            let k = Double(i) / 30
            phases.append(rec.track(fingers.map { TouchPoint(x: $0.x, y: $0.y + dy * k) } + [thumb], at: k * 0.24))
        }
        phases.append(rec.track([], at: 0.25))
        ok = ok && phases.allSatisfy { $0 == .none }
    }
    check(ok, "pinchSwipeWithRestingThumbIsNotAPinch")
}

// pinchPartialThenGradualLiftEndsOnce（手指一根根抬：5→4→3→2→0）
do {
    var rec = PinchRecognizer(threshold: 0.3, minFingers: 4, cooldown: 0)
    _ = rec.track(ring(5, radius: 0.30), at: 0)
    let started = isChanged(rec.track(ring(5, radius: 0.30 * 0.85), at: 0.1))
    var phases: [PinchPhase] = []
    phases.append(rec.track(ring(4, radius: 0.30 * 0.85), at: 0.11))
    phases.append(rec.track(ring(3, radius: 0.30 * 0.85), at: 0.12))
    phases.append(rec.track(ring(2, radius: 0.30 * 0.85), at: 0.13))
    phases.append(rec.track([], at: 0.14))
    let ended = phases.filter { if case .ended = $0 { return true }; return false }
    check(started && ended == [.ended(direction: .pinchIn, committed: false)], "pinchPartialThenGradualLiftEndsOnce")
}

// pinchCommittedThenGradualLiftReArms
do {
    var rec = PinchRecognizer(threshold: 0.3, minFingers: 4, cooldown: 0)
    _ = rec.track(ring(5, radius: 0.30), at: 0)
    var ok = rec.track(ring(5, radius: 0.10), at: 0.1) == .ended(direction: .pinchIn, committed: true)
    for n in [4, 3, 2, 1, 0] { _ = rec.track(ring(n, radius: 0.10), at: 0.2 + Double(5 - n) * 0.01) }
    _ = rec.track(ring(5, radius: 0.30), at: 1.0)
    ok = ok && rec.track(ring(5, radius: 0.10), at: 1.1) == .ended(direction: .pinchIn, committed: true)
    check(ok, "pinchCommittedThenGradualLiftReArms")
}

// multitouchGradualLiftDeliversEmptyFrame（帧过滤要放行最后的空白帧）
do {
    var previous: Int32 = 5
    var delivered: [Int32] = []
    for n: Int32 in [4, 3, 2, 1, 0] {
        if MultitouchDelivery.shouldDeliver(count: n, previous: previous, threshold: 4) {
            delivered.append(n)
            previous = n
        }
    }
    check(delivered.contains(0), "multitouchGradualLiftDeliversEmptyFrame")
}

// multitouchOrdinaryUseDropped（日常一、二指操作不叫醒主线程）
do {
    var previous: Int32 = 0
    var delivered = 0
    for n: Int32 in [1, 1, 2, 2, 1, 0, 1, 2, 0] {
        if MultitouchDelivery.shouldDeliver(count: n, previous: previous, threshold: 4) { delivered += 1; previous = n }
    }
    check(delivered == 0, "multitouchOrdinaryUseDropped")
}

// seedCopiesMissingKeys
do {
    let r = XPDefaults.seed(from: ["dockPins": Data([1]), "uiScale": 1.1], existing: ["uiScale"])
    check(r.keys.sorted() == ["dockPins"], "seedCopiesMissingKeys")
}
// seedSkipsStateKeys
do {
    let r = XPDefaults.seed(from: ["ignoredVersion": "2.19.0", "hideSystemDock": true,
                                   "savedSystemDockValid": true, "dockEdge": "top", "previewMode": "all"],
                            existing: [])
    check(r.keys.sorted() == ["previewMode"], "seedSkipsStateKeys")
}

// hexParses
do {
    let c = XPValues.rgba("#3C81F3")
    check(c != nil && abs(c!.r - 0x3C/255.0) < 1e-9 && abs(c!.b - 0xF3/255.0) < 1e-9 && c!.a == 1, "hexParses")
    check(XPValues.rgba("3C81F3") == nil && XPValues.rgba("#XYZ123") == nil, "hexRejectsBad")
}
// chineseFontFallback
do {
    check(XPValues.chineseFontFamily(installed: ["PMingLiU", "PingFang TC"]) == "PMingLiU", "fontPrefersPMingLiU")
    check(XPValues.chineseFontFamily(installed: ["新細明體"]) == "新細明體", "fontAcceptsChineseName")
    check(XPValues.chineseFontFamily(installed: ["LiSong Pro", "PingFang TC"]) == "LiSong Pro", "fontFallsToLiSong")
    check(XPValues.chineseFontFamily(installed: []) == "PingFang TC", "fontFallsToPingFang")
}
// xpSwitcherValues
do {
    let edges = XPValues.raisedEdgeTopLeft + XPValues.raisedEdgeBottomRight
        + XPValues.sunkenEdgeTopLeft + XPValues.sunkenEdgeBottomRight
    check(edges.allSatisfy { XPValues.rgba($0) != nil }, "bevelColorsParse")
    check(XPValues.switcherTitle("文件 1", minimized: false) == "文件 1", "switcherTitlePlain")
    check(XPValues.switcherTitle("文件 1", minimized: true) == "文件 1（已最小化）", "switcherTitleMinimized")
}

// XPTaskbarFit

func s(_ n: Int, always: Bool = false, never: Bool = false) -> XPTaskbarFit.Slot {
    XPTaskbarFit.Slot(windows: n, alwaysMerge: always, neverMerge: never)
}
check(XPTaskbarFit.fit([s(1), s(1), s(1)], mode: .shrinkThenGroup, available: 1000)
      == .init(merged: [], buttonWidth: 160), "fitsAtMaxWidth")
check(XPTaskbarFit.fit([s(1), s(1), s(1), s(1), s(1)], mode: .shrinkThenGroup, available: 500)
      == .init(merged: [], buttonWidth: 97), "shrinksBeforeGrouping")
check(XPTaskbarFit.fit([s(1), s(4), s(2)], mode: .shrinkThenGroup, available: 300)
      == .init(merged: [1], buttonWidth: 72), "groupsMostWindowsWhenBelowMin")
check(XPTaskbarFit.fit([s(3), s(3)], mode: .shrinkThenGroup, available: 150)
      == .init(merged: [0, 1], buttonWidth: 73), "tieMergesRightmostFirst")
check(XPTaskbarFit.fit([s(5, never: true), s(2)], mode: .shrinkThenGroup, available: 200)
      == .init(merged: [1], buttonWidth: 60), "neverMergeRespected")
check(XPTaskbarFit.fit([s(4, always: true), s(1)], mode: .shrinkThenGroup, available: 400)
      == .init(merged: [], buttonWidth: 160), "alwaysMergeCountsAsOne")
check(XPTaskbarFit.fit([s(1), s(4), s(2)], mode: .shrinkOnly, available: 300)
      == .init(merged: [], buttonWidth: 60), "shrinkOnlyNeverGroups")
check(XPTaskbarFit.fit([s(1), s(4), s(2)], mode: .byApp, available: 300)
      == .init(merged: [], buttonWidth: 98), "byAppOneButtonEach")
check(XPTaskbarFit.fit([], mode: .shrinkThenGroup, available: 300).buttonWidth == 160, "emptyIsMax")
check(XPTaskbarFit.fit([s(0)], mode: .shrinkThenGroup, available: 100).buttonWidth == 100, "windowlessIsOneButton")
// fitIsStableAtBoundary：同一輸入重複算結果相同；多一扇視窗最多多合併一格
do {
    let a = XPTaskbarFit.fit([s(2), s(3), s(1)], mode: .shrinkThenGroup, available: 380)
    let b = XPTaskbarFit.fit([s(2), s(3), s(1)], mode: .shrinkThenGroup, available: 380)
    let c = XPTaskbarFit.fit([s(2), s(4), s(1)], mode: .shrinkThenGroup, available: 380)
    check(a == b && c.merged.count - a.merged.count <= 1, "fitIsStableAtBoundary")
}

// XPFlash：工作列按鈕「需要注意」閃 7 次（每相位 0.53s），閃完停在橘色
check(XPFlash.isOrange(elapsed: 0), "flashStartsOrange")
check(!XPFlash.isOrange(elapsed: 0.6), "flashSecondPhaseNormal")
check(XPFlash.isOrange(elapsed: 1.1), "flashThirdPhaseOrange")
check(!XPFlash.isOrange(elapsed: 7.0), "flashLastNormalPhase")
check(XPFlash.isOrange(elapsed: 7.5) && XPFlash.isOrange(elapsed: 100), "flashEndsSteadyOrange")

// XPTrayLayout：主版六個小工具位置對應成 XP 的兩區；XPClockText：通知區時鐘與長日期
check(XPTrayLayout.zone(.beforeStart) == .afterQuickLaunch && XPTrayLayout.zone(.barLeading) == .afterQuickLaunch,
      "widgetsLeftGoAfterQuickLaunch")
check(XPTrayLayout.zone(.barTrailing) == .tray && XPTrayLayout.zone(.afterBar) == .tray, "widgetsRightGoToTray")
do {
    // 兩區各自照槽位先後、槽內照偏好先後
    let ws = [TaskbarWidget(kind: .salary, slot: .afterBar), TaskbarWidget(kind: .systemStats, slot: .afterStart),
              TaskbarWidget(kind: .nowPlaying, slot: .barTrailing), TaskbarWidget(kind: .folder(UUID()), slot: .beforeStart)]
    let a = WidgetArrangement.arrange(ws, isVisible: { _ in true }, hasTabs: true)
    check(XPTrayLayout.widgets(a, in: .afterQuickLaunch).map(\.id) == [ws[3].id, ws[1].id]
          && XPTrayLayout.widgets(a, in: .tray).map(\.id) == [ws[2].id, ws[0].id], "widgetsSplitKeepsSlotOrder")
}
do {
    var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Asia/Taipei")!
    cal.locale = Locale(identifier: "zh_Hant_TW")
    func d(_ h: Int, _ m: Int) -> Date { cal.date(from: DateComponents(year: 2026, month: 12, day: 9, hour: h, minute: m))! }
    check(XPClockText.short(d(15, 42), calendar: cal) == "下午 03:42", "clockAfternoonPadded")
    check(XPClockText.short(d(0, 5), calendar: cal) == "上午 12:05", "clockMidnight")
    check(XPClockText.short(d(12, 0), calendar: cal) == "下午 12:00", "clockNoon")
    check(XPClockText.long(d(15, 42), calendar: cal) == "2026年12月9日 星期三", "clockLongDate")
}

// XPFlash.phaseDates：閃爍的重畫時間表只排到閃完那一刻（之後穩定橘色，不再每 0.53s 重畫）
do {
    let t0 = Date(timeIntervalSince1970: 1000)
    let mid = XPFlash.phaseDates(start: t0, now: t0.addingTimeInterval(1.0))
    check(mid.count == 14 && mid.first == t0.addingTimeInterval(1.0)
          && abs(mid.last!.timeIntervalSince(t0) - 0.53 * 14) < 1e-6, "flashScheduleStopsAtEnd")
    check(XPFlash.phaseDates(start: t0, now: t0.addingTimeInterval(10)).count == 1, "flashScheduleDoneIsStatic")
}

// XPStartMenuLayout：開始選單左欄的「最近使用」與拖進資料夾的判定
// 選單高度跟著內容長（FIX-1）：左欄 = 上下留白 6×2 + 已固定 ×34 +（兩者都有時）分隔 9 + 最近 ×34
// + 分隔 9 + 搜尋框 22 + 分隔 9 + 所有程式 30；本體 = max(左欄, 右欄 229)；總高 = 橫幅＋橘線 62 + 本體 + 底列 36
do {
    let m = XPStartMenuLayout.Metrics(rowHeight: 34, separatorHeight: 9, columnPaddingV: 6, searchBoxHeight: 22,
                                      allProgramsHeight: 30, emptyListHeight: 68, rightColumnHeight: 229,
                                      headerHeight: 62, bottomHeight: 36)
    func h(_ p: Int, _ avail: Int, cap: CGFloat = 2000, max: Int = 8) -> XPStartMenuLayout.MenuSize {
        XPStartMenuLayout.menuSize(pinnedCount: p, recentAvailable: avail, maxRecent: max, metrics: m, cap: cap)
    }
    check(h(9, 8) == .init(height: 767, recentCount: 8), "menuGrowsWithPinnedAndRecent")
    check(h(9, 12) == .init(height: 767, recentCount: 8), "menuRecentCappedAtMax")
    check(h(0, 0) == .init(height: 327, recentCount: 0), "menuEmptyUsesRightColumnHeight")
    check(h(0, 8) == .init(height: 452, recentCount: 8), "menuNoPinnedNoSeparator")
    check(h(1, 8) == .init(height: 495, recentCount: 8), "menuPinnedAndRecentSeparator")
    check(h(9, 8, cap: 600) == .init(height: 597, recentCount: 3), "menuTrimsRecentFromEndToFitCap")
    check(h(20, 5, cap: 600) == .init(height: 600, recentCount: 1), "menuKeepsOneRecentWhenPinnedOverflow")
    check(h(20, 0, cap: 600) == .init(height: 600, recentCount: 0), "menuNoRecentWhenNoneAvailable")
    check(h(3, 8, cap: 400) == .init(height: 393, recentCount: 3) && h(3, 8, cap: 300) == .init(height: 300, recentCount: 1),
          "menuCapTrimsToFitOrClampsAtOne")
}
check(XPStartMenuLayout.recentIDs(["a", "b", "a", "c", "x", "d"], pinned: ["b"], limit: 2,
                                  resolvable: { $0 != "x" }) == ["a", "c"], "recentSkipsPinnedDupesUnknown")
check(XPStartMenuLayout.recentIDs(["a"], pinned: [], limit: 0, resolvable: { _ in true }).isEmpty, "recentZeroLimit")
// 拖 App 經過資料夾列（I4）：中段 = 放進去；離被拖那列較遠的 1/4 = 換位置；靠近那側的 1/4 = 不動
do {
    let row = CGRect(x: 0, y: 100, width: 190, height: 34)
    func a(_ y: CGFloat, down: Bool) -> XPStartMenuLayout.FolderDropAction {
        XPStartMenuLayout.folderDropAction(pointerY: y, row: row, draggingDown: down)
    }
    check(a(117, down: true) == .drop && a(117, down: false) == .drop, "folderDropMiddle")
    check(a(105, down: true) == .none && a(130, down: false) == .none, "folderDropNearQuarterDoesNothing")
    check(a(130, down: true) == .reorder && a(105, down: false) == .reorder, "folderDropFarQuarterReorders")
    check(a(100, down: true) == .none && a(133.9, down: true) == .reorder, "folderDropEdgesInclusive")
}

// XPMenuLayout：層疊選單分欄與飛出位置（座標系：原點左上、y 向下，與 tabFrames 同）
check(XPMenuLayout.columns(count: 0, maxRows: 10).isEmpty, "columnsEmpty")
check(XPMenuLayout.columns(count: 5, maxRows: 10) == [0..<5], "columnsSingle")
check(XPMenuLayout.columns(count: 25, maxRows: 10) == [0..<10, 10..<20, 20..<25], "columnsSplit")
check(XPMenuLayout.columns(count: 3, maxRows: 0) == [0..<1, 1..<2, 2..<3], "columnsMinOneRow")
do {
    let screen = CGRect(x: 0, y: 0, width: 1000, height: 800)
    let p = XPMenuLayout.origin(anchor: CGRect(x: 100, y: 400, width: 190, height: 30),
                                size: CGSize(width: 200, height: 300), screen: screen)
    check(p == CGPoint(x: 290, y: 400), "flyoutOpensRight")
    let q = XPMenuLayout.origin(anchor: CGRect(x: 700, y: 400, width: 190, height: 30),
                                size: CGSize(width: 400, height: 300), screen: screen)
    check(q.x == 300, "columnsFlipLeftWhenNoRoom")
    let r = XPMenuLayout.origin(anchor: CGRect(x: 100, y: 700, width: 190, height: 30),
                                size: CGSize(width: 200, height: 300), screen: screen)
    check(r.y == 500, "flyoutPushedUpIntoScreen")
    // 左右都放不下（直立小螢幕、App 很多）：貼螢幕左緣，不跑出螢幕
    let s = XPMenuLayout.origin(anchor: CGRect(x: 100, y: 400, width: 190, height: 30),
                                size: CGSize(width: 900, height: 300), screen: screen)
    check(s.x == 0, "flyoutClampedToScreenLeft")
    // 副螢幕在主螢幕左邊（x 為負）也照樣夾在那個螢幕裡
    let side = CGRect(x: -800, y: -200, width: 800, height: 600)
    let t = XPMenuLayout.origin(anchor: CGRect(x: -700, y: 300, width: 190, height: 30),
                                size: CGSize(width: 700, height: 500), screen: side)
    check(t == CGPoint(x: -800, y: -100), "flyoutClampedOnSecondaryScreen")
}
// 右鍵選單：從指標往右下開，放不下就往左 / 往上翻（座標系同上）
do {
    let screen = CGRect(x: 0, y: 25, width: 1000, height: 775)
    let size = CGSize(width: 200, height: 300)
    check(XPMenuLayout.contextOrigin(point: CGPoint(x: 100, y: 100), size: size, screen: screen)
          == CGPoint(x: 100, y: 100), "contextOpensDownRight")
    // 工作列（螢幕底）上右鍵：下緣貼指標往上開
    check(XPMenuLayout.contextOrigin(point: CGPoint(x: 100, y: 785), size: size, screen: screen)
          == CGPoint(x: 100, y: 485), "contextFlipsUpAtBottom")
    // 螢幕右緣：右緣貼指標往左開
    check(XPMenuLayout.contextOrigin(point: CGPoint(x: 900, y: 785), size: size, screen: screen)
          == CGPoint(x: 700, y: 485), "contextFlipsLeftAtRightEdge")
    // 上下都放不下（選單比螢幕還高）：貼螢幕頂（選單列下面）
    check(XPMenuLayout.contextOrigin(point: CGPoint(x: 100, y: 400), size: CGSize(width: 200, height: 900),
                                     screen: screen).y == 25, "contextClampedToScreenTop")
    // 左右都放不下：貼螢幕左緣
    check(XPMenuLayout.contextOrigin(point: CGPoint(x: 300, y: 100), size: CGSize(width: 900, height: 100),
                                     screen: screen).x == 0, "contextClampedToScreenLeft")
    // 副螢幕在主螢幕左邊（x 為負）
    let side = CGRect(x: -800, y: -200, width: 800, height: 600)
    check(XPMenuLayout.contextOrigin(point: CGPoint(x: -100, y: 350), size: size, screen: side)
          == CGPoint(x: -300, y: 50), "contextFlipsOnSecondaryScreen")
}
// 欄寬：總寬超過螢幕就把每欄縮到放得下
check(XPMenuLayout.columnWidth(natural: 220, columns: 3, screenWidth: 1000) == 220, "columnWidthNatural")
check(XPMenuLayout.columnWidth(natural: 220, columns: 5, screenWidth: 1000) == 200, "columnWidthShrinksToScreen")
check(XPMenuLayout.columnWidth(natural: 220, columns: 0, screenWidth: 1000) == 220, "columnWidthNoColumns")

// XP 浮層整窗大小：內容 + 左右各 3px 藍邊、上面 29pt 標題列、下面 3px 底邊
check(XPValues.windowSize(content: CGSize(width: 860, height: 520)) == CGSize(width: 866, height: 552), "xpWindowSize")
// 搜尋浮窗內容高 = 本體內距 8×2 + 頁籤 20+2 + 面板內距 10×2 + 文字框列 23 + 間距 6 + 提示列 14
check(XPValues.webSearchContentHeight == 101, "xpWebSearchContentHeight")
check([XPValues.contentFill, XPValues.contentText, XPValues.folderCellHoverFill.hex].allSatisfy { XPValues.rgba($0) != nil },
      "xpPopupColorsParse")

// XPBarPlacement：條貼在螢幕最底邊還是可用區底邊（螢幕座標，原點左下）
do {
    let screen = CGRect(x: 0, y: 0, width: 1710, height: 1112)
    func bottom(_ reserved: CGFloat, in s: CGRect) -> CGFloat {
        XPBarPlacement.bottom(screen: s, visible: CGRect(x: s.minX, y: s.minY + reserved, width: s.width,
                                                         height: s.height - reserved - 38))
    }
    check(bottom(0, in: screen) == 0, "barBottomNoReserve")
    // 雙螢幕時系統在筆電螢幕底部多留一點點：條照樣貼底，不露出桌布
    check(bottom(1, in: screen) == 0, "barBottomIgnoresOnePointReserve")
    check(bottom(4, in: screen) == 0, "barBottomIgnoresSmallReserve")
    // 系統 Dock 常駐（保留一大截）：停在 Dock 上方
    check(bottom(70, in: screen) == 70, "barBottomStaysAboveDock")
    // 筆電螢幕在主螢幕下方 / 旁邊（y 不是 0）
    let below = CGRect(x: 200, y: -1112, width: 1710, height: 1112)
    check(bottom(1, in: below) == -1112, "barBottomSecondaryScreen")
    check(bottom(70, in: below) == -1042, "barBottomSecondaryScreenAboveDock")
}

// missionControl*：系统 Dock 露出来（App 要求注意、鼠标碰底边）不能当成调度中心
do {
    typealias MC = MissionControlDetection
    let screen = CGSize(width: 1710, height: 1112), second = CGSize(width: 2560, height: 1440)
    let dock = MC.Window(owner: "Dock", layer: 20, size: screen)
    let manager = MC.Window(owner: "WindowManager", layer: 19, size: screen)
    func active(_ ids: [String]?, _ windows: [MC.Window]) -> Bool {
        MC.isActive(dockIdentifiers: ids, windows: windows, screens: [screen, second])
    }
    check(!active([], [dock]), "missionControlDockRevealIsNotActive")
    check(!active(["somethingElse"], [dock]), "missionControlUnknownGroupIsNotActive")
    check(active(["mc"], [dock, manager]), "missionControlActive")
    check(active(["appexpose"], [dock, manager]), "missionControlAppExposeActive")
    check(active(["mc"], [MC.Window(owner: "Dock", layer: 20, size: second)]), "missionControlOnSecondScreen")
    check(!active(["mc"], []), "missionControlNeedsDockWindow")
    check(!active([], [dock, manager]), "missionControlIdentifiersWinOverWindows")
    // 问不到无障碍树（没权限 / Dock 没回应）：退回看 WindowManager 的窗口
    check(active(nil, [dock, manager]), "missionControlFallbackActive")
    check(!active(nil, [dock]), "missionControlFallbackDockReveal")
    check(!active(nil, [dock, MC.Window(owner: "WindowManager", layer: 14, size: CGSize(width: 1710, height: 134))]),
          "missionControlFallbackIgnoresSmallWindow")
    check(!MC.dockCoversScreen([MC.Window(owner: "Dock", layer: 20, size: CGSize(width: 800, height: 80))], screens: [screen]),
          "missionControlSmallDockWindow")
}

// usableArea*：Dock 自动隐藏时不扣它的位子（系统会把调度中心里露出来的 Dock 算进 visibleFrame）
do {
    let screen = CGRect(x: 0, y: 0, width: 1710, height: 1112)
    let normal = CGRect(x: 0, y: 0, width: 1710, height: 1074)
    let stale = CGRect(x: 0, y: 50, width: 1710, height: 1024)
    check(UsableArea.rect(screen: screen, visible: stale, dockAutohides: true) == normal, "usableAreaIgnoresHiddenDock")
    check(UsableArea.rect(screen: screen, visible: normal, dockAutohides: true) == normal, "usableAreaUnchangedWhenDockHidden")
    check(UsableArea.rect(screen: screen, visible: stale, dockAutohides: false) == stale, "usableAreaKeepsShownDock")
    // Dock 停在左边：左右都还给条
    check(UsableArea.rect(screen: screen, visible: CGRect(x: 60, y: 0, width: 1650, height: 1074), dockAutohides: true) == normal,
          "usableAreaIgnoresHiddenSideDock")
    // 副屏原点不在 (0,0)
    let second = CGRect(x: -2560, y: 300, width: 2560, height: 1440)
    check(UsableArea.rect(screen: second, visible: CGRect(x: -2560, y: 350, width: 2560, height: 1365), dockAutohides: true)
          == CGRect(x: -2560, y: 300, width: 2560, height: 1415), "usableAreaOnSecondScreen")
}

if failures > 0 { print("\(failures) FAILED"); exit(1) }
print("ALL PASS")
