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
    @FocusState private var focused: Bool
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
        .onChange(of: renaming, initial: true) { _, id in
            guard let id, let entry = entries.first(where: { $0.id == id }) else { return }
            draft = entry.name
            // 栏位下一轮才出现，出现了才抓得住焦点
            DispatchQueue.main.async { focused = true }
        }
        .onChange(of: focused) { was, now in
            if was, !now { finish(save: true) }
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
            .focused($focused)
            .frame(width: 120)
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(Capsule().strokeBorder(Color.accentColor, lineWidth: 1.5))
            .onSubmit { finish(save: true) }
            .onExitCommand { finish(save: false) }
            .onAppear(perform: watchClicks)
            // 改到一半切到别页也算改完
            .onDisappear {
                if let clickMonitor { NSEvent.removeMonitor(clickMonitor) }
                clickMonitor = nil
                finish(save: true)
            }
    }

    /// 点栏位外面 = 改完（同 Finder 改档名）。按钮、滑杆和空白处都不会自己把焦点抢走，要另外看
    private func watchClicks() {
        guard clickMonitor == nil else { return }
        clickMonitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { event in
            let (number, point) = (event.windowNumber, event.locationInWindow)
            MainActor.assumeIsolated {
                guard let editor = NSApp.window(withWindowNumber: number)?.firstResponder as? NSTextView,
                      editor.convert(editor.bounds, to: nil).insetBy(dx: -12, dy: -5).contains(point)
                else { return finish(save: true) }
            }
            return event
        }
    }

    /// 空白的名字不算数，维持原来的
    private func finish(save: Bool) {
        guard let id = renaming else { return }
        renaming = nil
        if save { rename(id, draft) }
    }
}
