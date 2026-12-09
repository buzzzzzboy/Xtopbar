import AppKit
import SwiftUI
import CoreGraphics

struct PreviewItem: Identifiable {
    let id: UInt32
    var index: Int
    let title: String
    let frame: CGRect
    let isMinimized: Bool
    var image: CGImage?
    /// 原生分页（≥2 个才有）：卡片标题处改列分页名称
    var tabs: [WindowTab] = []
    /// 浏览器设定档（标题前面的小标签）；认不出 / 不是浏览器为 nil
    var profile: BrowserProfiles.WindowProfile? = nil
    /// 同一设定档开了好几扇窗口时的编号（1、2…），标在标签后面；只有一扇为 nil
    var profileNumber: Int? = nil

    /// 按卡片顺序给同一设定档的窗口编号：只有一扇的不编
    static func numberProfiles(_ items: inout [PreviewItem]) {
        var total: [String: Int] = [:]
        for item in items { if let name = item.profile?.name { total[name, default: 0] += 1 } }
        var seen: [String: Int] = [:]
        for i in items.indices {
            guard let name = items[i].profile?.name, (total[name] ?? 0) > 1 else {
                items[i].profileNumber = nil
                continue
            }
            seen[name, default: 0] += 1
            items[i].profileNumber = seen[name]
        }
    }
}

/// 指针落在哪张卡的哪个部位
struct PreviewSpot: Equatable {
    let index: Int
    /// true = 关闭按钮，false = 卡片本体
    let onClose: Bool
    /// 播放条上的按钮（此时 index 为 -1，不对应任何卡片）
    var control: MediaControl? = nil

    static func media(_ c: MediaControl) -> PreviewSpot { PreviewSpot(index: -1, onClose: false, control: c) }
}

/// 播放条按钮
enum MediaControl: String, CaseIterable {
    case previous, playPause, next
}

/// 预览面板要带播放条的 App：Spotify / Apple Music 有曲目通知；
/// Kaset（YouTube Music 客户端）没有广播，只能靠媒体键控制、窗口标题当曲名
enum PreviewMedia: Equatable {
    case player(MediaPlayer)
    case kaset

    init?(bundleID: String) {
        if let p = MediaPlayer.allCases.first(where: { $0.bundleID == bundleID }) {
            self = .player(p)
        } else if ["com.sertacozercan.Kaset", "com.sertacozercan.KasetPlus"].contains(bundleID) {
            self = .kaset
        } else {
            return nil
        }
    }
}

/// 播放条按钮的命中区域上报（key 是 MediaControl.rawValue）
struct PreviewControlFramesKey: PreferenceKey {
    static var defaultValue: [String: CGRect] = [:]
    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue()) { _, new in new }
    }
}

/// 关闭按钮的命中区域上报（和卡片的 key 都是卡片下标）
struct PreviewCloseFramesKey: PreferenceKey {
    static var defaultValue: [String: CGRect] = [:]
    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue()) { _, new in new }
    }
}

@MainActor
final class PreviewModel: ObservableObject {
    @Published var appName: String = ""
    @Published var icon: NSImage?
    @Published var items: [PreviewItem] = []
    @Published var hint: String = ""
    /// 播放器类 App：卡片上方多一条播放控制（不管窗口有没有最小化都显示）
    @Published var media: PreviewMedia?
    /// Kaset 没有曲目通知：拿窗口标题凑合（和 App 名一样就是没信息）
    @Published var mediaFallbackTitle: String = ""
    /// 每次重新拉取窗口就 +1：视图据此重播一次入场"弹一下"的小动效
    @Published var generation: Int = 0

    // MARK: 交互态
    /// 指针悬停的卡片 / 关闭按钮
    @Published var hovered: PreviewSpot?
    /// 正在按下的卡片（按下只给反馈，抬起才执行）
    @Published var pressed: PreviewSpot?
    /// 刚点中、正在回弹确认的卡片
    @Published var confirmed: Int?

    func clearInteraction() {
        hovered = nil
        pressed = nil
        confirmed = nil
    }
}

struct PreviewCard: View {
    let item: PreviewItem
    let icon: NSImage?
    /// 入场错峰用（第几张卡片），只影响动画延迟，不影响布局
    var appearIndex: Int = 0

    /// 指针在这张卡上
    var hovered: Bool = false
    /// 正在按下
    var pressed: Bool = false
    /// 刚被点中（回弹确认）
    var confirmed: Bool = false
    /// 指针在关闭按钮上
    var closeHovered: Bool = false
    /// 是否提供关闭按钮。没辅助功能权限就关不掉，别给个按了没反应的按钮
    var canClose: Bool = false

    @State private var shown = false

    /// 指针在这张卡的任何部位（含关闭按钮）
    private var hot: Bool { hovered || pressed }

    var body: some View {
        VStack(spacing: TTLayout.s(5)) {
            ZStack {
                RoundedRectangle(cornerRadius: TTLayout.s(8), style: .continuous)
                    .fill(Color.primary.opacity(hot ? 0.13 : 0.07))
                if let image = item.image {
                    Image(decorative: image, scale: 1)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .padding(TTLayout.s(2))
                        .transition(.opacity)
                } else if let icon {
                    Image(nsImage: icon)
                        .resizable()
                        .frame(width: TTLayout.s(34), height: TTLayout.s(34))
                        .opacity(0.35)
                } else {
                    ProgressView().controlSize(.small)
                }
            }
            .frame(width: PreviewLayout.cardWidth, height: PreviewLayout.imageHeight)
            .clipShape(RoundedRectangle(cornerRadius: TTLayout.s(8), style: .continuous))
            // 缩略图后到时淡入，避免"啪"地一下替换掉图标占位
            .animation(.easeOut(duration: 0.14), value: item.image == nil)
            .overlay(alignment: .bottomLeading) {
                if item.isMinimized {
                    Text("已最小化")
                        .font(.system(size: TTLayout.font(9), weight: .medium))
                        .padding(.horizontal, TTLayout.s(5)).padding(.vertical, TTLayout.s(1.5))
                        .background(.thinMaterial, in: Capsule())
                        .foregroundStyle(Color.primary.opacity(0.7))
                        .padding(TTLayout.s(5))
                }
            }
            // 选中环：悬停细环，按下加粗，确认时最亮
            .overlay(
                RoundedRectangle(cornerRadius: TTLayout.s(8), style: .continuous)
                    .strokeBorder(borderColor, lineWidth: borderWidth)
            )
            .overlay(alignment: .topLeading) {
                if canClose { closeButton }
            }
            // 缩放只作用在缩略图本身：卡片外框始终是 1:1，
            // 这样窗口层拿到的命中区域在整个入场动画期间都是准的。
            .scaleEffect(shown ? 1 : 0.94, anchor: .top)
            // "按下去"的反馈：幅度很小、曲线是 easeOut 不是弹簧。
            // 弹簧在这种高频交互里会拖出尾巴，看着"黏"；干脆的动作要短、要停得住。
            // 点中之后不再弹回来（原来会放大到 1.035），只留边框闪一下。
            .scaleEffect(pressed ? 0.975 : 1)
            // 悬停时浮起来一层，比只换边框更有"够得到"的感觉
            .shadow(color: .black.opacity(pressed ? 0.04 : (hot ? 0.16 : 0)),
                    radius: hot ? 6 : 0, y: hot ? 2 : 0)
            .animation(.easeOut(duration: 0.1), value: pressed)
            .animation(.easeOut(duration: 0.12), value: hovered)

            if item.tabs.isEmpty {
                titleText
            } else {
                tabList
            }
        }
        .opacity(shown ? 1 : 0)
        .background(
            GeometryReader { geo in
                Color.clear.preference(
                    key: TabFramesKey.self,
                    value: [String(item.index): geo.frame(in: .named(PreviewView.space))]
                )
            }
        )
        .onAppear {
            // 错峰只留一点点：0.018s × 下标。原来 0.035 的错峰加上弹簧尾巴，
            // 最后一张卡要 ~0.4s 才站定，扫过去像在等它。
            withAnimation(.easeOut(duration: 0.13)
                .delay(Double(appearIndex) * 0.018)) {
                shown = true
            }
        }
    }

    private var titleText: some View {
        HStack(spacing: TTLayout.s(4)) {
            if let profile = item.profile {
                profileTag(profile)
            }
            Text(item.title)
                // 字重固定：semibold 会让标题宽 1~2pt，截断位置跟着跳，
                // 鼠标在几张卡之间扫过时看得见抖动。选中感交给不透明度 + 颜色。
                .font(.system(size: TTLayout.font(10), weight: .medium))
                .foregroundStyle(hot ? Color.primary : Color.primary.opacity(0.7))
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .frame(width: PreviewLayout.cardWidth)
        .animation(.easeOut(duration: 0.1), value: hot)
    }

    /// 设定档标签：彩色胶囊里放设定档名，同一设定档多扇窗口时后面跟编号。
    /// 最多占卡片一半宽，名字太长截尾，标题照样看得到
    private func profileTag(_ profile: BrowserProfiles.WindowProfile) -> some View {
        let (fill, text) = PreviewCard.tagColors(profile)
        return HStack(spacing: TTLayout.s(3)) {
            Text(profile.name)
                .lineLimit(1)
                .truncationMode(.tail)
            if let n = item.profileNumber {
                Text("\(n)")
                    .monospacedDigit()
                    .padding(.horizontal, TTLayout.s(3.5))
                    .background(text.opacity(0.2), in: Capsule())
            }
        }
        .font(.system(size: TTLayout.font(9), weight: .semibold))
        .foregroundStyle(text)
        .padding(.leading, TTLayout.s(5))
        .padding(.trailing, TTLayout.s(item.profileNumber == nil ? 5 : 2))
        .padding(.vertical, TTLayout.s(1.5))
        // 实心底 + 按底色深浅挑黑 / 白字：淡底配同色字在浅色毛玻璃上看不清
        .background(fill, in: Capsule())
        .frame(maxWidth: PreviewLayout.cardWidth * 0.5)
        .fixedSize(horizontal: false, vertical: true)
        .layoutPriority(1)
    }

    /// 标签底色：优先用浏览器里给这个设定档挑的主题色；
    /// 没设就按设定档在列表里的顺序取（前几个保证不撞色），对不上就按名字算一个固定的。
    /// 备用色板都是中等深度、配白字够清楚的颜色（固定 sRGB，不跟深浅色模式变，字色才算得准）
    private static let tagPalette: [UInt32] = [
        0x2F6FEB, 0x8250DF, 0xD9730D, 0x2DA44E, 0xD63384, 0x1B8A99, 0x5856D6, 0x9A6B3F,
    ]
    /// 设定档标签的底色 / 字色（工作列的视窗按钮也用同一套）
    static func tagColors(_ profile: BrowserProfiles.WindowProfile) -> (fill: Color, text: Color) {
        let rgb: UInt32
        if let argb = profile.color {
            rgb = argb & 0xFF_FFFF
        } else {
            let i = profile.order ?? profile.name.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF }
            rgb = tagPalette[i % tagPalette.count]
        }
        let r = Double((rgb >> 16) & 0xFF) / 255, g = Double((rgb >> 8) & 0xFF) / 255, b = Double(rgb & 0xFF) / 255
        // 浅底（粉、浅黄、浅绿…）用深字，其余白字
        let luminance = 0.299 * r + 0.587 * g + 0.114 * b
        let text = luminance > 0.62 ? Color.black.opacity(0.85) : Color.white
        return (Color(.sRGB, red: r, green: g, blue: b), text)
    }

    /// 多分页窗口：标题处改列分页名称，当前分页前面一个小圆点、字最亮。
    /// 只是显示，点哪里都是切到这个窗口（当前分页）。
    private var tabList: some View {
        let tabs = item.tabs
        let limit = PreviewLayout.maxTabRows
        // 放不下就露 3 个 + 「還有 N 個」，并保证当前分页在露出来的那 3 个里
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
                HStack(spacing: TTLayout.s(5)) {
                    Circle()
                        .fill(tab.selected ? Color.accentColor : Color.clear)
                        .frame(width: TTLayout.s(5), height: TTLayout.s(5))
                    Text(tab.title.isEmpty ? "未命名分頁" : tab.title)
                        .font(.system(size: TTLayout.font(10), weight: .medium))
                        .foregroundStyle(Color.primary.opacity(tab.selected ? (hot ? 1 : 0.85) : 0.5))
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .frame(height: PreviewLayout.tabRowHeight)
            }
            if hidden > 0 {
                Text("還有 \(hidden) 個分頁")
                    .font(.system(size: TTLayout.font(9)))
                    .foregroundStyle(Color.primary.opacity(0.45))
                    .padding(.leading, TTLayout.s(10))
                    .frame(height: PreviewLayout.tabRowHeight)
            }
        }
        .padding(.horizontal, TTLayout.s(4))
        .frame(width: PreviewLayout.cardWidth, alignment: .leading)
        .animation(.easeOut(duration: 0.1), value: hot)
    }

    /// 左上角关闭按钮。动作在窗口层处理（SwiftUI 手势在非激活浮窗里命中不稳），
    /// 这里只负责画和上报命中区域。
    private var closeButton: some View {
        ZStack {
            Circle()
                .fill(closeHovered ? Color.red : Color.black.opacity(0.45))
            Image(systemName: "xmark")
                .font(.system(size: TTLayout.font(8), weight: .heavy))
                .foregroundStyle(.white)
        }
        .frame(width: TTLayout.s(17), height: TTLayout.s(17))
        .overlay(Circle().strokeBorder(Color.white.opacity(0.5), lineWidth: 0.5))
        .contentShape(Circle())
        .background(
            GeometryReader { geo in
                Color.clear.preference(
                    key: PreviewCloseFramesKey.self,
                    value: [String(item.index): geo.frame(in: .named(PreviewView.space))]
                )
            }
        )
        .padding(TTLayout.s(6))
        // 悬停 / 按下卡片时才浮现，平时不挡缩略图
        .opacity(hot ? 1 : 0)
        .animation(.easeOut(duration: 0.12), value: hot)
    }

    private var borderColor: Color {
        if confirmed { return Color.accentColor.opacity(0.95) }
        if pressed { return Color.accentColor.opacity(0.85) }
        if hot { return Color.accentColor.opacity(0.5) }
        return Color.primary.opacity(0.12)
    }

    private var borderWidth: CGFloat {
        if pressed || confirmed { return 1.8 }
        if hot { return 1.2 }
        return 0.5
    }
}

/// 预览面板的布局常量。全部是"1.0 档"的基准值，实际值乘界面缩放。
/// 缩放乘在布局常量上而不是套 scaleEffect：卡片的命中区域由 GeometryReader
/// 上报给窗口层做点击判定，渲染变换不会改变上报值，点了会偏。
@MainActor
enum PreviewLayout {
    private static func s(_ v: CGFloat) -> CGFloat { TTLayout.s(v) }

    static var cardWidth: CGFloat { s(186) }
    static var imageHeight: CGFloat { s(116) }
    static var spacing: CGFloat { s(9) }
    static var padding: CGFloat { s(11) }
    static let maxCards = 5

    /// 分页列表：每行高 14pt、行距 1pt；最多 4 行，再多就 3 个分页 + 「還有 N 個分頁」
    static var tabRowHeight: CGFloat { s(14) }
    static var tabRowStep: CGFloat { s(15) }
    static let maxTabRows = 4

    /// 播放条：高度 + 和上面卡片的间距。宽度跟卡片排一样宽（没卡片时按一张卡算）
    static var mediaBarHeight: CGFloat { s(40) }
    static var mediaBarGap: CGFloat { s(8) }

    /// 卡片标题区占几行（整排卡片取最高的那张，面板高度按它算）
    static func titleRows(_ items: [PreviewItem]) -> Int {
        items.map { $0.tabs.isEmpty ? 1 : min($0.tabs.count, maxTabRows) }.max() ?? 1
    }

    /// 缩略图抓取尺寸：卡片尺寸的 2 倍（Retina）
    static var thumbSize: CGSize {
        CGSize(width: cardWidth * 2, height: imageHeight * 2)
    }
}

struct PreviewView: View {
    static let space = "xtopbar.preview"

    @ObservedObject var model: PreviewModel
    @ObservedObject var prefs: Preferences
    var onCardFrames: ([String: CGRect]) -> Void
    var onCloseFrames: ([String: CGRect]) -> Void
    var onControlFrames: ([String: CGRect]) -> Void

    /// 整块预览的入场弹性（锚在顶部，跟"从主面板下方落下"的方向一致）
    @State private var popped = true

    private var visibleItems: [PreviewItem] { Array(model.items.prefix(PreviewLayout.maxCards)) }
    private var overflow: Int { max(0, model.items.count - PreviewLayout.maxCards) }

    private var computedSize: CGSize {
        PreviewView.size(for: model.items.count,
                         hasOverflow: overflow > 0,
                         hint: model.hint,
                         titleRows: PreviewLayout.titleRows(visibleItems),
                         media: model.media != nil)
    }

    /// 面板尺寸。
    ///
    /// 没有窗口的 App 一般不弹预览（`PreviewController.show` 里直接 return）；
    /// 例外是播放器：0 扇窗口也弹，只剩标题行 + 播放条。hint 是卡片下方那行橙色提示的高度。
    /// 内部常量一律走 PreviewLayout（已含界面缩放）。
    static func size(for itemCount: Int, hasOverflow: Bool, hint: String, titleRows: Int = 1,
                     media: Bool = false) -> CGSize {
        let n = max(1, min(itemCount, PreviewLayout.maxCards))
        let cards = CGFloat(n) * PreviewLayout.cardWidth + CGFloat(n - 1) * PreviewLayout.spacing
        let overflowWidth: CGFloat = hasOverflow ? TTLayout.s(74) : 0
        let hintHeight: CGFloat = hint.isEmpty ? 0 : TTLayout.s(18)
        let hasCards = itemCount > 0

        let contentWidth = hasCards ? cards + overflowWidth : PreviewLayout.cardWidth
        let cardsHeight = hasCards
            ? TTLayout.s(6) + PreviewLayout.imageHeight + TTLayout.s(5) + TTLayout.s(14) + hintHeight
                + CGFloat(max(0, titleRows - 1)) * PreviewLayout.tabRowStep
            : 0
        let mediaHeight = media ? PreviewLayout.mediaBarGap + PreviewLayout.mediaBarHeight : 0
        return CGSize(width: PreviewLayout.padding * 2 + contentWidth,
                      height: PreviewLayout.padding * 2 + TTLayout.s(16) + mediaHeight + cardsHeight)
    }

    var body: some View {
        cardList
            .padding(PreviewLayout.padding)
            .frame(width: computedSize.width, height: computedSize.height, alignment: .topLeading)
            .background(GlassBackdrop(style: prefs.glassStyle, cornerRadius: TTLayout.s(14)))
            .coordinateSpace(name: PreviewView.space)
            // 弹性入场退成"几乎察觉不到的托一下"：原来 0.96 + 弹簧回弹，
            // 每次换标签都先缩一下再弹起来，扫标签时反而显得拖沓。
            .scaleEffect(popped ? 1 : 0.99, anchor: .top)
            .onChange(of: model.generation) { _, _ in
                popped = false
                DispatchQueue.main.async {
                    withAnimation(.easeOut(duration: 0.12)) { popped = true }
                }
            }
            .onPreferenceChange(TabFramesKey.self) { frames in
                onCardFrames(frames)
            }
            .onPreferenceChange(PreviewCloseFramesKey.self) { frames in
                onCloseFrames(frames)
            }
            .onPreferenceChange(PreviewControlFramesKey.self) { frames in
                onControlFrames(frames)
            }
    }

    private var cardList: some View {
        VStack(alignment: .leading, spacing: TTLayout.s(6)) {
            HStack(spacing: TTLayout.s(5)) {
                if let icon = model.icon {
                    Image(nsImage: icon).resizable().frame(width: TTLayout.s(14), height: TTLayout.s(14))
                }
                Text(model.appName)
                    .font(.system(size: TTLayout.font(11), weight: .semibold))
                    .lineLimit(1)
                Spacer(minLength: 0)
                if model.items.count > 1 {
                    Text("\(model.items.count) 個視窗")
                        .font(.system(size: TTLayout.font(10)))
                        .foregroundStyle(Color.primary.opacity(0.55))
                }
            }
            .padding(.horizontal, TTLayout.s(2))

            if !visibleItems.isEmpty {
                HStack(alignment: .top, spacing: PreviewLayout.spacing) {
                    ForEach(Array(visibleItems.enumerated()), id: \.element.id) { offset, item in
                        PreviewCard(item: item,
                                    icon: model.icon,
                                    appearIndex: offset,
                                    hovered: model.hovered?.index == offset,
                                    pressed: model.pressed?.index == offset,
                                    confirmed: model.confirmed == offset,
                                    closeHovered: model.hovered?.index == offset
                                                    && model.hovered?.onClose == true,
                                    canClose: WindowBridge.isTrusted)
                    }
                    if overflow > 0 {
                        VStack {
                            Text("+\(overflow)")
                                .font(.system(size: TTLayout.font(13), weight: .semibold))
                            Text("更多")
                                .font(.system(size: TTLayout.font(9)))
                        }
                        .foregroundStyle(Color.primary.opacity(0.6))
                        .frame(width: TTLayout.s(64), height: PreviewLayout.imageHeight)
                        .background(
                            RoundedRectangle(cornerRadius: TTLayout.s(8), style: .continuous)
                                .fill(Color.primary.opacity(0.06))
                        )
                    }
                }
            }

            if !model.hint.isEmpty, !visibleItems.isEmpty {
                Text(model.hint)
                    .font(.system(size: TTLayout.font(10)))
                    .foregroundStyle(Color.orange.opacity(0.9))
                    .padding(.horizontal, TTLayout.s(2))
            }

            // 播放条放在卡片下面（没卡片时就直接接在标题行下）
            if let media = model.media {
                PreviewMediaBar(media: media,
                                fallbackTitle: model.mediaFallbackTitle,
                                hovered: model.hovered?.control,
                                pressed: model.pressed?.control)
                    .padding(.top, PreviewLayout.mediaBarGap - TTLayout.s(6))
            }
        }
    }
}

/// 预览面板里的播放条：歌名 / 歌手 + 上一首 / 播放暂停 / 下一首。
/// 按钮动作在窗口层处理（跟卡片一样），这里只画、上报命中区域。
///
/// 控制按悬停这个 App 自己的播放选单（`PlayerControl`），不会被浏览器抢走；
/// 认不出选单的 App（例如 Kaset 若没有 ⌘←/⌘→）才退回媒体键
struct PreviewMediaBar: View {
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

    /// 播放键的图标：知道状态就给播放 / 暂停，Kaset 不知道就用切换图标
    private var playSymbol: String {
        if case .kaset = media { return "playpause.fill" }
        return track?.playing == true ? "pause.fill" : "play.fill"
    }

    var body: some View {
        HStack(spacing: TTLayout.s(6)) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: TTLayout.font(11), weight: .medium))
                    .lineLimit(1)
                Text(subtitle)
                    .font(.system(size: TTLayout.font(9.5)))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            HStack(spacing: 0) {
                button(.previous, "backward.fill")
                button(.playPause, playSymbol, large: true)
                button(.next, "forward.fill")
            }
        }
        .padding(.leading, TTLayout.s(8))
        .padding(.trailing, TTLayout.s(5))
        .frame(height: PreviewLayout.mediaBarHeight)
        .background(
            RoundedRectangle(cornerRadius: TTLayout.s(8), style: .continuous)
                .fill(Color.primary.opacity(0.06))
        )
    }

    private func button(_ c: MediaControl, _ symbol: String, large: Bool = false) -> some View {
        Image(systemName: symbol)
            .font(.system(size: TTLayout.font(large ? 14 : 11)))
            .frame(width: TTLayout.s(large ? 26 : 22), height: TTLayout.s(28))
            .background(
                RoundedRectangle(cornerRadius: TTLayout.s(6), style: .continuous)
                    .fill(Color.primary.opacity(pressed == c ? 0.16 : hovered == c ? 0.09 : 0))
            )
            .scaleEffect(pressed == c ? 0.92 : 1)
            .animation(.easeOut(duration: 0.1), value: pressed == c)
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

/// 预览浮层：主面板下方弹出的窗口缩略图条
@MainActor
final class PreviewController {

    private let engine = ScreenCaptureEngine.shared
    private let model = PreviewModel()
    private let panel: FloatingPanel
    /// XP 版：XP 視窗外框的預覽（`XPPreviewView`），資料流同主版 `PreviewView`
    private var hosting: FirstMouseHostingView<XPPreviewView>?

    private var cardFrames: [String: CGRect] = [:]
    private var closeFrames: [String: CGRect] = [:]
    private var controlFrames: [String: CGRect] = [:]
    private var currentPID: pid_t?
    private var currentWindows: [WindowInfo] = []
    /// 按下但还没抬起的部位：抬起来要落在同一个部位才算点击
    private var pendingPress: PreviewSpot?
    /// 请求令牌：切换标签后旧请求的回包要能识别并丢弃
    private var token = 0

    /// 重新拉取窗口（关闭窗口后用）需要的现场
    private var lastEntry: AppEntry?
    private var lastAnchor: NSRect = .zero
    private var lastMainFrame: NSRect = .zero
    private var lastHideMinimized = false
    private var lastRegion: ScreenRegion?
    private var lastSingleWindow = false

    var isVisible: Bool { panel.isVisible }
    /// 正显示着的是哪个按钮的预览（没显示 = nil）
    var shownEntryID: String? { panel.isVisible ? lastEntry?.id : nil }
    var frame: NSRect { panel.frame }

    /// 点击缩略图回调
    var onSelectWindow: ((pid_t, WindowInfo) -> Void)?
    /// 显示的是哪个按钮的预览变了（收起 = nil）：XP 的群组按钮据此画按下
    var onShownChange: ((String?) -> Void)?

    init() {
        panel = FloatingPanel(contentRect: NSRect(x: 0, y: 0, width: 420, height: 170))
        panel.level = .statusBar
        panel.hasShadow = true

        let view = XPPreviewView(
            model: model,
            prefs: .shared,
            onCardFrames: { [weak self] frames in self?.cardFrames = frames; self?.logFrames() },
            onCloseFrames: { [weak self] frames in self?.closeFrames = frames; self?.logFrames() },
            onControlFrames: { [weak self] frames in self?.controlFrames = frames; self?.logFrames() }
        )
        let host = FirstMouseHostingView(rootView: view)
        host.sizingOptions = []   // XP：大小由控制器 setFrame 定（見 XPTooltipCenter）
        host.frame = NSRect(origin: .zero, size: panel.frame.size)
        host.autoresizingMask = [.width, .height]
        panel.contentView = host
        hosting = host

        // 两段式点击：按下只给反馈，抬起才执行。
        // SwiftUI 手势在非激活浮窗里命中不稳，所以判定还是放在窗口层。
        panel.onPress = { [weak self] locationInWindow in
            guard let self else { return false }
            let spot = self.hit(at: self.viewPoint(fromWindow: locationInWindow))
            self.model.pressed = spot
            self.pendingPress = spot
            // 点在空白处：清掉按压态但不消费这次点击
            return spot != nil
        }
        panel.onRelease = { [weak self] locationInWindow in
            guard let self else { return }
            let spot = self.hit(at: self.viewPoint(fromWindow: locationInWindow))
            let pressed = self.pendingPress
            self.model.pressed = nil
            self.pendingPress = nil
            // 拖出去再松手不算点击
            guard let pressed, spot == pressed else { return }
            self.confirm(pressed)
        }
    }

    // MARK: - 坐标 / 命中

    /// 窗口坐标（原点左下）→ SwiftUI 坐标（原点上左）
    private func viewPoint(fromWindow p: NSPoint) -> NSPoint {
        NSPoint(x: p.x, y: panel.frame.height - p.y)
    }

    /// 屏幕坐标（原点左下）→ SwiftUI 坐标（原点上左）
    private func viewPoint(fromScreen p: NSPoint) -> NSPoint {
        NSPoint(x: p.x - panel.frame.minX, y: panel.frame.maxY - p.y)
    }

    /// 命中优先级：关闭按钮 > 卡片。关闭按钮在卡片内，必须先判它。
    private func hit(at point: NSPoint) -> PreviewSpot? {
        if model.media != nil {
            for (key, rect) in controlFrames where rect.contains(point) {
                if let c = MediaControl(rawValue: key) { return .media(c) }
            }
        }
        for (key, rect) in closeFrames where rect.insetBy(dx: -2, dy: -2).contains(point) {
            if let index = Int(key) { return PreviewSpot(index: index, onClose: true) }
        }
        for (key, rect) in cardFrames where rect.contains(point) {
            if let index = Int(key) { return PreviewSpot(index: index, onClose: false) }
        }
        return nil
    }

    /// 由主面板的鼠标轮询驱动（10Hz）。
    ///
    /// 不用 SwiftUI `.onHover`：预览是非激活浮窗，onHover 的到达时机不可靠；
    /// 而按下 / 抬起的判定本来就在窗口层，两者共用一套坐标更不容易错位。
    func updatePointer(screenPoint: NSPoint) {
        guard panel.isVisible, !debugFrozen else { return }
        let spot = hit(at: viewPoint(fromScreen: screenPoint))
        if model.hovered != spot { model.hovered = spot }
    }

    // MARK: - 动作

    private func window(at index: Int) -> WindowInfo? {
        currentWindows.indices.contains(index) ? currentWindows[index] : nil
    }

    /// 点中了：**立刻执行**。
    ///
    /// 早先这里先让卡片弹 0.1 秒再切窗口，看着"有反馈"，代价是每次切换都硬生生
    /// 慢 100ms —— 恰恰是用户说的"不够干脆"。反馈改由视图层的按下态承担
    /// （mouseDown 就变色，松手就切），动作本身松手即发生。
    private func confirm(_ target: PreviewSpot) {
        // 点中后卡片边框闪一下，纯视觉，不参与动作时序
        if target.control == nil { model.confirmed = target.index }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) { [weak self] in
            self?.model.confirmed = nil
        }

        if let c = target.control {
            // 控制悬停的这个 App，不是系统认定的「正在播放」（那可能是浏览器）
            let action: PlayerMenuAction
            switch c {
            case .previous:  action = .previous
            case .playPause: action = .playPause
            case .next:      action = .next
            }
            if let pid = currentPID {
                PlayerControl.send(action, toPID: pid)
            } else {
                MediaKey.post(action.mediaKey)
            }
        } else if target.onClose {
            closeWindow(at: target.index)
        } else {
            activateWindow(at: target.index)
        }
    }

    private func activateWindow(at index: Int) {
        guard let pid = currentPID, let win = window(at: index) else { return }
        TTLog("activate idx=\(index) title=\"\(win.title)\" ax=\(String(describing: win.axIndex))")
        onSelectWindow?(pid, win)
    }

    /// 关闭窗口。
    ///
    /// **卡片即点即消失（乐观 UI）**：早先要等「AX 关闭 → 200ms → 全量重枚举 → 重建」
    /// 整条链跑完卡片才走，约 0.6~1 秒 —— 窗口其实早就关了，看着就是"点了没反应"。
    /// 现在按下红叉立刻把卡片摘掉（剩不到 2 张就直接收预览），真正的关闭在后台跑；
    /// 万一没关掉，reload 会把卡片放回来并给提示，账最终还是对得平。
    ///
    /// 真正的关闭走窗口自己的关闭按钮（等价于点红点），不会误关别的窗口。
    /// `WindowBridge.closeWindow` 内部用"窗口数量有没有减少"验过一遍，
    /// 这里再拿窗口服务器做二次确认：幽灵表面（微信挂屏幕外的主界面那类）
    /// 本来就不存在，不该报错吓人。
    private func closeWindow(at index: Int) {
        guard let pid = currentPID, let win = window(at: index) else { return }
        guard WindowBridge.isTrusted else {
            model.hint = "開啟「輔助使用」權限後才能關閉視窗"
            return
        }
        TTLog("close idx=\(index) title=\"\(win.title)\" ax=\(String(describing: win.axIndex))")
        let myToken = token
        let target = win
        // 兜底点击是落在屏幕坐标上的，得告诉桥接层哪些矩形是自己面板，
        // 免得红点被预览面板压住时一厢情愿地点进自己的卡片里
        let avoid = [panel.frame, lastMainFrame].map { Self.cgRect($0) }

        // 乐观移除：不等后台结果，先让界面动起来
        removeItem(at: index)
        // 播放器的面板还有播放条，卡片没了也留着
        if model.items.count < 2, model.media == nil { hide() }

        Task { [weak self] in
            let ok = await Task.detached(priority: .userInitiated) {
                WindowBridge.closeWindow(pid: pid, axIndex: target.axIndex,
                                         frame: target.frame, title: target.title,
                                         avoid: avoid)
            }.value
            guard let self else { return }
            // 无论预览还在不在都刷新一遍引擎快照（等关闭动画落地）：
            // 面板已收时也要让缓存里别留着刚关掉的幽灵，下次悬停才干净
            try? await Task.sleep(nanoseconds: 200_000_000)
            await self.engine.refresh(minInterval: 0, pids: [pid])
            guard self.token == myToken, self.currentPID == pid else { return }
            guard !ok else { return }
            // 没关掉：把卡片放回来（引擎刚重枚举过，状态是新的）
            self.reload()
            // 窗口服务器里还在，才叫真的没关掉
            guard WindowBridge.windowExists(pid: pid, frame: target.frame) else { return }
            self.model.hint = "沒能關掉這個視窗（App 沒有響應關閉請求）"
            TTLog("close failed idx=\(index) title=\"\(target.title)\"")
        }
    }

    /// 摘掉第 `index` 张卡片并把后面的卡片重新编号。
    /// 下标是命中测试的 key，删完必须连续，不然指针会指错卡。
    private func removeItem(at index: Int) {
        guard model.items.indices.contains(index) else { return }
        currentWindows.remove(at: index)
        model.items.remove(at: index)
        for i in index..<model.items.count { model.items[i].index = i }
        // 编号跟着重排：同设定档剩一扇就不再标数字
        PreviewItem.numberProfiles(&model.items)
        // 下标整体左移，旧的悬停/按压态全部作废；鼠标轮询会立刻重建悬停
        model.hovered = nil
        model.pressed = nil
        model.confirmed = nil
    }

    /// 用上次的现场重新枚举并刷新卡片
    private func reload() {
        guard let entry = lastEntry else { return }
        show(for: entry, anchorInScreen: lastAnchor,
             mainPanelFrame: lastMainFrame, hideMinimized: lastHideMinimized, region: lastRegion,
             singleWindow: lastSingleWindow)
    }

    /// 两扇窗口 frame 的差距（原点距离 + 尺寸差），配对用
    private static func distance(_ a: CGRect, _ b: CGRect) -> CGFloat {
        abs(a.minX - b.minX) + abs(a.minY - b.minY) + abs(a.width - b.width) + abs(a.height - b.height)
    }

    /// AppKit 窗口坐标（原点左下）→ CG 屏幕坐标（原点上左）
    private static func cgRect(_ r: NSRect) -> CGRect {
        let height = NSScreen.screens.map(\.frame.maxY).max() ?? NSScreen.main?.frame.height ?? 0
        return CGRect(x: r.minX, y: height - r.maxY, width: r.width, height: r.height)
    }

    // MARK: - 呈现

    /// - region: 多屏各屏一条时只列这块屏上的窗口（nil = 全部）
    func show(for entry: AppEntry,
              anchorInScreen: NSRect,
              mainPanelFrame: NSRect,
              hideMinimized: Bool,
              region: ScreenRegion? = nil,
              singleWindow: Bool = false) {
        token &+= 1
        let myToken = token

        lastEntry = entry
        lastAnchor = anchorInScreen
        lastMainFrame = mainPanelFrame
        lastHideMinimized = hideMinimized
        lastRegion = region
        lastSingleWindow = singleWindow

        currentPID = entry.pid
        model.appName = entry.name
        model.icon = entry.icon
        model.hint = ""
        model.media = PreviewMedia(bundleID: entry.appID)
        model.clearInteraction()
        model.generation &+= 1

        let everywhere = engine.windows(of: entry.pid)
        // 一扇都对不上（窗口刚挪过屏、快照还没跟上）就全列，别让悬停落空
        let here = region.map { r in everywhere.filter { r.contains($0.frame) } } ?? everywhere
        let all = here.isEmpty ? everywhere : here
        // 「只顯示已開啟的視窗」只在开着的窗口还够弹预览（≥ 2）时生效：
        // 否则一藏，最小化的窗口就再也没地方点回来（剩 1 扇不弹、0 扇更不弹）——
        // 这时照列最小化的，让卡片把它们放回来
        let open = all.filter { !$0.isMinimized }
        var windows = hideMinimized && open.count >= 2 ? open : all
        // 视窗按钮：只看这一扇（同 Vista 悬停单个按钮）。编号对不上（合成编号 / 快照没跟上）就挑位置最近的
        if let w = entry.window {
            let one = everywhere.first { $0.id == w.windowID }
                ?? everywhere.min { Self.distance($0.frame, w.frame) < Self.distance($1.frame, w.frame) }
            windows = one.map { [$0] } ?? []
        }
        currentWindows = windows

        // 先记一笔再分流：空列表 / 无权限也是有用的信号，不能只在成功路径打日志
        TTLog("preview \(entry.name) raw=\(all.count) shown=\(windows.count) "
              + "perm=\(ScreenCaptureEngine.hasPermission) "
              + "titles=\(all.map(\.title)) tabs=\(all.map { $0.tabs.map(\.title) })")

        // 预览只在「需要挑选」时才有意义：单窗口的 App 点标签本身就切过去了，
        // 再弹一张预览纯属打扰。例外是被最小化的窗口 —— 点图标把它收进去之后，
        // 预览卡片就是把它点回来的地方（Windows 任务栏同款），哪怕只有一个也要弹。
        // 其余窗口数 < 2 一律不弹（空态面板若还在屏上顺手收掉）。
        // 单扇的 App 按钮要不要弹是用户偏好，由调用方按清单传 singleWindow 进来。
        if model.media == .kaset {
            let title = everywhere.map(\.title).first { !$0.isEmpty && $0 != entry.name && !$0.hasPrefix("Kaset") }
            model.mediaFallbackTitle = title ?? ""
        }
        // 视窗按钮：单扇也弹（能排到这里说明预览模式已经放行，见 TabBarController.schedulePreview）。
        // 只剩一扇的 App 按钮弹不弹看 singleWindow（用户清单 / 所有按钮，PreviewPolicy.showsSingleWindow），
        // 不再按「是不是播放器」写死；播放器只决定一扇都没有时值不值得弹（播放条本身就有用）
        guard windows.count >= 2 || windows.contains(where: \.isMinimized)
                || (singleWindow && (!windows.isEmpty || model.media != nil))
                || (entry.window != nil && !windows.isEmpty) else {
            if panel.isVisible { hide() }
            TTLog("preview \(entry.name) → \(windows.count) 個視窗，不彈")
            return
        }

        // 先用缓存立刻铺满 —— 命中缓存时这里就是「零延迟」
        var items = windows.enumerated().map { idx, win in
            // 浏览器多设定档：标题里的「 - Google Chrome - 设定档」拆出来做成标签
            let profile = BrowserProfiles.windowProfile(title: win.title, appName: entry.name, bundleID: entry.appID)
            let title = profile?.page ?? win.title
            return PreviewItem(id: win.id,
                               index: idx,
                               title: title.isEmpty ? "視窗 \(idx + 1)" : title,
                               frame: win.frame,
                               isMinimized: win.isMinimized,
                               // 旧图先顶上（预热只保证 30 秒内），过期的下面再补抓换掉
                               image: engine.cached(win.id, maxAge: 0),
                               tabs: win.tabs,
                               profile: profile)
        }
        PreviewItem.numberProfiles(&items)
        model.items = items

        present(anchorInScreen: anchorInScreen, mainPanelFrame: mainPanelFrame)
        onShownChange?(entry.id)

        // 多窗口但没辅助功能权限时，点击只能把 App 拉到前台 —— 无法指定具体窗口，
        // 表现出来就是"点哪个都回到第一个窗口"。这里明说一句，别让用户以为是坏的。
        if windows.count > 1, !WindowBridge.isTrusted {
            model.hint = "開啟「輔助使用」權限後才能切到指定視窗"
        }

        guard ScreenCaptureEngine.hasPermission else {
            model.hint = "開啟「螢幕錄製」權限後可顯示視窗縮圖"
            ScreenCaptureEngine.requestPermissionIfNeeded()
            return
        }

        fetchMissingThumbnails(windows, token: myToken)
    }

    /// 缺图 / 图过期的卡片并行补抓，谁先回来先更新，不阻塞面板显示
    private func fetchMissingThumbnails(_ windows: [WindowInfo], token myToken: Int) {
        let size = PreviewLayout.thumbSize
        let engine = self.engine
        for (idx, win) in windows.enumerated() where engine.cached(win.id, maxAge: 4.0) == nil {
            Task { [weak self] in
                guard let image = await engine.capture(win.id, maxSize: size) else { return }
                guard let self, self.token == myToken else { return }
                guard self.model.items.indices.contains(idx),
                      self.model.items[idx].id == win.id else { return }
                self.model.items[idx].image = image.value
            }
        }
    }

    func hide() {
        guard panel.isVisible else { return }
        onShownChange?(nil)
        token &+= 1
        currentPID = nil
        currentWindows = []
        pendingPress = nil
        model.clearInteraction()
        // XP 版：直接收掉，不淡出（XP 的浮窗沒有過場）
        panel.orderOut(nil)
        panel.alphaValue = 1
    }

    /// 立刻收掉、不播动画（条被拆掉时用：淡出回调里 self 已经没了，面板会留在屏上）
    func close() {
        onShownChange?(nil)
        token &+= 1
        currentPID = nil
        currentWindows = []
        pendingPress = nil
        model.clearInteraction()
        panel.orderOut(nil)
        panel.alphaValue = 1
    }

    private func present(anchorInScreen: NSRect, mainPanelFrame: NSRect) {
        // 以主面板所在屏为准（NSScreen.main 跟着键盘焦点漂，多屏下会夹错边界）
        let screen = NSScreen.screens.first { $0.frame.intersects(mainPanelFrame) }
            ?? NSScreen.main ?? NSScreen.screens[0]
        // XP 版：尺寸含 XP 標題列與左右下藍邊（`XPPreviewView.size`）
        let size = XPPreviewView.size(for: model.items.count,
                                    hasOverflow: model.items.count > PreviewLayout.maxCards,
                                    hint: model.hint,
                                    titleRows: PreviewLayout.titleRows(Array(model.items.prefix(PreviewLayout.maxCards))),
                                    media: model.media != nil)
        let visible = screen.visibleFrame

        // 条在上半屏 → 主面板正下方；条停在底部（Dock）→ 主面板正上方
        let target = DockGeometry.popupFrame(size: size, anchorX: anchorInScreen.midX,
                                             alignLeft: false, barFrame: mainPanelFrame,
                                             visible: visible, gap: 8)

        // 内容自适应窗口大小（autoresizingMask 已设），所以先改内容再改窗口
        hosting?.frame = NSRect(origin: .zero, size: size)

        // XP 版：首次出现也直接定位上屏，不淡入、不滑出（XP 没有入场动画）
        panel.alphaValue = 1
        panel.setFrame(target, display: true)
        if !panel.isVisible { panel.orderFrontRegardless() }
        // 面板位置变了但卡片相对位置没变时 SwiftUI 不会再报一次：等这轮排版完补记一行
        DispatchQueue.main.async { [weak self] in self?.logFrames() }
    }

    // MARK: - 调试

    /// 命中区域一行：panel = 面板 AppKit 屏幕坐标（原点左下），其余是面板内 SwiftUI 坐标（原点左上）
    private var framesLine: String {
        func fmt(_ frames: [String: CGRect]) -> String {
            frames.sorted { $0.key < $1.key }
                .map { "\($0.key)=\(Int($0.value.minX)),\(Int($0.value.minY)),\(Int($0.value.width)),\(Int($0.value.height))" }
                .joined(separator: ";")
        }
        let f = panel.frame
        return "panel=\(Int(f.minX)),\(Int(f.minY)),\(Int(f.width)),\(Int(f.height)) "
            + "cards=\(fmt(cardFrames)) closes=\(fmt(closeFrames)) controls=\(fmt(controlFrames))"
    }

    /// 命中区域变了就记一行「preview frames …」（待滑鼠验收脚本据此算卡片 / 关闭钮的屏幕坐标）
    private func logFrames() {
        guard panel.isVisible else { return }
        TTLog("preview frames \(framesLine)")
    }

    /// `--xp-preview` 用：冻结交互态，指针轮询不再覆盖（被动截图时指针不在面板上）
    private var debugFrozen = false

    /// 调试：每隔 2.5 秒把交互态换成下一种（一般 → 卡片 hover → 卡片按下 → 关闭钮 hover → 关闭钮按下
    /// → 播放条，有的话），每换一次把状态名和各命中区域写进日志，脚本按日志时间截图
    func debugCycleStates() {
        debugFrozen = true
        let card = PreviewSpot(index: 0, onClose: false)
        let close = PreviewSpot(index: 0, onClose: true)
        var states: [(String, PreviewSpot?, PreviewSpot?)] = [
            ("idle", nil, nil),
            ("card-hover", card, nil),
            ("card-pressed", card, card),
            ("close-hover", close, nil),
            ("close-pressed", close, close),
        ]
        if model.media != nil {
            states.append(("media-hover", .media(.playPause), nil))
            states.append(("media-pressed", .media(.playPause), .media(.playPause)))
        }
        for (i, state) in states.enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0 + 2.5 * Double(i)) { [weak self] in
                guard let self else { return }
                self.model.hovered = state.1
                self.model.pressed = state.2
                TTLog("xp preview debug state=\(state.0) \(self.framesLine)")
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0 + 2.5 * Double(states.count)) {
            TTLog("xp preview debug done")
        }
    }
}
