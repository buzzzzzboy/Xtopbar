import Foundation

// 「内容」：工作列和开始菜单里放了什么。和长相分开存、分开切换。纯逻辑，不碰 AppKit

/// 一个被固定的 App（任务栏 / 开始菜单各一份列表）。
///
/// 存路径是为了 App 没在运行时也能画图标、能启动；
/// 存名字是为了 App 被删掉之后设置里还能认出它是谁。
struct PinnedApp: Codable, Equatable, Identifiable {
    let bundleID: String
    let path: String
    let name: String

    var id: String { bundleID }
    var url: URL { URL(fileURLWithPath: path) }
}

/// 开始菜单里的一个文件夹：自己起名、自己往里放 App，和「已固定」各管各的
struct StartFolder: Codable, Equatable, Identifiable {
    var id = UUID()
    var name: String
    var apps: [PinnedApp] = []
}

struct ContentSet: Codable, Equatable, Identifiable {
    var id = UUID()
    var name: String
    var dockPins: [PinnedApp] = []
    var startPins: [PinnedApp] = []
    /// 已固定 App 和资料夹的混排顺序
    var startOrder: [String] = []
    var startFolders: [StartFolder] = []
    /// bundleID → 名字
    var hiddenApps: [String: String] = [:]

    init(name: String, dockPins: [PinnedApp] = [], startPins: [PinnedApp] = [], startOrder: [String] = [],
         startFolders: [StartFolder] = [], hiddenApps: [String: String] = [:]) {
        self.name = name
        self.dockPins = dockPins
        self.startPins = startPins
        self.startOrder = startOrder
        self.startFolders = startFolders
        self.hiddenApps = hiddenApps
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func list<T: Decodable>(_ key: CodingKeys) -> [T] {
            ((try? c.decode([Lossy<T>].self, forKey: key)) ?? []).compactMap(\.value)
        }
        id = c.value(.id, UUID())
        name = c.value(.name, "平常")
        dockPins = list(.dockPins)
        startPins = list(.startPins)
        startOrder = list(.startOrder)
        startFolders = list(.startFolders)
        hiddenApps = c.value(.hiddenApps, [:])
    }

    /// 删除前给使用者看的：里面有什么。工作列和开始菜单都固定的同一个 App 只算一次
    var deleteWarning: String {
        let pins = Set((dockPins + startPins).map(\.bundleID)).count
        let parts = [pins > 0 ? "\(pins) 個固定項" : nil, startFolders.isEmpty ? nil : "\(startFolders.count) 個資料夾"].compactMap { $0 }
        return parts.isEmpty ? "裡面是空的，無法復原。" : "裡面有 " + parts.joined(separator: "、") + "，無法復原。"
    }

    /// 只换掉五个内容栏位，名称和 id 不动
    func taking(_ other: ContentSet) -> ContentSet {
        var copy = other
        copy.id = id
        copy.name = name
        return copy
    }
}

/// 存起来的每一套内容，和现在用的是哪一套。永远至少有一套；取名、选取、删除的规则同 `LookLibrary`
struct ContentLibrary: Equatable {
    private(set) var sets: [ContentSet]
    private(set) var currentID: UUID

    /// - Parameter working: 旧 key 里那份（降版期间旧版也会改它），现在这套的内容以它为准
    init(sets: [ContentSet], currentID: UUID?, working: ContentSet) {
        guard !sets.isEmpty else {
            self.sets = [working]
            self.currentID = working.id
            return
        }
        var seen: Set<UUID> = []
        self.sets = sets.map { set in
            var set = set
            if !seen.insert(set.id).inserted { set.id = UUID() }
            return set
        }
        self.currentID = self.sets.first { $0.id == currentID }?.id ?? self.sets[0].id
        self.sets[currentIndex] = current.taking(working)
    }

    private var currentIndex: Int { index(currentID) ?? 0 }
    private func index(_ id: UUID) -> Int? { sets.firstIndex { $0.id == id } }

    var current: ContentSet { sets[currentIndex] }

    /// 所有内容的资料夹：还有哪一套用着，工作列上的资料夹小工具就留着
    var folderIDs: Set<UUID> { Set(sets.flatMap { $0.startFolders.map(\.id) }) }

    mutating func updateCurrent(_ body: (inout ContentSet) -> Void) {
        var set = current
        body(&set)
        set.id = currentID
        sets[currentIndex] = set
    }

    mutating func select(_ id: UUID) {
        if index(id) != nil { currentID = id }
    }

    /// 资料夹沿用同一个 id：「工作」「下班」可以各有一个版本的同一个资料夹，工作列上的小工具跟着现在这套走
    mutating func duplicate(_ id: UUID) {
        guard let i = index(id) else { return }
        insert(sets[i], at: i + 1)
    }

    mutating func addEmpty() { insert(ContentSet(name: "新內容"), at: sets.count) }

    private mutating func insert(_ set: ContentSet, at index: Int) {
        var set = set
        set.id = UUID()
        set.name = SavedNames.unique(set.name, among: sets.map(\.name))
        sets.insert(set, at: index)
        currentID = set.id
    }

    mutating func remove(_ id: UUID) {
        guard sets.count > 1, let i = index(id) else { return }
        sets.remove(at: i)
        if currentID == id { currentID = sets[max(i - 1, 0)].id }
    }

    mutating func rename(_ id: UUID, _ name: String) {
        guard let i = index(id), let name = SavedNames.cleaned(name) else { return }
        sets[i].name = name
    }
}
