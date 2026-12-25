import SwiftUI

/// 一排名称：每套一颗，现在用的打勾；右键改名、复制、删除，最后的「＋」新增。长相页和内容页共用
struct SavedSetBar<Add: View, Extra: View>: View {
    struct Entry: Identifiable, Equatable {
        let id: UUID
        let name: String
    }

    let entries: [Entry]
    let currentID: UUID
    /// 正在改名的那套。新增之后由呼叫的人设成新的那套，直接打字就能改
    @Binding var renaming: UUID?
    let select: (UUID) -> Void
    let rename: (UUID, String) -> Void
    let duplicate: (UUID) -> Void
    let remove: (UUID) -> Void
    /// 「＋」菜单的内容
    @ViewBuilder let add: () -> Add
    /// 右键菜单最后多出来的项目
    @ViewBuilder let extra: (UUID) -> Extra

    @State private var draft = ""
    /// 正在打字的那套。记 id 不记 Bool：直接换成改另一套的名字时，前一格的收尾才不会算到新的那格
    @FocusState private var focused: UUID?
    @State private var clickMonitor: Any?

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(entries) { entry in
                    if renaming == entry.id { field(entry) } else { chip(entry) }
                }
                Menu { add() } label: { Image(systemName: "plus") }
                    .menuStyle(.button)
                    .menuIndicator(.hidden)
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                    .fixedSize()
                    .help("新增一套")
                    .accessibilityLabel("新增一套")
            }
            .padding(.vertical, 2)
        }
        .onChange(of: renaming, initial: true) { was, id in
            // 改到一半又去改另一套（右键 → 重新命名、复制）：打了的先存
            if let was, let id, was != id { rename(was, draft) }
            guard let id, let entry = entries.first(where: { $0.id == id }) else { return stopWatchingClicks() }
            watchClicks()
            draft = entry.name
            // 栏位下一轮才出现，出现了才抓得住焦点
            DispatchQueue.main.async { focused = id }
        }
        .onDisappear(perform: stopWatchingClicks)
        .onChange(of: focused) { was, now in
            if let was, now != was { finish(was, save: true) }
        }
    }

    private func chip(_ entry: Entry) -> some View {
        let isCurrent = entry.id == currentID
        return Button { select(entry.id) } label: {
            HStack(spacing: 4) {
                if isCurrent { Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)) }
                Text(entry.name).lineLimit(1)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(Capsule().fill(isCurrent ? Color.accentColor.opacity(0.22) : Color.primary.opacity(0.07)))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
        .contextMenu {
            Button("重新命名") { renaming = entry.id }
            Button("複製") { duplicate(entry.id) }
            Button("刪除", role: .destructive) { remove(entry.id) }
                .disabled(entries.count < 2)
            extra(entry.id)
        }
    }

    private func field(_ entry: Entry) -> some View {
        TextField("名稱", text: $draft)
            .textFieldStyle(.plain)
            .focused($focused, equals: entry.id)
            .frame(width: 120)
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(Capsule().strokeBorder(Color.accentColor, lineWidth: 1.5))
            .onSubmit { finish(entry.id, save: true) }
            .onExitCommand { finish(entry.id, save: false) }
            // 改到一半切到别页也算改完
            .onDisappear { finish(entry.id, save: true) }
    }

    /// 点栏位外面 = 改完（同 Finder 改档名）。按钮、滑杆和空白处都不会自己把焦点抢走，要另外看。
    /// 整排共用一个：直接换成改另一套时，新的那格出现得比旧的收掉还早
    private func watchClicks() {
        guard clickMonitor == nil else { return }
        clickMonitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { event in
            let (number, point) = (event.windowNumber, event.locationInWindow)
            MainActor.assumeIsolated {
                guard let editor = NSApp.window(withWindowNumber: number)?.firstResponder as? NSTextView,
                      editor.convert(editor.bounds, to: nil).insetBy(dx: -12, dy: -5).contains(point)
                else {
                    if let renaming { finish(renaming, save: true) }
                    return
                }
            }
            return event
        }
    }

    private func stopWatchingClicks() {
        if let clickMonitor { NSEvent.removeMonitor(clickMonitor) }
        clickMonitor = nil
    }

    /// 空白的名字不算数，维持原来的
    private func finish(_ id: UUID, save: Bool) {
        guard renaming == id else { return }
        renaming = nil
        if save { rename(id, draft) }
    }
}
