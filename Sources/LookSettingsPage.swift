import SwiftUI
import AppKit

extension LookItem.Kind {
    /// 元件盒、选项标题、预览说明里的名字
    @MainActor var title: String {
        switch self {
        case .apps:        return "App 按鈕"
        case .start:       return "開始鈕"
        case .search:      return "搜尋鈕"
        case .nowPlaying:  return "正在播放"
        case .systemStats: return "CPU 與記憶體"
        case .salary:      return "薪水累積器"
        case .clock:       return "時鐘"
        case .folder(let id):
            return "資料夾：" + (Preferences.shared.folder(id).map { $0.name.isEmpty ? "未命名" : $0.name } ?? "未命名")
        }
    }

    var symbol: String {
        switch self {
        case .apps:        return "app.dashed"
        case .start:       return "square.grid.2x2"
        case .search:      return "magnifyingglass"
        case .nowPlaying:  return "music.note"
        case .systemStats: return "cpu"
        case .salary:      return "dollarsign.circle"
        case .clock:       return "clock"
        case .folder:      return "folder"
        }
    }
}

/// 设定 →「長相」：选一套、放哪些元件、每个元件和整条的选项。改了立刻生效并存进现在这套
struct LookSettingsPage: View {
    @ObservedObject var prefs: Preferences
    /// 下面显示哪个元件的选项
    @Binding var selection: LookItem.Kind

    /// 窗口关掉后这一页还留着（下次打开停在同一页），预览要跟着窗口拆掉
    @ObservedObject private var settings = SettingsWindowController.shared
    @State private var renaming: UUID?
    @State private var keyMonitor: Any?

    /// 选着的那个被移除、复原或换套之后不在了：退回 App 按钮
    private var kind: LookItem.Kind { prefs.look.contains(selection) ? selection : .apps }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    names
                    Spacer(minLength: 8)
                    Button { prefs.undoLooks() } label: { Label("復原", systemImage: "arrow.uturn.backward") }
                        .disabled(!prefs.lookHistory.canUndo)
                        .help("復原（⌘Z）")
                    Button { prefs.redoLooks() } label: { Label("重做", systemImage: "arrow.uturn.forward") }
                        .disabled(!prefs.lookHistory.canRedo)
                        .help("重做（⇧⌘Z）")
                }
                if settings.isOpen {
                    LookPreview(prefs: prefs, selection: Binding(get: { kind }, set: { selection = $0 }))
                        // 拖出去的小标签要盖在下面的选项上
                        .zIndex(1)
                }
                elementBox
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .zIndex(1)

            HStack(alignment: .top, spacing: 0) {
                Form { LookOptionForms(kind: kind, prefs: prefs) }
                Form { WholeBarForm(prefs: prefs) }
            }
            .formStyle(.grouped)
            .toggleStyle(.switch)
        }
        .onAppear(perform: watchUndoKeys)
        // 滑杆、开关不会把焦点从月薪那种栏位抢走：改了长相就放开，接着按 ⌘Z 才是复原刚改的长相
        .onChange(of: prefs.lookHistory) { settings.endTextEditing() }
        .onDisappear {
            if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
            keyMonitor = nil
            LiveLook.shared.commit()
        }
    }

    // MARK: - 名称列

    private var names: some View {
        SavedSetBar(entries: prefs.lookLibrary.looks.map { .init(id: $0.id, name: $0.name) },
                    currentID: prefs.lookLibrary.currentID, renaming: $renaming,
                    select: { id in prefs.editLooks { $0.select(id) } },
                    rename: { id, name in prefs.editLooks { $0.rename(id, name) } },
                    duplicate: { id in create { $0.duplicate(id) } },
                    remove: { id in prefs.editLooks { $0.remove(id) } }) {
            Button("複製目前的") { create { $0.duplicate($0.currentID) } }
            Section("從範本新增") {
                ForEach(LookTemplate.allCases) { template in
                    Button(template.title) { create { $0.add(template) } }
                }
            }
        } extra: { id in
            Button("還原成範本的樣子") { prefs.editLooks { $0.reset(id) } }
                .disabled(prefs.lookLibrary.looks.first { $0.id == id }?.template == nil)
        }
    }

    /// 新的一套会自动选取，名字直接进入修改
    private func create(_ body: (inout LookLibrary) -> Void) {
        prefs.editLooks(body)
        renaming = prefs.lookLibrary.currentID
    }

    // MARK: - 元件盒

    /// 还没放上去的元件，点一下加到最右边
    private var elementBox: some View {
        let kinds: [LookItem.Kind] = [.start, .search, .nowPlaying, .systemStats, .salary, .clock]
        let look = prefs.look
        let folders = prefs.startFolders.filter { !look.contains(.folder($0.id)) }
        return HStack(spacing: 6) {
            Text("加入元件")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            ForEach(kinds.filter { !look.contains($0) }) { kind in
                Button { add(kind) } label: { Label(kind.title, systemImage: kind.symbol) }
            }
            Menu {
                ForEach(folders) { folder in
                    Button(folder.name.isEmpty ? "未命名" : folder.name) { add(.folder(folder.id)) }
                }
                if folders.isEmpty {
                    Text(prefs.startFolders.isEmpty ? "開始選單裡還沒有資料夾" : "資料夾都放上去了")
                }
            } label: { Label("資料夾", systemImage: "folder") }
                .fixedSize()
        }
        .buttonBorderShape(.capsule)
        .controlSize(.small)
    }

    private func add(_ kind: LookItem.Kind) {
        prefs.editLook { $0.items = LookEditing.add(kind, to: $0.items) }
        selection = kind
    }

    // MARK: - ⌘Z

    /// 这个 App 没有主菜单，⌘Z 要自己接。正在打字时复原的是文字，不是长相
    private func watchUndoKeys() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard let redo = Self.undoKey(event) else { return event }
            let number = event.windowNumber
            let handled = MainActor.assumeIsolated { Self.undo(redo: redo, inWindow: number) }
            return handled ? nil : event
        }
    }

    /// ⌘Z → false，⇧⌘Z → true（重做），其他按键 → nil
    nonisolated static func undoKey(_ event: NSEvent) -> Bool? {
        let flags = event.modifierFlags.intersection([.command, .shift, .option, .control])
        // 不看 `charactersIgnoringModifiers`：输入法是注音时那里是「ㄈ」
        guard event.characters?.lowercased() == "z", flags == .command || flags == [.command, .shift] else { return nil }
        return flags.contains(.shift)
    }

    /// - Returns: false = 不是设定窗口的按键，照常往下传
    private static func undo(redo: Bool, inWindow number: Int) -> Bool {
        guard let window = NSApp.window(withWindowNumber: number), SettingsWindowController.shared.owns(window)
        else { return false }
        if let text = window.firstResponder as? NSText {
            redo ? text.undoManager?.redo() : text.undoManager?.undo()
        } else {
            redo ? Preferences.shared.redoLooks() : Preferences.shared.undoLooks()
        }
        return true
    }
}

extension LookItem.Kind: Identifiable {
    var id: String { rawValue }
}
