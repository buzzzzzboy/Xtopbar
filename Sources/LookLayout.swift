import Foundation
import CoreGraphics

/// 一块玻璃：由左到右放了哪些元件（只含此刻画得出来的）
struct LookPiece: Equatable {
    var kinds: [LookItem.Kind]
    /// App 按钮区在这一块里
    var hasApps: Bool

    /// 画面上认这一块用：App 按钮区那块永远是同一块，旁边的元件来来去去不重建
    var id: LookItem.Kind { hasApps ? .apps : kinds[0] }
}

/// 一排元件怎么分块、把手放哪、放不下时收谁。纯逻辑，不碰 AppKit
enum LookLayout {

    /// 先依连接分块，再滤掉看不见的：反过来做的话，一块的第一个藏起来时，后面的会黏到前一块去。
    /// - Parameter hasTabs: 没有任何 App 要显示时不画 App 按钮区，原本和它连在一起的元件各自独立成一块
    static func pieces(_ items: [LookItem], isVisible: (LookItem.Kind) -> Bool, hasTabs: Bool) -> [LookPiece] {
        var joined: [[LookItem.Kind]] = []
        for item in items {
            if item.joinsPrevious, !joined.isEmpty { joined[joined.count - 1].append(item.kind) }
            else { joined.append([item.kind]) }
        }
        return joined.flatMap { kinds -> [LookPiece] in
            let hasApps = kinds.contains(.apps)
            let visible = kinds.filter { $0 == .apps ? hasTabs : isVisible($0) }
            guard !visible.isEmpty else { return [] }
            if hasApps && !hasTabs { return visible.map { LookPiece(kinds: [$0], hasApps: false) } }
            return [LookPiece(kinds: visible, hasApps: hasApps)]
        }
    }

    enum HandleSide { case left, right }

    /// 调大小的把手是 App 按钮区那块左边的缝；它排在最左边时改用右边的缝；两边都没东西就没有把手
    static func handleSide(_ pieces: [LookPiece]) -> HandleSide? {
        guard let index = pieces.firstIndex(where: \.hasApps) else { return nil }
        if index > 0 { return .left }
        return pieces.count > 1 ? .right : nil
    }

    /// App 按钮以外的总宽：各元件 + 块与块之间的缝
    static func fixedWidth(_ pieces: [LookPiece], gap: CGFloat, width: (LookItem.Kind) -> CGFloat) -> CGFloat {
        let items = pieces.flatMap(\.kinds).filter { $0 != .apps }.reduce(0) { $0 + width($1) }
        return items + gap * CGFloat(max(pieces.count - 1, 0))
    }

    /// 元件加起来宽到 App 按钮区连一个按钮都放不下：从最右边的小工具开始暂时收起，直到放得下。
    /// App 按钮区、开始钮、搜索钮不会被收
    static func dropped(_ items: [LookItem], isVisible: (LookItem.Kind) -> Bool, hasTabs: Bool, gap: CGFloat,
                        minTabs: CGFloat, maxWidth: CGFloat, width: (LookItem.Kind) -> CGFloat) -> Set<LookItem.Kind> {
        var dropped: Set<LookItem.Kind> = []
        var candidates = items.map(\.kind).filter { $0.isWidget && isVisible($0) }
        func fits() -> Bool {
            let shown = pieces(items, isVisible: { isVisible($0) && !dropped.contains($0) }, hasTabs: hasTabs)
            return fixedWidth(shown, gap: gap, width: width) + (hasTabs ? minTabs : 0) <= maxWidth
        }
        while !fits(), let last = candidates.popLast() { dropped.insert(last) }
        return dropped
    }
}

/// 改排列的规则：App 按钮区不能移除、每种元件最多一个、第一个元件不能连左边
enum LookEditing {

    /// - Parameter index: 移完之后的位置。移进一块的中间就加入那一块，其余情况自成一块
    static func move(_ kind: LookItem.Kind, to index: Int, in items: [LookItem]) -> [LookItem] {
        guard let from = items.firstIndex(where: { $0.kind == kind }) else { return items }
        let to = min(max(index, 0), items.count - 1)
        guard to != from else { return items }
        var copy = detached(kind, from: items)
        let joins = to > 0 && copy.indices.contains(to) && copy[to].joinsPrevious
        copy.insert(LookItem(kind: kind, joinsPrevious: joins), at: to)
        return copy
    }

    static func remove(_ kind: LookItem.Kind, from items: [LookItem]) -> [LookItem] {
        kind == .apps ? items : detached(kind, from: items)
    }

    static func add(_ kind: LookItem.Kind, to items: [LookItem]) -> [LookItem] {
        items.contains { $0.kind == kind } ? items : items + [LookItem(kind: kind)]
    }

    static func setJoined(_ kind: LookItem.Kind, _ on: Bool, in items: [LookItem]) -> [LookItem] {
        guard let index = items.firstIndex(where: { $0.kind == kind }), index > 0 else { return items }
        var copy = items
        copy[index].joinsPrevious = on
        return copy
    }

    /// 拖到 x 时该插在第几个：排在左边的中心点有几个，就是第几个
    static func dropIndex(x: CGFloat, otherCenters: [CGFloat]) -> Int { otherCenters.filter { $0 < x }.count }

    /// 拿掉一个：它是那一块的第一个时，后面那个变成新的第一个（不连）
    private static func detached(_ kind: LookItem.Kind, from items: [LookItem]) -> [LookItem] {
        guard let index = items.firstIndex(where: { $0.kind == kind }) else { return items }
        var copy = items
        let removed = copy.remove(at: index)
        if !removed.joinsPrevious, copy.indices.contains(index) { copy[index].joinsPrevious = false }
        return copy
    }
}

/// 什么变了会影响小工具的宽度 / 显示
enum WidgetChange {
    case nowPlaying, folders, salary
    /// 系统的语言或 12 / 24 小时制
    case clock

    /// 长相里没有对应的小工具就不必重排：没放的人换歌、改资料夹名都不该动到条
    func affects(_ look: Look) -> Bool {
        look.items.contains { item in
            switch self {
            case .nowPlaying: return item.kind == .nowPlaying
            case .folders:    return item.kind.folderID != nil
            case .salary:     return item.kind == .salary
            case .clock:      return item.kind == .clock
            }
        }
    }
}
