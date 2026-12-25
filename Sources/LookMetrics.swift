import Foundation
import CoreGraphics

/// 长相 → 尺寸。工作列画面、估宽、设定页预览都读这一份，数字只写在这里。
/// 纯逻辑，不碰 AppKit；文字宽度由呼叫的人量好传进来
struct LookMetrics: Equatable {
    let look: Look
    /// 按内容撑高之后的条高（未缩放）：App 图标放不进设定的高度时用放得下的高度，设定值本身不变。
    /// 最大字级 17 需要 34，等于高度下限，不必另外算
    let barBaseHeight: CGFloat

    init(_ look: Look) {
        self.look = look
        let needed = look.apps.iconSize + (!look.apps.showNames && look.apps.showRunningDot ? 14 : 12)
        barBaseHeight = max(look.height, needed)
    }

    // MARK: 已缩放

    /// 缩放一个长度，对齐到半 pt（Retina 的一个像素）：非 100% 缩放时
    /// 长度带零头会让图标和文字落在半像素上，整条发糊
    func s(_ v: CGFloat) -> CGFloat { (v * look.scale * 2).rounded() / 2 }
    /// 缩放一个字号（同样取半 pt）
    func font(_ v: CGFloat) -> CGFloat { s(v) }

    /// 小工具里的字：`v` 是字级 12 时的大小，跟着那个元件的字级等比缩放
    func font(_ v: CGFloat, for kind: LookItem.Kind) -> CGFloat { font(v * look.options(for: kind).fontSize / 12) }
    /// 「精簡」小工具里的图案：`v` 是条高 58 时的大小，跟着条高等比缩放，不会把矮的条撑高
    func compact(_ v: CGFloat) -> CGFloat { s(v * barBaseHeight / 58) }

    var scale: CGFloat { look.scale }
    var barHeight: CGFloat { s(barBaseHeight) }
    /// 100% = 膠囊，和里面的玻璃药丸同心
    var cornerRadius: CGFloat { barHeight / 2 * look.cornerFraction }
    var gap: CGFloat { s(look.gap) }

    // MARK: 未缩放

    /// App 按钮区至少要留多宽：一颗只有图标的按钮（图标 + 12）+ 左右各 1 + 条的左右内距 24
    var minTabs: CGFloat { look.apps.iconSize + 12 + 2 + 24 }

    /// - Parameter idlePinned: 固定但没在执行：只画图标
    func appButton(text: CGFloat, idlePinned: Bool) -> CGFloat {
        guard look.apps.showNames, !idlePinned else { return look.apps.iconSize + 12 }
        return 18 + look.apps.iconSize + 6 + text
    }

    /// - Parameter profileTag: 浏览器设定档标签的宽，含它和标题的间距
    func windowButton(text: CGFloat, cap: CGFloat, profileTag: CGFloat) -> CGFloat {
        guard look.apps.showNames else { return look.apps.iconSize + 12 }
        return 18 + look.apps.iconSize + 6 + min(text + 1, cap) + (look.apps.showProfileTag ? profileTag : 0)
    }

    /// 视窗数圆圈：图标 18 时 12，图标 36 时 16
    var badgeSize: CGFloat { 12 + (look.apps.iconSize - 18) * 2 / 9 }

    /// 资料夹名称最宽
    static let folderNameCap: CGFloat = 120

    /// App 按钮区以外的元件多宽。一律估，不等 SwiftUI 量回来
    /// - Parameters:
    ///   - text: 那个元件的字按它的字级量出来的宽：歌名、资料夹名、时钟、薪水最长字串。nil = 按上限
    ///   - hasTrack: 正在播放有没有曲目。没有就缩成「播放器图标 + ▶」一小颗
    func widget(_ kind: LookItem.Kind, text: CGFloat?, hasTrack: Bool) -> CGFloat {
        let options = look.options(for: kind)
        switch kind {
        case .apps:
            return 0
        case .start, .search:
            return barBaseHeight
        case .nowPlaying:
            let inner = coverSize(hasTrack: hasTrack) + 6 + playIconSize
            if !hasTrack { return 16 + inner + (options.compact ? 0 : 4) }
            // 两端 ⏮⏭ 各半个条高 + 中间：左右内距 8+8、封面、间距、（歌名）、状态图标
            let title = options.compact ? 0 : min((text ?? .infinity).rounded(.up), options.titleCap) + 6
            return barBaseHeight + 16 + inner + title
        case .systemStats:
            // 两组「标签 + 100% + 迷你横条 24」；精简 = 两条竖条
            return options.compact ? (barBaseHeight * 0.8).rounded() : (150 * options.fontSize / 12).rounded()
        case .salary:
            if options.compact { return barBaseHeight }
            // 左右内距 8+8 + 图标 + 间距 6 + 金额
            return 16 + salaryIconSize + 6 + (text ?? 120).rounded(.up)
        case .clock:
            return 16 + (text ?? 120).rounded(.up)
        case .folder:
            if options.compact { return barBaseHeight }
            return 16 + folderIconSize + 6 + min((text ?? .infinity).rounded(.up), Self.folderNameCap)
        }
    }

    /// 正在播放的封面 / 播放器图标。精简时跟着条高缩：条高 58 时是 36 / 30
    func coverSize(hasTrack: Bool) -> CGFloat {
        guard look.options(for: .nowPlaying).compact else { return 18 }
        return ((hasTrack ? 36 : 30) * barBaseHeight / 58).rounded()
    }

    /// 正在播放的 ▶ / ⏸
    var playIconSize: CGFloat { (14 * look.options(for: .nowPlaying).fontSize / 12).rounded() }
    var salaryIconSize: CGFloat { (barBaseHeight * 0.5).rounded() }
    var folderIconSize: CGFloat { (barBaseHeight * 0.6).rounded() }
    /// 开始 / 搜索的图标最大画多大：再大就碰到圆的边
    var roundIconLimit: CGFloat { barBaseHeight * 0.7 }
}
