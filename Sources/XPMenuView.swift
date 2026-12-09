import AppKit
import SwiftUI

/// XP 平面右鍵選單（工作列按鈕、快速啟動、條的空白處、通知區背景 App、開始選單）：
/// `TaskbarMenuController` 的主選單與子選單都用它畫，內容（`TaskbarMenuItem`）照主版。
///
///   ┌────────────────────┐
///   │ ✓ 保留在工作列       │  ← 左邊勾選欄（沒有 SF Symbol 圖示，XP 右鍵選單是純文字）
///   │   開啟              │  ← 預設動作粗體
///   │───────────────────│  ← 1px 灰線、上下留白
///   │   視窗按鈕        ▶ │  ← 子選單實心 ▶，反白時變白
///   │   放到工作列        │  ← 停用灰字（滑過照樣反白）
///   └────────────────────┘ ▒ 右下柔和陰影（畫在面板外，視窗多留 `menuShadowOffset`）
///
/// - 反白瞬間切換；開啟淡入 0.15s 由控制器做（`NSWindow.xpFadeIn`，與層疊選單共用）
/// - 各列位置上報到 `model.rowFrames`（原點左上），控制器在視窗層做命中測試
/// - 小標題（`.header`）畫成灰色粗體、不反白；`dimmed`（最小化的視窗）畫灰字但照樣能選
struct XPMenuView: View {
    static let space = "xtopbar.xpMenu"

    let items: [TaskbarMenuItem]
    @ObservedObject var model: TaskbarMenuModel
    @ObservedObject var prefs: Preferences

    var body: some View {
        XPMenuPanel {
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                row(index, item)
            }
        }
        // 寬度跟最長的項目走，但有上下限：視窗標題太長時截斷
        .frame(minWidth: XPValues.menuMinWidth, maxWidth: XPValues.menuMaxWidth, alignment: .leading)
        .fixedSize()
        .padding(.trailing, XPValues.menuShadowOffset)
        .padding(.bottom, XPValues.menuShadowOffset)
        .coordinateSpace(name: Self.space)
        .onPreferenceChange(XPMenuRowFramesKey.self) { frames in
            model.rowFrames = frames
            XPMenuRowLog.note(items, frames)
        }
        .transaction { $0.animation = nil }
    }

    @ViewBuilder
    private func row(_ index: Int, _ item: TaskbarMenuItem) -> some View {
        switch item.kind {
        case .separator:
            XPMenuSeparator()
        case .header:
            XPMenuRow(title: item.title, enabled: false, isDefault: true)
        case .item:
            let alt = model.optionDown && item.optionTitle != nil
            XPMenuRow(title: alt ? item.optionTitle ?? item.title : item.title,
                      selected: model.highlighted == index,
                      enabled: item.enabled && !item.dimmed,
                      isDefault: item.isDefault,
                      hasSubmenu: !item.children.isEmpty,
                      shortcut: item.shortcut,
                      checked: item.checked)
                .background(
                    GeometryReader { geo in
                        Color.clear.preference(key: XPMenuRowFramesKey.self,
                                               value: [index: geo.frame(in: .named(Self.space))])
                    }
                )
        }
    }
}

/// 各列的命中區域（選單自己的座標系，原點左上）
private struct XPMenuRowFramesKey: PreferenceKey {
    static var defaultValue: [Int: CGRect] = [:]
    static func reduce(value: inout [Int: CGRect], nextValue: () -> [Int: CGRect]) {
        value.merge(nextValue()) { _, new in new }
    }
}

/// 除錯日誌：各列位置變了就記一行「XP menu rows 標題=x,y,w,h;…」（選單自己的座標，原點左上），
/// 加上「XP menu open … cg=x,y」的選單左上角（CG 螢幕座標）就是螢幕上的位置，待滑鼠驗收的腳本拿來點
@MainActor private enum XPMenuRowLog {
    static var last = ""

    static func note(_ items: [TaskbarMenuItem], _ frames: [Int: CGRect]) {
        let line = frames.keys.sorted().compactMap { i -> String? in
            guard items.indices.contains(i), let r = frames[i] else { return nil }
            return "\(items[i].title)=\(Int(r.minX.rounded())),\(Int(r.minY.rounded())),"
                + "\(Int(r.width.rounded())),\(Int(r.height.rounded()))"
        }.joined(separator: ";")
        guard !line.isEmpty, line != last else { return }
        last = line
        TTLog("XP menu rows \(line)")
    }
}

extension NSWindow {
    /// 右鍵 / 層疊選單開啟：先透明上屏，再 0.15s 淡到不透明（XP 版唯一的動畫，兩種選單共用）
    func xpFadeIn(regardless: Bool = false) {
        alphaValue = 0
        if regardless { orderFrontRegardless() } else { orderFront(nil) }
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = XPValues.menuFadeIn
            animator().alphaValue = 1
        }
    }
}
