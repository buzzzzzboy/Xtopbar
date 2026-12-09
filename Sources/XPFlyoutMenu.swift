import AppKit
import Combine
import SwiftUI

/// XP 層疊選單：開始選單的「所有程式」與已固定資料夾往右飛出的平面選單。
///
///   所有程式 ▶ ┌──────────────┬──────────────┐
///              │ 📁 資料夾 ▶   │ App …        │  ← 項目太多照 XP 分成多欄（不捲動），欄間 1px 灰線
///              │ App …        │ App …        │
///              └──────────────┴──────────────┘
///
/// - 每一層一個 `XPFlyoutPanel`（比開始選單高一層、子層再高一層），內容 `XPMenuPanel` + `XPMenuRow`
/// - 第一層：所有程式 = 開始選單資料夾（▶）+ 所有 App（照主版「所有應用」的排序設定）；資料夾 = 裡面的 App
/// - 滑過停 0.4s 或點一下資料夾列 → 開子層；停在別列 0.4s → 收子層；子層開著時觸發列維持反白
/// - 點 App → `onLaunch`（開始選單控制器的啟動路徑：收選單、開 App）
/// - 右鍵 App / 資料夾列 → `onContextMenu`（開始選單控制器開 XP 右鍵選單，項目同開始選單裡的）
/// - Esc / 點外面 / 開始選單收起 → 全部收起（由 `StartMenuController` 呼叫）
/// - 開啟淡入 0.15s 是唯一的動畫；反白瞬間切換
///
/// 面板不接 key（鍵盤留在開始選單的搜尋框，Esc 由開始選單的 keyDown 監聽處理），
/// 點擊、滑過都在視窗層做命中測試（同 `TaskbarMenuController`：SwiftUI 在不接 key 的浮窗裡不穩）。
/// 座標：anchor / 螢幕範圍都用 CG 螢幕座標（主螢幕左上為原點、y 向下），見 `XPMenuLayout`
@MainActor
final class XPFlyoutMenu {

    /// 點了某個 App
    var onLaunch: ((LibraryApp) -> Void)?
    /// 右鍵某一列（App / 資料夾）：開始選單控制器開 XP 右鍵選單
    var onContextMenu: ((XPFlyoutItem) -> Void)?
    /// 最底層（第一層）的視窗層級；開始選單是 statusBar + 1，所以預設 + 2
    var baseLevel = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 2)

    private let library: AppLibrary
    private let prefs: Preferences
    private var levels: [Level] = []
    /// 開始選單所在條的位置（AppKit 螢幕座標）：層疊選單不蓋住工作列
    private var barFrame: NSRect?

    private final class Level {
        let kind: XPFlyoutKind
        let panel: XPFlyoutPanel
        let model: XPFlyoutModel
        var hoverWork: DispatchWorkItem?
        var pressed: Int?

        init(kind: XPFlyoutKind, panel: XPFlyoutPanel, model: XPFlyoutModel) {
            self.kind = kind
            self.panel = panel
            self.model = model
        }
    }

    init(library: AppLibrary, prefs: Preferences) {
        self.library = library
        self.prefs = prefs
        // 「所有程式」一次列 100 多個 App：圖示在背景先畫好，第一次開不卡主執行緒
        XPMenuIcons.shared.follow(library)
    }

    var isOpen: Bool { !levels.isEmpty }

    /// 這個視窗是不是層疊選單的某一層（開始選單「點外面就收」要放過它）
    func owns(_ window: NSWindow?) -> Bool {
        guard let window else { return false }
        return levels.contains { $0.panel === window }
    }

    // MARK: - 開 / 收

    /// 開第一層（已經開著同一種就不動）
    /// - Parameters:
    ///   - anchor: 觸發那一列的位置，CG 螢幕座標
    ///   - barFrame: 開始選單所在的條（AppKit 螢幕座標），算可用範圍時扣掉
    func open(_ kind: XPFlyoutKind, anchor: CGRect, barFrame: NSRect?) {
        if levels.count == 1, levels[0].kind == kind { return }
        closeAll()
        self.barFrame = barFrame
        present(kind, anchor: anchor)
        if Self.debugOpenSub, kind == .allPrograms {
            // 除錯：`--xp-open-flyout all-sub` 接著把第一個資料夾的子層也開出來（被動截圖用）
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
                guard let self, let first = self.levels.first,
                      let row = first.model.items.firstIndex(where: \.isFolder) else { return }
                self.openChild(of: first, row: row)
            }
        }
    }

    func closeAll() {
        guard !levels.isEmpty else { return }
        closeLevels(after: -1)
    }

    /// Esc：只收最深的子層（第一層由開始選單自己收）。有收到就回 true
    @discardableResult
    func closeDeepest() -> Bool {
        guard levels.count > 1 else { return false }
        closeLevels(after: levels.count - 2)
        return true
    }

    /// 收掉第 `depth` 層之後的所有層（-1 = 全收）
    private func closeLevels(after depth: Int) {
        while levels.count > depth + 1 {
            let level = levels.removeLast()
            level.hoverWork?.cancel()
            level.panel.orderOut(nil)
            TTLog("XP flyout panel close depth=\(levels.count) \(level.kind)")
        }
        if levels.indices.contains(depth) { levels[depth].model.openChild = nil }
    }

    // MARK: - 建一層

    private func present(_ kind: XPFlyoutKind, anchor: CGRect) {
        XPTooltipCenter.shared.dismissAll()
        let depth = levels.count
        let items = self.items(for: kind)
        let area = availableArea(around: anchor)
        let pad = XPValues.menuPanelPadding
        let rowHeight = XPValues.menuIconItemHeight
        let rule = XPValues.flyoutColumnRuleWidth
        let shadow = XPValues.menuShadowOffset

        let fitRows = Int(((area.height - pad * 2 - shadow) / rowHeight).rounded(.down))
        let maxRows = Self.debugMaxRows ?? fitRows
        let columns = XPMenuLayout.columns(count: items.count, maxRows: maxRows)
        let rules = CGFloat(max(columns.count - 1, 0)) * rule
        let width = XPMenuLayout.columnWidth(natural: naturalWidth(items), columns: columns.count,
                                             screenWidth: area.width - pad * 2 - rules - shadow)
        let rows = columns.map(\.count).max() ?? 0
        let size = CGSize(width: pad * 2 + CGFloat(columns.count) * width + rules,
                          height: pad * 2 + CGFloat(rows) * rowHeight)
        let origin = XPMenuLayout.origin(anchor: anchor, size: size, screen: area)

        let model = XPFlyoutModel(items: items, columns: columns, columnWidth: width, rowHeight: rowHeight)
        let panel = XPFlyoutPanel(contentRect: NSRect(origin: .zero, size: size))
        panel.level = NSWindow.Level(rawValue: baseLevel.rawValue + depth)
        // 陰影由 `XPMenuPanel` 自己畫在右下，視窗多留那一圈，不用系統陰影
        panel.hasShadow = false
        panel.animationBehavior = .none
        panel.acceptsMouseMovedEvents = true
        let frame = NSRect(x: origin.x, y: Self.primaryTop - origin.y - size.height - shadow,
                           width: size.width + shadow, height: size.height + shadow)
        panel.setFrame(frame, display: false)
        let host = FirstMouseHostingView(rootView: XPFlyoutView(model: model, size: size))
        // 大小已算好，hosting view 不回寫視窗最小 / 最大尺寸（見 XPTooltipCenter）
        host.sizingOptions = []
        host.frame = NSRect(origin: .zero, size: frame.size)
        host.autoresizingMask = [.width, .height]
        panel.contentView = host

        let level = Level(kind: kind, panel: panel, model: model)
        wire(level)
        levels.append(level)

        // 開啟淡入 0.15s（XP 版唯一的動畫，與右鍵選單共用）
        panel.xpFadeIn()
        // 除錯：主執行緒多久後才回來（畫 100 多個圖示卡住時這裡會晚到，驗收看這行）
        let opened = Date()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            TTLog("XP flyout responsive depth=\(depth) after \(Int(Date().timeIntervalSince(opened) * 1000))ms")
        }
        TTLog("XP flyout panel open depth=\(depth) \(kind) items=\(items.count) columns=\(columns.count) "
              + "rows=\(rows) colWidth=\(Int(width)) frame=\(Int(origin.x)),\(Int(origin.y)),"
              + "\(Int(size.width)),\(Int(size.height)) area=\(Int(area.minX)),\(Int(area.minY)),"
              + "\(Int(area.width)),\(Int(area.height))")
    }

    private func wire(_ level: Level) {
        let panel = level.panel
        // 兩段式點擊：按下記住哪一列，放開在同一列才動作；面板裡的點擊一律吃掉
        panel.onPress = { [weak self, weak level] location in
            guard let self, let level else { return true }
            level.pressed = level.model.index(at: self.viewPoint(location, in: level.panel))
            return true
        }
        panel.onRelease = { [weak self, weak level] location in
            guard let self, let level else { return }
            let index = level.model.index(at: self.viewPoint(location, in: level.panel))
            defer { level.pressed = nil }
            guard let index, index == level.pressed else { return }
            self.choose(index, in: level)
        }
        // 右鍵：交給開始選單開 XP 右鍵選單；面板裡的右鍵一律吃掉
        panel.onRightPress = { [weak self, weak level] location in
            guard let self, let level,
                  let index = level.model.index(at: self.viewPoint(location, in: level.panel)) else { return true }
            TTLog("XP flyout 右鍵 \(level.model.items[index].title)")
            self.onContextMenu?(level.model.items[index])
            return true
        }
        let tracker = XPFlyoutTracker(frame: panel.contentView?.bounds ?? .zero)
        tracker.autoresizingMask = [.width, .height]
        tracker.onMove = { [weak self, weak level] point in
            guard let self, let level else { return }
            self.pointer(point, in: level)
        }
        panel.contentView?.addSubview(tracker)
    }

    /// AppKit 視窗座標（原點左下）→ SwiftUI 座標（原點左上）
    private func viewPoint(_ location: NSPoint, in panel: NSPanel) -> CGPoint {
        CGPoint(x: location.x, y: panel.frame.height - location.y)
    }

    // MARK: - 滑過 / 點擊

    private func pointer(_ point: CGPoint?, in level: Level) {
        let index = point.flatMap(level.model.index(at:))
        guard index != level.model.hovered else { return }
        level.model.hovered = index
        level.hoverWork?.cancel()
        level.hoverWork = nil
        // 指標離開這一層（多半是往子層移）：子層照留
        guard let index, let depth = levels.firstIndex(where: { $0 === level }) else { return }
        let isFolder = level.model.items[index].isFolder
        if isFolder {
            guard level.model.openChild != index else { return }
        } else if level.model.openChild == nil {
            return
        }
        // 停 0.4s：資料夾列開它的子層；別的列收掉開著的子層（同 XP）
        let work = DispatchWorkItem { [weak self, weak level] in
            guard let self, let level, level.model.hovered == index,
                  self.levels.indices.contains(depth), self.levels[depth] === level else { return }
            if isFolder { self.openChild(of: level, row: index) } else { self.closeLevels(after: depth) }
        }
        level.hoverWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + XPValues.startFlyoutHoverDelay, execute: work)
    }

    private func choose(_ index: Int, in level: Level) {
        let item = level.model.items[index]
        switch item.kind {
        case .app(let app):
            TTLog("XP flyout launch \(app.bundleID)")
            onLaunch?(app)
        case .folder:
            level.hoverWork?.cancel()
            if level.model.openChild != index { openChild(of: level, row: index) }
        case .empty:
            break
        }
    }

    private func openChild(of level: Level, row: Int) {
        guard let depth = levels.firstIndex(where: { $0 === level }),
              case .folder(let folder) = level.model.items[row].kind else { return }
        closeLevels(after: depth)
        level.model.openChild = row
        present(.folder(folder.id), anchor: screenRect(of: row, in: level))
    }

    /// 某一列在螢幕上的位置（CG 螢幕座標）：子層的 anchor
    private func screenRect(of row: Int, in level: Level) -> CGRect {
        let r = level.model.rowRect(row)
        let frame = level.panel.frame
        return CGRect(x: frame.minX + r.minX, y: Self.primaryTop - frame.maxY + r.minY,
                      width: r.width, height: r.height)
    }

    // MARK: - 範圍

    /// 主螢幕頂（AppKit ↔ CG 換算：CG y = 主螢幕頂 − AppKit y）
    private static var primaryTop: CGFloat { NSScreen.screens.first?.frame.maxY ?? 0 }

    /// anchor 所在螢幕的可用範圍（扣掉選單列 / Dock 與 Xtopbar 的條），CG 螢幕座標
    private func availableArea(around anchor: CGRect) -> CGRect {
        let top = Self.primaryTop
        let point = NSPoint(x: anchor.midX, y: top - anchor.midY)
        let screen = NSScreen.screens.first { $0.frame.contains(point) }
            ?? NSScreen.screens.first { $0.frame.intersects(NSRect(x: anchor.minX, y: top - anchor.maxY,
                                                                   width: anchor.width, height: anchor.height)) }
            ?? NSScreen.main ?? NSScreen.screens[0]
        var visible = screen.visibleFrame
        if let bar = barFrame, bar.intersects(screen.frame) {
            if DockGeometry.opensUpward(barFrame: bar, visible: visible) {
                let cut = max(visible.minY, bar.maxY)
                visible.size.height -= cut - visible.minY
                visible.origin.y = cut
            } else {
                visible.size.height = max(0, min(visible.maxY, bar.minY) - visible.minY)
            }
        }
        return CGRect(x: visible.minX, y: top - visible.maxY, width: visible.width, height: visible.height)
    }

    // MARK: - 資料

    private func items(for kind: XPFlyoutKind) -> [XPFlyoutItem] {
        switch kind {
        case .allPrograms:
            let folders = prefs.startFolders.map { folder in
                XPFlyoutItem(kind: .folder(folder), title: Self.folderName(folder), icon: Self.folderIcon)
            }
            return folders + sortedApps().map(appItem)
        case .folder(let id):
            guard let folder = prefs.startFolders.first(where: { $0.id == id }) else { return [Self.emptyItem] }
            let apps = resolved(folder.apps).map(appItem)
            return apps.isEmpty ? [Self.emptyItem] : apps
        }
    }

    /// App 列的圖示由 `XPMenuIcons` 在畫的時候查（背景還沒畫好的先用佔位圖，畫好自動換上）
    private func appItem(_ app: LibraryApp) -> XPFlyoutItem {
        XPFlyoutItem(kind: .app(app), title: app.name, icon: XPMenuIcons.placeholder)
    }

    /// 所有 App，照主版開始選單「所有應用」的排序設定（名稱 / 最近加入 / 最近更新）
    private func sortedApps() -> [LibraryApp] {
        let sections: [StartMenuIndex.Section]
        switch prefs.startMenuSort {
        case .name:    sections = StartMenuIndex.sections(library.apps)
        case .added:   sections = StartMenuIndex.dateSections(library.apps, date: \.added)
        case .updated: sections = StartMenuIndex.dateSections(library.apps, date: \.updated)
        }
        return sections.flatMap(\.apps)
    }

    /// 資料夾裡的固定項 → App。App 被刪掉的不列（同開始選單的 `resolved`）
    private func resolved(_ pins: [PinnedApp]) -> [LibraryApp] {
        pins.compactMap { pin -> LibraryApp? in
            if let app = library.app(bundleID: pin.bundleID) { return app }
            if FileManager.default.fileExists(atPath: pin.path) {
                return LibraryApp(bundleID: pin.bundleID, url: pin.url,
                                  name: AppNames.localized(url: pin.url) ?? pin.name)
            }
            return nil
        }
    }

    /// 欄寬：圖示欄 + 最長的名稱 + 與 ▶ 欄的間距 + ▶ 欄，夾在上下限之間
    private func naturalWidth(_ items: [XPFlyoutItem]) -> CGFloat {
        let font = XPFont.nsFont(family: XPValues.latinFontFamily, size: XPValues.uiFontSize, bold: false)
        let text = items.map { ($0.title as NSString).size(withAttributes: [.font: font]).width }.max() ?? 0
        let natural = (XPValues.menuIconTextLeading + text + XPValues.menuShortcutGap
                       + XPValues.menuTrailingPadding).rounded(.up)
        return min(max(natural, XPValues.flyoutColumnMinWidth), XPValues.flyoutColumnMaxWidth)
    }

    private static func folderName(_ folder: StartFolder) -> String {
        folder.name.isEmpty ? "未命名" : folder.name
    }

    private static let folderIcon = NSWorkspace.shared.icon(for: .folder)
    /// 空資料夾：XP 的灰字「(空的)」列（停用，滑過照樣反白）
    private static let emptyItem = XPFlyoutItem(kind: .empty, title: "（空的）",
                                                icon: NSImage(size: NSSize(width: 16, height: 16)))

    // MARK: - 除錯

    /// `--xp-flyout-max-rows N`：每欄最多 N 列（不用很多 App 也能截多欄 / 往左翻 / 貼邊的樣子）
    private static let debugMaxRows: Int? = {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: "--xp-flyout-max-rows"), args.indices.contains(i + 1) else { return nil }
        return Int(args[i + 1])
    }()

    private static let debugOpenSub: Bool = {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: "--xp-open-flyout"), args.indices.contains(i + 1) else { return false }
        return args[i + 1] == "all-sub"
    }()
}

/// 層疊選單的面板：不接 key —— 鍵盤留在開始選單（搜尋框、Esc），點它也不會讓開始選單「失去 key 就收」
final class XPFlyoutPanel: FloatingPanel {
    override var canBecomeKey: Bool { false }
}

/// 層疊選單的一列
struct XPFlyoutItem {
    enum Kind {
        case app(LibraryApp)
        case folder(StartFolder)
        /// 空資料夾的「（空的）」
        case empty
    }

    let kind: Kind
    let title: String
    /// 資料夾 / 空列的圖示；App 列畫的時候改查 `XPMenuIcons`（見 `icon(in:)`）
    let icon: NSImage

    @MainActor func icon(in icons: XPMenuIcons) -> NSImage {
        if case .app(let app) = kind { return icons.icon(for: app.url) }
        return icon
    }

    var isFolder: Bool {
        if case .folder = kind { return true }
        return false
    }

    var enabled: Bool {
        if case .empty = kind { return false }
        return true
    }
}

/// 一層的狀態：項目、分欄、指標停在哪列、哪一列的子層開著
@MainActor
final class XPFlyoutModel: ObservableObject {
    let items: [XPFlyoutItem]
    let columns: [Range<Int>]
    let columnWidth: CGFloat
    let rowHeight: CGFloat
    @Published var hovered: Int?
    @Published var openChild: Int?

    init(items: [XPFlyoutItem], columns: [Range<Int>], columnWidth: CGFloat, rowHeight: CGFloat) {
        self.items = items
        self.columns = columns
        self.columnWidth = columnWidth
        self.rowHeight = rowHeight
    }

    /// 反白：指標所在列，加上子層開著的那一列（子層開著就一直反白，直到子層收起）
    func isLit(_ index: Int) -> Bool { index == hovered || index == openChild }

    private var columnStride: CGFloat { columnWidth + XPValues.flyoutColumnRuleWidth }

    /// SwiftUI 座標（原點左上）→ 第幾列；點在外框、欄間線、空白處回 nil
    func index(at point: CGPoint) -> Int? {
        let x = point.x - XPValues.menuPanelPadding
        let y = point.y - XPValues.menuPanelPadding
        guard x >= 0, y >= 0 else { return nil }
        let c = Int(x / columnStride)
        guard columns.indices.contains(c), x - CGFloat(c) * columnStride < columnWidth else { return nil }
        let i = columns[c].lowerBound + Int(y / rowHeight)
        return columns[c].contains(i) ? i : nil
    }

    /// 第幾列的位置（SwiftUI 座標，原點左上）
    func rowRect(_ index: Int) -> CGRect {
        let c = columns.firstIndex { $0.contains(index) } ?? 0
        let row = index - (columns.indices.contains(c) ? columns[c].lowerBound : 0)
        return CGRect(x: XPValues.menuPanelPadding + CGFloat(c) * columnStride,
                      y: XPValues.menuPanelPadding + CGFloat(row) * rowHeight,
                      width: columnWidth, height: rowHeight)
    }
}

/// 一層的畫面：XP 平面選單底板，裡面一欄一欄的 `XPMenuRow`，欄間 1px 灰線
struct XPFlyoutView: View {
    @ObservedObject var model: XPFlyoutModel
    /// 背景畫好一批圖示就重畫一次（佔位圖換成真的）
    @ObservedObject var icons = XPMenuIcons.shared
    /// 選單本身的大小（不含右下陰影那一圈）
    let size: CGSize

    var body: some View {
        XPMenuPanel {
            HStack(alignment: .top, spacing: 0) {
                ForEach(Array(model.columns.enumerated()), id: \.offset) { c, range in
                    if c > 0 {
                        Rectangle().fill(XPTheme.color(XPValues.menuBorder))
                            .frame(width: XPValues.flyoutColumnRuleWidth)
                            .frame(maxHeight: .infinity)
                    }
                    VStack(spacing: 0) {
                        ForEach(range, id: \.self) { i in
                            let item = model.items[i]
                            XPMenuRow(title: item.title, icon: item.icon(in: icons), selected: model.isLit(i),
                                      enabled: item.enabled, hasSubmenu: item.isFolder)
                                .frame(width: model.columnWidth, height: model.rowHeight)
                        }
                    }
                }
            }
            .frame(height: size.height - XPValues.menuPanelPadding * 2, alignment: .top)
        }
        .frame(width: size.width, height: size.height)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .transaction { $0.animation = nil }
    }
}

/// 滑過在視窗層判（SwiftUI 的 onHover 在不接 key 的浮窗裡會漏）：
/// 蓋在內容上只收追蹤事件，點擊照常穿過去
private final class XPFlyoutTracker: NSView {
    /// 指標位置（SwiftUI 座標，原點左上）；移出為 nil
    var onMove: ((CGPoint?) -> Void)?

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(
            rect: bounds,
            options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self))
    }

    private func report(_ event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        onMove?(CGPoint(x: p.x, y: bounds.height - p.y))
    }

    override func mouseMoved(with event: NSEvent) { report(event) }
    override func mouseEntered(with event: NSEvent) { report(event) }
    override func mouseExited(with event: NSEvent) { onMove?(nil) }
}

/// 層疊選單的 App 圖示：在背景執行緒把 `NSWorkspace` 的圖示畫成 16pt（@2x）的小點陣圖存起來。
/// 「所有程式」第一次開要一次畫 100 多個 icns，在主執行緒同步載會卡約 2 秒（I8）；
/// 這裡 App 清單一掃完就開始預熱，還沒畫好的列先放通用 App 圖示，畫好一批就換上（`version` 變了就重畫）
@MainActor
final class XPMenuIcons: ObservableObject {
    static let shared = XPMenuIcons()

    /// 還沒畫好時的佔位圖（通用 App 圖示，啟動時畫一次）
    static let placeholder: NSImage = {
        let icon = NSWorkspace.shared.icon(for: .application)
        return render(icon).map { NSImage(cgImage: $0, size: pointSize) } ?? icon
    }()

    @Published private(set) var version = 0
    private var cache: [String: NSImage] = [:]
    private var loading = Set<String>()
    private var observer: AnyCancellable?

    private static let pointSize = NSSize(width: XPValues.menuIconSize, height: XPValues.menuIconSize)
    /// 畫成幾 px：2 倍點（Retina）
    nonisolated private static let pixels = Int(XPValues.menuIconSize * 2)

    func icon(for url: URL) -> NSImage { cache[url.path] ?? Self.placeholder }

    /// App 清單一變（掃描完成）就在背景畫好所有圖示
    func follow(_ library: AppLibrary) {
        guard observer == nil else { return }
        observer = library.$apps
            .receive(on: RunLoop.main)
            .sink { [weak self] apps in self?.prewarm(apps.map(\.url)) }
    }

    func prewarm(_ urls: [URL]) {
        let todo = urls.filter { cache[$0.path] == nil && !loading.contains($0.path) }
        guard !todo.isEmpty else { return }
        todo.forEach { loading.insert($0.path) }
        let started = Date()
        Task.detached(priority: .userInitiated) {
            // 一批 24 個：先畫好的先換上，不用等全部
            for batch in stride(from: 0, to: todo.count, by: 24).map({ Array(todo[$0..<min($0 + 24, todo.count)]) }) {
                let done = batch.map { url in
                    (url.path, Self.render(NSWorkspace.shared.icon(forFile: url.path)))
                }
                await MainActor.run {
                    let icons = XPMenuIcons.shared
                    for (path, image) in done {
                        icons.loading.remove(path)
                        if let image { icons.cache[path] = NSImage(cgImage: image, size: Self.pointSize) }
                    }
                    icons.version &+= 1
                }
            }
            let ms = Int(Date().timeIntervalSince(started) * 1000)
            await MainActor.run { TTLog("XP 選單圖示預熱 \(todo.count) 個 \(ms)ms") }
        }
    }

    /// 把圖示畫進 32×32 px 的點陣圖（解碼在這裡做完，之後畫到選單上只是貼圖）
    nonisolated private static func render(_ icon: NSImage) -> CGImage? {
        let px = pixels
        guard let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        var rect = CGRect(x: 0, y: 0, width: px, height: px)
        guard let source = icon.cgImage(forProposedRect: &rect, context: nil, hints: nil) else { return nil }
        ctx.interpolationQuality = .high
        ctx.draw(source, in: CGRect(x: 0, y: 0, width: px, height: px))
        return ctx.makeImage()
    }
}
