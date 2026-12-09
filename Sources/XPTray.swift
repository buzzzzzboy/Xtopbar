import SwiftUI
import AppKit

// XP 版通知區（工作列最右）與工作列小工具的 XP 外觀。
// 通知區由左到右：左緣暗 + 亮兩條線 →（有背景 App）« 鈕 →（展開時）背景 App 的 16pt 圖示
// → 通知區小工具 → 時鐘。寬度估算在 `AppCatalog.xpTrayWidth`，兩邊要一起改。
// 點擊照主版兩段式：這裡只上報命中區域（`TabBarView.space`）和畫狀態，按下由 `AppCatalog.handleTrayPress`、
// 右鍵由 `TabBarController.openTaskbarMenu` 處理。狀態一律瞬間切換、不加動畫。

extension View {
    /// 上報命中區域（窗口座標、原點左上），窗口層的命中測試拿它判斷點到誰
    func xpHitFrame(_ id: String) -> some View {
        background(GeometryReader { geo in
            Color.clear.preference(key: TabFramesKey.self, value: [id: geo.frame(in: .named(TabBarView.space))])
        })
    }
}

// MARK: - 通知區

struct XPTray: View {
    @ObservedObject var catalog: AppCatalog
    @ObservedObject var prefs: Preferences
    /// 已縮放、取到半 pt 的總寬（同 `AppCatalog.xpTrayWidth` 的估算）
    let width: CGFloat
    let tooltipsEnabled: Bool

    @State private var hoveredID: String?

    /// 時鐘一律用西曆（系統設成民國曆時年份也照 XP 寫西元），時區跟系統
    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = .current
        return cal
    }

    var body: some View {
        let gap = TTLayout.s(XPValues.trayIconSpacing)
        HStack(spacing: 0) {
            if !catalog.backgroundApps.isEmpty {
                chevron.padding(.trailing, gap)
                if catalog.trayExpanded {
                    ForEach(catalog.backgroundApps) { entry in
                        backgroundIcon(entry).padding(.trailing, gap)
                    }
                }
            }
            ForEach(AppCatalog.xpWidgets(in: .tray)) { widget in
                XPWidgetItem(widget: widget, catalog: catalog, prefs: prefs, tooltipsEnabled: tooltipsEnabled)
                    .padding(.trailing, gap)
            }
            clock
        }
        .padding(.horizontal, TTLayout.s(XPValues.traySidePadding))
        // 靠右排：縮放取整多出 / 少掉的零頭落在左緣兩條線那裡
        .frame(width: width, height: TTLayout.barHeight, alignment: .trailing)
        .background(XPTheme.tray)
        .overlay(alignment: .leading) {
            HStack(spacing: 0) {
                Rectangle().fill(XPTheme.color(XPValues.trayEdgeOuter)).frame(width: 1)
                Rectangle().fill(XPTheme.color(XPValues.trayEdgeInner)).frame(width: 1)
            }
        }
        .clipped()
    }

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

    // MARK: « 鈕

    private var chevron: some View {
        let id = AppCatalog.trayChevronID
        let size = TTLayout.s(XPValues.trayChevronSize)
        let state: XPPressState = catalog.pressedTabID == id ? .pressed : (isHot(id) ? .hover : .normal)
        return Text(catalog.trayExpanded ? "»" : "«")
            .font(XPFont.ui(TTLayout.font(XPValues.uiFontSize + 2), bold: true))
            .foregroundStyle(XPTheme.color(XPValues.trayChevronText))
            .offset(y: -TTLayout.s(1))
            .frame(width: size, height: size)
            .background(Circle().fill(XPTheme.gradient(XPValues.trayChevronStops)))
            .overlay(Circle().strokeBorder(XPTheme.color(XPValues.trayChevronBorder), lineWidth: 1))
            .modifier(XPTrayBrightness(state: state))
            .frame(height: TTLayout.barHeight)
            .contentShape(Rectangle())
            .onHover { trackHover(id, $0) }
            .xpTooltip(catalog.trayExpanded ? XPValues.trayChevronTooltipExpanded : XPValues.trayChevronTooltip,
                       id: id, enabled: tooltipsEnabled)
            .accessibilityLabel(catalog.trayExpanded ? "隱藏背景執行的 App" : "顯示背景執行的 App")
            .xpHitFrame(id)
    }

    // MARK: 背景 App 圖示

    private func backgroundIcon(_ entry: AppEntry) -> some View {
        let id = AppCatalog.backgroundID(entry.pid)
        let size = TTLayout.s(XPValues.trayIconSize)
        return Image(nsImage: entry.icon).resizable().interpolation(.high)
            .frame(width: size, height: size)
            .frame(height: TTLayout.barHeight)
            .contentShape(Rectangle())
            .xpTooltip(entry.name, id: id, enabled: tooltipsEnabled)
            .accessibilityLabel(entry.name)
            .xpHitFrame(id)
    }

    // MARK: 時鐘

    private var clock: some View {
        let id = AppCatalog.clockID
        let cal = calendar
        return TimelineView(.everyMinute) { context in
            Text(XPClockText.short(context.date, calendar: cal))
                .font(XPFont.ui(TTLayout.font(XPValues.uiFontSize)))
                .foregroundStyle(XPTheme.color(XPValues.trayClockText))
                .lineLimit(1)
                .fixedSize()
                .frame(width: TTLayout.s(AppCatalog.xpClockWidth), height: TTLayout.barHeight)
                .contentShape(Rectangle())
                .xpTooltip(XPClockText.long(context.date, calendar: cal), id: id, enabled: tooltipsEnabled)
        }
        .xpHitFrame(id)
    }
}

/// « 鈕的 hover 提亮 / 按下變暗（同開始鈕）
private struct XPTrayBrightness: ViewModifier {
    let state: XPPressState

    func body(content: Content) -> some View {
        switch state {
        case .normal: content
        case .hover: content.brightness(XPValues.hoverBrighten)
        case .pressed: content.colorMultiply(Color(white: XPValues.pressedBrightness))
        }
    }
}

// MARK: - 快速啟動後面的小工具

/// 主版「開始按鈕左邊」「開始與搜尋之間」「搜尋右邊」「工作列開頭」四格的小工具，排在快速啟動列後面。
/// 每顆後面一道 `trayIconSpacing`（同 `AppCatalog.xpLeadingWidgetsWidth`）
struct XPWidgetStrip: View {
    @ObservedObject var catalog: AppCatalog
    @ObservedObject var prefs: Preferences
    /// 已縮放、取到半 pt 的總寬
    let width: CGFloat
    let tooltipsEnabled: Bool

    var body: some View {
        HStack(spacing: 0) {
            ForEach(AppCatalog.xpWidgets(in: .afterQuickLaunch)) { widget in
                XPWidgetItem(widget: widget, catalog: catalog, prefs: prefs, tooltipsEnabled: tooltipsEnabled)
                    .padding(.trailing, TTLayout.s(XPValues.trayIconSpacing))
            }
        }
        .frame(width: width, height: TTLayout.barHeight, alignment: .leading)
        .clipped()
    }
}

// MARK: - 小工具的 XP 外觀

/// 一顆小工具：內容同主版（正在播放 / CPU 與記憶體 / 薪水 / 資料夾），外觀改成通知區的 16pt 圖示 + 白字 Tahoma 11、
/// 不墊玻璃、沒有 hover 底。寬度照主版估寬（`TaskbarWidgets.baseWidth`），估算與畫面才對得上。
/// 整顆的命中區域用 `widget.hitID`，按下 / 右鍵照主版走 `pressWidget` / `TaskbarWidgetMenu`
struct XPWidgetItem: View {
    let widget: TaskbarWidget
    @ObservedObject var catalog: AppCatalog
    @ObservedObject var prefs: Preferences
    let tooltipsEnabled: Bool

    var body: some View {
        Group {
            switch widget.kind {
            case .nowPlaying:
                XPNowPlayingWidget(widget: widget, prefs: prefs, tooltipsEnabled: tooltipsEnabled)
            case .systemStats:
                XPSystemStatsWidget(id: widget.hitID, tooltipsEnabled: tooltipsEnabled)
            case .salary:
                XPSalaryWidget(id: widget.hitID, prefs: prefs, tooltipsEnabled: tooltipsEnabled)
            case .folder(let folderID):
                XPFolderWidget(id: widget.hitID, folderID: folderID, prefs: prefs, tooltipsEnabled: tooltipsEnabled)
            }
        }
        .frame(width: TTLayout.s(TaskbarWidgets.baseWidth(widget)), height: TTLayout.barHeight)
        .contentShape(Rectangle())
        .xpHitFrame(widget.hitID)
    }
}

/// 白字 Tahoma 11（小工具共用）
@MainActor private func xpWidgetText(_ text: String, color: Color = XPTheme.color(XPValues.trayWidgetText)) -> some View {
    Text(text)
        .font(XPFont.ui(TTLayout.font(XPValues.uiFontSize)))
        .foregroundStyle(color)
        .lineLimit(1)
        .truncationMode(.tail)
}

/// 正在播放：`⏮ │ 封面 16pt + 歌名 + ▶︎ │ ⏭`，兩端切歌鍵各自上報命中區域（先於整顆判斷）
private struct XPNowPlayingWidget: View {
    let widget: TaskbarWidget
    @ObservedObject var prefs: Preferences
    let tooltipsEnabled: Bool
    @ObservedObject var nowPlaying = NowPlaying.shared

    private var player: MediaPlayer? { nowPlaying.player ?? prefs.nowPlayingSource.player }
    private var hasTrack: Bool { nowPlaying.track != nil }

    var body: some View {
        HStack(spacing: 0) {
            if hasTrack { skipKey("backward.fill", id: widget.prevHitID) }
            playArea
            if hasTrack { skipKey("forward.fill", id: widget.nextHitID) }
        }
    }

    private var playArea: some View {
        let icon = TTLayout.s(XPValues.trayIconSize)
        return HStack(spacing: TTLayout.s(6)) {
            Group {
                if let art = nowPlaying.artwork {
                    Image(nsImage: art).resizable().interpolation(.high).aspectRatio(contentMode: .fill)
                } else if let url = player?.appURL {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().interpolation(.high)
                } else {
                    Image(systemName: "music.note").foregroundStyle(XPTheme.color(XPValues.trayWidgetText))
                }
            }
            .frame(width: icon, height: icon)
            .clipped()
            if hasTrack {
                xpWidgetText(NowPlayingWidgetView.title(nowPlaying.track))
            }
            Image(systemName: nowPlaying.track?.playing == true ? "pause.fill" : "play.fill")
                .font(.system(size: TTLayout.font(10), weight: .semibold))
                .foregroundStyle(XPTheme.color(XPValues.trayWidgetText))
                .frame(width: TTLayout.s(14))
        }
        .padding(.horizontal, TTLayout.s(8))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .xpTooltip(NowPlayingWidgetView.help(track: nowPlaying.track, player: player),
                   id: widget.hitID, enabled: tooltipsEnabled)
    }

    private func skipKey(_ symbol: String, id: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: TTLayout.font(9), weight: .semibold))
            .foregroundStyle(XPTheme.color(XPValues.trayWidgetText))
            .frame(width: TTLayout.barHeight / 2, height: TTLayout.barHeight)
            .contentShape(Rectangle())
            .xpHitFrame(id)
    }
}

/// CPU／記憶體：兩組「標籤 百分比」上排、迷你橫條下排，白字；超過 80% 改警示色。顯示著才取樣
private struct XPSystemStatsWidget: View {
    let id: String
    let tooltipsEnabled: Bool
    @ObservedObject var stats = SystemStats.shared

    var body: some View {
        HStack(spacing: TTLayout.s(10)) {
            group("CPU", stats.cpu)
            group("記憶體", stats.memory)
        }
        .padding(.horizontal, TTLayout.s(8))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .xpTooltip(SystemStatsWidgetView.tooltip(cpu: stats.cpu, memory: stats.memory),
                   id: id, enabled: tooltipsEnabled)
        .onAppear { stats.retain() }
        .onDisappear { stats.release() }
    }

    private func tint(_ v: Double) -> Color {
        v >= SystemStatsMath.warningThreshold
            ? XPTheme.color(XPValues.trayWidgetWarning) : XPTheme.color(XPValues.trayWidgetBarFill)
    }

    private func group(_ label: String, _ value: Double) -> some View {
        VStack(alignment: .leading, spacing: TTLayout.s(2)) {
            HStack(spacing: TTLayout.s(4)) {
                xpWidgetText(label, color: XPTheme.color(XPValues.trayWidgetDimText))
                xpWidgetText(SystemStatsWidgetView.percent(value),
                             color: value >= SystemStatsMath.warningThreshold
                                 ? XPTheme.color(XPValues.trayWidgetWarning)
                                 : XPTheme.color(XPValues.trayWidgetText))
                    .monospacedDigit()
                    // 定寬：數字位數變了整組也不跳
                    .frame(width: TTLayout.s(28), alignment: .trailing)
            }
            Rectangle().fill(XPTheme.color(XPValues.trayWidgetBarTrack))
                .overlay(alignment: .leading) {
                    GeometryReader { geo in
                        Rectangle().fill(tint(value)).frame(width: max(geo.size.width * value, 1))
                    }
                }
                .frame(height: TTLayout.s(3))
        }
        .fixedSize()
    }
}

/// 薪水累積器：16pt 綠色錢幣圖示 + 白字金額（本月模式前面加淡一點的「本月」），金額等寬數字
private struct XPSalaryWidget: View {
    let id: String
    @ObservedObject var prefs: Preferences
    let tooltipsEnabled: Bool
    @ObservedObject var ticker = SalaryTicker.shared

    var body: some View {
        let c = prefs.salary
        let icon = TTLayout.s(XPValues.trayIconSize)
        HStack(spacing: TTLayout.s(6)) {
            Image(systemName: "dollarsign.circle.fill")
                .resizable()
                .scaledToFit()
                .symbolRenderingMode(.palette)
                .foregroundStyle(XPTheme.color(XPValues.trayWidgetText), XPTheme.color(XPValues.traySalaryIcon))
                .frame(width: icon, height: icon)
            HStack(spacing: TTLayout.s(3)) {
                if c.monthlySalary <= 0 {
                    xpWidgetText("設定月薪", color: XPTheme.color(XPValues.trayWidgetDimText))
                } else {
                    if c.showMonth {
                        xpWidgetText("本月", color: XPTheme.color(XPValues.trayWidgetDimText))
                    }
                    xpWidgetText(SalaryMath.format(SalaryWidgetView.amount(c, now: ticker.now), c))
                        .monospacedDigit()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, TTLayout.s(8))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .xpTooltip(SalaryWidgetView.tooltip(c, now: ticker.now), id: id, enabled: tooltipsEnabled)
        .onAppear { ticker.retain() }
        .onDisappear { ticker.release() }
    }
}

/// 資料夾：16pt 資料夾圖示 + 白字名稱；點了照主版彈資料夾卡片
private struct XPFolderWidget: View {
    let id: String
    let folderID: UUID
    @ObservedObject var prefs: Preferences
    let tooltipsEnabled: Bool

    private static let folderIcon = NSImage(named: NSImage.folderName) ?? NSImage()

    private var name: String {
        prefs.startFolders.first { $0.id == folderID }.map { $0.name.isEmpty ? "未命名" : $0.name } ?? "資料夾"
    }

    var body: some View {
        let icon = TTLayout.s(XPValues.trayIconSize)
        HStack(spacing: TTLayout.s(6)) {
            Image(nsImage: Self.folderIcon).resizable().interpolation(.high)
                .frame(width: icon, height: icon)
            xpWidgetText(name)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, TTLayout.s(8))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .xpTooltip(name, id: id, enabled: tooltipsEnabled)
    }
}
