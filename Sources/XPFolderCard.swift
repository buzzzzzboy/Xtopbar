import AppKit
import SwiftUI

/// XP 版的資料夾小工具彈窗（取代 `FolderWidgetCard` 的畫面；資料、點選、Esc / 點外面收起都照 `FolderWidgetPopup`）：
/// XP 視窗外框，標題列 = 資料夾圖示 + 名稱 + 關閉鈕；本體是白色內容區（同 XP 檔案總管），裡面照舊是 App 格子。
/// 名稱已經在標題列上，內容區不再畫標題那一行。尺寸固定，不跟「介面縮放」走（同主版）
struct XPFolderCard: View {
    @ObservedObject var state: FolderWidgetPopup.State
    @ObservedObject var prefs: Preferences
    let onOpenApp: (LibraryApp) -> Void
    let onEdit: (UUID) -> Void
    let onClose: () -> Void

    private typealias Card = FolderWidgetCard
    private static let folderIcon = NSWorkspace.shared.icon(for: .folder)

    /// 內容區：格子 + 四周內距（沒有標題行）；空資料夾同主版 220 寬、扣掉標題行的高
    static func contentSize(count: Int) -> CGSize {
        guard count > 0 else {
            return CGSize(width: max(220, XPValues.folderPopupMinWidth), height: 120 - Card.header)
        }
        let cols = min(count, Card.columns)
        let rows = (count + Card.columns - 1) / Card.columns
        return CGSize(width: max(CGFloat(cols) * Card.cell.width + Card.padding * 2, XPValues.folderPopupMinWidth),
                      height: CGFloat(rows) * Card.cell.height + Card.padding * 2)
    }

    /// 整窗大小（`FolderWidgetPopup.toggle` 用它定窗口）：內容區 + XP 標題列與藍邊
    static func size(count: Int) -> CGSize {
        XPValues.windowSize(content: contentSize(count: count))
    }

    private var folder: StartFolder? {
        state.folderID.flatMap { id in prefs.startFolders.first { $0.id == id } }
    }

    var body: some View {
        let name = folder.map { $0.name.isEmpty ? "未命名" : $0.name } ?? ""
        XPWindowFrame(title: name, icon: Self.folderIcon, onClose: onClose) {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(XPTheme.color(XPValues.contentFill))
        }
        .environment(\.colorScheme, .light)
    }

    @ViewBuilder
    private var content: some View {
        if let folder {
            let apps = Card.apps(in: folder)
            if apps.isEmpty {
                VStack(spacing: 10) {
                    Text("資料夾是空的")
                        .font(XPFont.ui(XPValues.uiFontSize))
                        .foregroundStyle(XPTheme.color(XPValues.contentText))
                    Button("在開始選單中編輯") { onEdit(folder.id) }
                        .buttonStyle(XPPushButtonStyle(isDefault: true))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(Card.cell.width), spacing: 0),
                                         count: min(apps.count, Card.columns)), spacing: 0) {
                    ForEach(apps) { app in XPFolderCell(app: app) { onOpenApp(app) } }
                }
                .padding(Card.padding)
            }
        }
    }
}

/// 一格：40pt 圖示 + 名稱（Tahoma 11 黑字）；hover 淡淡一層、瞬間切換；名稱用 XP 黃色提示框
private struct XPFolderCell: View {
    let app: LibraryApp
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        VStack(spacing: 5) {
            Image(nsImage: AppLibrary.shared.icon(for: app.url))
                .resizable().interpolation(.high)
                .frame(width: 40, height: 40)
            Text(app.name)
                .font(XPFont.ui(XPValues.uiFontSize))
                .foregroundStyle(XPTheme.color(XPValues.contentText))
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .frame(width: FolderWidgetCard.cell.width, height: FolderWidgetCard.cell.height)
        .background(
            Rectangle()
                .fill(hovering ? XPTheme.color(XPValues.folderCellHoverFill) : .clear)
                .padding(3)
        )
        .contentShape(Rectangle())
        .onTapGesture(perform: action)
        .onHover { hovering = $0 }
        .xpTooltip(app.name, id: "xpFolderCell.\(app.id)")
        .transaction { $0.animation = nil }
    }
}
