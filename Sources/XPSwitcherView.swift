import AppKit
import SwiftUI

// XP 版 ⌥Tab 面板：螢幕中央一塊米色、四周細細的凸起邊、沒有標題列；卡片是縮圖 + 右下角 32pt App 圖示，
// 選中用方形 XP 藍框圈起；面板下方一條凹陷標題框，顯示選中視窗的標題（取代主版卡片上的標題列）。
// 資料流跟主版 `SwitcherView` 一樣：卡片位置用 `SwitcherFramesKey` 在 `SwitcherView.space` 座標空間上報，
// 命中判定照舊在 `WindowSwitcherController` 的窗口層做。一律瞬間切換，沒有動畫。

/// XP 面板的尺寸（1.0 檔基準；格子再整體乘 `SwitcherGrid.scale`）。縮圖尺寸、內距、卡片間距沿用主版
@MainActor
enum XPSwitcherLayout {
    /// 縮圖格四周留給選取框的空白（跟著格子縮放）
    static var cardPadding: CGFloat { TTLayout.s(XPValues.switcherCardPadding) }

    /// 一張卡片（含留白）原尺寸：主版扣掉卡片標題列
    static var cardSize: CGSize {
        CGSize(width: SwitcherLayout.thumbWidth + cardPadding * 2,
               height: SwitcherLayout.thumbHeight + cardPadding * 2)
    }

    /// 格子下面的標題框（含上方間距）：不跟格子縮放，排格子時要先從可用高度扣掉
    static var footerHeight: CGFloat { XPValues.switcherTitleBoxGap + XPValues.switcherTitleBoxHeight }

    static func panelSize(_ grid: SwitcherGrid) -> CGSize {
        let card = cardSize
        let gap = SwitcherLayout.spacing * grid.scale
        let padding = SwitcherLayout.padding
        return CGSize(
            width: padding * 2 + CGFloat(grid.columns) * card.width * grid.scale
                + CGFloat(grid.columns - 1) * gap,
            height: padding * 2 + CGFloat(grid.rows) * card.height * grid.scale
                + CGFloat(grid.rows - 1) * gap + footerHeight)
    }
}

struct XPSwitcherView: View {
    @ObservedObject var model: SwitcherModel
    @ObservedObject var prefs: Preferences
    var onCardFrames: ([Int: CGRect]) -> Void

    var body: some View {
        let grid = model.grid
        let size = XPSwitcherLayout.panelSize(grid)
        VStack(spacing: XPValues.switcherTitleBoxGap) {
            VStack(spacing: SwitcherLayout.spacing * grid.scale) {
                ForEach(0..<grid.rows, id: \.self) { row in
                    // 最後一行不滿時置中（同主版）
                    HStack(spacing: SwitcherLayout.spacing * grid.scale) {
                        ForEach(Array(model.cards[grid.range(row: row, count: model.cards.count)])) { card in
                            XPSwitcherCard(card: card,
                                           selected: card.index == model.selected,
                                           scale: grid.scale)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity)
            titleBox
        }
        .padding(SwitcherLayout.padding)
        .frame(width: size.width, height: size.height)
        .background(XPTheme.frameBody)
        .xpBevel(.raised)
        .coordinateSpace(name: SwitcherView.space)
        .focusEffectDisabled()
        .transaction { $0.animation = nil }
        .onPreferenceChange(SwitcherFramesKey.self) { frames in
            onCardFrames(frames)
        }
    }

    /// 選中的那張卡
    private var selectedCard: SwitcherCard? {
        model.cards.indices.contains(model.selected) ? model.cards[model.selected] : nil
    }

    /// 凹陷標題框：米色底、1px 淺凹邊、黑字置中；太長從中間截斷（尾巴的「已最小化」保得住）
    private var titleBox: some View {
        Text(selectedCard.map { XPValues.switcherTitle($0.title, minimized: $0.isMinimized) } ?? "")
            .font(XPFont.ui(XPValues.uiFontSize))
            .foregroundStyle(XPTheme.color(XPValues.switcherText))
            .lineLimit(1)
            .truncationMode(.middle)
            .padding(.horizontal, XPValues.switcherTitlePaddingH)
            .frame(maxWidth: .infinity)
            .frame(height: XPValues.switcherTitleBoxHeight)
            .background(XPTheme.frameBody)
            .xpBevel(.sunken)
    }
}

/// 一張卡：白底灰邊的縮圖格（同預覽卡片）+ 右下角 32pt App 圖示；選中時整張卡外圍一圈方形 XP 藍框
struct XPSwitcherCard: View {
    let card: SwitcherCard
    let selected: Bool
    let scale: CGFloat

    var body: some View {
        thumbnail
            .padding(XPSwitcherLayout.cardPadding * scale)
            .frame(width: XPSwitcherLayout.cardSize.width * scale,
                   height: XPSwitcherLayout.cardSize.height * scale)
            .overlay(
                Rectangle().strokeBorder(selected ? XPTheme.selection : .clear,
                                         lineWidth: XPValues.switcherSelectionWidth)
            )
            .background(
                GeometryReader { geo in
                    Color.clear.preference(
                        key: SwitcherFramesKey.self,
                        value: [card.index: geo.frame(in: .named(SwitcherView.space))]
                    )
                }
            )
            .transaction { $0.animation = nil }
    }

    private var thumbnail: some View {
        ZStack {
            Rectangle().fill(XPTheme.color(XPValues.previewCardFill))
            if let image = card.image {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .padding(TTLayout.s(3) * scale)
            }
        }
        .frame(width: SwitcherLayout.thumbWidth * scale, height: SwitcherLayout.thumbHeight * scale)
        .clipped()
        .overlay(Rectangle().strokeBorder(XPTheme.color(XPValues.previewCardBorder), lineWidth: 1))
        .overlay(alignment: .bottomLeading) {
            if card.isMinimized { XPMinimizedBadge() }
        }
        .overlay(alignment: card.image == nil ? .center : .bottomTrailing) {
            // 還沒有縮圖（或抓不到）時圖示放中間，有縮圖就退到右下角
            if let icon = card.icon {
                Image(nsImage: icon)
                    .resizable()
                    .frame(width: XPValues.switcherIconSize * scale, height: XPValues.switcherIconSize * scale)
                    .padding(card.image == nil ? 0 : XPValues.switcherIconInset * scale)
            }
        }
    }
}
