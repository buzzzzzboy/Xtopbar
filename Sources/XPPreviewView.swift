import AppKit
import SwiftUI

// XP 版的視窗預覽：XP 作用中視窗外框（藍標題列 = App 圖示 + 名稱）裡排縮圖卡片，本體米色。
// 資料流跟主版 `PreviewView` 一模一樣：卡片 / 關閉鈕 / 播放條按鈕的位置用同一組 PreferenceKey、
// 同一個座標空間（`PreviewView.space`）上報，命中判定照舊在 `PreviewController` 的窗口層做。
// 座標空間掛在最外層（含標題列），上報的位置已經把標題列的高度算進去，窗口層不用另外補偏移。
// 一律瞬間切換：沒有入場、懸停、按下的動畫。

struct XPPreviewView: View {
    @ObservedObject var model: PreviewModel
    @ObservedObject var prefs: Preferences
    var onCardFrames: ([String: CGRect]) -> Void
    var onCloseFrames: ([String: CGRect]) -> Void
    var onControlFrames: ([String: CGRect]) -> Void

    private var visibleItems: [PreviewItem] { Array(model.items.prefix(PreviewLayout.maxCards)) }
    private var overflow: Int { max(0, model.items.count - PreviewLayout.maxCards) }

    private var computedSize: CGSize {
        XPPreviewView.size(for: model.items.count,
                           hasOverflow: overflow > 0,
                           hint: model.hint,
                           titleRows: PreviewLayout.titleRows(visibleItems),
                           media: model.media != nil)
    }

    /// 卡片標題列高（反白底要比字高一點）
    static var titleHeight: CGFloat { TTLayout.s(16) }
    /// 縮圖和標題之間
    static var titleGap: CGFloat { TTLayout.s(4) }
    /// 卡片下方提示那一行（含上方間距）
    static var hintHeight: CGFloat { TTLayout.s(20) }
    /// 「+N 更多」那一格（含左邊間距）
    static var overflowWidth: CGFloat { TTLayout.s(74) }
    /// 本體裡各列之間
    static var rowSpacing: CGFloat { TTLayout.s(6) }

    /// 面板尺寸 = 本體（同主版的卡片排法，少了標題行：名稱已經在標題列上）+ XP 標題列 + 左右下藍邊。
    /// `PreviewController.present` 用它定窗口大小；跟 `body` 的排法必須對得上，不然外框會被切掉
    static func size(for itemCount: Int, hasOverflow: Bool, hint: String, titleRows: Int = 1,
                     media: Bool = false) -> CGSize {
        let n = max(1, min(itemCount, PreviewLayout.maxCards))
        let cards = CGFloat(n) * PreviewLayout.cardWidth + CGFloat(n - 1) * PreviewLayout.spacing
        let hasCards = itemCount > 0
        let contentWidth = hasCards ? cards + (hasOverflow ? overflowWidth : 0) : PreviewLayout.cardWidth
        let cardsHeight = hasCards
            ? PreviewLayout.imageHeight + titleGap + titleHeight
                + CGFloat(max(0, titleRows - 1)) * PreviewLayout.tabRowStep
                + (hint.isEmpty ? 0 : hintHeight)
            : 0
        let mediaHeight = media ? (hasCards ? PreviewLayout.mediaBarGap : 0) + PreviewLayout.mediaBarHeight : 0
        let border = XPValues.frameBorderWidth
        return CGSize(width: PreviewLayout.padding * 2 + contentWidth + border * 2,
                      height: XPValues.titleBarHeight + PreviewLayout.padding * 2 + cardsHeight + mediaHeight + border)
    }

    var body: some View {
        XPWindowFrame(title: model.appName, icon: model.icon, closeState: nil) {
            content
                .padding(PreviewLayout.padding)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(width: computedSize.width, height: computedSize.height, alignment: .topLeading)
        .coordinateSpace(name: PreviewView.space)
        .transaction { $0.animation = nil }
        .onPreferenceChange(TabFramesKey.self) { frames in onCardFrames(frames) }
        .onPreferenceChange(PreviewCloseFramesKey.self) { frames in onCloseFrames(frames) }
        .onPreferenceChange(PreviewControlFramesKey.self) { frames in onControlFrames(frames) }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: XPPreviewView.rowSpacing) {
            if !visibleItems.isEmpty {
                HStack(alignment: .top, spacing: PreviewLayout.spacing) {
                    ForEach(Array(visibleItems.enumerated()), id: \.element.id) { offset, item in
                        XPPreviewCard(item: item,
                                      icon: model.icon,
                                      hovered: model.hovered?.index == offset,
                                      pressed: model.pressed?.index == offset,
                                      confirmed: model.confirmed == offset,
                                      closeState: closeState(offset),
                                      canClose: WindowBridge.isTrusted)
                    }
                    if overflow > 0 { overflowBox }
                }
            }

            if !model.hint.isEmpty, !visibleItems.isEmpty {
                Text(model.hint)
                    .font(XPFont.ui(XPValues.uiFontSize))
                    .foregroundStyle(XPTheme.color(XPValues.previewHintText))
                    .lineLimit(1)
                    .padding(.horizontal, TTLayout.s(2))
            }

            // 播放條放在卡片下面（沒卡片時直接接在標題列下）
            if let media = model.media {
                XPPreviewMediaBar(media: media,
                                  fallbackTitle: model.mediaFallbackTitle,
                                  hovered: model.hovered?.control,
                                  pressed: model.pressed?.control)
                    .padding(.top, visibleItems.isEmpty ? 0 : PreviewLayout.mediaBarGap - XPPreviewView.rowSpacing)
            }
        }
    }

    /// 第 `offset` 張卡的關閉鈕三態：按著它 = 按下、指著它 = hover，其餘一般
    private func closeState(_ offset: Int) -> XPPressState {
        if let p = model.pressed, p.index == offset, p.onClose { return .pressed }
        if let h = model.hovered, h.index == offset, h.onClose { return .hover }
        return .normal
    }

    private var overflowBox: some View {
        VStack(spacing: TTLayout.s(2)) {
            Text("+\(overflow)")
                .font(XPFont.ui(XPValues.uiFontSize + 2, bold: true))
            Text("更多")
                .font(XPFont.ui(XPValues.uiFontSize))
        }
        .foregroundStyle(XPTheme.color(XPValues.previewCardText))
        .frame(width: XPPreviewView.overflowWidth - PreviewLayout.spacing, height: PreviewLayout.imageHeight)
        .background(XPTheme.color(XPValues.previewCardFill))
        .overlay(Rectangle().strokeBorder(XPTheme.color(XPValues.previewCardBorder), lineWidth: 1))
    }
}

/// 一張縮圖卡片：白底灰邊的縮圖格 + 下方標題（同 XP 檔案總管「縮圖」檢視）。
/// 指著 / 按著：縮圖格換 2px XP 藍框、標題反白；按下與點中藍色加深。
/// 關閉鈕在右上角（`XPCloseButton` 縮小版），只在卡片被指著時出現，命中區域一直上報
struct XPPreviewCard: View {
    let item: PreviewItem
    let icon: NSImage?
    var hovered: Bool = false
    var pressed: Bool = false
    var confirmed: Bool = false
    var closeState: XPPressState = .normal
    /// 沒輔助功能權限就關不掉，別給個按了沒反應的按鈕
    var canClose: Bool = false

    /// 指標在這張卡的任何部位（含關閉鈕）
    private var hot: Bool { hovered || pressed }
    private var selected: Bool { hot || confirmed }

    private var selectionColor: Color {
        pressed || confirmed
            ? XPTheme.shaded(XPValues.selectionFill, -XPValues.previewCardPressedDarken)
            : XPTheme.selection
    }

    private var textColor: Color {
        XPTheme.color(selected ? XPValues.selectionText : XPValues.previewCardText)
    }

    var body: some View {
        VStack(spacing: XPPreviewView.titleGap) {
            thumbnail
            if item.tabs.isEmpty {
                titleRow
            } else {
                tabList
            }
        }
        .frame(width: PreviewLayout.cardWidth)
        .background(
            GeometryReader { geo in
                Color.clear.preference(
                    key: TabFramesKey.self,
                    value: [String(item.index): geo.frame(in: .named(PreviewView.space))]
                )
            }
        )
        .transaction { $0.animation = nil }
    }

    private var thumbnail: some View {
        ZStack {
            Rectangle().fill(XPTheme.color(XPValues.previewCardFill))
            if let image = item.image {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .padding(TTLayout.s(3))
            } else if let icon {
                Image(nsImage: icon)
                    .resizable()
                    .frame(width: TTLayout.s(32), height: TTLayout.s(32))
                    .opacity(0.35)
            }
        }
        .frame(width: PreviewLayout.cardWidth, height: PreviewLayout.imageHeight)
        .clipped()
        .overlay(alignment: .bottomLeading) {
            if item.isMinimized { minimizedBadge }
        }
        .overlay(
            Rectangle().strokeBorder(selected ? selectionColor : XPTheme.color(XPValues.previewCardBorder),
                                     lineWidth: selected ? XPValues.previewCardSelectedWidth : 1)
        )
        .overlay(alignment: .topTrailing) {
            if canClose { closeButton }
        }
    }

    private var minimizedBadge: some View {
        Text("已最小化")
            .font(XPFont.ui(XPValues.uiFontSize - 1))
            .foregroundStyle(XPTheme.color(XPValues.previewCardText))
            .padding(.horizontal, XPValues.previewBadgePaddingH)
            .padding(.vertical, XPValues.previewBadgePaddingV)
            .background(XPTheme.frameBody)
            .overlay(Rectangle().strokeBorder(XPTheme.color(XPValues.previewCardBorder), lineWidth: 1))
            .padding(XPValues.previewBadgeInset)
    }

    /// 關閉鈕：動作在窗口層處理，這裡只畫和上報命中區域。
    /// 平常透明但照樣上報，指標一指到那個位置窗口層就認得是關閉鈕
    private var closeButton: some View {
        XPCloseButton(state: closeState, size: XPValues.previewCloseSize)
            .background(
                GeometryReader { geo in
                    Color.clear.preference(
                        key: PreviewCloseFramesKey.self,
                        value: [String(item.index): geo.frame(in: .named(PreviewView.space))]
                    )
                }
            )
            .padding(XPValues.previewCloseInset)
            .opacity(hot ? 1 : 0)
    }

    /// 標題：選中時字後面一塊 XP 藍反白（只包住字，同檔案總管）
    private var titleRow: some View {
        HStack(spacing: TTLayout.s(4)) {
            if let profile = item.profile { profileTag(profile) }
            Text(item.title)
                .font(XPFont.ui(XPValues.uiFontSize))
                .foregroundStyle(textColor)
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .padding(.horizontal, TTLayout.s(3))
        .frame(height: XPPreviewView.titleHeight)
        .background(selected ? selectionColor : .clear)
        .frame(maxWidth: PreviewLayout.cardWidth)
        .frame(width: PreviewLayout.cardWidth)
    }

    /// 瀏覽器設定檔標籤：直角色塊（顏色同主版，工作列按鈕也用這一套）
    private func profileTag(_ profile: BrowserProfiles.WindowProfile) -> some View {
        let (fill, text) = PreviewCard.tagColors(profile)
        let label = item.profileNumber.map { "\(profile.name) \($0)" } ?? profile.name
        return Text(label)
            .font(XPFont.ui(XPValues.uiFontSize - 2, bold: true))
            .foregroundStyle(text)
            .lineLimit(1)
            .truncationMode(.tail)
            .padding(.horizontal, TTLayout.s(3))
            .background(fill)
            .frame(maxWidth: PreviewLayout.cardWidth * 0.5)
            .fixedSize(horizontal: false, vertical: true)
            .layoutPriority(1)
    }

    /// 多分頁視窗：標題處列分頁名稱，目前分頁前面一個 XP 藍小方塊，選中時那一列反白。
    /// 只是顯示，點哪裡都是切到這扇視窗
    private var tabList: some View {
        let tabs = item.tabs
        let limit = PreviewLayout.maxTabRows
        // 放不下就露 3 個 +「還有 N 個」，並保證目前分頁在露出來的那 3 個裡
        let shown: ArraySlice<WindowTab>
        if tabs.count <= limit {
            shown = tabs[...]
        } else {
            let current = tabs.firstIndex(where: \.selected) ?? 0
            let start = min(max(0, current - 1), tabs.count - (limit - 1))
            shown = tabs[start..<(start + limit - 1)]
        }
        let hidden = tabs.count - shown.count
        return VStack(alignment: .leading, spacing: PreviewLayout.tabRowStep - PreviewLayout.tabRowHeight) {
            ForEach(Array(shown.enumerated()), id: \.offset) { _, tab in
                let lit = tab.selected && selected
                HStack(spacing: TTLayout.s(4)) {
                    Rectangle()
                        .fill(tab.selected ? (lit ? textColor : XPTheme.selection) : .clear)
                        .frame(width: TTLayout.s(4), height: TTLayout.s(4))
                    Text(tab.title.isEmpty ? "未命名分頁" : tab.title)
                        .font(XPFont.ui(XPValues.uiFontSize - 1))
                        .foregroundStyle(lit ? textColor
                                         : tab.selected ? XPTheme.color(XPValues.previewCardText)
                                         : XPTheme.color(XPValues.previewCardDimText))
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .padding(.horizontal, TTLayout.s(2))
                .frame(height: PreviewLayout.tabRowHeight)
                .background(lit ? selectionColor : .clear)
            }
            if hidden > 0 {
                Text("還有 \(hidden) 個分頁")
                    .font(XPFont.ui(XPValues.uiFontSize - 2))
                    .foregroundStyle(XPTheme.color(XPValues.previewCardDimText))
                    .padding(.leading, TTLayout.s(10))
                    .frame(height: PreviewLayout.tabRowHeight)
            }
        }
        .padding(.horizontal, TTLayout.s(2))
        .frame(width: PreviewLayout.cardWidth, alignment: .leading)
    }
}

/// XP 版播放條：歌名 / 歌手 + 上一首 / 播放暫停 / 下一首（XP 按鈕縮成圖示鈕）。
/// 顯示邏輯同主版 `PreviewMediaBar`；按鈕動作在窗口層處理，這裡只畫、上報命中區域
struct XPPreviewMediaBar: View {
    let media: PreviewMedia
    let fallbackTitle: String
    var hovered: MediaControl?
    var pressed: MediaControl?

    @ObservedObject private var nowPlaying = NowPlaying.shared

    private var track: NowPlayingTrack? {
        if case .player(let p) = media { return nowPlaying.states[p] }
        return nil
    }

    private var title: String {
        if let t = track, !t.title.isEmpty { return t.title }
        if case .kaset = media, !fallbackTitle.isEmpty { return fallbackTitle }
        return "未在播放"
    }

    private var subtitle: String {
        switch media {
        case .player(let p):
            guard let t = track else { return p.title }
            return t.artist.isEmpty ? p.title : t.artist
        case .kaset:
            return "YouTube Music"
        }
    }

    /// 播放鍵：知道狀態就給播放 / 暫停，Kaset 不知道就用切換圖示
    private var playSymbol: String {
        if case .kaset = media { return "playpause.fill" }
        return track?.playing == true ? "pause.fill" : "play.fill"
    }

    var body: some View {
        HStack(spacing: TTLayout.s(6)) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(XPFont.ui(XPValues.uiFontSize, bold: true))
                    .lineLimit(1)
                Text(subtitle)
                    .font(XPFont.ui(XPValues.uiFontSize))
                    .foregroundStyle(XPTheme.color(XPValues.previewCardDimText))
                    .lineLimit(1)
            }
            .foregroundStyle(XPTheme.color(XPValues.previewCardText))
            Spacer(minLength: 0)
            HStack(spacing: XPValues.previewMediaButtonGap) {
                button(.previous, "backward.fill")
                button(.playPause, playSymbol)
                button(.next, "forward.fill")
            }
        }
        .padding(.horizontal, TTLayout.s(2))
        .frame(height: PreviewLayout.mediaBarHeight)
    }

    private func button(_ c: MediaControl, _ symbol: String) -> some View {
        let state: XPPressState = pressed == c ? .pressed : hovered == c ? .hover : .normal
        return Image(systemName: symbol)
            .font(.system(size: XPValues.previewMediaGlyphSize))
            .foregroundStyle(XPTheme.color(XPValues.buttonText))
            // 按下：圖示往右下位移 1pt（同 XP 按鈕的字）
            .offset(x: state == .pressed ? 1 : 0, y: state == .pressed ? 1 : 0)
            .frame(width: XPValues.previewMediaButtonWidth, height: XPValues.buttonHeight)
            .xpPushButtonChrome(state: state)
            .background(
                GeometryReader { geo in
                    Color.clear.preference(
                        key: PreviewControlFramesKey.self,
                        value: [c.rawValue: geo.frame(in: .named(PreviewView.space))]
                    )
                }
            )
    }
}
