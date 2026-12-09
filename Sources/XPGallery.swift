import AppKit
import SwiftUI

/// 除錯用：`open "Xtopbar XP.app" --args --xp-gallery` 開一個普通視窗，把 XP 共用元件的每個狀態
/// 並排畫出來並標名稱，截圖對照設計文件附錄「XP 視覺規格」。不是給使用者看的畫面。
enum XPGallery {
    private static var window: NSWindow?

    static func show() {
        let hosting = NSHostingView(rootView: XPGalleryView())
        let window = window ?? NSWindow(contentRect: NSRect(origin: .zero, size: hosting.fittingSize),
                                        styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = "XP 元件展示"
        window.isReleasedWhenClosed = false
        // XP 沒有深色模式：系統是深色時，沒指定顏色的字（例如 TextField）會變白
        window.appearance = NSAppearance(named: .aqua)
        window.contentView = hosting
        window.setContentSize(hosting.fittingSize)
        window.center()
        // 背景 App（LSUIElement）要先 activate 才會跑到最前面，截圖才拍得到
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        self.window = window
        // 驗證 cascade：CoreText 對中文字實際挑哪個字型（該是上面選到的中文家族，不是蘋方）
        let probe = XPFont.nsFont(family: XPValues.latinFontFamily, size: XPValues.uiFontSize, bold: false)
        let han = CTFontCreateForString(probe as CTFont, "我" as CFString, CFRange(location: 0, length: 1))
        TTLog("XP 元件展示 frame=\(window.frame) 中文字型=\(XPFont.chineseFamily) "
              + "「我」實際用 \(CTFontCopyPostScriptName(han)) cascade=\(probe.fontDescriptor.object(forKey: .cascadeList) ?? "nil")")
    }
}

private struct XPGalleryView: View {
    private let folderIcon = NSImage(named: NSImage.folderName)
    private let finderIcon = NSWorkspace.shared.icon(forFile: "/System/Library/CoreServices/Finder.app")
    @State private var fieldText = "搜尋 Search"

    var body: some View {
        HStack(alignment: .top, spacing: 28) {
            VStack(alignment: .leading, spacing: 18) {
                section("漸層：工作列 / 通知區 / 標題列 / 開始選單橫幅 / 底列") { gradients }
                section("開始鈕漸層 + 斜切「開始」") { startSample }
                section("XPCloseButton 一般 / hover / 按下 / 縮小版") { closeButtons }
                section("XPPushButton 一般 / hover / 預設 / 按下 / 停用") { pushButtons }
                section("XPTabStrip（選中 0、hover 2）") { tabs }
                section("XPTextFieldFrame / XPTooltip") { fieldAndTooltip }
                section("字型（中文：\(XPFont.chineseFamily)）") { fonts }
            }
            VStack(alignment: .leading, spacing: 18) {
                section("XPMenuPanel + XPMenuRow + XPMenuSeparator") { menu }
                section("XPWindowFrame") { windowFrame }
                section("預覽播放條（上一首 hover、下一首按下）") { mediaBar }
            }
        }
        .padding(20)
        .background(XPTheme.frameBody)
        .fixedSize()
    }

    private func section<C: View>(_ name: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            label(name)
            content()
        }
    }

    private func label(_ text: String) -> some View {
        Text(text).font(XPFont.ui(XPValues.uiFontSize, bold: true)).foregroundStyle(.black)
    }

    private func caption(_ text: String) -> some View {
        Text(text).font(XPFont.ui(XPValues.uiFontSize)).foregroundStyle(.black)
    }

    private var gradients: some View {
        HStack(spacing: 6) {
            ForEach(Array([XPTheme.taskbar, XPTheme.tray, XPTheme.titleBarActive,
                           XPTheme.startBanner, XPTheme.startBottom].enumerated()), id: \.offset) { _, g in
                Rectangle().fill(g).frame(width: 70, height: XPValues.taskbarHeight)
            }
            Rectangle().fill(XPTheme.startOrangeLine)
                .frame(width: 70, height: XPValues.startOrangeLineHeight)
        }
    }

    private var startSample: some View {
        let r = XPValues.startButtonCornerRadius
        return Text("開始")
            .font(XPFont.ui(XPValues.startLabelSize, bold: true))
            .foregroundStyle(XPTheme.color(XPValues.startLabelText))
            .xpSkewed()
            .shadow(color: XPTheme.color(XPValues.startLabelShadow), radius: 0, x: 1, y: 1)
            .frame(width: XPValues.startButtonWidth, height: XPValues.taskbarHeight)
            .background(UnevenRoundedRectangle(bottomTrailingRadius: r, topTrailingRadius: r)
                .fill(XPTheme.startButton))
    }

    private var closeButtons: some View {
        HStack(spacing: 14) {
            XPCloseButton(state: .normal)
            XPCloseButton(state: .hover)
            XPCloseButton(state: .pressed)
            XPCloseButton(state: .normal, size: 14)
        }
    }

    private var mediaBar: some View {
        XPPreviewMediaBar(media: .kaset, fallbackTitle: "測試歌曲 Test Song", hovered: .previous, pressed: .next)
            .frame(width: 260)
    }

    private var pushButtons: some View {
        HStack(spacing: 8) {
            XPPushButton(title: "確定", state: .normal)
            XPPushButton(title: "確定", state: .hover)
            XPPushButton(title: "確定", state: .normal, isDefault: true)
            XPPushButton(title: "確定", state: .pressed)
            XPPushButton(title: "確定", state: .normal, enabled: false)
        }
    }

    private var tabs: some View {
        VStack(spacing: 0) {
            XPTabStrip(titles: ["Google", "AI Mode", "設定"], selected: 0, hovered: 2)
            caption("面板與選中頁籤相連")
                .frame(maxWidth: .infinity, minHeight: 40)
                .background(XPTheme.color(XPValues.tabPanelFill))
                .overlay(XPPanelSides().stroke(XPTheme.color(XPValues.tabBorder), lineWidth: 1))
        }
        .frame(width: 320)
    }

    private var fieldAndTooltip: some View {
        HStack(spacing: 16) {
            TextField("", text: $fieldText).font(XPFont.ui(XPValues.uiFontSize))
                .xpTextFieldFrame()
                .frame(width: 160)
            XPTooltip(text: "2026年12月9日 星期三")
        }
    }

    private var fonts: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("我的文件 My Documents 下午 03:42").font(XPFont.ui(XPValues.uiFontSize))
            Text("我的文件 My Documents 下午 03:42").font(XPFont.ui(XPValues.uiFontSize, bold: true))
            Text("標題列 Trebuchet MS 我的電腦").font(XPFont.title(XPValues.titleFontSize))
        }
        .foregroundStyle(.black)
    }

    private var menu: some View {
        XPMenuPanel {
            XPMenuRow(title: "開啟(O)", isDefault: true)
            XPMenuRow(title: "選中項目", selected: true, shortcut: "Ctrl+C")
            XPMenuRow(title: "停用項目", enabled: false)
            XPMenuRow(title: "停用 + 選中", selected: true, enabled: false)
            XPMenuRow(title: "已勾選", checked: true)
            XPMenuRow(title: "已勾選（選中）", selected: true, checked: true)
            XPMenuSeparator()
            XPMenuRow(title: "子選單", hasSubmenu: true)
            XPMenuRow(title: "子選單（選中）", selected: true, hasSubmenu: true)
            XPMenuSeparator()
            XPMenuRow(title: "Finder", icon: finderIcon)
            XPMenuRow(title: "我的文件", icon: folderIcon, selected: true, hasSubmenu: true)
        }
        .frame(width: 220)
    }

    private var windowFrame: some View {
        XPWindowFrame(title: "我的文件 My Documents", icon: folderIcon, closeState: .normal) {
            VStack(alignment: .leading, spacing: 10) {
                caption("本體 #ECE9D8，左右下 3px 藍邊")
                HStack {
                    Spacer()
                    XPPushButton(title: "確定", isDefault: true)
                    XPPushButton(title: "取消")
                }
            }
            .padding(10)
        }
        .frame(width: 320)
    }
}

/// 頁籤下方面板的左、右、下邊（上緣由 `XPTabStrip` 的灰線負責）
private struct XPPanelSides: Shape {
    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: 0.5, dy: 0.5)
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX, y: rect.minY))
        return p
    }
}
