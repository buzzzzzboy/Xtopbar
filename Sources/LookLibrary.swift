import Foundation

/// 存成好几套的东西怎么取名（长相、内容共用）
enum SavedNames {
    /// 没人用就照用；重复就在后面加序号：「平常」→「平常 2」→「平常 3」
    static func unique(_ name: String, among taken: [String]) -> String {
        guard taken.contains(name) else { return name }
        // 复制「平常 2」要得到「平常 3」，不是「平常 2 2」
        var base = name
        if let space = name.lastIndex(of: " "), Int(name[name.index(after: space)...]) != nil { base = String(name[..<space]) }
        var n = 2
        while taken.contains("\(base) \(n)") { n += 1 }
        return "\(base) \(n)"
    }

    /// 改名用：去掉头尾空白，空的 = 不改
    static func cleaned(_ name: String) -> String? {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? nil : name
    }
}

/// 存起来的每一套长相，和现在用的是哪一套。永远至少有一套
struct LookLibrary: Equatable {
    private(set) var looks: [Look]
    private(set) var currentID: UUID

    /// 读不到任何一套就用「平常」范本；存档里两套撞了 id，后面那套换新的
    init(looks: [Look], currentID: UUID?) {
        var seen: Set<UUID> = []
        self.looks = (looks.isEmpty ? [.make(.plain)] : looks).map { look in
            var look = look.normalized()
            if !seen.insert(look.id).inserted { look.id = UUID() }
            return look
        }
        self.currentID = self.looks.first { $0.id == currentID }?.id ?? self.looks[0].id
    }

    private var currentIndex: Int { index(currentID) ?? 0 }
    private func index(_ id: UUID) -> Int? { looks.firstIndex { $0.id == id } }

    var current: Look { looks[currentIndex] }

    mutating func update(_ body: (inout Look) -> Void) {
        var look = current
        body(&look)
        look.id = currentID
        looks[currentIndex] = look.normalized()
    }

    /// 依 id 换掉，不管是不是现在用的那套；那套已经不在了就不理
    mutating func replace(_ look: Look) {
        guard let i = index(look.id) else { return }
        looks[i] = look.normalized()
    }

    mutating func select(_ id: UUID) {
        if index(id) != nil { currentID = id }
    }

    mutating func duplicate(_ id: UUID) {
        guard let i = index(id) else { return }
        insert(looks[i], named: looks[i].name, at: i + 1)
    }

    /// 从范本新增 = 复制现在这套，再套上范本管的那些值：放了哪些元件、材质、停靠位置都跟着
    mutating func add(_ t: LookTemplate) {
        insert(current.applying(t), named: t.title, at: looks.count)
    }

    private mutating func insert(_ look: Look, named name: String, at index: Int) {
        var look = look
        look.id = UUID()
        look.name = SavedNames.unique(name, among: looks.map(\.name))
        looks.insert(look, at: index)
        currentID = look.id
    }

    mutating func remove(_ id: UUID) {
        guard looks.count > 1, let i = index(id) else { return }
        looks.remove(at: i)
        if currentID == id { currentID = looks[max(i - 1, 0)].id }
    }

    mutating func rename(_ id: UUID, _ name: String) {
        guard let i = index(id), let name = SavedNames.cleaned(name) else { return }
        looks[i].name = name
    }

    mutating func reset(_ id: UUID) {
        guard let i = index(id) else { return }
        looks[i] = looks[i].resetToTemplate()
    }

    /// 资料夹从所有内容里都消失了：每一套长相里对应的小工具和它的选项一起清掉
    mutating func pruneFolders(existing: Set<UUID>) {
        func isGone(_ kind: LookItem.Kind?) -> Bool { kind?.folderID.map { !existing.contains($0) } ?? false }
        for i in looks.indices {
            for item in looks[i].items where isGone(item.kind) {
                looks[i].items = LookEditing.remove(item.kind, from: looks[i].items)
            }
            looks[i].widgets = looks[i].widgets.filter { !isGone(LookItem.Kind(rawValue: $0.key)) }
        }
    }
}

/// 复原 / 重做。记的是整份清单加上现在选哪一套，所以删除、改名、换长相都能复原，也不会改错套
struct LookHistory: Equatable {
    private var past: [LookLibrary] = []
    private var future: [LookLibrary] = []
    private static let limit = 50

    var canUndo: Bool { !past.isEmpty }
    var canRedo: Bool { !future.isEmpty }

    /// - Parameter before: 改之前的样子
    mutating func record(_ before: LookLibrary) {
        past.append(before)
        if past.count > Self.limit { past.removeFirst() }
        future = []
    }

    mutating func undo(from now: LookLibrary) -> LookLibrary? {
        guard let previous = past.popLast() else { return nil }
        future.append(now)
        return previous
    }

    mutating func redo(from now: LookLibrary) -> LookLibrary? {
        guard let next = future.popLast() else { return nil }
        past.append(now)
        return next
    }

    mutating func clear() { (past, future) = ([], []) }
}
