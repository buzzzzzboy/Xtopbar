import Foundation
import CoreGraphics

// 长相 / 内容的纯逻辑测试，由 main.swift 呼叫

func runLookTests() {
    lookModelTests()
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
