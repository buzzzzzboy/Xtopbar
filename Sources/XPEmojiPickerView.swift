import AppKit
import SwiftUI

/// XP 版的表情符號選擇器（取代 `EmojiPickerView` 外面那層玻璃；搜尋、分類、鍵盤、貼上 / 拷貝都照 `EmojiPickerController`）：
/// XP 視窗外框包住原本的內容（`EmojiPickerView(chromeless: true)`）——搜尋列與底欄在米色本體上，
/// 分類欄與網格是白色內容區。內容區大小同主版（`EmojiPickerLayout.size`，鍵盤上下移動按它算列數）
struct XPEmojiPickerView: View {
    @ObservedObject var model: EmojiPickerModel
    @ObservedObject var store: EmojiStore
    @ObservedObject var prefs: Preferences
    let onPick: (Emoji, Bool) -> Void
    let onClose: () -> Void

    /// 整窗大小（`EmojiPickerController` 用它定窗口）：內容區 + XP 標題列與藍邊
    static var size: CGSize { XPValues.windowSize(content: EmojiPickerLayout.size) }

    /// 標題列圖示：把 😀 畫成 16pt 小圖（XP 視窗一定有圖示；系統沒有現成的「表情符號」App 圖示可借）
    private static let icon: NSImage = {
        let side = XPValues.titleIconSize
        return NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            let text = NSAttributedString(string: "😀", attributes: [.font: NSFont.systemFont(ofSize: side * 0.8)])
            let size = text.size()
            text.draw(at: NSPoint(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2))
            return true
        }
    }()

    var body: some View {
        XPWindowFrame(title: "表情符號與符號", icon: Self.icon, onClose: onClose) {
            EmojiPickerView(model: model, store: store, prefs: prefs, chromeless: true, onPick: onPick)
        }
        .environment(\.colorScheme, .light)
    }
}
