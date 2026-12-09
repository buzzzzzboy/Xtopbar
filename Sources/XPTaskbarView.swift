import SwiftUI
import AppKit

// XP 版工作列本體：綠色開始鈕 → 快速啟動 → 快速啟動後的小工具 → 工作列按鈕 → 通知區（XPTray.swift）。
// 只換畫法，行為層照主版：點擊 / 拖曳由窗口層（FloatingPanel + catalog.tabFrames）判定，
// 這裡只上報命中區域（座標系 `TabBarView.space`，窗口座標、原點左上）和畫狀態。
// 數值一律取自 XPValues（附錄「XP 視覺規格」），所有狀態瞬間切換、不加動畫。

/// 縮放並往下取到半 pt：各段寬度都往下取，加起來才不會比 `xpAvailableWidth` 算的多出零頭、平白冒出捲動
@MainActor private func sd(_ v: CGFloat) -> CGFloat { (v * TTLayout.scale * 2).rounded(.down) / 2 }

struct XPTaskbarView: View {
    @ObservedObject var catalog: AppCatalog
    @ObservedObject var prefs: Preferences
    /// 介面縮放改了要重算（同 TabBarView）
    @ObservedObject var liveScale = LiveScale.shared
    let onHoverChange: (Bool) -> Void

    /// 指標停在哪一格（開始鈕、快速啟動、按鈕都用自己的命中 id）
    @State private var hoveredID: String?
    /// 按下那一刻那顆按鈕是不是前景：放開後先照「點了會怎樣」畫（前景 → 一般、其他 → 前景），
    /// 不用等重掃視窗才跟上（點前景按鈕最小化時按鈕要立刻回到一般）
    @State private var pressSnapshot: (id: String, wasFront: Bool)?

    init(catalog: AppCatalog, prefs: Preferences, onHoverChange: @escaping (Bool) -> Void) {
        self.catalog = catalog
        self.prefs = prefs
        self.onHoverChange = onHoverChange
    }

    private var quickLaunch: [AppEntry] { catalog.groups.first { $0.category == .pinned }?.entries ?? [] }
    private var buttons: [AppEntry] { catalog.groups.first { $0.category == .other }?.entries ?? [] }

    var body: some View {
        let startWidth = sd(XPValues.startButtonWidth)
        let quickWidth = sd(catalog.xpQuickLaunchWidth)
        let leadingWidgets = sd(catalog.xpLeadingWidgetsWidth)
        let tray = sd(catalog.xpTrayWidth)
        let area = max(0, catalog.barWidth - startWidth - quickWidth - leadingWidgets - tray)
        HStack(spacing: 0) {
            startButton(width: startWidth)
            quickLaunchRow(width: quickWidth)
            // 快速啟動後面的小工具（主版「開始按鈕左邊」「開始與搜尋之間」「搜尋右邊」「工作列開頭」）
            XPWidgetStrip(catalog: catalog, prefs: prefs, width: leadingWidgets, tooltipsEnabled: tooltipsEnabled)
            buttonArea(width: area, leadingInset: startWidth + quickWidth + leadingWidgets)
            // 通知區（« 背景 App、小工具、時鐘）
            XPTray(catalog: catalog, prefs: prefs, width: tray, tooltipsEnabled: tooltipsEnabled)
        }
        .frame(width: catalog.barWidth, height: TTLayout.barHeight, alignment: .leading)
        .background(XPTheme.taskbar)
        .focusEffectDisabled()
        .onHover { inside in
            if catalog.pointerOverBar != inside { catalog.pointerOverBar = inside }
            onHoverChange(inside)
        }
        // 右鍵不用 SwiftUI 的系統右鍵選單：`TabBarController.openTaskbarMenu` 在視窗層判，一律開 XP 選單
        .coordinateSpace(name: TabBarView.space)
        .onPreferenceChange(TabFramesKey.self) { frames in
            catalog.tabFrames = frames
            XPFrameLog.note(frames)
        }
        .onChange(of: catalog.pressedTabID) { _, id in
            guard let id, let entry = buttons.first(where: { $0.id == id }) else { return }
            pressSnapshot = (id, isActive(entry))
        }
        // XP 沒有過場：拖曳落位、重排等外面包的 withAnimation 在這裡一律拿掉
        .transaction { $0.animation = nil }
    }

    // MARK: - 狀態

    /// 指標在這格上、還在條上、沒在拖
    private func isHot(_ id: String) -> Bool {
        hoveredID == id && catalog.pointerOverBar && catalog.drag == nil
    }

    private func trackHover(_ id: String, _ inside: Bool) {
        if inside {
            hoveredID = id
        } else if hoveredID == id {
            hoveredID = nil
        }
    }

    /// 前景（同 TabBarView.isActive）：沒在跑的快速啟動項 pid = 0 不會亮；視窗按鈕只亮前台 App 最前面那扇
    private func isActive(_ entry: AppEntry) -> Bool {
        entry.pid > 0 && entry.pid == catalog.activePID
            && (entry.window == nil || entry.isFrontWindow)
    }

    /// 剛點過（`releasedTabID` 撐 0.6s）的按鈕先照點下去的結果畫：前景被點 → 最小化成一般，其他 → 前景
    private func showsFront(_ entry: AppEntry) -> Bool {
        guard entry.mergedCount < 2, catalog.releasedTabID == entry.id,
              let snap = pressSnapshot, snap.id == entry.id else { return isActive(entry) }
        return snap.wasFront ? !prefs.clickToMinimize : true
    }

    private func pressState(_ id: String) -> XPPressState {
        if catalog.pressedTabID == id, catalog.drag == nil { return .pressed }
        return isHot(id) ? .hover : .normal
    }

    /// 提示框能不能出：按住、拖曳、右鍵選單 / 預覽 / 開始選單開著都不出
    private var tooltipsEnabled: Bool {
        catalog.pressedTabID == nil && catalog.drag == nil && !catalog.tabMenuOpen
            && catalog.previewEntryID == nil && !catalog.startMenuOpen
    }

    private func reportFrame(_ id: String) -> some View {
        Color.clear.xpHitFrame(id)
    }

    // MARK: - 開始鈕

    private func startButton(width: CGFloat) -> some View {
        let id = AppCatalog.startButtonID
        let state: XPPressState = catalog.startMenuOpen ? .pressed : (isHot(id) ? .hover : .normal)
        return XPStartButton(state: state, width: width)
            .onHover { trackHover(id, $0) }
            .xpTooltip(XPValues.startTooltip, id: id, enabled: tooltipsEnabled)
            .background(reportFrame(id))
    }

    // MARK: - 快速啟動

    private func quickLaunchRow(width: CGFloat) -> some View {
        HStack(spacing: 0) {
            ForEach(quickLaunch) { entry in
                XPQuickLaunchCell(state: pressState(entry.id)) {
                    Image(nsImage: entry.icon).resizable().interpolation(.high)
                }
                // 快速啟動項 pid = 0、沒有預覽：不通知按鈕區的 hover（免得改掉 hoveredEntry / hoverEndTime）
                .onHover { trackHover(entry.id, $0) }
                .xpTooltip(entry.name, id: entry.id, enabled: tooltipsEnabled)
                .background(reportFrame(entry.id))
                .offset(x: catalog.dragOffset(for: entry.id))
                .zIndex(catalog.isDragging(entry.id) ? 1 : 0)
            }
            if prefs.showWebSearchButton { webSearchCell }
        }
        .padding(.horizontal, sd(XPValues.quickLaunchPadding))
        .frame(width: width, height: TTLayout.barHeight, alignment: .leading)
    }

    private var webSearchCell: some View {
        let id = AppCatalog.webSearchButtonID
        let tip = prefs.webSearchHotKey.map { "Google 搜尋（\($0.display)）" } ?? "Google 搜尋"
        return XPQuickLaunchCell(state: pressState(id)) {
            Image(systemName: "magnifyingglass")
                .resizable()
                .scaledToFit()
                .fontWeight(.bold)
                .foregroundStyle(XPTheme.color(XPValues.taskButtonText))
                .padding(TTLayout.s(1))
        }
        .onHover { trackHover(id, $0) }
        .xpTooltip(tip, id: id, enabled: tooltipsEnabled)
        .accessibilityLabel("Google 搜尋")
        .background(reportFrame(id))
    }

    // MARK: - 工作列按鈕

    /// - Parameter leadingInset: 按鈕區左緣在窗口座標裡的 x（捲動到需要注意的按鈕時判斷看不看得到）
    private func buttonArea(width: CGFloat, leadingInset: CGFloat) -> some View {
        ScrollViewReader { scroll in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: sd(XPValues.taskButtonGap)) {
                    ForEach(buttons) { entry in
                        taskButton(entry)
                            .id(entry.id)
                    }
                }
                .padding(.top, TTLayout.s(XPValues.taskButtonTopInset))
                .frame(minWidth: width, maxHeight: .infinity, alignment: .topLeading)
            }
            .onChange(of: catalog.attentionTabIDs, initial: true) { previous, current in
                // 新冒出需要注意的按鈕捲出了可視區：捲過去（同 TabBarView）
                let added = previous == current ? current : current.subtracting(previous)
                guard !added.isEmpty, let tab = buttons.first(where: { added.contains($0.id) }) else { return }
                let visible = CGRect(x: leadingInset, y: 0, width: width, height: TTLayout.barHeight)
                if let frame = catalog.tabFrames[tab.id], visible.contains(frame) { return }
                scroll.scrollTo(tab.id, anchor: .center)
            }
        }
        .frame(width: width, height: TTLayout.barHeight)
        .clipped()
        // 可視範圍：捲出去的按鈕命中區域會疊到快速啟動 / 通知區上，AppCatalog.entry(at:) 拿它夾
        .background(reportFrame(AppCatalog.xpButtonAreaID))
    }

    @ViewBuilder
    private func taskButton(_ entry: AppEntry) -> some View {
        if catalog.attentionTabIDs.contains(entry.id), let start = catalog.attentionStart[entry.id] {
            // 只排到閃完那一刻：之後是穩定橘色，不必再每 0.53s 重畫
            TimelineView(.explicit(XPFlash.phaseDates(start: start, now: Date()))) { context in
                // 加一點點：剛好落在相位邊界時浮點除法可能少算一格
                taskButton(entry, orange: XPFlash.isOrange(elapsed: context.date.timeIntervalSince(start) + 0.001))
            }
        } else {
            taskButton(entry, orange: false)
        }
    }

    private func taskButton(_ entry: AppEntry, orange: Bool) -> some View {
        let hot = isHot(entry.id)
        let look: XPTaskButton.Look
        if catalog.pressedTabID == entry.id, catalog.drag == nil {
            look = .sunken(hover: false)                    // 按下 / 前景 + 按下
        } else if entry.mergedCount >= 2, catalog.previewEntryID == entry.id {
            look = .sunken(hover: false)                    // 群組預覽開著：維持按下
        } else if showsFront(entry) {
            look = .sunken(hover: hot)                      // 前景 / 前景 + hover
        } else if orange {
            look = .attention(hover: hot)                   // 需要注意（閃爍的橘色相位 / 閃完的穩定橘色）
        } else {
            look = hot ? .hover : .normal
        }
        return XPTaskButton(entry: entry, look: look, width: sd(entry.buttonWidth))
            .onHover { inside in
                trackHover(entry.id, inside)
                if inside { catalog.onTabHover?(entry) } else { catalog.onTabHoverEnd?() }
            }
            .xpTooltip(tooltip(for: entry), id: entry.id, enabled: tooltipsEnabled)
            .accessibilityValue(catalog.attentionTabIDs.contains(entry.id) ? Text("需要注意") : Text(""))
            .background(reportFrame(entry.id))
            .offset(x: catalog.dragOffset(for: entry.id))
            .zIndex(catalog.isDragging(entry.id) ? 1 : 0)
    }

    /// 按鈕的提示：視窗按鈕是完整標題（XP 按鈕定寬、標題常被截斷），群組按鈕是「名稱（N 個視窗）」
    private func tooltip(for entry: AppEntry) -> String {
        if entry.mergedCount >= 2 { return "\(entry.name)（\(entry.mergedCount) 個視窗）" }
        guard let w = entry.window else { return entry.displayName }
        let title = w.title.trimmingCharacters(in: .whitespacesAndNewlines)
        return title.isEmpty ? entry.name : title
    }
}

/// 條的空白處（含開始鈕、搜尋鈕）右鍵的 XP 選單項目：內容同主版 `TabBarView` 空白處的系統右鍵選單，
/// 拿掉 XP 版用不到的「Dock 位置」「只顯示圖示」（工作列固定貼底、按鈕固定有字）。
/// Picker / Toggle 換成勾選項，`Menu` 換成子選單
@MainActor
enum XPBarMenu {
    static func items(catalog: AppCatalog, prefs: Preferences) -> [TaskbarMenuItem] {
        let host = catalog.host
        var items: [TaskbarMenuItem] = []
        if let summary = host?.permissionSummary(), !summary.isEmpty { items.append(.header(summary)) }
        items.append(TaskbarMenuItem(title: "設定…") { host?.openSettings() })
        items.append(TaskbarMenuItem(title: "開啟開始選單") { host?.toggleStartMenu() })
        items.append(.separator)
        items.append(TaskbarMenuItem(title: "工作列按鈕", children: TaskbarGrouping.allCases.map { mode in
            TaskbarMenuItem(title: mode.title, checked: prefs.taskbarGrouping == mode) { prefs.taskbarGrouping = mode }
        }))
        items.append(toggle("只顯示有視窗的 App", prefs.onlyWindowedApps) { prefs.onlyWindowedApps = $0 })
        items.append(toggle("不擋視窗", prefs.avoidWindows) { prefs.avoidWindows = $0 })
        if NSScreen.screens.count > 1 {
            items.append(toggle("在所有螢幕上顯示", prefs.allScreens) { prefs.allScreens = $0 })
        }
        items.append(TaskbarMenuItem(title: "自動隱藏", children: Preferences.delayOptions.map { option in
            TaskbarMenuItem(title: option.label, checked: prefs.hideDelay == option.value) {
                prefs.hideDelay = option.value
            }
        }))
        items.append(TaskbarMenuItem(title: "視窗預覽", children: PreviewMode.allCases.map { mode in
            TaskbarMenuItem(title: mode.title, checked: prefs.previewMode == mode) { prefs.previewMode = mode }
        }))
        items.append(toggle("只顯示已開啟的視窗", prefs.hideMinimizedWindows) { prefs.hideMinimizedWindows = $0 })
        items.append(.separator)
        items.append(TaskbarMenuItem(title: "權限", children: [
            TaskbarMenuItem(title: "請求螢幕錄製權限") { host?.requestScreenCapturePermission() },
            TaskbarMenuItem(title: "請求輔助使用權限") { host?.requestAccessibilityPermission() },
        ]))
        items.append(.separator)
        items.append(TaskbarMenuItem(title: "重新整理列表") { catalog.refresh() })
        items.append(TaskbarMenuItem(title: "結束 Xtopbar") { NSApp.terminate(nil) })
        return items
    }

    /// 開關：勾選項，點一下切換
    private static func toggle(_ title: String, _ on: Bool, _ set: @escaping (Bool) -> Void) -> TaskbarMenuItem {
        TaskbarMenuItem(title: title, checked: on) { set(!on) }
    }
}

/// 除錯日誌：命中區域（取整）變了就記一行「XP frames id=x,y,w,h;…」（窗口座標、原點左上），
/// 待滑鼠驗收的腳本拿最後一行算點擊座標
@MainActor private enum XPFrameLog {
    static var last = ""

    static func note(_ frames: [String: CGRect]) {
        let line = frames.sorted { $0.key < $1.key }.map { id, r in
            "\(id)=\(Int(r.minX.rounded())),\(Int(r.minY.rounded())),\(Int(r.width.rounded())),\(Int(r.height.rounded()))"
        }.joined(separator: ";")
        guard line != last else { return }
        last = line
        TTLog("XP frames \(line)")
    }
}

// MARK: - 開始鈕

/// 綠色開始鈕：左邊直角貼齊螢幕、右側圓角、右緣深綠陰影；「開始」白色粗字斜切、1px 右下陰影。
/// `~/Library/Application Support/Xtopbar XP/start-logo.png` 有檔案才在字前面畫 logo（不進 repo）。
/// hover 整顆提亮；按下（含開始選單開著）換深綠漸層 + 上左內陰影、字往右下挪 1pt（凹下）
struct XPStartButton: View {
    let state: XPPressState
    let width: CGFloat

    /// 使用者自己放的 logo；啟動時讀一次
    static let logo: NSImage? = {
        guard let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        else { return nil }
        return NSImage(contentsOf: dir.appending(path: "Xtopbar XP/start-logo.png"))
    }()

    var body: some View {
        let radius = TTLayout.s(XPValues.startButtonCornerRadius)
        let shape = UnevenRoundedRectangle(bottomTrailingRadius: radius, topTrailingRadius: radius)
        let shadow = XPValues.startButtonShadowOffset
        let pressed = state == .pressed
        let sink = pressed ? XPValues.startLabelPressedOffset : 0
        HStack(spacing: TTLayout.s(XPValues.startLogoSpacing)) {
            if let logo = Self.logo {
                Image(nsImage: logo).resizable().interpolation(.high)
                    .frame(width: TTLayout.s(XPValues.startLogoSize), height: TTLayout.s(XPValues.startLogoSize))
            }
            Text("開始")
                .font(XPFont.ui(TTLayout.font(XPValues.startLabelSize), bold: true))
                .foregroundStyle(XPTheme.color(XPValues.startLabelText))
                .xpSkewed()
                .shadow(color: XPTheme.color(XPValues.startLabelShadow), radius: 0, x: 1, y: 1)
        }
        .padding(.leading, Self.logo == nil ? 0 : TTLayout.s(XPValues.startLogoLeading))
        // 沒 logo 時字放在直的那段中間（右邊圓角那截不算）
        .padding(.trailing, Self.logo == nil ? radius / 2 : 0)
        .offset(x: sink, y: sink)
        .frame(width: width, height: TTLayout.barHeight, alignment: Self.logo == nil ? .center : .leading)
        .background {
            Group {
                if pressed {
                    shape.fill(XPTheme.startButtonPressed.shadow(.inner(
                        color: XPTheme.color(XPValues.startButtonPressedInset),
                        radius: XPValues.startButtonPressedInsetRadius, x: 1, y: 1)))
                } else {
                    shape.fill(XPTheme.startButton)
                }
            }
            .shadow(color: XPTheme.color(XPValues.startButtonShadow),
                    radius: XPValues.startButtonShadowRadius, x: shadow, y: 0)
        }
        // 按下的樣子已經畫在漸層 / 內陰影裡，不再整顆乘暗
        .modifier(XPBrightness(state: pressed ? .normal : state))
        .contentShape(Rectangle())
    }
}

/// 整顆提亮 / 變暗：hover 提亮 `hoverBrighten`，按下 ≈ 85% 亮度
private struct XPBrightness: ViewModifier {
    let state: XPPressState

    func body(content: Content) -> some View {
        switch state {
        case .normal: content
        case .hover: content.brightness(XPValues.hoverBrighten)
        case .pressed: content.colorMultiply(Color(white: XPValues.pressedBrightness))
        }
    }
}

// MARK: - 快速啟動格

/// 快速啟動的一格：16pt 圖示；一般無底、hover 浮起的圓角小方塊（淡白 + 淺藍邊）、按下深色凹下
struct XPQuickLaunchCell<Icon: View>: View {
    let state: XPPressState
    let icon: Icon

    init(state: XPPressState, @ViewBuilder icon: () -> Icon) {
        self.state = state
        self.icon = icon()
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: TTLayout.s(XPValues.quickLaunchHoverCorner))
        let size = TTLayout.s(XPValues.quickLaunchIconSize)
        icon
            .frame(width: size, height: size)
            .offset(x: state == .pressed ? 1 : 0, y: state == .pressed ? 1 : 0)
            .frame(width: sd(XPValues.quickLaunchCellWidth), height: TTLayout.s(XPValues.quickLaunchCellHeight))
            .background {
                switch state {
                case .normal:
                    Color.clear
                case .hover:
                    shape.fill(XPTheme.color(XPValues.quickLaunchHoverFill))
                        .overlay(shape.strokeBorder(XPTheme.color(XPValues.quickLaunchHoverBorder), lineWidth: 1))
                case .pressed:
                    XPSunkenFace(fill: XPTheme.color(XPValues.quickLaunchPressedFill), shape: shape)
                }
            }
            .contentShape(Rectangle())
    }
}

// MARK: - 工作列按鈕

/// 工作列按鈕：16pt 圖示 + 白字 Tahoma 11（`…` 截斷），定寬；群組按鈕「圖示 N 名稱」＋最右白色 ▾
struct XPTaskButton: View {
    enum Look: Equatable {
        /// 一般（凸起 `#3C81F3`）
        case normal
        /// 一般 + hover（`#53A3FF`）
        case hover
        /// 按下 / 前景（`#1E52B7` 凹下）；前景 + hover 是 `#3576F3`
        case sunken(hover: Bool)
        /// 需要注意（橘色漸層，凸起）；hover 再亮一階
        case attention(hover: Bool)
    }

    let entry: AppEntry
    let look: Look
    let width: CGFloat

    private var isGroup: Bool { entry.mergedCount >= 2 }

    var body: some View {
        let iconSize = TTLayout.s(XPValues.taskButtonIconSize)
        let iconLeading = TTLayout.s(XPValues.taskButtonIconLeading)
        let textGap = max(0, TTLayout.s(XPValues.taskButtonTextLeading) - iconLeading - iconSize)
        HStack(spacing: 0) {
            Image(nsImage: entry.icon).resizable().interpolation(.high)
                .frame(width: iconSize, height: iconSize)
                .padding(.leading, iconLeading)
                .padding(.trailing, textGap)
            if isGroup {
                label("\(entry.mergedCount)")
                    .fixedSize()
                    .padding(.trailing, TTLayout.s(XPValues.groupCountSpacing))
            }
            label(isGroup ? entry.name : entry.displayName)
                .frame(maxWidth: .infinity, alignment: .leading)
            if isGroup {
                XPDownArrow()
                    .fill(XPTheme.color(XPValues.taskButtonText))
                    .frame(width: TTLayout.s(XPValues.groupArrowSize.width),
                           height: TTLayout.s(XPValues.groupArrowSize.height))
                    .padding(.leading, TTLayout.s(XPValues.groupCountSpacing))
                    .padding(.trailing, TTLayout.s(XPValues.groupArrowTrailing))
            } else {
                Color.clear.frame(width: TTLayout.s(XPValues.taskButtonTextTrailing))
            }
        }
        .frame(width: width, height: TTLayout.s(XPValues.taskButtonHeight))
        .background { face }
        .contentShape(Rectangle())
    }

    private func label(_ text: String) -> some View {
        Text(text)
            .font(XPFont.ui(TTLayout.font(XPValues.uiFontSize)))
            .foregroundStyle(XPTheme.color(XPValues.taskButtonText))
            .lineLimit(1)
            .truncationMode(.tail)
    }

    @ViewBuilder
    private var face: some View {
        let shape = RoundedRectangle(cornerRadius: TTLayout.s(XPValues.taskButtonCornerRadius))
        switch look {
        case .normal:
            XPRaisedFace(fill: XPTheme.color(XPValues.taskButtonNormal), shape: shape)
        case .hover:
            XPRaisedFace(fill: XPTheme.color(XPValues.taskButtonHover), shape: shape)
        case .sunken(let hover):
            XPSunkenFace(fill: XPTheme.color(hover ? XPValues.taskButtonActiveHover : XPValues.taskButtonPressed),
                         shape: shape)
        case .attention(let hover):
            XPRaisedFace(fill: XPTheme.taskButtonAttention, shape: shape)
                .brightness(hover ? XPValues.hoverBrighten : 0)
        }
    }
}

/// 凸起：右側 1px 暗、左上 1px 亮（附錄「一般」的內陰影）
private struct XPRaisedFace<Fill: ShapeStyle, S: Shape>: View {
    let fill: Fill
    let shape: S

    var body: some View {
        shape.fill(fill)
            .overlay(alignment: .top) {
                Rectangle().fill(XPTheme.color(XPValues.taskButtonRaisedLight)).frame(height: 1)
            }
            .overlay(alignment: .leading) {
                Rectangle().fill(XPTheme.color(XPValues.taskButtonRaisedLight)).frame(width: 1)
            }
            .overlay(alignment: .trailing) {
                Rectangle().fill(XPTheme.color(XPValues.taskButtonRaisedDark)).frame(width: 1)
            }
            .clipShape(shape)
    }
}

/// 凹下：四周 1px 暗暈 + 左側 1px 深色（附錄「按下 / 前景」）
private struct XPSunkenFace<S: Shape>: View {
    let fill: Color
    let shape: S

    var body: some View {
        shape.fill(fill.shadow(.inner(color: XPTheme.color(XPValues.taskButtonSunkenGlow),
                                      radius: XPValues.taskButtonSunkenRadius)))
            .overlay(alignment: .leading) {
                Rectangle().fill(XPTheme.color(XPValues.taskButtonSunkenLeft)).frame(width: 1)
            }
            .clipShape(shape)
    }
}

/// 群組按鈕最右的實心 ▾
private struct XPDownArrow: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}
