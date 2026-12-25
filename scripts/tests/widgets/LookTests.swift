import Foundation
import CoreGraphics

// 长相 / 内容的纯逻辑测试，由 main.swift 呼叫

func runLookTests() {
    lookModelTests()
    lookLayoutTests()
    lookMetricsTests()
    clockTests()
    lookLibraryTests()
    lookMigrationTests()
    contentTests()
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
    func dark(_ r: Double, _ g: Double, _ b: Double) -> Bool { LookColor(r: r, g: g, b: b, a: 1).needsDarkText }
    check(dark(1, 1, 1) && dark(1, 0.85, 0.2) && !dark(0, 0.48, 1) && !dark(0.9, 0.2, 0.2) && !dark(0, 0, 0), "badgeTextStaysReadable")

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
    // 数字等宽，所以样本只要涵盖每个月 × 每个星期几 × 上下午：全年任何一刻都不会比最宽的样本宽
    let samples = ClockText.widthSamples(showDate: true, showWeekday: true, locale: gb)
    let shape = { (s: String) in String(s.filter { !$0.isNumber }) }
    var uncovered: [String] = []
    for hours in stride(from: 0, to: 24 * 366, by: 5) {
        let now = ClockText.string(day.addingTimeInterval(Double(hours) * 3600), showDate: true, showWeekday: true, locale: gb, timeZone: tz)
        if !samples.contains(where: { shape($0) == shape(now) && $0.count >= now.count }) { uncovered.append(now) }
    }
    check(uncovered.isEmpty, "clockSamplesCoverWholeYear \(uncovered.prefix(2))")
    check(ClockText.widthSamples(showDate: false, showWeekday: false, locale: tw).count == 2, "clockSamplesSkipHiddenParts")
}

// MARK: - 多套长相

private func lookLibraryTests() {
    var lib = LookLibrary(looks: [], currentID: nil)
    check(lib.looks.count == 1 && lib.current.template == .plain, "emptyFallsBackToPlain")
    let first = lib.currentID
    check(LookLibrary(looks: lib.looks, currentID: UUID()).currentID == first, "unknownCurrentFallsBackToFirst")
    // 存档被改坏、两套同一个 id：后面那套换一个新的，不能两套一起被选到、一起被改
    let twins = LookLibrary(looks: [plain, plain], currentID: plain.id)
    check(twins.looks.count == 2 && twins.looks[0].id == plain.id && twins.looks[1].id != plain.id, "duplicateIDsAreSeparated")

    lib.duplicate(first)
    check(lib.looks.map(\.name) == ["平常", "平常 2"] && lib.currentID == lib.looks[1].id && lib.looks[0].id != lib.looks[1].id, "duplicate")
    var names = lib; names.duplicate(names.currentID)
    check(names.current.name == "平常 3", "duplicateOfDuplicateCountsOn")
    lib.update { $0.items = LookEditing.add(.clock, to: $0.items) }
    lib.add(.largeIcons)
    check(lib.current.name == "大圖示" && lib.current.contains(.clock) && lib.current.height == 58
          && lib.current.template == .largeIcons, "addFromTemplateKeepsItems")
    check(!lib.looks[0].contains(.clock), "looksAreIndependent")
    var again = lib; again.add(.largeIcons)
    check(again.current.name == "大圖示 2", "addNumbersRepeatedNames")
    lib.remove(lib.currentID)
    check(lib.current.name == "平常 2", "removeCurrentSelectsLeft")
    var firstGone = lib; firstGone.select(first); firstGone.remove(first)
    check(firstGone.current.name == "平常 2", "removeFirstSelectsRight")
    firstGone.remove(firstGone.currentID)
    check(firstGone.looks.count == 1, "lastLookStays")
    var other = lib; other.remove(first)
    check(other.currentID == lib.currentID, "removeOtherKeepsCurrent")
    var renamed = lib; renamed.rename(first, "  "); renamed.rename(lib.currentID, " 工作 ")
    check(renamed.looks.map(\.name) == ["平常", "工作"], "rename")
    var reset = lib; reset.update { $0.height = 60 }; reset.reset(reset.currentID)
    check(reset.current.height == 42 && reset.current.contains(.clock), "resetKeepsItems")

    // liveCommitGoesToItsOwnLook：拖到一半换了套，写回的是原本那套
    var live = lib.current; live.height = 60
    lib.select(first); lib.replace(live)
    check(lib.current.height == 42 && lib.looks[1].height == 60, "liveCommitGoesToItsOwnLook")
    // 拖到一半那套被删了：不会跑回来
    var deleted = lib; deleted.remove(live.id); deleted.replace(live)
    check(deleted.looks.map(\.id) == [first], "liveCommitOfDeletedLookIsDropped")

    var h = LookHistory(); let before = lib
    h.record(before); lib.update { $0.gap = 20 }
    let after = lib
    lib = h.undo(from: lib)!
    check(lib == before && h.canRedo && !h.canUndo && h.redo(from: lib) == after, "undoRedo")
    h.record(before)
    check(!h.canRedo && h.undo(from: after) == before, "newStepClearsRedo")
    h.clear()
    check(!h.canUndo && !h.canRedo && h.undo(from: lib) == nil && h.redo(from: lib) == nil, "clearHistory")
    for i in 0..<60 { var step = before; step.update { $0.gap = 4 + Double(i) / 10 }; h.record(step) }
    var steps = 0; while h.undo(from: before) != nil { steps += 1 }
    check(steps == 50, "historyKeepsFiftySteps")

    // undoResultCanBePruned：复原叫回来的资料夹小工具，资料夹已经没了就清掉
    let gone = UUID()
    var withFolder = lib
    withFolder.update { $0.items = LookEditing.add(.folder(gone), to: $0.items); $0.widgets["folder:\(gone)"] = WidgetOptions() }
    var kept = withFolder; kept.pruneFolders(existing: [gone])
    check(kept == withFolder, "pruneKeepsExistingFolders")
    withFolder.pruneFolders(existing: [])
    check(!withFolder.current.contains(.folder(gone)) && withFolder.current.widgets.isEmpty, "undoResultCanBePruned")
    // 被清掉的是一块的第一个时，后面的不能黏到前一块
    var joined = lib; joined.update { $0.items = row("start folder:\(gone) +clock apps") }
    joined.pruneFolders(existing: [])
    check(text(joined.current.items) == "start clock apps", "pruneRespectsPieces")
}

// MARK: - 旧设定搬迁

private func lookMigrationTests() {
    let a = UUID(), b = UUID(), c = UUID()
    var old = LegacyLook(edge: .top, scale: 1.1, glassStyle: .frosted, idleOpacity: 0.7, grouping: .never, iconOnly: false,
                         showStart: true, showSearch: true, widgets: [
        TaskbarWidget(kind: .folder(c), slot: .afterBar), TaskbarWidget(kind: .nowPlaying, slot: .beforeStart),
        TaskbarWidget(kind: .salary, slot: .afterStart), TaskbarWidget(kind: .systemStats, slot: .beforeBar),
        TaskbarWidget(kind: .folder(a), slot: .barLeading), TaskbarWidget(kind: .folder(b), slot: .barTrailing)])
    let m = LookMigration.library(from: old)
    check(text(m.current.items) == "nowPlaying start salary search systemStats folder:\(a) +apps +folder:\(b) folder:\(c)", "migrateSlots")
    check(m.looks.map(\.name) == ["平常", "精簡", "大圖示"] && m.current.name == "平常" && m.current.template == .plain, "migrateNames")
    check(m.looks.allSatisfy { $0.items == m.current.items && $0.edge == .top && $0.scale == 1.1 && $0.glassStyle == .frosted
          && $0.idleOpacity == 0.7 && $0.apps.grouping == .never }, "migrateSharesArrangement")
    check(Set(m.looks.map(\.id)).count == 3 && m.looks[1].height == 34 && m.looks[2].height == 58, "migrateTemplates")
    // 同一个槽里有好几个：照原本的先后，条内开头那几个和 App 按钮连成一块
    old.widgets = [TaskbarWidget(kind: .salary, slot: .barLeading), TaskbarWidget(kind: .systemStats, slot: .barLeading)]
    check(text(LookMigration.library(from: old).current.items) == "start search salary +systemStats +apps", "migrateLeadingOrder")
    old.iconOnly = true; old.showStart = false; old.showSearch = false; old.widgets = []
    let i = LookMigration.library(from: old).current
    check(text(i.items) == "apps" && i.name == "平常" && i.template == .largeIcons && i.height == 58, "migrateIconOnly")
}

// MARK: - 多套内容

private func contentTests() {
    let dir = StartFolder(name: "工具")
    let mail = PinnedApp(bundleID: "com.apple.mail", path: "/System/Applications/Mail.app", name: "郵件")
    let now = ContentSet(name: "平常", dockPins: [mail], startFolders: [dir])
    var cl = ContentLibrary(sets: [], currentID: nil, working: now)
    check(cl.sets.count == 1 && cl.current.dockPins == [mail] && cl.current.name == "平常", "contentFirstLaunch")
    let home = cl.currentID
    cl.duplicate(home)
    check(cl.current.name == "平常 2" && cl.current.startFolders[0].id == dir.id && cl.currentID != home, "duplicateKeepsFolderID")
    cl.updateCurrent { $0.dockPins = []; $0.startFolders = [] }
    cl.select(home)
    check(cl.current.dockPins == [mail] && cl.current.startFolders == [dir], "editsAfterSwitchStayInTheirSet")
    check(cl.folderIDs == [dir.id], "folderStillReferenced")
    var more = cl; more.addEmpty()
    check(more.current.name == "新內容" && more.current.dockPins.isEmpty && more.sets.count == 3, "addEmptyContent")
    more.rename(more.currentID, " 下班 "); more.rename(home, "")
    check(more.current.name == "下班" && more.sets[0].name == "平常", "renameContent")
    cl.remove(home)
    check(cl.folderIDs.isEmpty && cl.sets.count == 1 && cl.currentID == cl.sets[0].id, "removingSetDropsItsFolders")
    cl.remove(cl.currentID)
    check(cl.sets.count == 1, "lastContentStays")

    // 降版期间用旧版改过固定项：再升版时以旧 key 为准，其他套不动
    var edited = now; edited.id = UUID(); edited.name = "別的"; edited.dockPins = []
    let back = ContentLibrary(sets: [now, ContentSet(name: "下班", dockPins: [mail])], currentID: now.id, working: edited)
    check(back.current.dockPins.isEmpty && back.current.name == "平常" && back.currentID == now.id
          && back.sets[1].dockPins == [mail], "workingCopyWins")

    // 删除前要写明里面有什么：两边都固定的同一个 App 只算一次
    let packed = ContentSet(name: "下班", dockPins: [mail, PinnedApp(bundleID: "b", path: "/b", name: "B")],
                            startPins: [mail, PinnedApp(bundleID: "c", path: "/c", name: "C")],
                            startFolders: [StartFolder(name: "遊戲")])
    check(packed.deleteWarning == "裡面有 3 個固定項、1 個資料夾，無法復原。", "deleteWarningCounts")
    check(ContentSet(name: "空", startFolders: [StartFolder(name: "x"), StartFolder(name: "y")]).deleteWarning
          == "裡面有 2 個資料夾，無法復原。", "deleteWarningFoldersOnly")
    check(ContentSet(name: "空").deleteWarning == "裡面是空的，無法復原。", "deleteWarningEmpty")

    // 开始菜单里就能把资料夹放上工作列、删资料夹：只动元件时开着的菜单要留着
    var before = Look(); before.items.append(LookItem(kind: .folder(dir.id)))
    var after = before; after.items.removeLast(); after.widgets["salary"] = WidgetOptions(compact: true)
    check(!after.closesStartMenu(from: before) && !before.closesStartMenu(from: after), "itemChangeKeepsStartMenu")
    var renamed = before; renamed.name = "別的名字"; renamed.template = nil
    check(!renamed.closesStartMenu(from: before), "renameKeepsStartMenu")
    var taller = before; taller.height = 60
    var top = before; top.edge = .top
    var other = before; other.id = UUID()
    check(taller.closesStartMenu(from: before) && top.closesStartMenu(from: before) && other.closesStartMenu(from: before), "frameChangeClosesStartMenu")

    let json = #"{"name":"壞一半","dockPins":[{"bundleID":"a","path":"/a","name":"A"},{"bundleID":"b"}],"startOrder":3}"#
    let read = try? JSONDecoder().decode(ContentSet.self, from: Data(json.utf8))
    check(read?.name == "壞一半" && read?.dockPins.map(\.bundleID) == ["a"] && read?.startOrder == [], "contentDecodeKeepsGoodFields")
    check((try? JSONDecoder().decode(ContentSet.self, from: JSONEncoder().encode(now))) == now, "contentRoundTrip")
}
