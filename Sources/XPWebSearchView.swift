import AppKit
import SwiftUI

/// XP 版的網頁搜尋浮窗（取代 `WebSearchView` 的畫面；查詢、Tab 切換、Return 送出、Esc / 點外面收起都照 `WebSearchController`）：
///
///   [🔍 Google 搜尋 ……………………………… ×]   ← XP 標題列（關閉鈕 = 收起浮窗）
///   ┌ Google 搜尋 ┐ Google AI Mode           ← XP 頁籤：選中的和下方面板相連、上緣橘線
///   │ [文字框……………………………………] [ 搜尋 ] │
///   │ 按 Tab 切換搜尋方式                     │   ← 打不開瀏覽器時換成紅字
///   └──────────────────────────────┘
struct XPWebSearchView: View {
    @ObservedObject var model: WebSearchModel
    let onSubmit: () -> Void
    let onClose: () -> Void

    @FocusState private var focused: Bool
    @State private var hoveredTab: Int?

    private static let modes = WebSearchMode.allCases
    private static let icon = NSWorkspace.shared.icon(forFile: "/System/Library/CoreServices/Spotlight.app")

    /// 整窗大小（`WebSearchController` 用它定窗口）：內容區 + XP 標題列與藍邊
    static var size: CGSize {
        XPValues.windowSize(content: CGSize(width: XPValues.webSearchWidth, height: XPValues.webSearchContentHeight))
    }

    private var selectedIndex: Int { Self.modes.firstIndex(of: model.mode) ?? 0 }

    var body: some View {
        XPWindowFrame(title: "Google 搜尋", icon: Self.icon, onClose: onClose) {
            VStack(spacing: 0) {
                XPTabStrip(titles: Self.modes.map(\.rawValue), selected: selectedIndex, hovered: hoveredTab,
                           onSelect: { model.mode = Self.modes[$0] },
                           onHover: { i, inside in
                               if inside { hoveredTab = i } else if hoveredTab == i { hoveredTab = nil }
                           })
                tabPanel
            }
            .padding(XPValues.webSearchBodyPadding)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .environment(\.colorScheme, .light)
        .transaction { $0.animation = nil }
        .onAppear { focused = true }
        .onChange(of: model.focusToken) { _, _ in
            DispatchQueue.main.async { focused = true }
        }
        .onChange(of: model.mode) { _, _ in focused = true }
    }

    /// 頁籤下面的面板：頁籤列底下那條灰線是它的上緣，這裡補左右下邊
    private var tabPanel: some View {
        VStack(alignment: .leading, spacing: XPValues.webSearchRowSpacing) {
            HStack(spacing: XPValues.webSearchRowSpacing) {
                TextField(model.mode.prompt, text: $model.query)
                    .font(XPFont.ui(XPValues.webSearchFieldFontSize))
                    .focused($focused)
                    .onSubmit(onSubmit)
                    .frame(maxHeight: .infinity)
                    .xpTextFieldFrame()
                Button("搜尋", action: onSubmit)
                    .buttonStyle(XPPushButtonStyle(isDefault: true))
                    .disabled(model.url == nil)
                    .xpTooltip("在預設瀏覽器開啟結果（Return）", id: "xpWebSearchSubmit")
            }
            .frame(height: XPValues.buttonHeight)

            Group {
                if model.openFailed {
                    Text("無法開啟瀏覽器，請再試一次。")
                        .foregroundStyle(XPTheme.color(XPValues.previewHintText))
                } else {
                    Text("按 Tab 切換搜尋方式")
                        .foregroundStyle(XPTheme.color(XPValues.previewCardDimText))
                }
            }
            .font(XPFont.ui(XPValues.uiFontSize))
            .lineLimit(1)
            .frame(height: XPValues.webSearchHintHeight)
        }
        .padding(XPValues.webSearchPanelPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(XPTheme.color(XPValues.tabPanelFill))
        .overlay(TabPanelSides().stroke(XPTheme.color(XPValues.tabBorder), lineWidth: 1))
    }
}

/// 面板的左、下、右三邊（上緣是頁籤列的灰線）
private struct TabPanelSides: Shape {
    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: 0.5, dy: 0)
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY - 0.5))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - 0.5))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        return p
    }
}
