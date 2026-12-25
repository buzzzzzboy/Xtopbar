import SwiftUI
import AppKit

// 长相页下半部的选项：左边是选取的那个元件，右边是整条。范围和默认值在 `Look` 的 `Limits`

extension Look {
    /// 某种小工具的选项，给 key path 用
    subscript(widget kind: LookItem.Kind) -> WidgetOptions {
        get { options(for: kind) }
        set { widgets[kind.rawValue] = newValue }
    }
}

extension Preferences {
    /// 开关和选单：一改就存
    func lookBinding<V>(_ key: WritableKeyPath<Look, V>) -> Binding<V> {
        Binding(get: { self.look[keyPath: key] }, set: { value in self.editLook { $0[keyPath: key] = value } })
    }
}

/// 滑杆：拖动中只改临时长相（工作列和预览立刻跟着变），放开才存，算一步复原
struct LookSlider: View {
    let title: String
    let key: WritableKeyPath<Look, Double>
    let range: ClosedRange<Double>
    /// 一格多少。不用 `Slider` 自己的 step：那个会画出一整排刻度
    let step: Double
    let format: (Double) -> String

    @ObservedObject private var prefs = Preferences.shared
    @ObservedObject private var live = LiveLook.shared

    init(_ title: String, _ key: WritableKeyPath<Look, Double>, in range: ClosedRange<Double>, step: Double = 1,
         format: @escaping (Double) -> String = { "\(Int($0))" }) {
        (self.title, self.key, self.range, self.step, self.format) = (title, key, range, step, format)
    }

    static func percent(_ value: Double) -> String { "\(Int((value * 100).rounded()))%" }

    var body: some View {
        LabeledContent(title) {
            HStack(spacing: 8) {
                Slider(value: Binding(
                    get: { prefs.look[keyPath: key] },
                    set: { value in
                        let rounded = ((value / step).rounded() * step).clamped(range)
                        LiveLook.shared.edit { $0[keyPath: key] = rounded }
                    }
                ), in: range) { Text(title) } onEditingChanged: { editing in
                    if !editing { LiveLook.shared.commit() }
                }
                .labelsHidden()
                .frame(minWidth: 80)
                Text(format(prefs.look[keyPath: key]))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(width: 38, alignment: .trailing)
            }
        }
    }
}

/// 颜色：不自选就照现在的画法
private struct LookColorRow: View {
    let title: String
    let automatic: String
    let key: WritableKeyPath<Look, LookColor?>
    /// 第一次切到「自選」时先给这个颜色
    let initial: LookColor
    var supportsOpacity = false

    @ObservedObject private var prefs = Preferences.shared
    @ObservedObject private var live = LiveLook.shared

    var body: some View {
        LabeledContent(title) {
            HStack(spacing: 8) {
                if let color = prefs.look[keyPath: key] {
                    ColorPicker(title, selection: Binding(
                        get: { color.color },
                        set: { picked in
                            guard let c = NSColor(picked).usingColorSpace(.sRGB) else { return }
                            LiveLook.shared.edit {
                                $0[keyPath: key] = LookColor(r: c.redComponent, g: c.greenComponent, b: c.blueComponent,
                                                             a: supportsOpacity ? c.alphaComponent : 1)
                            }
                        }
                    ), supportsOpacity: supportsOpacity)
                    .labelsHidden()
                }
                Picker(title, selection: Binding(
                    get: { prefs.look[keyPath: key] != nil },
                    set: { custom in prefs.editLook { $0[keyPath: key] = custom ? initial : nil } }
                )) {
                    Text(automatic).tag(false)
                    Text("自選").tag(true)
                }
                .labelsHidden()
                .fixedSize()
            }
        }
    }
}

private struct Footnote: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.system(size: 11)).foregroundStyle(.secondary)
    }
}

/// 整条：停靠、大小、材质、颜色
struct WholeBarForm: View {
    @ObservedObject var prefs: Preferences
    @ObservedObject private var live = LiveLook.shared

    var body: some View {
        let look = prefs.look
        let height = LookMetrics(look).barBaseHeight
        Section("整條") {
            Picker("停靠位置", selection: prefs.lookBinding(\.edge)) {
                ForEach(DockEdge.allCases) { Text($0.title).tag($0) }
            }
            Footnote(look.edge.subtitle)

            LookSlider("整體縮放", \.scale, in: Look.Limits.scale, step: 0.01, format: LookSlider.percent)
            Footnote("視窗預覽和右鍵選單也跟著變。也可以按住工作列上 App 按鈕旁邊的縫上下拖。")
            LookSlider("高度", \.height, in: Look.Limits.height)
            if height > look.height {
                Footnote("圖示放不進這個高度，實際畫成 \(Int(height))。")
            }
            LookSlider("圓角", \.cornerFraction, in: Look.Limits.cornerFraction, step: 0.05, format: LookSlider.percent)
            LookSlider("元件間距", \.gap, in: Look.Limits.gap)
        }

        Section("材質與顏色") {
            Picker("背景材質", selection: prefs.lookBinding(\.glassStyle)) {
                ForEach(GlassStyle.allCases) { Label($0.title, systemImage: $0.symbol).tag($0) }
            }
            Footnote(look.glassStyle.subtitle)
            LookColorRow(title: "背景顏色", automatic: "不上色", key: \.barTint,
                         initial: LookColor(r: 0.1, g: 0.45, b: 0.95, a: 0.35), supportsOpacity: true)
            LookColorRow(title: "文字與圖示顏色", automatic: "自動", key: \.inkColor,
                         initial: LookColor(r: 1, g: 1, b: 1, a: 1))
            LookColorRow(title: "重點色", automatic: "自動", key: \.accentColor,
                         initial: LookColor(r: 1, g: 0.27, b: 0.23, a: 1))
            Footnote("重點色用在視窗數圓圈和需要注意的圓點。")
            LookSlider("待機不透明度", \.idleOpacity, in: Look.Limits.idleOpacity, step: 0.01, format: LookSlider.percent)
        }
    }
}

/// 选取的那个元件的选项
struct LookOptionForms: View {
    let kind: LookItem.Kind
    @ObservedObject var prefs: Preferences
    @ObservedObject private var live = LiveLook.shared

    var body: some View {
        Section(kind.title) {
            switch kind {
            case .apps:   appOptions
            case .start:  startOptions
            case .search: LookSlider("圖示大小", \.searchIconSize, in: Look.Limits.roundIcon); roundLimit(prefs.look.searchIconSize)
            case .clock:  clockOptions
            case .nowPlaying, .systemStats, .salary, .folder: widgetOptions
            }
        }
        if kind == .apps { groupingOptions }

        if kind == .salary {
            Section("薪資設定（所有長相共用）") { SalarySettings(prefs: prefs) }
        }

        placement
    }

    private var appOptions: some View {
        Group {
            let apps = prefs.look.apps
            LookSlider("圖示大小", \.apps.iconSize, in: AppButtonOptions.Limits.iconSize)
            Toggle("顯示名字", isOn: prefs.lookBinding(\.apps.showNames))
            Group {
                LookSlider("字級", \.apps.fontSize, in: AppButtonOptions.Limits.fontSize, step: 0.5, format: Self.fontText)
                LookSlider("視窗按鈕的名字最寬", \.apps.windowNameCap, in: AppButtonOptions.Limits.windowNameCap, step: 5)
                    .disabled(apps.grouping == .always)
            }
            .disabled(!apps.showNames)
            LookSlider("按鈕間距", \.apps.spacing, in: AppButtonOptions.Limits.spacing)
            LookSlider("固定與執行中兩組的間距", \.apps.groupSpacing, in: AppButtonOptions.Limits.groupSpacing)
            Toggle("視窗數圓圈", isOn: prefs.lookBinding(\.apps.showBadge))
            Toggle("執行小圓點", isOn: prefs.lookBinding(\.apps.showRunningDot))
            Toggle("最小化的變淡", isOn: prefs.lookBinding(\.apps.dimMinimized))
            Toggle("瀏覽器設定檔標籤", isOn: prefs.lookBinding(\.apps.showProfileTag))
                .disabled(!apps.showNames)
        }
    }

    private var groupingOptions: some View {
        Section("合併方式") {
            Picker("合併方式", selection: prefs.lookBinding(\.apps.grouping)) {
                ForEach(TaskbarGrouping.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.radioGroup)
            .labelsHidden()
            Footnote(prefs.look.apps.grouping.subtitle
                     + (prefs.look.apps.grouping == .always ? "" : "需要「輔助使用」權限，沒有時一律依 App 合併。"))
        }
    }

    private static func fontText(_ v: Double) -> String { v == v.rounded() ? "\(Int(v))" : String(format: "%.1f", v) }

    @ViewBuilder
    private var startOptions: some View {
        LabeledContent("圖示") {
            HStack(spacing: 4) {
                startIcon(nil)
                ForEach(StartSymbols.all, id: \.self) { startIcon($0) }
            }
        }
        LookSlider("圖示大小", \.startIconSize, in: Look.Limits.roundIcon)
        roundLimit(prefs.look.startIconSize)
    }

    private func startIcon(_ symbol: String?) -> some View {
        let selected = prefs.look.startSymbol == symbol
        return Button { prefs.editLook { $0.startSymbol = symbol } } label: {
            Group {
                if let symbol {
                    Image(systemName: symbol).resizable().fontWeight(.semibold)
                } else if let logo = StartButton.logo {
                    Image(nsImage: logo).renderingMode(.template).resizable()
                }
            }
            .aspectRatio(contentMode: .fit)
            .frame(width: 15, height: 15)
            .padding(6)
            .background(RoundedRectangle(cornerRadius: 6).fill(selected ? Color.accentColor.opacity(0.25) : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(symbol == nil ? "Xtopbar 標誌" : "")
        .accessibilityLabel(symbol ?? "Xtopbar 標誌")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    /// 图示比圆还大时会画小一点，讲清楚，免得以为滑杆坏了
    @ViewBuilder
    private func roundLimit(_ size: Double) -> some View {
        let limit = LookMetrics(prefs.look).roundIconLimit
        if size > limit { Footnote("工作列不夠高，實際畫成 \(Int(limit))。調高「高度」就會變大。") }
    }

    @ViewBuilder
    private var clockOptions: some View {
        LookSlider("字級", \.[widget: kind].fontSize, in: WidgetOptions.Limits.fontSize, step: 0.5, format: Self.fontText)
        Toggle("顯示日期", isOn: prefs.lookBinding(\.[widget: kind].showDate))
        Toggle("顯示星期", isOn: prefs.lookBinding(\.[widget: kind].showWeekday))
    }

    @ViewBuilder
    private var widgetOptions: some View {
        let compact = prefs.look[widget: kind].compact
        Toggle("精簡", isOn: prefs.lookBinding(\.[widget: kind].compact))
        LookSlider("字級", \.[widget: kind].fontSize, in: WidgetOptions.Limits.fontSize, step: 0.5, format: Self.fontText)
            // 正在播放精简后，▶ 的大小还是跟着字级走
            .disabled(compact && kind != .nowPlaying)
        if kind == .nowPlaying {
            LookSlider("歌名最寬", \.[widget: kind].titleCap, in: WidgetOptions.Limits.titleCap, step: 5)
                .disabled(compact)
        }
    }

    /// 和左边连不连、移除。App 按钮区不能移除，第一个元件左边没东西可以连
    @ViewBuilder
    private var placement: some View {
        let items = prefs.look.items
        let index = items.firstIndex { $0.kind == kind } ?? 0
        if index > 0 || kind != .apps {
            Section {
                if index > 0 {
                    Toggle("和左邊連成一塊", isOn: Binding(
                        get: { items[index].joinsPrevious },
                        set: { on in prefs.editLook { $0.items = LookEditing.setJoined(kind, on, in: $0.items) } }))
                }
                if kind != .apps {
                    Button("從工作列移除", role: .destructive) {
                        prefs.editLook { $0.items = LookEditing.remove(kind, from: $0.items) }
                    }
                }
            }
        }
    }
}
