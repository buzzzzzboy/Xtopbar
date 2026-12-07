import Foundation

/// 视窗预览模式（纯逻辑，不碰 AppKit，`scripts/test-widgets.sh` 能单独编译测）。
///
/// 为什么默认「只在合并按钮上」：一个窗口一个按钮时，点下去本来就切到那扇，
/// 悬停再弹它自己的缩图等于重复一次，只会挡视线。真正要预览的是「一格底下好几扇、要挑」。
/// 哪些 App 单窗口也要弹，是个人偏好（有人要播放条，有人要看浏览器缩图），所以不写死名单，
/// 由用户的「單一視窗也顯示預覽」清单决定（DEV_PRINCIPLES §2「偏好做成設定，不做成特例」）。
/// v2.17.0 曾经写死过「播放器 + 默认浏览器」，从那版升级的人用 `upgradeSeedIDs` 预填，行为不变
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
        case .mergedOnly: return "一格裡有好幾扇視窗時才彈；單一視窗的按鈕不彈，加進下面例外清單的 App 除外。"
        case .all:        return "每個按鈕懸停都彈，單一視窗的按鈕也彈這一扇的縮圖。"
        }
    }
}

enum PreviewPolicy {
    /// 悬停这个按钮时要不要排预览。合并按钮 / App 按钮放行后，弹不弹仍由
    /// `PreviewController.show` 自己的规则定（≥ 2 扇、有最小化的、播放器）
    /// - isListed: 这个 App 在「單一視窗也顯示預覽」清单里（只在 mergedOnly 时起作用）
    static func showsOnHover(mode: PreviewMode, isWindowButton: Bool, isListed: Bool) -> Bool {
        switch mode {
        case .off:        return false
        case .all:        return true
        case .mergedOnly: return !isWindowButton || isListed
        }
    }

    /// 只剩一扇窗口的按钮（不管是视窗按钮还是依 App 合并的 App 按钮）弹不弹 ——
    /// PreviewController.show 用。以前这里看「是不是播放器」，那是按 bundle id 写死的偏好，改成跟清单走
    static func showsSingleWindow(mode: PreviewMode, isListed: Bool) -> Bool {
        switch mode {
        case .off:        return false
        case .all:        return true
        case .mergedOnly: return isListed
        }
    }

    /// v2.17.0 写死的例外（播放器 + 默认浏览器）。只用来给从那版升级的人预填清单，不参与判断
    private static let v217Exceptions = ["com.spotify.client", "com.apple.Music",
                                         "com.sertacozercan.Kaset", "com.sertacozercan.KasetPlus"]

    /// 启动时定出清单：要预填就预填（名字查不到 = 没装，不收），否则用存着的，没存过就是空。
    /// 永远回非 nil —— 调用方每次启动都要把它写回去，清单 key 才能当「这版跑过了」的记号；
    /// 否则 previewMode 每次启动都会写，新安装第二次启动就被误认成 v2.17.0 升级而预填。
    /// 默认浏览器用闭包，只在真要预填时才去问 LaunchServices
    static func loadSingleWindowApps(stored: [String: String]?, hasModeKey: Bool,
                                     defaultBrowserID: () -> String?,
                                     name: (String) -> String?) -> [String: String] {
        guard stored == nil, hasModeKey,
              let ids = upgradeSeedIDs(hasModeKey: hasModeKey, hasListKey: false,
                                       defaultBrowserID: defaultBrowserID()) else {
            return stored ?? [:]
        }
        var seeded: [String: String] = [:]
        for id in ids { if let n = name(id) { seeded[id] = n } }
        return seeded
    }

    /// 要不要预填清单：跑过 v2.17.0（previewMode 写过）而清单 key 从没写过 → 回当时的例外名单；
    /// 否则 nil。清单 key 一旦存在（哪怕用户删到空）就再也不预填
    static func upgradeSeedIDs(hasModeKey: Bool, hasListKey: Bool, defaultBrowserID: String?) -> [String]? {
        guard hasModeKey, !hasListKey else { return nil }
        var ids = v217Exceptions
        if let browser = defaultBrowserID, !ids.contains(browser) { ids.append(browser) }
        return ids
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

/// 背景预热（条一出现 / 常驻时定期补图）的节流闸门。纯逻辑，所有萤幕的条共用一个
///（放在 `ScreenCaptureEngine.shared`）。
///
/// 为什么要闸：每抓一张缩图、每枚举一次窗口，系统的 replayd 都要去问 tccd 一次权限。
/// 以前每条每 3 秒预热一轮、把 3 秒前的图全重抓，两块萤幕实测 1 分钟替 Xtopbar 问了 600 多次，
/// 系统层 tccd 撑到「Too many open files」，验不了签名就当没授权，弹出「Xtopbar 想要录制萤幕」——
/// 设定里明明勾着。预热是投机的，悬停时 `PreviewController` 会先显示旧图、再补抓过期的
struct WarmupGate {
    /// 两次预热至少隔这么久（不管几条、谁叫的）
    static let interval: TimeInterval = 10
    /// 预热只补没图或比这旧的；要比 `interval` 长，相邻两轮才不会把同一批图又全抓一遍
    static let prewarmFreshFor: TimeInterval = 30

    private var last: Date?

    /// 放行就记下时间；被挡的那次不重新计时
    mutating func admit(now: Date) -> Bool {
        if let last, now.timeIntervalSince(last) < Self.interval { return false }
        last = now
        return true
    }
}
