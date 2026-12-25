import Foundation

// v2.19.1 以前的外观设定 → 长相。旧的小工具型别只留着解码

/// 槽位是固定的六个（见设计文档）：
/// `[1] (开始) [2] (搜索) [3] ┃把手┃ [ [4] 标签… [5] ] [6]`
enum TaskbarWidgetSlot: String, Codable, CaseIterable, Identifiable {
    case beforeStart, afterStart, beforeBar, barLeading, barTrailing, afterBar

    var id: String { rawValue }

    var title: String {
        switch self {
        case .beforeStart: return "開始按鈕左邊"
        case .afterStart:  return "開始與搜尋之間"
        case .beforeBar:   return "搜尋右邊"
        case .barLeading:  return "工作列開頭"
        case .barTrailing: return "工作列結尾"
        case .afterBar:    return "工作列右邊"
        }
    }
}

struct TaskbarWidget: Codable, Identifiable, Equatable {
    enum Kind: Codable, Equatable {
        case nowPlaying, systemStats
        /// 薪水累积器（设定在 `Preferences.salary`）
        case salary
        /// 指向开始菜单的 `StartFolder.id`
        case folder(UUID)
    }

    var id = UUID()
    var kind: Kind
    var slot: TaskbarWidgetSlot

    /// 窗口层命中测试的保留 id（同 `AppCatalog.startButtonID`）
    var hitID: String { "__widget__\(id.uuidString)" }
    /// 正在播放两端的上一首 / 下一首
    var prevHitID: String { hitID + "__prev" }
    var nextHitID: String { hitID + "__next" }
}

/// 第一次启动新版时读到的旧设定
struct LegacyLook {
    var edge: DockEdge
    var scale: Double
    var glassStyle: GlassStyle
    var idleOpacity: Double
    var grouping: TaskbarGrouping
    var iconOnly: Bool
    var showStart: Bool
    var showSearch: Bool
    var widgets: [TaskbarWidget]
}

enum LookMigration {
    /// 现有设定组成「平常」，另外用「从范本新增」的规则放进「精簡」「大圖示」。
    /// 开着「只顯示圖示」的人，「平常」用大图标范本的数值，还原也还原成大图标
    static func library(from old: LegacyLook) -> LookLibrary {
        var look = Look.make(old.iconOnly ? .largeIcons : .plain, name: LookTemplate.plain.title)
        look.edge = old.edge
        look.scale = old.scale
        look.glassStyle = old.glassStyle
        look.idleOpacity = old.idleOpacity
        look.apps.grouping = old.grouping
        look.items = items(from: old)
        var library = LookLibrary(looks: [look], currentID: look.id)
        library.add(.compact)
        library.select(look.id)
        library.add(.largeIcons)
        library.select(look.id)
        return library
    }

    /// 六个固定槽位摊平成一排；条内两端的和 App 按钮连成一块
    private static func items(from old: LegacyLook) -> [LookItem] {
        func slot(_ slot: TaskbarWidgetSlot) -> [LookItem.Kind] {
            old.widgets.filter { $0.slot == slot }.map { widget in
                switch widget.kind {
                case .nowPlaying: return .nowPlaying
                case .systemStats: return .systemStats
                case .salary: return .salary
                case .folder(let id): return .folder(id)
                }
            }
        }
        let bar = slot(.barLeading) + [.apps] + slot(.barTrailing)
        let left = slot(.beforeStart) + (old.showStart ? [.start] : []) + slot(.afterStart)
            + (old.showSearch ? [.search] : []) + slot(.beforeBar)
        return left.map { LookItem(kind: $0) }
            + bar.enumerated().map { LookItem(kind: $1, joinsPrevious: $0 > 0) }
            + slot(.afterBar).map { LookItem(kind: $0) }
    }
}
