import SwiftUI

/// 设定 →「內容」：选一套，下面是这一套里固定和隐藏的 App。长什么样子在「長相」页
struct ContentSettingsPage: View {
    @ObservedObject var prefs: Preferences

    @State private var renaming: UUID?
    /// 正在问要不要删的那套。内容没有复原，删之前一定要问
    @State private var deleting: ContentSet?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SavedSetBar(entries: prefs.contentLibrary.sets.map { .init(id: $0.id, name: $0.name) },
                        currentID: prefs.contentLibrary.currentID, renaming: $renaming,
                        select: { prefs.selectContent($0) },
                        rename: { id, name in prefs.editContents { $0.rename(id, name) } },
                        duplicate: { id in create { $0.duplicate(id) } },
                        remove: { id in deleting = prefs.contentLibrary.sets.first { $0.id == id } }) {
                Button("複製目前的") { create { $0.duplicate($0.currentID) } }
                Button("空白的") { create { $0.addEmpty() } }
            } extra: { _ in }
            .padding(.horizontal, 20)
            .padding(.top, 12)

            Form {
                Section {
                    PinnedAppsRow(title: "固定到工作列", pins: $prefs.dockPins, reorderable: true)
                    PinnedAppsRow(title: "固定到開始選單", pins: $prefs.startPins, reorderable: true)

                    Text("在條上或開始選單裡右鍵任意 App →「固定到工作列 / 開始選單」。固定到工作列的 App 沒在執行也會留在條上，點一下即開啟。資料夾在開始選單裡編輯。")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)

                    HiddenAppsRow(prefs: prefs)
                } footer: {
                    Text("每一套各有自己的固定項、資料夾和隱藏的 App，換一套就整組換掉；長相不會跟著變。")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            }
            .formStyle(.grouped)
        }
        .alert("刪除「\(deleting?.name ?? "")」？", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
               presenting: deleting) { set in
            Button("刪除", role: .destructive) { prefs.editContents { $0.remove(set.id) } }
            Button("取消", role: .cancel) {}
        } message: { set in
            Text(set.deleteWarning)
        }
    }

    /// 新的一套会自动选取，名字直接进入修改
    private func create(_ body: (inout ContentLibrary) -> Void) {
        prefs.editContents(body)
        renaming = prefs.contentLibrary.currentID
    }
}
