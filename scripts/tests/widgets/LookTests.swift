import Foundation
import CoreGraphics

// 长相 / 内容的纯逻辑测试，由 main.swift 呼叫

func runLookTests() {
    lookModelTests()
    lookLayoutTests()
    lookMetricsTests()
    clockTests()
}

/// `row("start apps +clock")`：`+` = 和左边连成一块；`text` 反过来印
private func row(_ s: String) -> [LookItem] {
    s.split(separator: " ").map { part in
        let joined = part.hasPrefix("+")
        return LookItem(kind: LookItem.Kind(rawValue: String(joined ? part.dropFirst() : part))!, joinsPrevious: joined)
    }
}
private func text(_ items: [LookItem]) -> String {
    items.map { ($0.joinsPrevious ? "+" : "") + $0.kind.rawValue }.joined(separator: " ")
}
private func show(_ pieces: [LookPiece]) -> String {
    pieces.map { $0.kinds.map(\.rawValue).joined(separator: " ") }.joined(separator: " | ")
}

// MARK: - 长相的资料模型

private let plain = Look.make(.plain), large = Look.make(.largeIcons), slim = Look.make(.compact)

private func lookModelTests() {
    check(plain.height == 42 && plain.apps.iconSize == 18 && plain.apps.windowNameCap == 160 && plain.gap == 10, "plainDefaults")
    check(plain.items.map(\.kind) == [.start, .search, .apps] && plain.name == "平常" && plain.template == .plain, "plainItems")
    check(large.height == 58 && large.apps.iconSize == 36 && !large.apps.showNames && large.apps.showRunningDot
          && large.apps.spacing == 0 && large.apps.groupSpacing == 4 && large.widgetDefaults.compact
          && large.startIconSize == 24 && large.searchIconSize == 21, "largeIconsDefaults")
    check(slim.height == 34 && slim.cornerFraction == 0.45 && slim.gap == 5 && !slim.apps.showBadge
          && slim.widgetDefaults.compact && slim.widgetDefaults.fontSize == 11, "compactDefaults")

    // 范本只动尺寸和样式
    var mine = plain
    mine.items.append(LookItem(kind: .clock)); mine.edge = .top; mine.scale = 1.1; mine.glassStyle = .solid
    mine.barTint = LookColor(r: 1, g: 0, b: 0, a: 0.3); mine.idleOpacity = 0.5; mine.startSymbol = "star"
    mine.apps.grouping = .always; mine.widgets["clock"] = WidgetOptions(showDate: false)
    let big = mine.applying(.largeIcons)
    check(big.items == mine.items && big.edge == .top && big.scale == 1.1 && big.glassStyle == .solid
          && big.barTint == mine.barTint && big.idleOpacity == 0.5 && big.startSymbol == "star"
          && big.apps.grouping == .always && big.id == mine.id && big.name == mine.name, "applyingKeepsArrangementAndColors")
    check(big.height == 58 && big.template == .largeIcons && big.options(for: .clock).compact
          && !big.options(for: .clock).showDate, "applyingRestylesWidgets")
    check(big.options(for: .salary) == big.widgetDefaults, "untouchedWidgetsUseDefaults")

    // 还原：回到自己那个范本；没有范本的不动
    var tweaked = big; tweaked.height = 66; tweaked.apps.iconSize = 20
    check(tweaked.resetToTemplate().height == 58 && tweaked.resetToTemplate().items == mine.items, "resetToOwnTemplate")
    var custom = tweaked; custom.template = nil
    check(custom.resetToTemplate() == custom, "resetWithoutTemplateIsNoop")

    // normalized
    var bad = plain; bad.height = 500; bad.scale = 0.1; bad.apps.fontSize = 99; bad.widgetDefaults.titleCap = 1
    bad.items = [LookItem(kind: .clock, joinsPrevious: true), LookItem(kind: .clock)]
    bad.widgets["clock"] = WidgetOptions(fontSize: 2)
    bad.barTint = LookColor(r: 3, g: -1, b: 0.5, a: 9)
    let good = bad.normalized()
    check(good.height == 66 && good.scale == 0.8 && good.apps.fontSize == 17 && good.widgetDefaults.titleCap == 40
          && good.widgets["clock"]?.fontSize == 10 && good.barTint == LookColor(r: 1, g: 0, b: 0.5, a: 1), "normalizedClamps")
    check(good.items.map(\.kind) == [.clock, .apps] && !good.items[0].joinsPrevious, "normalizedItems")

    // decodeKeepsGoodFields：不认得的元件、坏掉的栏位只丢那一项
    let json = #"{"name":"舊的","height":"壞","gap":7,"apps":{"iconSize":20,"showBadge":"?"},"# +
        #""widgets":{"clock":{"compact":true},"salary":7},"# +
        #""items":[{"kind":"start"},{"kind":"hologram"},{"kind":"apps"},{"kind":"folder:壞的"},{"joinsPrevious":true}]}"#
    let read = try? JSONDecoder().decode(Look.self, from: Data(json.utf8))
    check(read?.name == "舊的" && read?.gap == 7 && read?.height == 42 && read?.items.map(\.kind) == [.start, .apps],
          "decodeKeepsGoodFields")
    check(read?.apps.iconSize == 20 && read?.apps.showBadge == true && read?.widgets["clock"]?.compact == true
          && read?.widgets["salary"] == nil, "decodeKeepsGoodNestedFields")
    let folder = LookItem.Kind.folder(UUID())
    mine.items.append(LookItem(kind: folder, joinsPrevious: true))
    check((try? JSONDecoder().decode(Look.self, from: JSONEncoder().encode(mine))) == mine, "lookRoundTrip")
    check(LookItem.Kind(rawValue: folder.rawValue) == folder && folder.isWidget && !LookItem.Kind.search.isWidget, "kindRawValue")
}

// MARK: - 分块与排列

private func lookLayoutTests() {
    let all: (LookItem.Kind) -> Bool = { _ in true }
    func pieces(_ s: String, hide: Set<LookItem.Kind> = [], tabs: Bool = true) -> [LookPiece] {
        LookLayout.pieces(row(s), isVisible: { !hide.contains($0) }, hasTabs: tabs)
    }
    check(show(pieces("start search apps +systemStats nowPlaying")) == "start | search | apps systemStats | nowPlaying", "piecesJoin")
    check(pieces("start apps +systemStats").map(\.hasApps) == [false, true], "piecesKnowApps")
    check(show(pieces("start nowPlaying +clock apps", hide: [.nowPlaying])) == "start | clock | apps", "hiddenHeadDoesNotMergeNeighbours")
    check(show(pieces("start +nowPlaying +clock apps", hide: [.nowPlaying])) == "start clock | apps", "hiddenMiddleKeepsPiece")
    check(show(pieces("start +apps +clock nowPlaying", tabs: false)) == "start | clock | nowPlaying", "noTabsSplitsAppPiece")

    check(LookLayout.handleSide(pieces("start apps")) == .left && LookLayout.handleSide(pieces("apps clock")) == .right
          && LookLayout.handleSide(pieces("apps")) == nil
          && LookLayout.handleSide(pieces("start apps", tabs: false)) == nil, "handleSide")

    let w: (LookItem.Kind) -> CGFloat = { $0 == .start || $0 == .search ? 42 : ($0 == .apps ? 0 : 100) }
    check(LookLayout.fixedWidth(pieces("start search apps +systemStats nowPlaying"), gap: 10, width: w) == 314, "fixedWidth")
    func drop(_ max: CGFloat) -> Set<LookItem.Kind> {
        LookLayout.dropped(row("start search apps clock salary nowPlaying"), isVisible: all, hasTabs: true,
                           gap: 10, minTabs: 56, maxWidth: max, width: w)
    }
    check(drop(490).isEmpty && drop(489) == [.nowPlaying], "fittingDropsRightmostFirst")
    check(drop(50) == [.clock, .salary, .nowPlaying], "fittingNeverDropsStartSearchApps")
    // 看不见的不算宽度，也不会被「收起」
    check(LookLayout.dropped(row("apps clock salary"), isVisible: { $0 != .salary }, hasTabs: true, gap: 10,
                             minTabs: 56, maxWidth: 170, width: w).isEmpty, "fittingIgnoresHidden")

    check(text(LookEditing.move(.search, to: 0, in: row("start search apps"))) == "search start apps", "moveToFront")
    check(text(LookEditing.move(.clock, to: 2, in: row("start apps +salary clock"))) == "start apps +clock +salary", "moveIntoPieceJoins")
    check(text(LookEditing.move(.apps, to: 0, in: row("start apps +salary"))) == "apps start salary", "moveHeadLeavesNewHead")
    check(text(LookEditing.move(.clock, to: 1, in: row("start apps clock"))) == "start clock apps", "moveBetweenPiecesStaysAlone")
    check(text(LookEditing.move(.clock, to: 9, in: row("start clock apps"))) == "start apps clock", "moveClampsIndex")
    check(text(LookEditing.move(.salary, to: 1, in: row("apps +salary clock"))) == "apps +salary clock", "moveToSamePlaceKeepsJoin")
    check(text(LookEditing.remove(.clock, from: row("apps +clock +salary"))) == "apps +salary", "removeMiddle")
    check(text(LookEditing.remove(.clock, from: row("apps clock +salary"))) == "apps salary", "removeHeadLeavesNewHead")
    check(text(LookEditing.remove(.apps, from: row("start apps"))) == "start apps", "appsCannotBeRemoved")
    check(text(LookEditing.add(.clock, to: row("apps clock"))) == "apps clock", "addRejectsDuplicate")
    check(text(LookEditing.add(.salary, to: row("apps clock"))) == "apps clock salary", "addGoesLast")
    check(text(LookEditing.setJoined(.start, true, in: row("start apps"))) == "start apps", "firstCannotJoin")
    check(text(LookEditing.setJoined(.apps, true, in: row("start apps"))) == "start +apps", "setJoined")
    check(LookEditing.dropIndex(x: 55, otherCenters: [20, 50, 90]) == 2, "dropIndex")
}

// MARK: - 尺寸与估宽

private func lookMetricsTests() {
    let p = LookMetrics(plain), l = LookMetrics(large)
    check(p.barBaseHeight == 42 && l.barBaseHeight == 58, "heights")
    check(p.cornerRadius == 21 && l.cornerRadius == 29 && LookMetrics(slim).cornerRadius == 34 / 2 * 0.45, "cornerRadius")
    var tall = plain; tall.apps.iconSize = 40
    check(LookMetrics(tall).barBaseHeight == 52 && tall.height == 42, "heightGrowsForIcon")
    tall.apps.showNames = false; tall.apps.showRunningDot = true
    check(LookMetrics(tall).barBaseHeight == 54, "heightGrowsForIconAndDot")
    var small = plain; small.scale = 0.9
    check(LookMetrics(small).barHeight == 38 && LookMetrics(small).gap == 9, "scaleRoundsToHalfPoint")

    check(p.appButton(text: 50, idlePinned: false) == 92 && p.appButton(text: 50, idlePinned: true) == 30, "appButtonLabel")
    check(l.appButton(text: 50, idlePinned: false) == 48 && l.windowButton(text: 300, cap: 160, profileTag: 0) == 48, "appButtonIcon")
    check(p.windowButton(text: 300, cap: 160, profileTag: 0) == 202 && p.windowButton(text: 48, cap: 160, profileTag: 20) == 111,
          "windowButtonCapped")
    check(p.minTabs == 56 && l.minTabs == 74, "minTabs")

    // 和 v2.19.1 相同的数字
    check(p.widget(.nowPlaying, text: 500, hasTrack: true) == 242 && p.widget(.nowPlaying, text: nil, hasTrack: false) == 58, "nowPlayingLabel")
    check(l.widget(.nowPlaying, text: 500, hasTrack: true) == 130 && l.widget(.nowPlaying, text: nil, hasTrack: false) == 66, "nowPlayingIcon")
    check(p.widget(.systemStats, text: nil, hasTrack: false) == 150 && l.widget(.systemStats, text: nil, hasTrack: false) == 46, "stats")
    check(p.widget(.salary, text: 120, hasTrack: false) == 163 && l.widget(.salary, text: 120, hasTrack: false) == 58, "salary")
    let f = LookItem.Kind.folder(UUID())
    check(p.widget(f, text: 50, hasTrack: false) == 97 && p.widget(f, text: 999, hasTrack: false) == 167, "folder")
    check(p.widget(.start, text: nil, hasTrack: false) == 42 && l.widget(.search, text: nil, hasTrack: false) == 58, "roundButtons")
    check(p.widget(.clock, text: 70.2, hasTrack: false) == 87, "clockWidth")

    // 矮条放精简小工具：封面跟着缩，条不变高
    let sm = LookMetrics(slim)
    check(sm.barBaseHeight == 34 && sm.coverSize(hasTrack: true) == 21 && sm.widget(.nowPlaying, text: 500, hasTrack: true) == 90,
          "compactWidgetFitsShortBar")
    // 每个小工具各看自己的选项
    var mixed = plain; mixed.widgets["salary"] = WidgetOptions(compact: true); mixed.widgets["systemStats"] = WidgetOptions(fontSize: 16)
    check(LookMetrics(mixed).widget(.salary, text: 120, hasTrack: false) == 42
          && LookMetrics(mixed).widget(.systemStats, text: nil, hasTrack: false) == 200
          && LookMetrics(mixed).widget(f, text: 50, hasTrack: false) == 97, "perWidgetOptions")
}

// MARK: - 时钟

private func clockTests() {
    let tz = TimeZone(identifier: "Asia/Taipei")!, gb = Locale(identifier: "en_GB"), tw = Locale(identifier: "zh_TW")
    let day = ISO8601DateFormatter().date(from: "2026-12-25T06:30:20Z")!   // 台北 14:30:20、星期五
    let full = ClockText.string(day, showDate: true, showWeekday: true, locale: gb, timeZone: tz)
    check(full.contains("14:30") && full.contains("25") && full.contains("Fri") && !full.contains(" at "), "clockFull")
    check(ClockText.string(day, showDate: false, showWeekday: false, locale: gb, timeZone: tz) == "14:30", "clockTimeOnly")
    let chinese = ClockText.string(day, showDate: true, showWeekday: true, locale: tw, timeZone: tz)
    check(chinese.contains("12月25日") && chinese.contains("2:30"), "clockFollowsLocale")
    let weekdayOnly = ClockText.string(day, showDate: false, showWeekday: true, locale: gb, timeZone: tz)
    check(weekdayOnly == "Fri 14:30", "clockWeekdayOnly")
    check(ClockText.nextMinute(after: day).timeIntervalSince(day) == 40, "clockNextMinute")
    check(ClockText.nextMinute(after: day.addingTimeInterval(40)).timeIntervalSince(day) == 100, "clockNextMinuteOnTheDot")
    check(ClockText.widthSamples(showDate: true, showWeekday: true, locale: gb).count == 14
          && Set(ClockText.widthSamples(showDate: true, showWeekday: true, locale: gb)).count == 14, "clockSamples")
}
