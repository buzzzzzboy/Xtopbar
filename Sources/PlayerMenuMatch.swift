import Foundation

/// 播放控制要按的动作
enum PlayerMenuAction: String {
    case playPause, next, previous
}

/// 播放器选单列里的一项（只留辨认要用的快捷键资料，从 AX 读出来）
struct PlayerMenuItem: Equatable {
    /// kAXMenuItemCmdVirtualKey：方向键、空白键这类没有字元的键
    var virtualKey: Int?
    /// kAXMenuItemCmdChar
    var cmdChar: String?
    /// kAXMenuItemCmdModifiers：0 = 只有 ⌘；1 ⇧、2 ⌥、4 ⌃ 叠加；8 = 不含 ⌘
    var modifiers: Int
}

/// 在播放器的选单列里找「播放 / 下一首 / 上一首」（纯逻辑，`scripts/test-widgets.sh` 能单独编译测）。
///
/// **靠快捷键认，不靠标题**：标题跟着系统语言走（Spotify 繁中把下一首翻成「下一步」），
/// 快捷键不会。实测 Spotify 和 Apple Music 都是 ⌘→ 下一首、⌘← 上一首，
/// 所以「同时有 ⌘→ 和 ⌘← 的选单」就是播放选单。要只认纯 ⌘（mods 0）：
/// Spotify「檢視」选单的返回 / 前进是 ⌥⌘←→，⇧⌘←→ 是快转 / 倒转。
///
/// 播放 / 暂停：Apple Music 是空白键无修饰键（mods 8，「智選推薦隨機播放」是 ⌥空白键，要避开）；
/// Spotify 的「播放」没有快捷键，退而取播放选单第一项（两家第一项都是它）
enum PlayerMenuMatch {
    struct Location: Equatable {
        var menu: Int
        var item: Int
    }

    static let leftArrow = 123
    static let rightArrow = 124
    static let space = 49

    static func locate(_ action: PlayerMenuAction, in menus: [[PlayerMenuItem]]) -> Location? {
        func index(in items: [PlayerMenuItem], key: Int, modifiers: Int) -> Int? {
            items.firstIndex { $0.virtualKey == key && $0.modifiers == modifiers }
        }
        for (m, items) in menus.enumerated() {
            guard let next = index(in: items, key: rightArrow, modifiers: 0),
                  let previous = index(in: items, key: leftArrow, modifiers: 0) else { continue }
            switch action {
            case .next:     return Location(menu: m, item: next)
            case .previous: return Location(menu: m, item: previous)
            case .playPause:
                let item = index(in: items, key: space, modifiers: 8) ?? 0
                return items.isEmpty ? nil : Location(menu: m, item: item)
            }
        }
        return nil
    }
}
