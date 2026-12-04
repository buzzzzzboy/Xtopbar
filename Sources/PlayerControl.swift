import AppKit

/// 对「指定的」播放器送播放控制：用辅助功能按它选单列里的播放 / 下一首 / 上一首。
///
/// 为什么不只送媒体键：媒体键由系统转给「正在播放」的 App，浏览器放过影片就会被它抢走，
/// 条上显示 Spotify、按下去却控制浏览器。按选单项目是直接对那个 App 下指令，
/// 实测 Spotify 在背景时也立刻生效、不抢前景。
/// 不用 Apple Event：「自动化」授权在 macOS 27 上卡住不弹框（见 NowPlaying.swift 文件头）。
///
/// 兜底（媒体键）只在「这条路走不通」时用：没有辅助功能授权、或选单列里认不出播放选单。
/// 认出来了但按下失败就只记日志 —— 退回媒体键很可能又控制到浏览器，正是要修的问题。
/// 不看项目的 enabled：Apple Music 的项目要等选单打开才验证，背景读到的停用状态不可信，
/// 按到真的停用项目也只是没反应
@MainActor
enum PlayerControl {
    /// 按 bundle ID 找播放器；没在跑就什么都不做（送媒体键会被别的 App 接走）
    static func send(_ action: PlayerMenuAction, toBundleID bundleID: String) {
        guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first else {
            TTLog("playerControl \(action.rawValue) \(bundleID) 没在跑，略过")
            return
        }
        send(action, toPID: app.processIdentifier)
    }

    static func send(_ action: PlayerMenuAction, toPID pid: pid_t) {
        guard AXIsProcessTrusted() else {
            TTLog("playerControl \(action.rawValue) 没有辅助功能授权，退回媒体键")
            return MediaKey.post(action.mediaKey)
        }
        let app = AXUIElementCreateApplication(pid)
        // 播放器卡住时 AX 默认要等好几秒，这里在主线程上，别让它拖住整条工作列
        AXUIElementSetMessagingTimeout(app, 0.5)

        let menus = playbackCandidates(app)
        guard let loc = PlayerMenuMatch.locate(action, in: menus.map { $0.map(\.item) }) else {
            TTLog("playerControl \(action.rawValue) pid=\(pid) 认不出播放选单，退回媒体键")
            return MediaKey.post(action.mediaKey)
        }
        let element = menus[loc.menu][loc.item].element
        let result = AXUIElementPerformAction(element, kAXPressAction as CFString)
        TTLog("playerControl \(action.rawValue) pid=\(pid) press \(title(element) ?? "?") → \(result.rawValue)")
    }

    // MARK: - AX

    /// 选单列每个顶层选单的项目（跳过苹果选单）
    private static func playbackCandidates(_ app: AXUIElement) -> [[(element: AXUIElement, item: PlayerMenuItem)]] {
        var barValue: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXMenuBarAttribute as CFString, &barValue) == .success,
              let bar = barValue, CFGetTypeID(bar) == AXUIElementGetTypeID() else { return [] }
        return children(bar as! AXUIElement).dropFirst().map { top in
            (children(top).first.map(children) ?? []).map { ($0, item($0)) }
        }
    }

    private static func item(_ element: AXUIElement) -> PlayerMenuItem {
        PlayerMenuItem(
            virtualKey: number(element, kAXMenuItemCmdVirtualKeyAttribute),
            cmdChar: value(element, kAXMenuItemCmdCharAttribute) as? String,
            modifiers: number(element, kAXMenuItemCmdModifiersAttribute) ?? 0)
    }

    private static func children(_ element: AXUIElement) -> [AXUIElement] {
        value(element, kAXChildrenAttribute) as? [AXUIElement] ?? []
    }

    private static func title(_ element: AXUIElement) -> String? {
        value(element, kAXTitleAttribute) as? String
    }

    private static func number(_ element: AXUIElement, _ attribute: String) -> Int? {
        (value(element, attribute) as? NSNumber)?.intValue
    }

    private static func value(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
        var v: CFTypeRef?
        AXUIElementCopyAttributeValue(element, attribute as CFString, &v)
        return v
    }
}

extension PlayerMenuAction {
    var mediaKey: MediaKey {
        switch self {
        case .playPause: return .play
        case .next:      return .next
        case .previous:  return .previous
        }
    }
}
