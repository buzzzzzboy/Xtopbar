import Foundation

/// 视窗预览模式（纯逻辑，不碰 AppKit，`scripts/test-widgets.sh` 能单独编译测）。
///
/// 为什么默认「只在合并按钮上」：一个窗口一个按钮时，点下去本来就切到那扇，
/// 悬停再弹它自己的缩图等于重复一次，只会挡视线。真正要预览的是「一格底下好几扇、要挑」。
/// 例外：
/// - 播放器（Spotify / Apple Music / Kaset）：弹出来是为了播放条，不是为了挑窗口
/// - 默认浏览器：卡片上列着这扇窗口的分页，点了能直接跳分页
enum PreviewMode: String, CaseIterable, Identifiable {
    case off
    case mergedOnly
    case all

    var id: String { rawValue }

    var title: String {
        switch self {
        case .off:        return "關閉"
        case .mergedOnly: return "只在合併按鈕上"
        case .all:        return "所有按鈕"
        }
    }

    var subtitle: String {
        switch self {
        case .off:        return "懸停不彈預覽；點合併按鈕仍會跳出視窗清單。"
        case .mergedOnly: return "一格裡有好幾扇視窗時才彈。單一視窗的按鈕不彈，但播放器（Spotify、Apple Music、Kaset）和預設瀏覽器照彈。"
        case .all:        return "每個按鈕懸停都彈，單一視窗的按鈕也彈這一扇的縮圖。"
        }
    }
}

enum PreviewPolicy {
    /// 悬停这个按钮时要不要排预览。合并按钮 / App 按钮放行后，弹不弹仍由
    /// `PreviewController.show` 自己的规则定（≥ 2 扇、有最小化的、播放器）
    static func showsOnHover(mode: PreviewMode, isWindowButton: Bool,
                             isMediaApp: Bool, isDefaultBrowser: Bool) -> Bool {
        switch mode {
        case .off:        return false
        case .all:        return true
        case .mergedOnly: return !isWindowButton || isMediaApp || isDefaultBrowser
        }
    }

    /// 悬停被模式挡掉的按钮时，要不要把正开着的预览收起：开着的是别的按钮的就收 ——
    /// 否则从合并按钮 A 滑到单窗口按钮 B，A 的预览一直挂着，点 B 之后的刷新还会把 B 的单扇预览弹出来。
    /// 开着的就是这个按钮自己的（「關閉」模式下点合并按钮开的，指针又回到它上面）不收
    static func dismissesOnHover(allowed: Bool, hoveredID: String, shownID: String?) -> Bool {
        guard !allowed, let shownID else { return false }
        return shownID != hoveredID
    }

    /// 读偏好：存过新值就用；没存过（或存了认不得的，比如降版再升版）就从旧开关
    /// `previewEnabled` 搬 —— 开着的升级后行为不变（所有按钮），关着的还是关；都没有才用新默认
    static func resolvedMode(stored: String?, legacyEnabled: Bool?) -> PreviewMode {
        if let stored, let mode = PreviewMode(rawValue: stored) { return mode }
        if let legacyEnabled { return legacyEnabled ? .all : .off }
        return .mergedOnly
    }
}
