import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// 開始選單的層疊選單種類（飛出的面板由 Task 9 的 `XPFlyoutMenu` 畫）
enum XPFlyoutKind: Equatable {
    case allPrograms
    case folder(UUID)
}

/// XP 雙欄開始選單（取代 `StartMenuView` 的畫面；搜尋 / 鍵盤 / 資料夾資料流沿用主版）：
///
///   ┌ 頭像 使用者全名 ───────────────┐  藍色橫幅
///   ══════ 橘色淡出線 ══════
///   已固定（含資料夾 ▶）   │ 我的文件 / 圖片 / 音樂、下載、我的電腦
///   ─────                 │ ─────
///   最近使用              │ 控制台、搜尋、Xtopbar 設定
///   [搜尋框]
///   ─────
///   所有程式 ▶
///   正在播放…                       登出  電腦關機     藍色底列
///
/// 搜尋框開選單就聚焦，打字（`model.searching`）時左欄換成結果 +「網頁」列，
/// ↑↓ / Return / Esc / Tab 由 `StartMenuController` 的 keyDown 監聽處理（同主版）。
/// 「所有程式」與資料夾列：滑過停 0.4s 或點一下 → `openFlyout`；飛出期間那一列維持反白。
///
/// 各列 id（`frames`、日誌「XP start frames」）：`pin:<bundle id 或 folder:uuid>`、`recent:<bundle id>`、
/// `result:<下標>`、`web`、`search`、`allPrograms`、`right:<名稱>`、`logOff`、`shutDown`
struct XPStartMenuView: View {
    @ObservedObject var model: StartMenuModel
    @ObservedObject var library: AppLibrary
    @ObservedObject var prefs: Preferences
    @ObservedObject var nowPlaying = NowPlaying.shared
    let catalog: AppCatalog
    let onLaunch: (LibraryApp) -> Void
    /// 用瀏覽器的某個設定檔開新視窗（右鍵選單「開啟設定檔」）
    let onOpenProfile: (LibraryApp, BrowserProfiles.Profile) -> Void
    /// 用搜尋詞在瀏覽器開 Google 搜尋 / AI Mode（搜尋清單最後那列「網頁」）
    let onOpenWeb: () -> Void
    let onWebSearch: () -> Void
    let onSettings: () -> Void
    /// 收起選單（右欄開資料夾、登出 / 關機前先收）。主版沒有這個參數，有預設值所以照主版的參數也能建
    var onDismiss: () -> Void = {}
    /// 層疊選單開 / 收（kind 為 nil = 收起）：飛出的面板由控制器的 `XPFlyoutMenu` 畫。
    /// anchor 是觸發那一列的 CG 螢幕座標（見 `openFlyout`）
    var onFlyout: (XPFlyoutKind?, CGRect) -> Void = { _, _ in }
    /// 右鍵：控制器拿面板上的點來問這裡該開哪些 XP 選單項（見 `XPStartMenuContext`）
    var context: XPStartMenuContext? = nil
    /// 高度上限（控制器每次開選單填）：選單跟著已固定 + 最近使用長高，超過就少列最近使用
    @ObservedObject var sizing = XPStartMenuSizing()
    /// 內容變了、算出來的高度跟視窗不一樣（開著時新增資料夾、拖進資料夾…）：控制器照新高度 setFrame
    var onResize: (CGFloat) -> Void = { _ in }

    /// 座標系：整個選單（= 視窗座標，原點左上）
    static let space = "xpStartMenu"

    @FocusState private var searchFocused: Bool
    @FocusState private var renameFocused: Bool

    /// 指標停在哪一列（id 見上）
    @State private var hovered: String?
    /// 滑過計時：每次換列 +1，0.4s 後還是同一個號碼才開 / 收層疊選單
    @State private var hoverToken = 0
    /// 現在飛出的層疊選單（nil = 沒有）
    @State private var presentedFlyout: XPFlyoutKind?
    @State private var frames: [String: CGRect] = [:]
    @State private var pinSlots: [Int: CGRect] = [:]
    @State private var pinDrag: PinDrag?
    /// 拖曳中的 App 正要放進的資料夾
    @State private var dropFolder: UUID?
    /// 正在就地改名的資料夾
    @State private var renaming: UUID?
    @State private var window: NSWindow?

    private struct PinDrag {
        let id: String
        /// 按下點相對該列左上角的偏移：浮起的那列按它跟手
        let grab: CGSize
        var location: CGPoint
    }

    /// 除錯：`--xp-start-query <字>` 每次開選單就自動打這些字（不用鍵盤也能截搜尋畫面）
    private static let debugQuery: String? = {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: "--xp-start-query"), args.indices.contains(i + 1) else { return nil }
        return args[i + 1]
    }()

    /// 除錯：`--xp-open-flyout all|all-sub|folder` 每次開選單就自動飛出所有程式 /
    /// 所有程式 + 第一個資料夾的子層 / 第一個已固定資料夾（不用滑鼠也能截層疊選單）
    private static let debugFlyout: String? = {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: "--xp-open-flyout"), args.indices.contains(i + 1) else { return nil }
        return args[i + 1]
    }()

    private static let userName: String = {
        let full = NSFullUserName()
        return full.isEmpty ? NSUserName() : full
    }()

    var body: some View {
        let radius = XPValues.startBannerCornerRadius
        let size = Self.menuSize(library: library, prefs: prefs, catalog: catalog, cap: sizing.cap)
        VStack(spacing: 0) {
            XPStartBanner(name: Self.userName)
            Rectangle().fill(XPTheme.startOrangeLine)
                .frame(height: XPValues.startOrangeLineHeight)
                .background(XPTheme.color(XPValues.startBannerStops.last?.0 ?? XPValues.startMenuBorder))
            HStack(spacing: 0) {
                leftColumn(recentCount: size.recentCount).frame(width: XPValues.startLeftWidth)
                rightColumn
            }
            .frame(maxHeight: .infinity)
            .overlay(alignment: .top) {
                Rectangle().fill(XPTheme.color(XPValues.startMenuBannerSeparator)).frame(height: 1)
            }
            .padding(.horizontal, XPValues.startMenuBorderWidth)
            bottomBar
        }
        .frame(width: StartMenuController.size.width, height: size.height)
        .background(XPTheme.color(XPValues.startMenuBorder))
        .clipShape(UnevenRoundedRectangle(topLeadingRadius: radius, topTrailingRadius: radius))
        .overlay(alignment: .topLeading) { liftedRow }
        .coordinateSpace(name: Self.space)
        .onPreferenceChange(XPStartFramesKey.self) { frames = $0; logFrames() }
        .onPreferenceChange(XPPinSlotsKey.self) { pinSlots = $0 }
        .background(XPWindowReader { window = $0 })
        .onAppear {
            searchFocused = true
            // 右鍵選單的項目要用到畫面自己的狀態（就地改名、層疊選單），交給控制器一份問法
            context?.items = { contextItems(at: $0) }
            context?.appItems = { appItems($0) }
            context?.folderItems = { folderItems($0) }
            context?.debugRowPoint = { debugRowPoint() }
        }
        .onChange(of: model.focusToken) { _, _ in menuDidOpen() }
        .onChange(of: model.showAll) { _, on in
            // 外面叫開的（捏合手勢 `showAllApps`）也走同一個掛點
            if on, presentedFlyout != .allPrograms { requestFlyout(.allPrograms) }
            if !on, presentedFlyout == .allPrograms { flyoutDidClose() }
        }
        .onChange(of: model.openFolder) { _, id in
            // 工作列資料夾小工具「在開始選單中編輯」→ `showFolder` 也走這裡
            if let id, presentedFlyout != .folder(id) { requestFlyout(.folder(id)) }
            if id == nil, case .folder = presentedFlyout { flyoutDidClose() }
        }
        .onChange(of: model.searching) { _, on in if on { closeFlyout() } }
        .onChange(of: renameFocused) { _, focused in if !focused, renaming != nil { endRename() } }
        .onChange(of: size.height) { _, height in onResize(height) }
    }

    // MARK: - 高度（FIX-1：跟著內容長，同 XP）

    /// 算高度用的固定尺寸，全部取自 `XPValues`（右欄 = 5 列 + 分隔 + 3 列，見 `rightColumn`）
    static let metrics = XPStartMenuLayout.Metrics(
        rowHeight: XPValues.startLeftItemHeight,
        separatorHeight: XPStartSeparator.height,
        columnPaddingV: XPValues.startColumnPaddingV,
        searchBoxHeight: XPValues.startSearchBoxHeight,
        allProgramsHeight: XPValues.allProgramsHeight,
        emptyListHeight: XPValues.startEmptyListHeight,
        rightColumnHeight: XPValues.startColumnPaddingV * 2 + XPValues.startRightItemHeight * 8
            + XPStartSeparator.height,
        headerHeight: XPValues.startBannerHeight + XPValues.startOrangeLineHeight,
        bottomHeight: XPValues.startBottomHeight)

    /// 選單高度與「最近使用」列幾個（控制器開選單前、畫面每次重畫都用這一份算）
    static func menuSize(library: AppLibrary, prefs: Preferences, catalog: AppCatalog,
                         cap: CGFloat) -> XPStartMenuLayout.MenuSize {
        let pinned = pinnedCells(library: library, prefs: prefs, catalog: catalog).count
        let recent = recentApps(limit: XPValues.startRecentMax, library: library, prefs: prefs).count
        return XPStartMenuLayout.menuSize(pinnedCount: pinned, recentAvailable: recent,
                                          maxRecent: XPValues.startRecentMax, metrics: metrics, cap: cap)
    }

    // MARK: - 左欄

    private func leftColumn(recentCount: Int) -> some View {
        VStack(spacing: 0) {
            Group {
                if model.searching { searchList } else { programList(recentCount: recentCount) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            XPStartSeparator(color: XPTheme.color(XPValues.startLeftSeparator))
            searchBox
            XPStartSeparator(color: XPTheme.color(XPValues.startLeftSeparator))
            XPAllProgramsRow(lit: hovered == "allPrograms" || presentedFlyout == .allPrograms)
                .xpStartFrame("allPrograms")
                .onHover { hover("allPrograms", $0, flyout: .allPrograms) }
                .onTapGesture { requestFlyout(.allPrograms) }
        }
        .padding(.vertical, XPValues.startColumnPaddingV)
        .background(XPTheme.color(XPValues.startLeftFill))
    }

    /// 已固定（App 與資料夾混排，`catalog.startGridKeys()` 的順序）→ 分隔線 → 最近使用（`recentCount` 個，
    /// 選單高度已照它算好；已固定多到選單頂到上限時清單自己捲）
    private func programList(recentCount: Int) -> some View {
        Group {
            let cells = pinnedCells
            let recent = recentApps(limit: recentCount)
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 0) {
                    ForEach(Array(cells.enumerated()), id: \.element.id) { index, cell in
                        pinnedRow(cell, index: index)
                    }
                    if !cells.isEmpty, !recent.isEmpty {
                        XPStartSeparator(color: XPTheme.color(XPValues.startLeftSeparator))
                    }
                    ForEach(recent, id: \.bundleID) { app in
                        let id = "recent:" + app.bundleID
                        XPStartItem(icon: library.icon(for: app.url), title: app.name, lit: lit(id))
                            .xpStartFrame(id)
                            .onHover { hover(id, $0) }
                            .onTapGesture { onLaunch(app) }
                    }
                    if cells.isEmpty, recent.isEmpty {
                        Text("右鍵任意程式 →「固定到開始選單」")
                            .font(XPFont.ui(XPValues.uiFontSize))
                            .foregroundStyle(XPTheme.color(XPValues.startLeftSubtitle))
                            .multilineTextAlignment(.center)
                            .padding(XPValues.startItemPaddingH)
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
        // 清單的可視範圍：右鍵落在這裡但不在任何一列上 → 新增資料夾（見 `contextItems`）
        .xpStartFrame("programList")
    }

    // MARK: 已固定（拖曳排序、拖進資料夾、資料夾就地改名）

    @ViewBuilder
    private func pinnedRow(_ cell: XPStartCell, index: Int) -> some View {
        let id = "pin:" + cell.id
        if case .folder(let folder) = cell, renaming == folder.id {
            renameRow(folder)
                .xpStartFrame(id)
                .background(slotReporter(index))
        } else {
            pinnedContent(cell, lit: lit(id) || flyoutLit(cell) || dropLit(cell))
                .opacity(pinDrag?.id == cell.id ? XPValues.startDragSourceOpacity : 1)
                .xpStartFrame(id)
                .background(slotReporter(index))
                .onHover { hover(id, $0, flyout: cell.flyout) }
                .onTapGesture {
                    switch cell {
                    case .app(let app): onLaunch(app)
                    case .folder(let folder): requestFlyout(.folder(folder.id))
                    }
                }
                .highPriorityGesture(pinDragGesture(cell))
        }
    }

    private func pinnedContent(_ cell: XPStartCell, lit: Bool) -> XPStartItem {
        switch cell {
        case .app(let app):
            return XPStartItem(icon: library.icon(for: app.url), title: app.name, bold: true, lit: lit)
        case .folder(let folder):
            return XPStartItem(icon: Self.folderIcon, title: Self.folderName(folder), bold: true, lit: lit, arrow: true)
        }
    }

    /// 資料夾改名：名稱換成 XP 文字框，Return / 點別處結束
    private func renameRow(_ folder: StartFolder) -> some View {
        HStack(spacing: XPValues.startItemIconGap) {
            Image(nsImage: Self.folderIcon).resizable().interpolation(.high)
                .frame(width: XPValues.startLeftIconSize, height: XPValues.startLeftIconSize)
            TextField("資料夾名稱", text: Binding(
                get: { folder.name },
                set: { catalog.renameStartFolder(folder.id, to: $0) }
            ))
            .font(XPFont.ui(XPValues.uiFontSize, bold: true))
            .focused($renameFocused)
            .onSubmit { endRename() }
            .xpTextFieldFrame()
        }
        .padding(.horizontal, XPValues.startItemPaddingH)
        .frame(height: XPValues.startLeftItemHeight)
    }

    private func slotReporter(_ index: Int) -> some View {
        GeometryReader { g in
            Color.clear.preference(key: XPPinSlotsKey.self, value: [index: g.frame(in: .named(Self.space))])
        }
    }

    /// 拖曳中跟著指標走的那一列（只上下移，同 XP 清單）
    @ViewBuilder
    private var liftedRow: some View {
        if let drag = pinDrag,
           let cell = pinnedCells.first(where: { $0.id == drag.id }),
           let slot = pinSlots.values.first {
            pinnedContent(cell, lit: true)
                .frame(width: slot.width, height: slot.height)
                .opacity(XPValues.startDragLiftedOpacity)
                .offset(x: slot.minX, y: drag.location.y - drag.grab.height)
                .allowsHitTesting(false)
        }
    }

    /// 按住拖到別列上就換位置（照主版 `pinDragGesture` 的資料流：`moveStartGridItem` 即時重排）；
    /// App 拖到資料夾列中段 → 那個資料夾反白，放開就移進資料夾（加進資料夾、從已固定拿掉）
    private func pinDragGesture(_ cell: XPStartCell) -> some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .named(Self.space))
            .onChanged { value in
                let cells = pinnedCells
                if pinDrag == nil {
                    hoverToken &+= 1
                    closeFlyout()
                    let origin = cells.firstIndex { $0.id == cell.id }.flatMap { pinSlots[$0]?.origin } ?? .zero
                    pinDrag = PinDrag(id: cell.id,
                                      grab: CGSize(width: value.startLocation.x - origin.x,
                                                   height: value.startLocation.y - origin.y),
                                      location: value.location)
                } else {
                    pinDrag?.location = value.location
                }
                let y = value.location.y
                guard let (target, row) = pinSlots.first(where: { y >= $0.value.minY && y < $0.value.maxY }),
                      cells.indices.contains(target), cells[target].id != cell.id else {
                    dropFolder = nil
                    return
                }
                if case .app = cell, case .folder(let folder) = cells[target] {
                    // 中段放進資料夾；剛進來那側的 1/4 不動，到了另一側的 1/4 才換位置
                    let from = cells.firstIndex { $0.id == cell.id } ?? target
                    switch XPStartMenuLayout.folderDropAction(pointerY: y, row: row, draggingDown: from < target) {
                    case .drop:
                        dropFolder = folder.id
                        return
                    case .none:
                        dropFolder = nil
                        return
                    case .reorder:
                        break
                    }
                }
                dropFolder = nil
                catalog.moveStartGridItem(cell.id, to: cells[target].id)
            }
            .onEnded { _ in
                if let folderID = dropFolder, case .app(let app) = cell {
                    catalog.addToStartFolder(folderID, app.pinned)
                    catalog.unpinFromStart(app.bundleID)
                    TTLog("XP start 拖進資料夾 \(app.bundleID) → \(folderID)")
                } else if pinDrag != nil {
                    TTLog("XP start 拖曳排序 → \(catalog.startGridKeys())")
                }
                dropFolder = nil
                pinDrag = nil
            }
    }

    private func startRename(_ id: UUID) {
        closeFlyout()
        renaming = id
        TTLog("XP start 改名資料夾 \(id)")
        // 下一拍再聚焦：文字框這一拍才剛換上去
        DispatchQueue.main.async { renameFocused = true }
    }

    private func endRename() {
        guard let id = renaming else { return }
        TTLog("XP start 改名完成 \(id)：\(prefs.startFolders.first { $0.id == id }?.name ?? "")")
        renaming = nil
        renameFocused = false
        DispatchQueue.main.async { searchFocused = true }
    }

    // MARK: 搜尋

    /// 搜尋框：XP 沒有，做成 XP 文字框（白底、1px `#7F9DB9`、聚焦無光暈）
    private var searchBox: some View {
        TextField("搜尋程式和系統設定", text: $model.query)
            .font(XPFont.ui(XPValues.uiFontSize))
            .focused($searchFocused)
            .xpTextFieldFrame()
            .frame(height: XPValues.startSearchBoxHeight)
            .padding(.horizontal, XPValues.startSearchPaddingH)
            .xpStartFrame("search")
    }

    /// 搜尋模式的左欄：結果（沒打字時是「建議」）+「網頁」列。選中 = 反白；滑過就把選中移過去（同 XP 選單）
    private var searchList: some View {
        let items = model.listed
        return Group {
            if items.isEmpty && !model.hasWebRow {
                Text(library.apps.isEmpty ? "正在建立程式索引…"
                     : model.query.isEmpty ? "輸入名稱開始搜尋。" : "沒有找到「\(model.query)」")
                    .font(XPFont.ui(XPValues.uiFontSize))
                    .foregroundStyle(XPTheme.color(XPValues.startLeftSubtitle))
                    .padding(XPValues.startItemPaddingH)
            } else {
                ScrollViewReader { proxy in
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 0) {
                            if !items.isEmpty { listHeader(model.query.isEmpty ? "建議" : "程式") }
                            ForEach(Array(items.enumerated()), id: \.element.id) { i, app in
                                XPStartItem(icon: library.icon(for: app.url), title: app.name,
                                            lit: i == model.selection,
                                            iconSize: XPValues.startResultIconSize,
                                            height: XPValues.startResultItemHeight)
                                    .id(app.id)
                                    .xpStartFrame("result:\(i)")
                                    .onHover { if $0 { model.selection = i } }
                                    .onTapGesture { onLaunch(app) }
                            }
                            if model.hasWebRow {
                                listHeader("網頁")
                                webRow(selected: model.selection == items.count)
                                    .id(Self.webRowID)
                                    .xpStartFrame("web")
                                    .onHover { if $0 { model.selection = items.count } }
                                    .onTapGesture(perform: onOpenWeb)
                                    .xpTooltip("按 Tab 切換 Google 搜尋 / AI Mode", id: "xpStartWeb")
                            }
                        }
                    }
                    .onChange(of: model.selection) { _, index in
                        if items.indices.contains(index) {
                            proxy.scrollTo(items[index].id)
                        } else if index == items.count, model.hasWebRow {
                            proxy.scrollTo(Self.webRowID)
                        }
                    }
                }
            }
        }
        // 清單可視範圍（同 programList：捲出去的列 frame 會疊到搜尋框上，右鍵時先用它擋）
        .xpStartFrame("searchList")
    }

    private static let webRowID = "xpStartMenu.web"

    private func listHeader(_ title: String) -> some View {
        Text(title)
            .font(XPFont.ui(XPValues.uiFontSize, bold: true))
            .foregroundStyle(XPTheme.color(XPValues.startLeftSubtitle))
            .padding(.horizontal, XPValues.startItemPaddingH)
            .padding(.vertical, XPValues.startSeparatorPaddingV)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// 「網頁」列：拿搜尋詞去 Google 搜尋 / AI Mode（Tab 切換，同主版）
    private func webRow(selected: Bool) -> some View {
        let q = model.query.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = model.webMode == .google ? "在 Google 搜尋「\(q)」" : "向 AI Mode 提問「\(q)」"
        return HStack(spacing: XPValues.startItemIconGap) {
            Image(systemName: model.webMode.symbol)
                .font(.system(size: XPValues.startBottomGlyphSize))
                .frame(width: XPValues.startResultIconSize, height: XPValues.startResultIconSize)
            Text(title)
                .font(XPFont.ui(XPValues.uiFontSize))
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 0)
        }
        .foregroundStyle(XPTheme.color(selected ? XPValues.selectionText : XPValues.menuText))
        .padding(.horizontal, XPValues.startItemPaddingH)
        .frame(height: XPValues.startResultItemHeight)
        .background(selected ? XPTheme.selection : Color.clear)
        .contentShape(Rectangle())
        .transaction { $0.animation = nil }
    }

    // MARK: - 右欄

    private var rightColumn: some View {
        VStack(spacing: 0) {
            rightItem("我的文件", icon: Self.dirIcon(.documentDirectory), bold: true) { Self.openDir(.documentDirectory) }
            rightItem("我的圖片", icon: Self.dirIcon(.picturesDirectory), bold: true) { Self.openDir(.picturesDirectory) }
            rightItem("我的音樂", icon: Self.dirIcon(.musicDirectory), bold: true) { Self.openDir(.musicDirectory) }
            rightItem("下載", icon: Self.dirIcon(.downloadsDirectory)) { Self.openDir(.downloadsDirectory) }
            // 我的電腦 → /Volumes：列出所有磁碟，最接近 XP 的「我的電腦」，不需要自動化權限
            rightItem("我的電腦", icon: Self.computerIcon, bold: true) {
                NSWorkspace.shared.open(URL(fileURLWithPath: "/Volumes"))
            }
            XPStartSeparator(color: XPTheme.color(XPValues.startRightSeparator))
            rightItem("控制台", icon: Self.settingsIcon) {
                if let url = URL(string: "x-apple.systempreferences:") { NSWorkspace.shared.open(url) }
            }
            rightItem("搜尋", icon: Self.searchIcon, dismiss: false, action: onWebSearch)
            rightItem("Xtopbar 設定", icon: NSApp.applicationIconImage, dismiss: false, action: onSettings)
            Spacer(minLength: 0)
        }
        .padding(.vertical, XPValues.startColumnPaddingV)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(XPTheme.color(XPValues.startRightFill))
        .overlay(alignment: .leading) {
            Rectangle().fill(XPTheme.color(XPValues.startRightDivider)).frame(width: 1)
        }
    }

    /// 右欄一列：點了先收起選單再做事（`onWebSearch` / `onSettings` 自己會收，`dismiss` 傳 false）
    private func rightItem(_ title: String, icon: NSImage, bold: Bool = false, dismiss: Bool = true,
                           action: @escaping () -> Void) -> some View {
        let id = "right:" + title
        return XPStartItem(icon: icon, title: title, bold: bold, lit: lit(id),
                           iconSize: XPValues.startRightIconSize, height: XPValues.startRightItemHeight,
                           textColor: XPValues.startRightText)
            .xpStartFrame(id)
            .onHover { hover(id, $0) }
            .onTapGesture {
                TTLog("XP start 右欄 \(title)")
                if dismiss { onDismiss() }
                action()
            }
    }

    private static func dirURL(_ d: FileManager.SearchPathDirectory) -> URL {
        FileManager.default.urls(for: d, in: .userDomainMask)[0]
    }

    private static func openDir(_ d: FileManager.SearchPathDirectory) { NSWorkspace.shared.open(dirURL(d)) }

    private static func dirIcon(_ d: FileManager.SearchPathDirectory) -> NSImage {
        NSWorkspace.shared.icon(forFile: dirURL(d).path)
    }

    private static let folderIcon = NSWorkspace.shared.icon(for: .folder)
    private static let computerIcon = NSImage(named: NSImage.computerName) ?? NSWorkspace.shared.icon(for: .volume)
    private static let settingsIcon: NSImage = {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.systempreferences")
        else { return NSWorkspace.shared.icon(for: .application) }
        return NSWorkspace.shared.icon(forFile: url.path)
    }()
    /// 搜尋：借 Spotlight 的放大鏡圖示（XP 是放大鏡）
    private static let searchIcon = NSWorkspace.shared.icon(forFile: "/System/Library/CoreServices/Spotlight.app")

    // MARK: - 底列

    private var bottomBar: some View {
        HStack(spacing: XPValues.startBottomGap) {
            XPStartNowPlaying(nowPlaying: nowPlaying, prefs: prefs)
                .xpStartFrame("nowPlaying")
            XPStartBottomButton(action: {
                TTLog("XP start 登出")
                onDismiss()
                XPPower.logOut()
            }) { XPStartPowerLabel(kind: .logOff) }
                .xpStartFrame("logOff")
                .onHover { hover("logOff", $0) }
            XPStartBottomButton(action: {
                TTLog("XP start 電腦關機")
                onDismiss()
                XPPower.shutDownDialog()
            }) { XPStartPowerLabel(kind: .shutDown) }
                .xpStartFrame("shutDown")
                .onHover { hover("shutDown", $0) }
        }
        .padding(.horizontal, XPValues.startBottomPaddingH)
        .frame(height: XPValues.startBottomHeight)
        .frame(maxWidth: .infinity)
        .background(XPTheme.startBottom)
    }

    // MARK: - 反白 / 滑過 / 層疊選單

    private func lit(_ id: String) -> Bool { hovered == id && pinDrag == nil }

    private func flyoutLit(_ cell: XPStartCell) -> Bool {
        cell.flyout != nil && cell.flyout == presentedFlyout
    }

    private func dropLit(_ cell: XPStartCell) -> Bool {
        if case .folder(let folder) = cell { return dropFolder == folder.id }
        return false
    }

    /// 指標進出某一列。停 0.4s：是層疊列就開它；別的列就把開著的層疊選單收起（同 XP）
    private func hover(_ id: String, _ inside: Bool, flyout: XPFlyoutKind? = nil) {
        guard inside else {
            if hovered == id {
                hovered = nil
                hoverToken &+= 1
            }
            return
        }
        hovered = id
        hoverToken &+= 1
        guard pinDrag == nil, renaming == nil else { return }
        if let flyout {
            guard presentedFlyout != flyout else { return }
        } else if presentedFlyout == nil {
            return
        }
        let token = hoverToken
        DispatchQueue.main.asyncAfter(deadline: .now() + XPValues.startFlyoutHoverDelay) {
            guard hoverToken == token, hovered == id else { return }
            if let flyout { requestFlyout(flyout) } else { closeFlyout() }
        }
    }

    /// 開某個層疊選單：錨點取那一列的螢幕位置
    private func requestFlyout(_ kind: XPFlyoutKind) {
        let id: String
        switch kind {
        case .allPrograms: id = "allPrograms"
        case .folder(let folderID): id = "pin:" + AppCatalog.startFolderKey(folderID)
        }
        openFlyout(kind, anchor: screenRect(id) ?? .zero)
    }

    /// 給 Task 9 的掛點：飛出層疊選單。
    /// - Parameter anchor: 觸發那一列的位置，**CG 螢幕座標**（主螢幕左上為原點、y 向下，
    ///   與 `XPMenuLayout.origin` 的測試同一套；換 AppKit 座標：`y = 主螢幕高 − anchor.maxY`）。
    /// 狀態記在 `model.showAll` / `model.openFolder`：控制器的 Esc 先收層疊選單，再收開始選單（同主版）
    func openFlyout(_ kind: XPFlyoutKind, anchor: CGRect) {
        presentedFlyout = kind
        switch kind {
        case .allPrograms:
            if model.openFolder != nil { model.openFolder = nil }
            if !model.showAll { model.showAll = true }
        case .folder(let id):
            if model.showAll { model.showAll = false }
            if model.openFolder != id { model.openFolder = id }
        }
        TTLog("XP flyout open \(kind) anchor=\(Int(anchor.minX)),\(Int(anchor.minY)),\(Int(anchor.width)),\(Int(anchor.height))")
        onFlyout(kind, anchor)
    }

    private func closeFlyout() {
        guard presentedFlyout != nil || model.showAll || model.openFolder != nil else { return }
        if model.showAll { model.showAll = false }
        if model.openFolder != nil { model.openFolder = nil }
        flyoutDidClose()
    }

    private func flyoutDidClose() {
        guard let kind = presentedFlyout else { return }
        presentedFlyout = nil
        TTLog("XP flyout close \(kind)")
        onFlyout(nil, .zero)
    }

    /// 每次開選單（控制器 `reset()` 會 +1 `focusToken`）：清掉上次的狀態、焦點回搜尋框
    private func menuDidOpen() {
        hovered = nil
        hoverToken &+= 1
        presentedFlyout = nil
        // 拖到一半選單被關掉時手勢不會走 onEnded，重新打開時清掉
        pinDrag = nil
        dropFolder = nil
        renaming = nil
        // 下一拍再聚焦：面板剛 makeKey，同一拍裡設焦點有時不生效
        DispatchQueue.main.async {
            searchFocused = true
            if let q = Self.debugQuery { model.query = q }
        }
        // 等開場動畫與排版落定再記一次各列位置（待滑鼠驗收的腳本用）
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            logFrames()
            switch Self.debugFlyout {
            case "all", "all-sub": requestFlyout(.allPrograms)
            case "folder":
                if let folder = pinnedCells.lazy.compactMap(\.flyout).first { requestFlyout(folder) }
            default: break
            }
        }
    }

    // MARK: - 座標

    /// 視窗座標（原點左上）→ CG 螢幕座標（主螢幕左上為原點、y 向下）
    private func screenRect(_ id: String) -> CGRect? {
        guard let r = frames[id], let window else { return nil }
        let top = NSScreen.screens.first?.frame.maxY ?? 0
        return CGRect(x: window.frame.minX + r.minX, y: top - window.frame.maxY + r.minY,
                      width: r.width, height: r.height)
    }

    private func logFrames() {
        guard let window, window.isVisible else { return }
        var out: [String: CGRect] = [:]
        for id in frames.keys { out[id] = screenRect(id) }
        XPStartFrameLog.note(out)
    }

    // MARK: - 資料

    /// 已固定清單：App 和資料夾按統一順序混排（解析不到的 App 跳過），同主版 `pinnedCells`
    private var pinnedCells: [XPStartCell] { Self.pinnedCells(library: library, prefs: prefs, catalog: catalog) }

    private static func pinnedCells(library: AppLibrary, prefs: Preferences, catalog: AppCatalog) -> [XPStartCell] {
        let apps = Dictionary(resolved(prefs.startPins, library: library).map { ($0.bundleID, $0) },
                              uniquingKeysWith: { a, _ in a })
        let folders = Dictionary(prefs.startFolders.map { (AppCatalog.startFolderKey($0.id), $0) },
                                 uniquingKeysWith: { a, _ in a })
        return catalog.startGridKeys().compactMap { key in
            folders[key].map(XPStartCell.folder) ?? apps[key].map(XPStartCell.app)
        }
    }

    /// 最近使用（`prefs.recentApps`），已固定的不重複列
    private func recentApps(limit: Int) -> [LibraryApp] { Self.recentApps(limit: limit, library: library, prefs: prefs) }

    private static func recentApps(limit: Int, library: AppLibrary, prefs: Preferences) -> [LibraryApp] {
        let pinned = Set(prefs.startPins.map(\.bundleID))
        return XPStartMenuLayout.recentIDs(prefs.recentApps, pinned: pinned, limit: limit,
                                           resolvable: { library.app(bundleID: $0) != nil })
            .compactMap { library.app(bundleID: $0) }
    }

    /// 固定項 → App。App 被刪掉的不顯示，但仍留在偏好裡（同主版 `resolved`）
    private static func resolved(_ pins: [PinnedApp], library: AppLibrary) -> [LibraryApp] {
        pins.compactMap { pin -> LibraryApp? in
            if let app = library.app(bundleID: pin.bundleID) { return app }
            if FileManager.default.fileExists(atPath: pin.path) {
                return LibraryApp(bundleID: pin.bundleID, url: pin.url,
                                  name: AppNames.localized(url: pin.url) ?? pin.name)
            }
            return nil
        }
    }

    private static func folderName(_ folder: StartFolder) -> String {
        folder.name.isEmpty ? "未命名" : folder.name
    }

    // MARK: - 右鍵選單（XP 平面選單，由控制器的 `TaskbarMenuController` 開；內容同主版 `StartMenuView`）

    /// 面板上某一點（視窗座標，原點左上）該開的選單項；nil = 這裡沒有 XP 選單
    /// （搜尋框、改名框照系統的文字右鍵選單，右欄 / 底列按鈕沒有選單）
    private func contextItems(at point: CGPoint) -> [TaskbarMenuItem]? {
        guard pinDrag == nil else { return nil }
        if frames["nowPlaying"]?.contains(point) == true { return XPStartNowPlaying.sourceItems(prefs: prefs) }
        // 只認左欄清單的可視範圍：捲出去的列 frame 會疊到搜尋框 / 所有程式上
        guard let list = frames[model.searching ? "searchList" : "programList"], list.contains(point) else { return nil }
        let rowPrefixes = ["pin:", "recent:", "result:"]
        let hit = frames.first { id, rect in
            rect.contains(point) && rowPrefixes.contains { id.hasPrefix($0) }
        }?.key
        guard let hit else {
            // 列與列之外的空白處：新增資料夾（搜尋結果裡沒有，同主版）
            if model.searching { return nil }
            return [TaskbarMenuItem(title: "新增資料夾") { startRename(catalog.createStartFolder()) }]
        }
        TTLog("XP start 右鍵 \(hit)")
        if hit.hasPrefix("pin:") {
            let key = String(hit.dropFirst("pin:".count))
            switch pinnedCells.first(where: { $0.id == key }) {
            case .app(let app): return appItems(app)
            case .folder(let folder):
                // 改名中的那列是文字框：照系統的文字右鍵選單
                return renaming == folder.id ? nil : folderItems(folder)
            case nil: return nil
            }
        }
        if hit.hasPrefix("recent:") {
            return library.app(bundleID: String(hit.dropFirst("recent:".count))).map(appItems)
        }
        let index = Int(hit.dropFirst("result:".count)) ?? -1
        let listed = model.listed
        return listed.indices.contains(index) ? appItems(listed[index]) : nil
    }

    /// App 的右鍵選單：開啟（預設動作粗體）→ 開啟設定檔 ▶ → 固定 / 取消固定 → 加入資料夾 ▶ → 搜尋 / Finder
    private func appItems(_ app: LibraryApp) -> [TaskbarMenuItem] {
        var items = [TaskbarMenuItem(title: "開啟") { onLaunch(app) }.asDefault()]
        // 系統設定面板不是 App：不能固定、不能進資料夾
        guard !app.isSettingsPane else { return items }
        let profiles = BrowserProfiles.profiles(for: app.bundleID)
        if !profiles.isEmpty {
            items.append(TaskbarMenuItem(title: "開啟設定檔", children: profiles.map { profile in
                TaskbarMenuItem(title: profile.name) { onOpenProfile(app, profile) }
            }))
        }
        items.append(.separator)
        if prefs.startPins.contains(where: { $0.bundleID == app.bundleID }) {
            items.append(TaskbarMenuItem(title: "從開始選單取消固定") { catalog.unpinFromStart(app.bundleID) })
        } else {
            items.append(TaskbarMenuItem(title: "固定到開始選單") { catalog.pinToStart(app.pinned) })
        }
        if prefs.dockPins.contains(where: { $0.bundleID == app.bundleID }) {
            items.append(TaskbarMenuItem(title: "從工作列取消固定") { catalog.unpinFromDock(app.bundleID) })
        } else {
            items.append(TaskbarMenuItem(title: "固定到工作列") { catalog.pinToDock(app.pinned) })
        }
        var folders: [TaskbarMenuItem] = prefs.startFolders.map { folder in
            let inside = catalog.folderContains(folder.id, app.bundleID)
            return TaskbarMenuItem(title: Self.folderName(folder), checked: inside) {
                if inside { catalog.removeFromStartFolder(folder.id, app.bundleID) }
                else { catalog.addToStartFolder(folder.id, app.pinned) }
            }
        }
        if !folders.isEmpty { folders.append(.separator) }
        folders.append(TaskbarMenuItem(title: "新增資料夾") {
            let id = catalog.createStartFolder(with: app.pinned)
            // 搜尋中就原地建好；首頁才直接就地改名
            if !model.searching { startRename(id) }
        })
        items.append(TaskbarMenuItem(title: "加入資料夾", children: folders))
        items.append(.separator)
        if prefs.searchHiddenApps[app.bundleID] != nil {
            items.append(TaskbarMenuItem(title: "在搜尋結果中顯示") {
                prefs.searchHiddenApps.removeValue(forKey: app.bundleID)
            })
        } else {
            items.append(TaskbarMenuItem(title: "從搜尋結果隱藏") { prefs.searchHiddenApps[app.bundleID] = app.name })
        }
        items.append(TaskbarMenuItem(title: "在 Finder 中顯示") {
            NSWorkspace.shared.activateFileViewerSelecting([app.url])
        })
        return items
    }

    /// 資料夾的右鍵選單（Task 8 的資料夾管理）：開啟 → 重新命名 → 放到工作列 → 新增 / 移除資料夾
    private func folderItems(_ folder: StartFolder) -> [TaskbarMenuItem] {
        var toTaskbar = TaskbarMenuItem(title: "放到工作列") {
            catalog.addTaskbarWidget(.folder(folder.id), slot: .afterBar)
        }
        toTaskbar.enabled = TaskbarWidgetList.canAdd(.folder(folder.id), to: prefs.taskbarWidgets)
        return [
            TaskbarMenuItem(title: "開啟") { requestFlyout(.folder(folder.id)) }.asDefault(),
            TaskbarMenuItem(title: "重新命名") { startRename(folder.id) },
            toTaskbar,
            .separator,
            TaskbarMenuItem(title: "新增資料夾") { startRename(catalog.createStartFolder()) },
            TaskbarMenuItem(title: "移除資料夾") {
                TTLog("XP start 移除資料夾 \(folder.id)")
                catalog.deleteStartFolder(folder.id)
            },
        ]
    }

    /// 除錯（`--xp-context-menu start`）：第一個已固定項目（沒有就第一個最近使用）的中心，視窗座標
    private func debugRowPoint() -> CGPoint? {
        let rows = frames.filter { $0.key.hasPrefix("pin:") || $0.key.hasPrefix("recent:") }
        guard let first = rows.values.min(by: { $0.minY < $1.minY }) else { return nil }
        return CGPoint(x: first.midX, y: first.midY)
    }
}

/// 開始選單右鍵的問法：畫面在 onAppear 填好，控制器的面板 `onRightPress` / 層疊選單右鍵來問。
/// 選單項目的動作會用到畫面自己的狀態（就地改名、層疊選單），所以由畫面來組
@MainActor
final class XPStartMenuContext {
    /// 面板上一點（視窗座標，原點左上）→ 選單項；nil = 這裡不開 XP 選單
    var items: ((CGPoint) -> [TaskbarMenuItem]?)?
    /// 層疊選單（所有程式 / 資料夾）裡的 App、資料夾列
    var appItems: ((LibraryApp) -> [TaskbarMenuItem])?
    var folderItems: ((StartFolder) -> [TaskbarMenuItem])?
    /// 除錯：第一列的中心（視窗座標）
    var debugRowPoint: (() -> CGPoint?)?
}

/// 已固定清單的一列：App 或資料夾（id 同 `AppCatalog.startGridKeys` 的 key）
enum XPStartCell: Identifiable {
    case app(LibraryApp)
    case folder(StartFolder)

    var id: String {
        switch self {
        case .app(let app): return app.bundleID
        case .folder(let folder): return AppCatalog.startFolderKey(folder.id)
        }
    }

    /// 資料夾列會飛出層疊選單
    var flyout: XPFlyoutKind? {
        if case .folder(let folder) = self { return .folder(folder.id) }
        return nil
    }
}

/// 開始選單的高度上限（螢幕可用高 − 工作列高）：控制器每次開選單時填，畫面照它算高度與最近使用幾個
@MainActor
final class XPStartMenuSizing: ObservableObject {
    @Published var cap: CGFloat = 10_000
}
