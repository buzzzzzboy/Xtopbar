import AppKit
import SwiftUI

// XP 版共用元件：視窗外框、關閉鈕、平面選單、按鈕、頁籤、文字框、黃色提示框、斜切文字。
// 數值一律取自 `XPValues`（經 `XPTheme` 轉色）。元件本身沒有狀態，外觀由呼叫端給的狀態決定；
// 狀態切換要瞬間（XP 沒有過場），所以每個會隨狀態變的元件都把動畫關掉。

/// 按鈕類元件的三種滑鼠狀態
enum XPPressState { case normal, hover, pressed }

private extension View {
    /// XP 的 hover / 按下 / 選中都是瞬間切換：就算呼叫端包在 withAnimation 裡也不補間
    func xpInstant() -> some View { transaction { $0.animation = nil } }
}

// MARK: - 關閉鈕

/// 橘紅底、1px 白邊、小圓角、白色粗 ×。預覽卡片用縮小版（傳 `size`）
struct XPCloseButton: View {
    let state: XPPressState
    var size: CGFloat = XPValues.closeButtonSize

    var body: some View {
        let scale = size / XPValues.closeButtonSize
        let shape = RoundedRectangle(cornerRadius: XPValues.closeButtonCornerRadius * scale)
        ZStack {
            switch state {
            case .pressed:
                // 按下：變暗、凹下（左上內陰影）
                shape.fill(XPTheme.color(XPValues.closeButtonPressed)
                    .shadow(.inner(color: XPTheme.color(XPValues.closeButtonPressedShadow),
                                   radius: scale, x: scale, y: scale)))
            case .hover:
                shape.fill(LinearGradient(colors: [
                    XPTheme.shaded(XPValues.closeButtonFill, XPValues.closeButtonHoverMix),
                    XPTheme.shaded(XPValues.closeButtonFill, XPValues.closeButtonLightMix / 2),
                    XPTheme.color(XPValues.closeButtonFill),
                ], startPoint: .topLeading, endPoint: .bottomTrailing))
            case .normal:
                shape.fill(LinearGradient(colors: [
                    XPTheme.shaded(XPValues.closeButtonFill, XPValues.closeButtonLightMix),
                    XPTheme.color(XPValues.closeButtonFill),
                    XPTheme.shaded(XPValues.closeButtonFill, -XPValues.closeButtonDarkMix),
                ], startPoint: .topLeading, endPoint: .bottomTrailing))
            }
            shape.strokeBorder(XPTheme.color(XPValues.closeButtonBorder), lineWidth: max(1, scale))
            XPCrossGlyph()
                .stroke(XPTheme.color(XPValues.closeButtonGlyph),
                        style: StrokeStyle(lineWidth: size * XPValues.closeGlyphStrokeRatio, lineCap: .square))
                .frame(width: size * XPValues.closeGlyphRatio, height: size * XPValues.closeGlyphRatio)
                .offset(x: state == .pressed ? scale : 0, y: state == .pressed ? scale : 0)
        }
        .frame(width: size, height: size)
        .xpInstant()
    }
}

private struct XPCrossGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY)); p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.move(to: CGPoint(x: rect.maxX, y: rect.minY)); p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        return p
    }
}

/// 能按的關閉鈕（key 視窗用）：hover / 按下由 SwiftUI 追，畫法同 `XPCloseButton`
struct XPCloseControl: View {
    let action: () -> Void
    var size: CGFloat = XPValues.closeButtonSize
    @State private var hovering = false

    var body: some View {
        Button(action: action) { Color.clear }
            .buttonStyle(Style(hovering: hovering, size: size))
            .onHover { hovering = $0 }
            .accessibilityLabel("關閉")
    }

    private struct Style: ButtonStyle {
        let hovering: Bool
        let size: CGFloat

        func makeBody(configuration: Configuration) -> some View {
            XPCloseButton(state: configuration.isPressed ? .pressed : hovering ? .hover : .normal, size: size)
                .contentShape(Rectangle())
        }
    }
}

// MARK: - 視窗外框

/// XP 作用中視窗：藍色漸層標題列（上緣圓角）+ 左右下 3px 藍邊 + 米色本體。
/// 浮窗多半不是 key window，XP 版一律畫作用中配色。`closeState` 為 nil 就不畫關閉鈕。
/// 用 `onClose` 版本時關閉鈕是真的按鈕（hover / 按下自己追），只給 key 視窗用（裡面本來就用 SwiftUI `Button` 的浮窗）
struct XPWindowFrame<Content: View>: View {
    let title: String
    let icon: NSImage?
    let closeState: XPPressState?
    let onClose: (() -> Void)?
    let content: Content

    init(title: String, icon: NSImage?, closeState: XPPressState?, @ViewBuilder content: () -> Content) {
        self.title = title
        self.icon = icon
        self.closeState = closeState
        self.onClose = nil
        self.content = content()
    }

    init(title: String, icon: NSImage?, onClose: @escaping () -> Void, @ViewBuilder content: () -> Content) {
        self.title = title
        self.icon = icon
        self.closeState = nil
        self.onClose = onClose
        self.content = content()
    }

    var body: some View {
        VStack(spacing: 0) {
            titleBar
            framedBody
        }
    }

    private var titleBar: some View {
        let r = XPValues.titleBarCornerRadius
        let shape = UnevenRoundedRectangle(topLeadingRadius: r, topTrailingRadius: r)
        return HStack(spacing: XPValues.titleBarSpacing) {
            if let icon {
                Image(nsImage: icon).resizable().interpolation(.high)
                    .frame(width: XPValues.titleIconSize, height: XPValues.titleIconSize)
            }
            Text(title)
                .font(XPFont.title(XPValues.titleFontSize))
                .foregroundStyle(XPTheme.color(XPValues.titleText))
                .shadow(color: XPTheme.color(XPValues.titleTextShadow), radius: 0, x: 1, y: 1)
                .lineLimit(1)
            Spacer(minLength: XPValues.titleBarSpacing)
            if let onClose {
                XPCloseControl(action: onClose)
            } else if let closeState {
                XPCloseButton(state: closeState)
            }
        }
        .padding(.horizontal, XPValues.titleBarPadding)
        .frame(height: XPValues.titleBarHeight)
        .frame(maxWidth: .infinity)
        .background(shape.fill(XPTheme.titleBarActive))
        // 外圈一條暗邊，左上內側再一條亮邊
        .overlay(shape.strokeBorder(XPTheme.color(XPValues.frameHighlights[0]), lineWidth: 1))
        .overlay(XPTopLeftEdge(radius: r - 1).inset(by: 1.5)
            .stroke(XPTheme.color(XPValues.frameHighlights[1]), lineWidth: 1))
    }

    /// 左右下各 3 條 1px 邊，外 → 內
    private var framedBody: some View {
        let sides: Edge.Set = [.leading, .trailing, .bottom]
        let edges = XPValues.frameEdges
        return content
            .background(XPTheme.frameBody)
            .padding(sides, 1).background(XPTheme.color(edges[2]))
            .padding(sides, 1).background(XPTheme.color(edges[1]))
            .padding(sides, 1).background(XPTheme.color(edges[0]))
    }
}

/// 只有左邊與上緣（含左上圓角）的線，畫標題列內側亮邊
private struct XPTopLeftEdge: InsettableShape {
    let radius: CGFloat
    var insetAmount: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: insetAmount, dy: insetAmount)
        let radius = max(0, radius - insetAmount)
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: rect.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + radius))
        p.addArc(center: CGPoint(x: r.minX + radius, y: r.minY + radius), radius: radius,
                 startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
        p.addLine(to: CGPoint(x: r.maxX - radius, y: r.minY))
        return p
    }

    func inset(by amount: CGFloat) -> XPTopLeftEdge {
        var s = self
        s.insetAmount += amount
        return s
    }
}

// MARK: - 平面選單

/// 右鍵 / 層疊選單的底板：白底、1px 灰邊、直角、右下柔和陰影。
/// 陰影畫在面板外，承載它的視窗要多留 `XPValues.menuShadowOffset` 的邊
struct XPMenuPanel<Content: View>: View {
    let content: Content

    init(@ViewBuilder content: () -> Content) { self.content = content() }

    var body: some View {
        let offset = XPValues.menuShadowOffset / 2
        VStack(alignment: .leading, spacing: 0) { content }
            .padding(XPValues.menuPanelPadding)
            .background(Rectangle().fill(XPTheme.color(XPValues.menuFill))
                .shadow(color: XPTheme.color(XPValues.menuShadow), radius: offset, x: offset, y: offset))
            .overlay(Rectangle().strokeBorder(XPTheme.color(XPValues.menuBorder), lineWidth: 1))
    }
}

/// 選單項目：左邊勾選 / 圖示欄、預設動作粗體、快捷鍵靠右、子選單實心 ▶。
/// 選中 `#316AC5` 底白字；停用灰字，選中時照樣反白（XP 行為）
struct XPMenuRow: View {
    let title: String
    let icon: NSImage?
    let selected: Bool
    let enabled: Bool
    let isDefault: Bool
    let hasSubmenu: Bool
    let shortcut: String?
    /// 勾選欄畫 ✓（沒有圖示時才畫）
    let checked: Bool

    init(title: String, icon: NSImage? = nil, selected: Bool = false, enabled: Bool = true,
         isDefault: Bool = false, hasSubmenu: Bool = false, shortcut: String? = nil, checked: Bool = false) {
        self.title = title
        self.icon = icon
        self.selected = selected
        self.enabled = enabled
        self.isDefault = isDefault
        self.hasSubmenu = hasSubmenu
        self.shortcut = shortcut
        self.checked = checked
    }

    private var textColor: Color {
        if !enabled { return XPTheme.color(XPValues.menuDisabledText) }
        return XPTheme.color(selected ? XPValues.selectionText : XPValues.menuText)
    }

    var body: some View {
        HStack(spacing: 0) {
            ZStack {
                if let icon {
                    Image(nsImage: icon).resizable().interpolation(.high)
                        .frame(width: XPValues.menuIconSize, height: XPValues.menuIconSize)
                } else if checked {
                    XPCheckMark().fill(textColor)
                        .frame(width: XPValues.menuCheckSize.width, height: XPValues.menuCheckSize.height)
                }
            }
            .frame(width: icon == nil ? XPValues.menuTextLeading : XPValues.menuIconTextLeading)
            Text(title)
                .font(XPFont.ui(XPValues.uiFontSize, bold: isDefault))
                .lineLimit(1)
            Spacer(minLength: XPValues.menuShortcutGap)
            if let shortcut {
                Text(shortcut).font(XPFont.ui(XPValues.uiFontSize)).lineLimit(1)
            }
            ZStack {
                if hasSubmenu {
                    XPSubmenuArrow().fill(textColor)
                        .frame(width: XPValues.menuSubmenuArrow.width, height: XPValues.menuSubmenuArrow.height)
                }
            }
            .frame(width: XPValues.menuTrailingPadding)
        }
        .foregroundStyle(textColor)
        .frame(height: icon == nil ? XPValues.menuItemHeight : XPValues.menuIconItemHeight)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(selected ? XPTheme.selection : .clear)
        .xpInstant()
    }
}

/// 子選單的實心右箭頭
struct XPSubmenuArrow: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

/// 勾選欄的 ✓：XP 選單那個 7×7、筆畫約 3px 粗的勾（實心多邊形）
struct XPCheckMark: Shape {
    func path(in rect: CGRect) -> Path {
        let u = rect.width / 6, v = rect.height / 6
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * u, y: rect.minY + y * v) }
        var path = Path()
        path.addLines([p(0, 2), p(2, 4), p(6, 0), p(6, 2), p(2, 6), p(0, 4)])
        path.closeSubpath()
        return path
    }
}

/// 選單分隔線：1px 灰、上下留白
struct XPMenuSeparator: View {
    var body: some View {
        Rectangle().fill(XPTheme.color(XPValues.menuBorder))
            .frame(height: 1)
            .padding(.vertical, XPValues.menuSeparatorPadding)
    }
}

// MARK: - 按鈕

/// XP 按鈕：深藍 1px 邊、圓角 3、白 → 米灰漸層。hover 內側橘邊、預設 / 焦點內側藍邊、
/// 按下變平、停用灰字灰邊
struct XPPushButton: View {
    let title: String
    let state: XPPressState
    let isDefault: Bool
    let enabled: Bool

    init(title: String, state: XPPressState = .normal, isDefault: Bool = false, enabled: Bool = true) {
        self.title = title
        self.state = state
        self.isDefault = isDefault
        self.enabled = enabled
    }

    var body: some View {
        Text(title)
            .font(XPFont.ui(XPValues.uiFontSize))
            .foregroundStyle(XPTheme.color(enabled ? XPValues.buttonText : XPValues.buttonDisabledText))
            .lineLimit(1)
            .padding(.horizontal, XPValues.buttonPaddingH)
            // 按下：字往右下位移 1pt（XP 的凹下感）
            .offset(x: state == .pressed && enabled ? 1 : 0, y: state == .pressed && enabled ? 1 : 0)
            .frame(minWidth: XPValues.buttonMinWidth, minHeight: XPValues.buttonHeight,
                   maxHeight: XPValues.buttonHeight)
            .xpPushButtonChrome(state: state, isDefault: isDefault, enabled: enabled)
    }
}

/// 能按的 XP 按鈕（key 視窗裡的 SwiftUI `Button` 用）：hover / 按下 / 停用自己追，畫法同 `XPPushButton`
struct XPPushButtonStyle: ButtonStyle {
    var isDefault = false

    func makeBody(configuration: Configuration) -> some View {
        Face(configuration: configuration, isDefault: isDefault)
    }

    private struct Face: View {
        let configuration: ButtonStyleConfiguration
        let isDefault: Bool
        @Environment(\.isEnabled) private var enabled
        @State private var hovering = false

        var body: some View {
            let state: XPPressState = configuration.isPressed ? .pressed : hovering ? .hover : .normal
            configuration.label
                .font(XPFont.ui(XPValues.uiFontSize))
                .foregroundStyle(XPTheme.color(enabled ? XPValues.buttonText : XPValues.buttonDisabledText))
                .lineLimit(1)
                .padding(.horizontal, XPValues.buttonPaddingH)
                .offset(x: state == .pressed && enabled ? 1 : 0, y: state == .pressed && enabled ? 1 : 0)
                .frame(minWidth: XPValues.buttonMinWidth, minHeight: XPValues.buttonHeight,
                       maxHeight: XPValues.buttonHeight)
                .xpPushButtonChrome(state: state, isDefault: isDefault, enabled: enabled)
                .contentShape(Rectangle())
                .onHover { hovering = $0 }
        }
    }
}

/// XP 按鈕的底、內側色邊與外框，不管內容與大小（`XPPushButton` 與預覽播放條的圖示鈕共用）
struct XPPushButtonChrome: ViewModifier {
    let state: XPPressState
    let isDefault: Bool
    let enabled: Bool

    /// 內側那圈色邊：hover 優先於預設；按下、停用都沒有
    private var ring: XPValues.Stops? {
        guard enabled, state != .pressed else { return nil }
        if state == .hover { return XPValues.buttonHoverRing }
        return isDefault ? XPValues.buttonDefaultRing : nil
    }

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: XPValues.buttonCornerRadius)
        content
            .background {
                if !enabled {
                    shape.fill(XPTheme.color(XPValues.buttonDisabledFill))
                } else if state == .pressed {
                    shape.fill(XPTheme.color(XPValues.buttonPressedFill))
                } else {
                    shape.fill(XPTheme.pushButton)
                }
            }
            .overlay {
                if let ring {
                    RoundedRectangle(cornerRadius: XPValues.buttonCornerRadius - 1)
                        .strokeBorder(XPTheme.gradient(ring), lineWidth: XPValues.buttonRingWidth)
                        .padding(1)
                }
            }
            .overlay(shape.strokeBorder(
                XPTheme.color(enabled ? XPValues.buttonBorder : XPValues.buttonDisabledBorder), lineWidth: 1))
            .xpInstant()
    }
}

extension View {
    func xpPushButtonChrome(state: XPPressState, isDefault: Bool = false, enabled: Bool = true) -> some View {
        modifier(XPPushButtonChrome(state: state, isDefault: isDefault, enabled: enabled))
    }
}

// MARK: - 頁籤

/// XP 頁籤列：選中頁籤較高、底下不封邊，和下方面板相連；選中與 hover 的上緣有橘色亮線。
/// 底下畫一條 1px 灰線當面板上緣，面板本身由呼叫端畫（左右下邊、`XPValues.tabPanelFill` 底）
struct XPTabStrip: View {
    let titles: [String]
    let selected: Int
    let hovered: Int?
    /// 給了就把每個頁籤做成按鈕（key 視窗用）：點一下選它；`onHover(i, 進 / 出)` 讓呼叫端記 hover
    var onSelect: ((Int) -> Void)? = nil
    var onHover: ((Int, Bool) -> Void)? = nil

    var body: some View {
        ZStack(alignment: .bottom) {
            Rectangle().fill(XPTheme.color(XPValues.tabBorder)).frame(height: 1)
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(titles.indices, id: \.self) { tab($0) }
            }
            .padding(.leading, 2)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .xpInstant()
    }

    @ViewBuilder
    private func tab(_ i: Int) -> some View {
        if let onSelect {
            Button { onSelect(i) } label: { tabFace(i).contentShape(Rectangle()) }
                .buttonStyle(.plain)
                .onHover { onHover?(i, $0) }
                .accessibilityAddTraits(i == selected ? .isSelected : [])
        } else {
            tabFace(i)
        }
    }

    private func tabFace(_ i: Int) -> some View {
        let isSelected = i == selected
        let lit = isSelected || i == hovered
        let radius = XPValues.tabCornerRadius
        let shape = UnevenRoundedRectangle(topLeadingRadius: radius, topTrailingRadius: radius)
        return Text(titles[i])
            .font(XPFont.ui(XPValues.uiFontSize))
            .foregroundStyle(XPTheme.color(XPValues.buttonText))
            .lineLimit(1)
            .padding(.horizontal, XPValues.tabPaddingH)
            .frame(height: XPValues.tabHeight + (isSelected ? XPValues.tabSelectedRise : 0))
            .background {
                if isSelected {
                    shape.fill(XPTheme.color(XPValues.tabPanelFill))
                } else {
                    shape.fill(XPTheme.tab)
                }
            }
            .overlay(XPTabOutline(radius: radius).stroke(XPTheme.color(XPValues.tabBorder), lineWidth: 1))
            .overlay(alignment: .top) {
                if lit {
                    VStack(spacing: 0) {
                        Rectangle().fill(XPTheme.color(XPValues.tabTopLine)).frame(height: 1)
                        Rectangle().fill(XPTheme.color(XPValues.tabTopGlow)).frame(height: 2)
                    }
                    .clipShape(shape)
                }
            }
            // 未選中的坐在灰線上；選中的蓋住灰線，和面板接起來
            .padding(.bottom, isSelected ? 0 : 1)
    }
}

/// 頁籤外框：左、上（圓角）、右，底下開口
private struct XPTabOutline: Shape {
    let radius: CGFloat

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: 0.5, dy: 0.5)
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: rect.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + radius))
        p.addArc(center: CGPoint(x: r.minX + radius, y: r.minY + radius), radius: radius,
                 startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
        p.addLine(to: CGPoint(x: r.maxX - radius, y: r.minY))
        p.addArc(center: CGPoint(x: r.maxX - radius, y: r.minY + radius), radius: radius,
                 startAngle: .degrees(270), endAngle: .degrees(0), clockwise: false)
        p.addLine(to: CGPoint(x: r.maxX, y: rect.maxY))
        return p
    }
}

// MARK: - 文字框

/// XP 文字框：白底、1px `#7F9DB9` 邊、直角，聚焦不畫 Mac 光暈
struct XPTextFieldFrame: ViewModifier {
    func body(content: Content) -> some View {
        content
            .textFieldStyle(.plain)
            .foregroundStyle(XPTheme.color(XPValues.textFieldText))
            .focusEffectDisabled()
            .padding(.horizontal, XPValues.textFieldPaddingH)
            .padding(.vertical, XPValues.textFieldPaddingV)
            .background(XPTheme.color(XPValues.textFieldFill))
            .overlay(Rectangle().strokeBorder(XPTheme.color(XPValues.textFieldBorder), lineWidth: 1))
    }
}

extension View {
    func xpTextFieldFrame() -> some View { modifier(XPTextFieldFrame()) }
}

// MARK: - 立體邊

/// XP 的凸起 / 凹陷邊（同 Win32 `DrawEdge`）：左上一組、右下一組顏色，外 → 內各 1px。
/// 只畫邊、不管底色，蓋在內容上面
struct XPBevel: ViewModifier {
    enum Style {
        /// 2px 凸起：對話框、⌥Tab 面板
        case raised
        /// 1px 淺凹：靜態文字框（⌥Tab 標題框）
        case sunken
    }

    let style: Style

    func body(content: Content) -> some View {
        let (topLeft, bottomRight) = switch style {
        case .raised: (XPValues.raisedEdgeTopLeft, XPValues.raisedEdgeBottomRight)
        case .sunken: (XPValues.sunkenEdgeTopLeft, XPValues.sunkenEdgeBottomRight)
        }
        content.overlay {
            Canvas { ctx, size in
                // 先畫右下、再畫左上：左下 / 右上兩個轉角歸左上那組（同 DrawEdge）
                for (i, hex) in bottomRight.enumerated() {
                    let d = CGFloat(i)
                    let c = GraphicsContext.Shading.color(XPTheme.color(hex))
                    ctx.fill(Path(CGRect(x: d, y: size.height - 1 - d, width: size.width - 2 * d, height: 1)), with: c)
                    ctx.fill(Path(CGRect(x: size.width - 1 - d, y: d, width: 1, height: size.height - 2 * d)), with: c)
                }
                for (i, hex) in topLeft.enumerated() {
                    let d = CGFloat(i)
                    let c = GraphicsContext.Shading.color(XPTheme.color(hex))
                    ctx.fill(Path(CGRect(x: d, y: d, width: size.width - 2 * d - 1, height: 1)), with: c)
                    ctx.fill(Path(CGRect(x: d, y: d, width: 1, height: size.height - 2 * d - 1)), with: c)
                }
            }
            .allowsHitTesting(false)
        }
    }
}

extension View {
    func xpBevel(_ style: XPBevel.Style) -> some View { modifier(XPBevel(style: style)) }
}

// MARK: - 「已最小化」小標

/// 縮圖左下角的「已最小化」：米色底、1px 灰邊、黑字（預覽卡片與 ⌥Tab 卡片共用）
struct XPMinimizedBadge: View {
    var body: some View {
        Text("已最小化")
            .font(XPFont.ui(XPValues.uiFontSize - 1))
            .foregroundStyle(XPTheme.color(XPValues.previewCardText))
            .padding(.horizontal, XPValues.previewBadgePaddingH)
            .padding(.vertical, XPValues.previewBadgePaddingV)
            .background(XPTheme.frameBody)
            .overlay(Rectangle().strokeBorder(XPTheme.color(XPValues.previewCardBorder), lineWidth: 1))
            .padding(XPValues.previewBadgeInset)
    }
}

// MARK: - 提示框

/// XP 黃色提示框：`#FFFFE1` 底、1px 黑邊、直角、黑字、淡陰影。
/// 延遲 `XPValues.tooltipDelay` 後才出現，由呼叫端的懸停計時決定（不用系統 `.help`）
struct XPTooltip: View {
    let text: String

    var body: some View {
        Text(text)
            .font(XPFont.ui(XPValues.uiFontSize))
            .foregroundStyle(XPTheme.color(XPValues.tooltipText))
            .lineLimit(1)
            // 照理想寬度畫、不截短（浮窗寬度由 XPTooltipCenter 照同一份內容量出來）
            .fixedSize()
            .padding(.vertical, XPValues.tooltipPaddingV)
            .padding(.horizontal, XPValues.tooltipPaddingH)
            .background(Rectangle().fill(XPTheme.color(XPValues.tooltipFill))
                .shadow(color: XPTheme.color(XPValues.tooltipShadow), radius: 1, x: 2, y: 2))
            .overlay(Rectangle().strokeBorder(XPTheme.color(XPValues.tooltipBorder), lineWidth: 1))
    }
}

// MARK: - 斜切文字

extension Text {
    /// 仿射斜切成「斜體」：Tahoma / 蘋方沒有斜體字面，`.italic()` 不會傾斜（開始鈕的「開始」用）
    func xpSkewed(degrees: Double = XPValues.startLabelSkewDegrees) -> some View {
        modifier(XPSkew(degrees: degrees))
    }
}

/// 以文字中線為軸水平斜切：上緣往右、下緣往左，版面位置不變
private struct XPSkew: GeometryEffect {
    let degrees: Double

    func effectValue(size: CGSize) -> ProjectionTransform {
        let t = CGFloat(tan(degrees * .pi / 180))
        return ProjectionTransform(CGAffineTransform(a: 1, b: 0, c: -t, d: 1, tx: t * size.height / 2, ty: 0))
    }
}

// MARK: - 提示框浮窗

/// 懸停提示的浮窗：全 App 同時只有一個。指標停在某個東西上 `tooltipDelay` 秒才出現，
/// 離開、按下或被別的浮窗（預覽、選單）取代時收掉。條只有 30pt 高，提示框得畫在條外的獨立視窗裡。
/// 位置：指標在條（矮的浮窗）上 → 條上緣上方、水平從指標起；其他浮窗 → 指標下方（同 XP）
///
/// 視窗大小只由 `show` 量好後 setFrame 決定：hosting view 只建一個、只換 rootView，
/// 而且 `sizingOptions = []`。預設的 sizingOptions 會讓 hosting view 依內容回寫視窗的
/// 最小 / 最大內容尺寸與 intrinsic 約束；某些字串（「Finder」「Google Chrome」）量出來帶小數，
/// 每一輪約束更新視窗被縮 1pt、`Text` 再截短、再縮……AppKit 的「Update Constraints in Window」
/// 次數超過視窗裡的 view 數就丟例外，整個 App 當掉（懸停快速啟動第 1、2 格必當）。
@MainActor
final class XPTooltipCenter {
    static let shared = XPTooltipCenter()

    private var panel: NSPanel?
    private var host: NSHostingView<AnyView>?
    private var pending: DispatchWorkItem?
    private var owner: String?
    /// 顯示期間盯著指標：條被收起 / 指標離開 / 有選單蓋上來時 onHover 不一定收得到 false
    private var watch: Timer?

    /// 指標進來：重新計時（換了一個東西就先收掉舊的）
    func schedule(_ id: String, text: String) {
        pending?.cancel()
        hidePanel()
        owner = id
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated { self?.show(text) }
        }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + XPValues.tooltipDelay, execute: work)
    }

    /// 指標離開 / 按下 / 不該再提示：只收自己那個（別人已經接手就不動）
    func dismiss(_ id: String) {
        guard owner == id else { return }
        dismissAll()
    }

    /// 全收（含還在計時的）：按下、右鍵、開選單時由浮窗層呼叫
    func dismissAll() {
        pending?.cancel()
        pending = nil
        owner = nil
        hidePanel()
    }

    /// 右鍵 / 層疊選單（`.popUpMenu` 以上的浮窗）開著：提示框不出、已出的收掉
    private func menuIsOpen() -> Bool {
        NSApp.windows.contains {
            $0 !== panel && $0.isVisible && $0.level.rawValue >= NSWindow.Level.popUpMenu.rawValue
        }
    }

    private func show(_ text: String) {
        pending = nil
        let mouse = NSEvent.mouseLocation
        guard !menuIsOpen(), let anchor = NSApp.windows.first(where: {
            $0 is FloatingPanel && $0.isVisible && $0.frame.contains(mouse)
        }) else {
            owner = nil
            return
        }
        let panel = self.panel ?? makePanel()
        self.panel = panel
        // 右下多留 3pt 給 XPTooltip 自己畫的陰影
        let view = AnyView(XPTooltip(text: text).padding(.trailing, 3).padding(.bottom, 3))
        let size = Self.measure(view)
        host?.rootView = view
        host?.frame = NSRect(origin: .zero, size: size)

        // 夾在可用區裡（不蓋選單列；Dock 常駐時不鑽到 Dock 底下）
        let screen = (anchor.screen ?? NSScreen.main)?.visibleFrame ?? anchor.frame
        let gap = XPValues.tooltipGap
        var origin = anchor.frame.height <= 60
            ? NSPoint(x: mouse.x, y: anchor.frame.maxY + gap)
            : NSPoint(x: mouse.x, y: mouse.y - XPValues.tooltipCursorOffset - size.height)
        origin.x = max(screen.minX, min(origin.x, screen.maxX - size.width))
        origin.y = max(screen.minY, min(origin.y, screen.maxY - size.height))
        panel.setFrame(NSRect(origin: origin, size: size), display: true)
        panel.orderFrontRegardless()

        watch?.invalidate()
        watch = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self, weak anchor] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                guard let anchor, anchor.isVisible, anchor.frame.contains(NSEvent.mouseLocation),
                      !self.menuIsOpen() else {
                    self.dismissAll()
                    return
                }
            }
        }
    }

    /// 照內容的理想大小量（`XPTooltip` 的字 `fixedSize`，不會被截短），往上取整再多留 1pt
    private static func measure(_ view: AnyView) -> CGSize {
        let fit = NSHostingController(rootView: view)
            .sizeThatFits(in: CGSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude))
        return CGSize(width: ceil(fit.width) + 1, height: ceil(fit.height))
    }

    private func hidePanel() {
        watch?.invalidate()
        watch = nil
        panel?.orderOut(nil)
    }

    private func makePanel() -> NSPanel {
        let rect = NSRect(x: 0, y: 0, width: 40, height: 20)
        let p = NSPanel(contentRect: rect, styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: true)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.ignoresMouseEvents = true
        p.isReleasedWhenClosed = false
        // 蓋過條、預覽（.statusBar）
        p.level = .popUpMenu
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        let host = NSHostingView(rootView: AnyView(EmptyView()))
        host.sizingOptions = []
        host.frame = rect
        p.contentView = host
        self.host = host
        return p
    }
}

/// 掛 XP 黃色提示框：指標停 `tooltipDelay` 秒出現；`enabled` 變 false（按下、預覽 / 選單開著、拖曳中）就收掉，
/// 要再看到得重新指進來（同 XP：按過之後不會自己再冒出來）
private struct XPTooltipModifier: ViewModifier {
    let text: String?
    let id: String
    let enabled: Bool

    func body(content: Content) -> some View {
        content
            .onHover { inside in
                if inside, enabled, let text, !text.isEmpty {
                    XPTooltipCenter.shared.schedule(id, text: text)
                } else {
                    XPTooltipCenter.shared.dismiss(id)
                }
            }
            .onChange(of: enabled) { _, on in
                if !on { XPTooltipCenter.shared.dismiss(id) }
            }
            .onDisappear { XPTooltipCenter.shared.dismiss(id) }
    }
}

extension View {
    /// XP 黃色提示框（不用系統 `.help`）。`id` 用來分辨是誰的提示，同命中區域 id 即可
    func xpTooltip(_ text: String?, id: String, enabled: Bool = true) -> some View {
        modifier(XPTooltipModifier(text: text, id: id, enabled: enabled))
    }
}
