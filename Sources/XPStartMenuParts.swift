import AppKit
import Collaboration
import SwiftUI

// XP 開始選單的零件：橫幅（頭像 + 全名）、左右欄的一列、淡出分隔線、底列按鈕、正在播放小條。
// 數值一律取自 `XPValues`；hover / 選中瞬間切換（不補間）。

private extension View {
    func xpStartInstant() -> some View { transaction { $0.animation = nil } }
}

// MARK: - 橫幅

/// 藍色漸層橫幅：頭像 + 使用者全名（白色粗體帶陰影），上緣偏下一條半透明白亮帶
struct XPStartBanner: View {
    let name: String

    var body: some View {
        HStack(spacing: XPValues.startAvatarNameGap) {
            XPStartAvatar()
            Text(name)
                .font(XPFont.ui(XPValues.startBannerNameSize, bold: true))
                .foregroundStyle(XPTheme.color(XPValues.startBannerNameText))
                .shadow(color: XPTheme.color(XPValues.startBannerNameShadow), radius: 0, x: 1, y: 1)
                .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.leading, XPValues.startAvatarLeading)
        .frame(height: XPValues.startBannerHeight)
        .frame(maxWidth: .infinity)
        .background(XPTheme.startBanner)
        .overlay(alignment: .top) {
            Rectangle().fill(XPTheme.color(XPValues.startBannerShine))
                .frame(height: XPValues.startBannerShineHeight)
                .padding(.top, XPValues.startBannerShineOffset)
        }
    }
}

/// 使用者頭像（系統帳號的照片）：淡白邊框、小圓角、陰影；拿不到就畫 XP 風格的預設圖框
struct XPStartAvatar: View {
    /// 帳號照片啟動後讀一次（`CBIdentity` 讀的是「使用者與群組」裡那張）
    static let picture: NSImage? = {
        let image = CBIdentity(name: NSUserName(), authority: CBIdentityAuthority.default())?.image
        TTLog("XP 開始選單頭像：\(image == nil ? "取不到，畫預設圖框" : "帳號照片")")
        return image
    }()

    var body: some View {
        let size = XPValues.startAvatarSize
        let shape = RoundedRectangle(cornerRadius: XPValues.startAvatarCornerRadius)
        ZStack {
            if let picture = Self.picture {
                Image(nsImage: picture).resizable().interpolation(.high).aspectRatio(contentMode: .fill)
            } else {
                shape.fill(XPTheme.gradient(XPValues.startAvatarDefaultStops,
                                            startPoint: .topLeading, endPoint: .bottomTrailing))
                Image(systemName: "person.fill")
                    .resizable().aspectRatio(contentMode: .fit)
                    .foregroundStyle(XPTheme.color(XPValues.startBannerNameText))
                    .padding(size / 6)
            }
        }
        .frame(width: size, height: size)
        .clipShape(shape)
        .overlay(shape.strokeBorder(XPTheme.color(XPValues.startAvatarBorder),
                                    lineWidth: XPValues.startAvatarBorderWidth))
        .shadow(color: XPTheme.color(XPValues.startAvatarShadow), radius: 1, x: 1, y: 1)
    }
}

// MARK: - 一列

/// 左右欄的一列：圖示 + 名稱（+ 資料夾的黑色 ▶）。反白 = `#316AC5` 底白字、直角
struct XPStartItem: View {
    let icon: NSImage
    let title: String
    var bold = false
    var lit = false
    var iconSize: CGFloat = XPValues.startLeftIconSize
    var height: CGFloat = XPValues.startLeftItemHeight
    var textColor: String = XPValues.menuText
    var arrow = false

    var body: some View {
        let color = XPTheme.color(lit ? XPValues.selectionText : textColor)
        HStack(spacing: XPValues.startItemIconGap) {
            Image(nsImage: icon).resizable().interpolation(.high)
                .frame(width: iconSize, height: iconSize)
            Text(title)
                .font(XPFont.ui(XPValues.uiFontSize, bold: bold))
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 0)
            if arrow {
                XPSubmenuArrow().fill(color)
                    .frame(width: XPValues.menuSubmenuArrow.width, height: XPValues.menuSubmenuArrow.height)
            }
        }
        .foregroundStyle(color)
        .padding(.horizontal, XPValues.startItemPaddingH)
        .frame(height: height)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(lit ? XPTheme.selection : Color.clear)
        .contentShape(Rectangle())
        .xpStartInstant()
    }
}

/// 「所有程式」：粗體 + 綠色圓角方塊裡白色 ▶，在左欄置中
struct XPAllProgramsRow: View {
    let lit: Bool

    var body: some View {
        HStack(spacing: XPValues.allProgramsGap) {
            Text("所有程式")
                .font(XPFont.ui(XPValues.uiFontSize, bold: true))
                .foregroundStyle(XPTheme.color(lit ? XPValues.selectionText : XPValues.menuText))
            ZStack {
                RoundedRectangle(cornerRadius: XPValues.allProgramsBadgeCornerRadius)
                    .fill(XPTheme.gradient(XPValues.allProgramsBadgeStops))
                XPSubmenuArrow().fill(XPTheme.color(XPValues.allProgramsArrowColor))
                    .frame(width: XPValues.allProgramsArrow.width, height: XPValues.allProgramsArrow.height)
            }
            .frame(width: XPValues.allProgramsBadgeSize, height: XPValues.allProgramsBadgeSize)
        }
        .frame(maxWidth: .infinity)
        .frame(height: XPValues.allProgramsHeight)
        .background(lit ? XPTheme.selection : Color.clear)
        .contentShape(Rectangle())
        .xpStartInstant()
    }
}

/// 兩端淡出的 1px 分隔線（左欄中段 `rgba(0,0,0,.1)`、右欄 `#87B3E2`）
struct XPStartSeparator: View {
    let color: Color

    /// 含上下留白的總高（算「最近使用」放幾個要扣掉它）
    static var height: CGFloat { 1 + XPValues.startSeparatorPaddingV * 2 }

    var body: some View {
        LinearGradient(colors: [color.opacity(0), color, color.opacity(0)],
                       startPoint: .leading, endPoint: .trailing)
            .frame(height: 1)
            .padding(.horizontal, XPValues.startSeparatorInset)
            .padding(.vertical, XPValues.startSeparatorPaddingV)
    }
}

// MARK: - 底列

/// 底列的按鈕（登出、電腦關機、播放控制）：hover 後面墊半透明藍底塊；按下內容往右下位移 1pt。
/// 開始選單是 key 視窗，照主版用 `Button`；不畫 Mac 的焦點框
struct XPStartBottomButton<Label: View>: View {
    var enabled = true
    let action: () -> Void
    @ViewBuilder let label: () -> Label

    @State private var hovering = false

    var body: some View {
        Button(action: action, label: label)
            .buttonStyle(XPStartBottomButtonStyle(hovering: hovering && enabled))
            .focusEffectDisabled()
            .disabled(!enabled)
            .onHover { hovering = $0 }
    }
}

private struct XPStartBottomButtonStyle: ButtonStyle {
    let hovering: Bool

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        configuration.label
            .offset(x: pressed ? 1 : 0, y: pressed ? 1 : 0)
            .padding(XPValues.startBottomButtonPadding)
            .background(
                RoundedRectangle(cornerRadius: XPValues.startBottomButtonCornerRadius)
                    .fill(hovering || pressed ? XPTheme.color(XPValues.startBottomHoverFill) : .clear)
            )
            .contentShape(Rectangle())
            .xpStartInstant()
    }
}

/// 登出（黃 / 橘底方塊配鑰匙）、電腦關機（紅底方塊配電源）+ 白字
struct XPStartPowerLabel: View {
    enum Kind { case logOff, shutDown }
    let kind: Kind

    var body: some View {
        let stops = kind == .logOff ? XPValues.startLogOffStops : XPValues.startShutdownStops
        let shape = RoundedRectangle(cornerRadius: XPValues.startBottomIconCornerRadius)
        HStack(spacing: XPValues.startBottomGap) {
            ZStack {
                shape.fill(XPTheme.gradient(stops, startPoint: .topLeading, endPoint: .bottomTrailing))
                shape.strokeBorder(XPTheme.color(XPValues.startBottomIconBorder), lineWidth: 1)
                Image(systemName: kind == .logOff ? "key.fill" : "power")
                    .font(.system(size: XPValues.startBottomGlyphSize, weight: .bold))
            }
            .frame(width: XPValues.startBottomIconSize, height: XPValues.startBottomIconSize)
            Text(kind == .logOff ? "登出" : "電腦關機")
                .font(XPFont.ui(XPValues.uiFontSize))
                .lineLimit(1)
        }
        .foregroundStyle(XPTheme.color(XPValues.startBottomText))
    }
}

/// 底列左邊的「正在播放」小條：封面 + 歌名 / 歌手（白字）+ 上一首 / 播放暫停 / 下一首。
/// 點歌名切到播放器；右鍵選來源（自動 / Spotify / Apple Music，XP 右鍵選單見 `sourceItems`）。控制照主版 `NowPlaying`
struct XPStartNowPlaying: View {
    @ObservedObject var nowPlaying: NowPlaying
    @ObservedObject var prefs: Preferences

    private var player: MediaPlayer? { nowPlaying.player ?? prefs.nowPlayingSource.player }

    var body: some View {
        HStack(spacing: XPValues.startBottomGap) {
            HStack(spacing: XPValues.startBottomGap) {
                cover
                VStack(alignment: .leading, spacing: 0) {
                    Text(title)
                        .font(XPFont.ui(XPValues.uiFontSize))
                        .foregroundStyle(XPTheme.color(XPValues.startBottomText))
                    Text(subtitle)
                        .font(XPFont.ui(XPValues.uiFontSize))
                        .foregroundStyle(XPTheme.color(XPValues.startNowPlayingDimText))
                }
                .lineLimit(1)
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
            .onTapGesture { nowPlaying.openPlayer() }
            .xpTooltip(player.map { "開啟 \($0.title)" }, id: "xpStartNowPlaying")

            control("backward.fill", enabled: nowPlaying.track != nil) { nowPlaying.previous() }
            control(nowPlaying.track?.playing == true ? "pause.fill" : "play.fill", enabled: true) {
                nowPlaying.playPause()
            }
            control("forward.fill", enabled: nowPlaying.track != nil) { nowPlaying.next() }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// 右鍵選來源（自動 / Spotify / Apple Music）：開始選單的 XP 右鍵選單用（`XPStartMenuView.contextItems`）
    static func sourceItems(prefs: Preferences) -> [TaskbarMenuItem] {
        [.header("來源")] + NowPlayingSource.allCases.map { source in
            TaskbarMenuItem(title: source.title, checked: prefs.nowPlayingSource == source) {
                prefs.nowPlayingSource = source
            }
        }
    }

    private var title: String {
        if let t = nowPlaying.track, !t.title.isEmpty { return t.title }
        return "未在播放"
    }

    private var subtitle: String {
        if let t = nowPlaying.track { return t.artist.isEmpty ? (player?.title ?? "") : t.artist }
        return player.map { $0.isRunning ? $0.title : "按 ▶ 開啟 \($0.title)" } ?? "Spotify / Apple Music"
    }

    @ViewBuilder
    private var cover: some View {
        let size = XPValues.startNowPlayingCoverSize
        Group {
            if let art = nowPlaying.artwork {
                Image(nsImage: art).resizable().interpolation(.high).aspectRatio(contentMode: .fill)
            } else if let url = player?.appURL {
                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().interpolation(.high)
            } else {
                Image(systemName: "music.note")
                    .font(.system(size: XPValues.startBottomGlyphSize))
                    .foregroundStyle(XPTheme.color(XPValues.startBottomText))
            }
        }
        .frame(width: size, height: size)
    }

    private func control(_ symbol: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        XPStartBottomButton(enabled: enabled, action: action) {
            Image(systemName: symbol)
                .font(.system(size: XPValues.startMediaGlyphSize))
                .foregroundStyle(enabled ? XPTheme.color(XPValues.startBottomText)
                                         : XPTheme.color(XPValues.startNowPlayingDisabled))
                .frame(width: XPValues.startMediaButtonSize, height: XPValues.startMediaButtonSize)
        }
    }
}

// MARK: - 位置上報

/// 開始選單各列的位置（座標系 `XPStartMenuView.space` = 視窗座標、原點左上），按 id
struct XPStartFramesKey: PreferenceKey {
    static let defaultValue: [String: CGRect] = [:]
    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue()) { _, new in new }
    }
}

/// 已固定清單各列的位置（按下標，拖曳排序用；理由同主版 `PinSlotFramesKey`）
struct XPPinSlotsKey: PreferenceKey {
    static let defaultValue: [Int: CGRect] = [:]
    static func reduce(value: inout [Int: CGRect], nextValue: () -> [Int: CGRect]) {
        value.merge(nextValue()) { _, new in new }
    }
}

extension View {
    /// 上報這一列的位置（id 見 `XPStartMenuView` 的命名）
    func xpStartFrame(_ id: String) -> some View {
        background(GeometryReader { g in
            Color.clear.preference(key: XPStartFramesKey.self,
                                   value: [id: g.frame(in: .named(XPStartMenuView.space))])
        })
    }
}

/// 拿到承載這個畫面的 NSWindow（把視窗座標換成螢幕座標用）
struct XPWindowReader: NSViewRepresentable {
    let onWindow: (NSWindow?) -> Void

    func makeNSView(context: Context) -> NSView {
        let view = ReaderView()
        view.onWindow = onWindow
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}

    final class ReaderView: NSView {
        var onWindow: ((NSWindow?) -> Void)?
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            let window = self.window
            DispatchQueue.main.async { [weak self] in self?.onWindow?(window) }
        }
    }
}

/// 除錯日誌：開始選單各列的位置變了就記一行「XP start frames id=x,y,w,h;…」
/// （CG 螢幕座標：主螢幕左上為原點、y 向下，`accept/mouse.swift` 直接能用）
@MainActor enum XPStartFrameLog {
    private static var last = ""

    static func note(_ frames: [String: CGRect]) {
        let line = frames.sorted { $0.key < $1.key }.map { id, r in
            "\(id)=\(Int(r.minX.rounded())),\(Int(r.minY.rounded())),\(Int(r.width.rounded())),\(Int(r.height.rounded()))"
        }.joined(separator: ";")
        guard line != last else { return }
        last = line
        TTLog("XP start frames \(line)")
    }
}
